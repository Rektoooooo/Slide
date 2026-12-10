import AppKit

/// Wires keys, controllers and the pill together.
@MainActor
final class SlideController {
    static let shared = SlideController()

    private let tap = MediaKeyTap()
    private let volume = VolumeController()
    private let brightness = BrightnessController()
    private let hud = HUDController()
    private let mic = MicrophoneController()
    private let capsLock = CapsLockMonitor()
    private let micHotKey = HotKey()
    private let power = PowerMonitor()
    /// The shortcut currently registered, so a settings change re-registers only when it matters.
    private var registeredShortcut: MicShortcut?
    private var started = false
    private var batteryTask: Task<Void, Never>?
    private var monitorTask: Task<Void, Never>?
    private var powerFollowTask: Task<Void, Never>?
    private var lowBattery = LowBatteryTracker()
    /// The end the current scroll gesture already pushed against, so it bumps once.
    private var scrollEndReached: Direction?
    /// Volume and output changes made in the Sound panel, which shows them itself: no pill or banner for those.
    private var panelChanges = PanelChangeGuard()
    private static var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    /// The volume for the menu bar icon.
    let status = VolumeStatus()

    /// Keeps AirPods in High Stereo; the Sound panel shows its status and rate.
    let highStereo = HighStereo()

    /// Starts everything; `promptForAccess` shows the system Accessibility prompt if access is missing (the welcome
    /// window asks instead when it shows).
    func start(promptForAccess: Bool) {
        guard !started else { return }
        started = true
        Prefs.register()

        volume.onExternalChange = { [weak self] state in
            guard let self else { return }
            status.update(level: state.level, muted: state.muted)
            // While paused, macOS shows its own pop-up for the change; the menu bar icon still follows.
            guard !Prefs.paused, !panelChanges.quietsVolume(at: Self.now) else { return }
            hud.present(kind: .volume, level: state.level, muted: state.muted, output: state.output)
        }
        volume.onDeviceChange = { [weak self] device, state in
            guard let self else { return }
            status.update(level: state.level, muted: state.muted)
            // A switch made in the Sound panel is shown there already: no banner, no pill.
            let fromPanel = panelChanges.takeOutput(uid: device.uid, at: Self.now)
            if !fromPanel, BannerRule.shouldShow(enabled: Prefs.deviceBanner, onSpeakers: Prefs.bannerOnSpeakers,
                                                 paused: Prefs.paused, output: device.output) {
                showBanner(for: device, state: state)
            } else if !fromPanel, !Prefs.paused {
                hud.present(kind: .volume, level: state.level, muted: state.muted, output: state.output)
            }
            monitorBattery(of: device)
        }
        volume.start()
        monitorBattery(of: volume.currentDevice)
        if let state = volume.readState() { status.update(level: state.level, muted: state.muted) }
        refreshBrightness()

        hud.model.onDrag = { [weak self] fraction in self?.dragged(to: fraction) }
        tap.handler = { [weak self] event, flags in self?.handle(event, flags: flags) ?? false }

        // Microphone: the shortcut toggles it; mutes made elsewhere show the pill too.
        mic.onExternalChange = { [weak self] state in
            guard let self else { return }
            status.updateMic(state)
            hud.presentStatus(StatusState(kind: .microphone, isActive: state.muted))
        }
        // Another microphone became the default: the panel and the menu bar follow its mute state.
        mic.onDeviceChange = { [weak self] state in self?.status.updateMic(state) }
        mic.start()
        status.updateMic(mic.state)
        micHotKey.onPress = { [weak self] in self?.toggleMic() }
        applyMicShortcut()
        NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.applyMicShortcut() }
        }

        // Caps Lock.
        capsLock.onChange = { [weak self] on in
            guard let self, Prefs.capsLockPill, !Prefs.paused else { return }
            hud.presentStatus(StatusState(kind: .capsLock, isActive: on))
        }
        capsLock.start()

        // Plugging in and unplugging the charger; the banner follows the battery while it shows.
        power.onEvent = { [weak self] _, state in
            guard let self, Prefs.powerBanner, !Prefs.paused else { return }
            hud.presentPower(state)
            followPowerBanner()
        }
        power.onUpdate = { [weak self] state in self?.hud.updatePower(state) }
        power.start()

        // High Stereo: cheap while the setting is off, it only writes when `Prefs.highStereo` is on.
        highStereo.start()

        // Create the tap only once Accessibility is granted; before that the system refuses it.
        Task { @MainActor [tap] in
            await AccessibilityMonitor.shared.waitUntilTrusted(prompt: promptForAccess)
            tap.start()
        }
    }

    /// Mutes or unmutes the default microphone and shows the pill; for one that can't be muted, says so.
    func toggleMic() {
        guard let current = mic.state else { return }
        guard current.strategy != .unsupported else {
            hud.presentStatus(StatusState(kind: .microphone, isActive: false, unsupportedDevice: current.name))
            return
        }
        guard let state = mic.toggle() else { return }
        status.updateMic(state)
        hud.presentStatus(StatusState(kind: .microphone, isActive: state.muted))
    }

    /// The Sound panel's microphone button: like `toggleMic()` without the pill. A microphone that can't be muted
    /// stays as it is (the panel disables the button for it).
    func toggleMicFromPanel() {
        guard let current = mic.state, current.strategy != .unsupported, let state = mic.toggle() else { return }
        // The toggle recorded the new state itself, so the mute listener doesn't report it as an outside change.
        status.updateMic(state)
    }

    /// Shows a status pill as it would look, for the Indicators settings.
    func previewStatus(_ state: StatusState) {
        hud.presentStatus(state)
    }

    /// Right after plugging in or out, the charging current and the estimates settle within seconds without IOKit
    /// posting a change, so the banner reads the battery each second while it shows. If the time hasn't come in by
    /// the time it would hide, it stays up a little longer for it (about 3 s at most).
    private func followPowerBanner() {
        powerFollowTask?.cancel()
        powerFollowTask = Task { @MainActor [weak self] in
            for second in 1...7 {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled, let self else { return }
                power.refresh()
                guard let state = power.state else { return }
                if second >= 4 {
                    guard !state.hasTime else { return }
                    hud.extendPower(by: .milliseconds(1500))
                }
            }
        }
    }

    /// Shows the power banner with sample values, for the Indicators settings and `--demo-power`.
    func previewPower(pluggedIn: Bool) {
        hud.presentPower(.sample(pluggedIn: pluggedIn))
    }

    /// Whether this Mac has a battery, for the Indicators settings.
    var hasBattery: Bool { PowerMonitor.reading() != nil }

    /// Registers the mute shortcut the settings ask for, or none.
    private func applyMicShortcut() {
        let wanted: MicShortcut? = Prefs.micShortcutEnabled ? Prefs.micShortcut : nil
        guard wanted != registeredShortcut else { return }
        registeredShortcut = wanted
        if let wanted {
            micHotKey.register(keyCode: wanted.keyCode, modifiers: wanted.carbonModifiers)
        } else {
            micHotKey.unregister()
        }
    }

    /// Shows the pill at the current volume, for trying a look from Settings. Doesn't count towards Minimize.
    func showOnScreen() {
        guard let state = volume.readState() else { return }
        hud.present(kind: .volume, level: state.level, muted: state.muted, output: state.output, countsAsChange: false)
    }

    /// The current output device, for the settings preview.
    var currentDevice: DeviceInfo? { volume.currentDevice }

    /// Shows the device banner for the current output, for trying it from Settings. The low battery look uses sample
    /// levels, so it can be seen without draining a pair.
    func previewBanner(lowBattery: Bool = false) {
        guard let state = volume.readState() else { return }
        if lowBattery {
            let device = volume.currentDevice.flatMap { $0.bluetoothAddress == nil ? nil : $0 } ?? .sampleAirPods
            hud.presentDevice(device, level: state.level, muted: state.muted, battery: .sampleLow, lowBattery: true)
        } else if let device = volume.currentDevice {
            showBanner(for: device, state: state)
        }
    }

    /// While Bluetooth headphones are the output, reads their battery every 5 minutes and raises the low battery
    /// alert at 20 % and 10 %. The first reading only seeds the tracker: the connect banner already shows it.
    private func monitorBattery(of device: DeviceInfo?) {
        monitorTask?.cancel()
        monitorTask = nil
        guard let device, let address = device.bluetoothAddress else { return }
        monitorTask = Task { @MainActor [weak self] in
            var seeded = false
            var firstPass = true
            while !Task.isCancelled {
                // Every reading after the first waits, failed ones included: no tight loop for a device that never
                // reports a battery.
                if !firstPass { try? await Task.sleep(for: .seconds(300)) }
                firstPass = false
                guard !Task.isCancelled, let self else { return }
                guard let battery = await BatteryReader.read(address: address), let buds = battery.buds else { continue }
                if !seeded {
                    lowBattery.seed(level: buds)
                    seeded = true
                } else if lowBattery.check(level: buds) != nil, Prefs.lowBatteryAlert, !Prefs.paused,
                          let state = volume.readState() {
                    hud.presentDevice(device, level: state.level, muted: state.muted, battery: battery, lowBattery: true)
                }
            }
        }
    }

    /// The banner first, then its battery once read: right after a pair connects the level can take a second or
    /// two to appear, so one retry.
    private func showBanner(for device: DeviceInfo, state: VolumeState) {
        hud.presentDevice(device, level: state.level, muted: state.muted)
        batteryTask?.cancel()
        guard let address = device.bluetoothAddress else { return }
        batteryTask = Task { @MainActor [weak self] in
            for attempt in 0..<2 {
                if attempt > 0 { try? await Task.sleep(for: .milliseconds(1500)) }
                guard !Task.isCancelled else { return }
                if let battery = await BatteryReader.read(address: address) {
                    self?.hud.updateBattery(battery, for: address)
                    return
                }
            }
        }
    }

    /// Returns true when the key was handled (and should be swallowed).
    private func handle(_ event: MediaKeyEvent, flags: CGEventFlags) -> Bool {
        if Prefs.paused { return false }
        let option = flags.contains(.maskAlternate)
        let fine = option && flags.contains(.maskShift)
        // Option alone is macOS's shortcut for opening Sound or Displays settings.
        if option && !fine { return false }

        switch event.key {
        case .soundUp, .soundDown, .mute:
            guard volume.canControl, let state = volume.readState() else { return false }
            if event.isDown { adjustVolume(event.key, from: state, fine: fine) }
            return true
        case .brightnessUp, .brightnessDown:
            guard Prefs.brightnessHUD, brightness.isAvailable, let level = brightness.level() else { return false }
            if event.isDown { adjustBrightness(event.key, from: level, fine: fine) }
            return true
        }
    }

    private func adjustVolume(_ key: MediaKey, from state: VolumeState, fine: Bool) {
        var level = state.level
        var muted = state.muted
        var hit: Direction?
        if key == .mute {
            muted.toggle()
            volume.setMuted(muted)
        } else if let direction = key.direction {
            // Volume up while muted unmutes, as macOS does; only a press that changes nothing rubber-bands.
            if !(muted && direction == .up), RubberBand.triggers(level: level, direction: direction) { hit = direction }
            level = Level.step(level, direction, fine: fine)
            volume.setLevel(level)
            if muted && direction == .up {
                muted = false
                volume.setMuted(false)
            }
        }
        status.update(level: level, muted: muted)
        bumpIfAtEnd(from: state.level, to: level, hit: hit)
        hud.present(kind: .volume, level: level, muted: muted, output: state.output, hit: hit)
    }

    private func adjustBrightness(_ key: MediaKey, from current: Double, fine: Bool) {
        guard let direction = key.direction else { return }
        let hit = RubberBand.triggers(level: current, direction: direction) ? direction : nil
        let level = Level.step(current, direction, fine: fine)
        brightness.setLevel(level)
        status.updateBrightness(level)
        bumpIfAtEnd(from: current, to: level, hit: hit)
        hud.present(kind: .brightness, level: level, muted: false, output: .speakers, hit: hit)
    }

    /// Scrolling over the menu bar icon. Like the volume keys, but continuous: the bar follows at once (no glide, no
    /// icon bounce), and pushing on past an end stretches the pill and bumps the trackpad once per gesture, not once
    /// per scroll event.
    func scrollVolume(by delta: Double) {
        guard delta != 0, !Prefs.paused, volume.canControl, let state = volume.readState() else { return }
        let direction: Direction = delta > 0 ? .up : .down
        var muted = state.muted
        if RubberBand.triggers(level: state.level, direction: direction), !(muted && direction == .up) {
            let first = scrollEndReached != direction
            scrollEndReached = direction
            if first { bumpIfAtEnd(from: state.level, to: state.level, hit: direction) }
            hud.present(kind: .volume, level: state.level, muted: muted, output: state.output, hit: first ? direction : nil,
                        countsAsChange: false, quick: true)
            return
        }
        // Continuous: the volume follows the fingers, not the 1/16 grid the keys use.
        let level = Level.clamp(state.level + delta)
        // Arriving at an end bumps once (below); pushing on in the same gesture then stays quiet.
        scrollEndReached = level <= 0 || level >= 1 ? direction : nil
        volume.setLevel(level)
        if muted && direction == .up {
            muted = false
            volume.setMuted(false)
        }
        status.update(level: level, muted: muted)
        bumpIfAtEnd(from: state.level, to: level, hit: nil)
        hud.present(kind: .volume, level: level, muted: muted, output: state.output, countsAsChange: false, quick: true)
    }

    /// A new scroll gesture: the ends can stretch and bump again.
    func scrollGestureBegan() {
        scrollEndReached = nil
    }

    /// A light bump on the trackpad when a level arrives at 0 % or 100 %, or is pushed past it. macOS only plays it
    /// while a finger is on the trackpad (scrolling, dragging), so key presses stay silent.
    private func bumpIfAtEnd(from old: Double, to new: Double, hit: Direction?) {
        let arrived = old != new && (new <= 0 || new >= 1)
        guard Prefs.haptics, arrived || hit != nil else { return }
        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
    }

    /// The Sound panel's slider: like dragging the pill, without showing it.
    func setVolumeFromPanel(_ level: Double) {
        guard volume.canControl, let state = volume.readState() else { return }
        let level = Level.clamp(level)
        panelChanges.volumeSet(at: Self.now)
        bumpIfAtEnd(from: state.level, to: level, hit: nil)
        volume.setLevel(level)
        if state.muted && level > 0 { volume.setMuted(false) }
        status.update(level: level, muted: state.muted && level == 0)
    }

    /// The Sound panel is about to make the output with this UID the default: no banner when it lands.
    func panelWillSwitchOutput(to uid: String) {
        panelChanges.outputRequested(uid: uid, at: Self.now)
    }

    /// The Sound panel's Mute tile: the output's mute, without the pill.
    func toggleOutputMuteFromPanel() {
        guard volume.canControl, let state = volume.readState() else { return }
        panelChanges.volumeSet(at: Self.now)
        volume.setMuted(!state.muted)
        status.update(level: state.level, muted: !state.muted)
    }

    /// Whether the built-in display's brightness can be set (a lid-closed or desktop Mac: no).
    var brightnessAvailable: Bool { brightness.isAvailable }

    /// Reads the brightness fresh into `status`, for the panel's slider.
    func refreshBrightness() {
        if let level = brightness.level() { status.updateBrightness(level) }
    }

    /// The Sound panel's brightness slider: like dragging the brightness pill, without showing it.
    func setBrightnessFromPanel(_ level: Double) {
        let level = Level.clamp(level)
        if let current = brightness.level() { bumpIfAtEnd(from: current, to: level, hit: nil) }
        brightness.setLevel(level)
        status.updateBrightness(level)
    }

    /// Turns Instant mic on or off for every UI (the Sound panel and the AirPods tab) and returns the resulting state.
    /// Turning it on without Microphone permission asks for it first, and only switches on if it is granted. If it was
    /// refused before, macOS won't ask again: System Settings opens at Microphone instead of the switch failing
    /// silently. `HighStereo` follows the preference by itself (see `HighStereo.observePreferences`).
    @discardableResult
    func setInstantMic(_ on: Bool) async -> Bool {
        guard on, !InstantMic.permissionGranted else {
            UserDefaults.standard.set(on, forKey: PrefKey.instantMic)
            return on
        }
        guard !InstantMic.permissionRefused else {
            PanelLinks.openMicrophonePrivacy()
            return Prefs.instantMic
        }
        if await InstantMic.requestPermission() { UserDefaults.standard.set(true, forKey: PrefKey.instantMic) }
        return Prefs.instantMic
    }

    /// Click & drag on the pill sets the level of whatever it is showing.
    private func dragged(to fraction: Double) {
        switch hud.model.pill.kind {
        case .volume:
            guard let state = volume.readState() else { return }
            bumpIfAtEnd(from: state.level, to: fraction, hit: nil)
            volume.setLevel(fraction)
            if state.muted && fraction > 0 { volume.setMuted(false) }
            status.update(level: fraction, muted: state.muted && fraction == 0)
            hud.present(kind: .volume, level: fraction, muted: state.muted && fraction == 0, output: state.output, countsAsChange: false,
                        quick: true)
        case .brightness:
            if let current = brightness.level() { bumpIfAtEnd(from: current, to: fraction, hit: nil) }
            brightness.setLevel(fraction)
            status.updateBrightness(fraction)
            hud.present(kind: .brightness, level: fraction, muted: false, output: .speakers, countsAsChange: false, quick: true)
        }
    }
}
