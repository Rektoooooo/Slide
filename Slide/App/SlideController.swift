import AppKit

/// Wires keys, controllers and the pill together.
@MainActor
final class SlideController {
    static let shared = SlideController()

    private let tap = MediaKeyTap()
    private let volume = VolumeController()
    private let brightness = BrightnessController()
    private let hud = HUDController()
    private var started = false
    private var batteryTask: Task<Void, Never>?

    /// The volume for the menu bar icon.
    let status = VolumeStatus()

    func start() {
        guard !started else { return }
        started = true
        Prefs.register()

        volume.onExternalChange = { [weak self] state in
            guard let self else { return }
            status.update(level: state.level, muted: state.muted)
            // While paused, macOS shows its own pop-up for the change; the menu bar icon still follows.
            guard !Prefs.paused else { return }
            hud.present(kind: .volume, level: state.level, muted: state.muted, output: state.output)
        }
        volume.onDeviceChange = { [weak self] device, state in
            guard let self else { return }
            status.update(level: state.level, muted: state.muted)
            if BannerRule.shouldShow(enabled: Prefs.deviceBanner, onSpeakers: Prefs.bannerOnSpeakers,
                                     paused: Prefs.paused, output: device.output) {
                showBanner(for: device, state: state)
            } else if !Prefs.paused {
                hud.present(kind: .volume, level: state.level, muted: state.muted, output: state.output)
            }
        }
        volume.start()
        if let state = volume.readState() { status.update(level: state.level, muted: state.muted) }

        hud.model.onDrag = { [weak self] fraction in self?.dragged(to: fraction) }
        tap.handler = { [weak self] event, flags in self?.handle(event, flags: flags) ?? false }

        // Create the tap only once Accessibility is granted; before that the system refuses it.
        Task { @MainActor [tap] in
            await AccessibilityMonitor.shared.waitUntilTrusted()
            tap.start()
        }
    }

    /// Shows the pill at the current volume, for trying a look from Settings. Doesn't count towards Minimize.
    func showOnScreen() {
        guard let state = volume.readState() else { return }
        hud.present(kind: .volume, level: state.level, muted: state.muted, output: state.output, countsAsChange: false)
    }

    /// The current output device, for the settings preview.
    var currentDevice: DeviceInfo? { volume.currentDevice }

    /// Shows the device banner for the current output, for trying it from Settings.
    func previewBanner() {
        guard let device = volume.currentDevice, let state = volume.readState() else { return }
        showBanner(for: device, state: state)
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
        hud.present(kind: .volume, level: level, muted: muted, output: state.output, hit: hit)
    }

    private func adjustBrightness(_ key: MediaKey, from current: Double, fine: Bool) {
        guard let direction = key.direction else { return }
        let hit = RubberBand.triggers(level: current, direction: direction) ? direction : nil
        let level = Level.step(current, direction, fine: fine)
        brightness.setLevel(level)
        hud.present(kind: .brightness, level: level, muted: false, output: .speakers, hit: hit)
    }

    /// Click & drag on the pill sets the level of whatever it is showing.
    private func dragged(to fraction: Double) {
        switch hud.model.pill.kind {
        case .volume:
            guard let state = volume.readState() else { return }
            volume.setLevel(fraction)
            if state.muted && fraction > 0 { volume.setMuted(false) }
            status.update(level: fraction, muted: state.muted && fraction == 0)
            hud.present(kind: .volume, level: fraction, muted: state.muted && fraction == 0, output: state.output, countsAsChange: false)
        case .brightness:
            brightness.setLevel(fraction)
            hud.present(kind: .brightness, level: fraction, muted: false, output: .speakers, countsAsChange: false)
        }
    }
}
