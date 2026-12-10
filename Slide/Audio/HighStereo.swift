import AppKit
import CoreAudio
import IOKit

/// Keeps AirPods in macOS's "High Stereo HFP" mode: the output stays 48 kHz stereo while the microphone is in use,
/// instead of dropping to 24 kHz call quality. The mode is the CoreAudio property `'btfo'` of the Bluetooth audio
/// driver (BTAudioHALPlugin); see HANDOFF.md, "AirPods controls and High Stereo".
///
/// - Slide writes the property on the output device only (the input rejects the write but follows).
/// - The mode only takes while the output is idle, so Slide engages when `DeviceIsRunningSomewhere` is 0 and re-reads
///   after ~1.5 s to confirm. A driver that drops it again is not retried until the output goes idle or busy again.
/// - Slide never writes while Airband (`codes.kaeden.airband`) runs, and doesn't try while a Bluetooth keyboard or
///   mouse is connected (it blocks the mode).
/// - It releases (writes 0) only a mode it owns: one it switched on, or one it found on while the setting is on (left
///   by a copy that crashed or was killed rather than quit). A mode found on while the setting is off is left alone.
///
/// `SlideController` owns it. Call `start()` to begin and `stop()` to end (also on app quit). It follows the four
/// preferences itself, whoever writes them (`observePreferences`).
@MainActor @Observable
final class HighStereo {
    /// What a UI shows.
    private(set) var status: QualityStatus = .off
    /// The output's nominal sample rate, read on each property notification. It lags a change by a moment.
    private(set) var outputSampleRate: Double?
    /// The default output is Bluetooth and exposes the mode (AirPods-like), whatever the setting says. `status` can't
    /// tell: with the setting off it is `.off` for every output.
    private(set) var outputSupportsHighStereo = false

    @ObservationIgnored private let instantMic = InstantMic()
    @ObservationIgnored private var started = false
    @ObservationIgnored private var outputID = AudioObjectID(kAudioObjectUnknown)
    @ObservationIgnored private var inputID = AudioObjectID(kAudioObjectUnknown)
    @ObservationIgnored private var listeners: [(id: AudioObjectID, address: AudioObjectPropertyAddress, block: AudioObjectPropertyListenerBlock)] = []
    @ObservationIgnored private var observers: [(center: NotificationCenter, token: NSObjectProtocol)] = []

    // Environment samples.
    /// The four preferences as last seen, so a defaults write that touched something else is ignored.
    @ObservationIgnored private var seenPreferences = QualityPreferences.current
    @ObservationIgnored private var asleep = false
    @ObservationIgnored private var screenLocked = false
    @ObservationIgnored private var airbandRunning = false

    // Ownership and retry state.
    /// Slide owns the mode (it switched it on, or took it over: `QualityPolicy.adoptsExistingMode`), so Slide switches
    /// it off.
    @ObservationIgnored private var engagedBySlide = false
    @ObservationIgnored private var engagedDevice = AudioObjectID(kAudioObjectUnknown)
    /// A write is waiting for its re-read.
    @ObservationIgnored private var confirming = false
    /// The last engage didn't hold (or the write failed): wait for the output to change state before trying again.
    @ObservationIgnored private var engageSuppressed = false
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var confirmTask: Task<Void, Never>?
    @ObservationIgnored private var timerTask: Task<Void, Never>?
    /// A "Pause briefly" run is in progress.
    @ObservationIgnored private var pausing = false

    static let airbandBundleID = "codes.kaeden.airband"
    private static let confirmDelay: Duration = .milliseconds(1500)
    private static let pollInterval: Duration = .seconds(30)

    private static let modeSelector: UInt32 = 0x6274_666F // 'btfo'
    private static let modeKey = "kBluetoothAudioDevicePropertyFormat"
    private static let globalScope = UInt32(kAudioObjectPropertyScopeGlobal)

    // MARK: Lifecycle

    func start() {
        guard !started else { return }
        started = true
        airbandRunning = Self.isAirbandRunning()

        var address = Self.address(UInt32(kAudioHardwarePropertyDefaultOutputDevice))
        let block = Self.makeListener { [weak self] in self?.defaultOutputChanged() }
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, DispatchQueue.main, block)
        listeners.append((AudioObjectID(kAudioObjectSystemObject), address, block))

        let workspace = NSWorkspace.shared.notificationCenter
        observe(workspace, NSWorkspace.willSleepNotification) { $0.asleep = true }
        observe(workspace, NSWorkspace.didWakeNotification) { $0.asleep = false; $0.engageSuppressed = false }
        observe(workspace, NSWorkspace.didLaunchApplicationNotification) { $0.airbandRunning = Self.isAirbandRunning() }
        observe(workspace, NSWorkspace.didTerminateApplicationNotification) { $0.airbandRunning = Self.isAirbandRunning() }
        let distributed = DistributedNotificationCenter.default()
        observe(distributed, Notification.Name("com.apple.screenIsLocked")) { $0.screenLocked = true }
        observe(distributed, Notification.Name("com.apple.screenIsUnlocked")) { $0.screenLocked = false; $0.engageSuppressed = false }
        observe(NotificationCenter.default, NSApplication.willTerminateNotification) { $0.stop() }
        observePreferences()

        attach()
        evaluate()
    }

    /// Releases the mode if Slide engaged it, stops the microphone stream and removes every listener.
    func stop() {
        guard started else { return }
        started = false
        confirmTask?.cancel()
        timerTask?.cancel()
        confirmTask = nil
        timerTask = nil
        confirming = false
        release()
        detach(includingSystem: true)
        for (center, token) in observers { center.removeObserver(token) }
        observers.removeAll()
        outputID = AudioObjectID(kAudioObjectUnknown)
        inputID = AudioObjectID(kAudioObjectUnknown)
        outputSampleRate = nil
        outputSupportsHighStereo = false
        status = .off
    }

    /// A preference changed (`highStereo`, `instantMic`, `idleReleaseMinutes` or `releaseOnLockAndSleep`). Safe to
    /// repeat: a second call finds the write confirming and engages nothing twice.
    func settingsChanged() {
        seenPreferences = .current
        engageSuppressed = false
        evaluate()
    }

    /// Re-evaluates when one of the four preferences differs from the last value seen. `UserDefaults` posts for every
    /// write in the app, so the comparison keeps the unrelated ones from triggering an evaluation.
    private func observePreferences() {
        seenPreferences = .current
        let token = Self.makeObserver(NotificationCenter.default, UserDefaults.didChangeNotification) { [weak self] in
            guard let self, QualityPreferences.current != seenPreferences else { return }
            settingsChanged()
        }
        observers.append((NotificationCenter.default, token))
    }

    // MARK: Pause briefly

    /// The user pressed "Pause briefly": pauses playback so the output goes idle, lets the engine engage by itself,
    /// then resumes (see `PauseBriefly`). Run it from an unstructured task, not one a view cancels: a cancelled sleep
    /// would skip the wait and the resume press. Nil when there is nothing to do: the status isn't
    /// `.waitingForPlaybackToStop`, or a run is already going.
    func pauseBrieflyToSwitch() async -> PauseOutcome? {
        guard started, !pausing, status == .waitingForPlaybackToStop, outputID != kAudioObjectUnknown else { return nil }
        pausing = true
        defer { pausing = false }
        // Who plays to the output before the press: an app that joins them afterwards was started by the key (it went
        // to the last "now playing" app, not to what holds the output), so the run undoes at once.
        let output = outputID
        let before = Set(await MicUsers.read(outputDevice: output).map(\.pid))
        var machine = PauseBriefly()
        while true {
            let running = (getUInt32(outputID, UInt32(kAudioDevicePropertyDeviceIsRunningSomewhere)) ?? 0) != 0
            let started = await MicUsers.read(outputDevice: output).contains { !before.contains($0.pid) }
            switch machine.next(.init(outputRunning: running, modeConfirmed: status == .on && !confirming,
                                      anotherAppStarted: started)) {
            case .pressPlayPause:
                MediaPlayback.postPlayPause()
            case .wait:
                try? await Task.sleep(for: PauseBriefly.tick)
            case .pressPlayPauseAndFinish(let outcome):
                MediaPlayback.postPlayPause()
                return outcome
            }
        }
    }

    // MARK: Policy

    private func evaluate() {
        guard started else { return }
        let enabled = Prefs.highStereo
        let capable = outputID != kAudioObjectUnknown
        let releaseOnLock = Prefs.releaseOnLockAndSleep
        let idleLimit = TimeInterval(Prefs.idleReleaseMinutes * 60)

        let inputs = QualityInputs(
            enabled: enabled,
            outputIsBluetoothWithHighStereo: capable,
            currentlyOn: capable ? readMode(outputID) : nil,
            outputRunning: capable && (getUInt32(outputID, UInt32(kAudioDevicePropertyDeviceIsRunningSomewhere)) ?? 0) != 0,
            userIdleSeconds: idleLimit > 0 ? Self.userIdleSeconds() : 0,
            idleLimitSeconds: idleLimit,
            screenLocked: releaseOnLock && screenLocked,
            asleep: releaseOnLock && asleep,
            airbandRunning: airbandRunning,
            bluetoothHIDConnected: enabled && capable && Self.bluetoothHIDConnected(),
            instantMicEnabled: Prefs.instantMic)

        if !engagedBySlide, QualityPolicy.adoptsExistingMode(inputs) {
            engagedBySlide = true
            engagedDevice = outputID
        }
        let outcome = QualityPolicy.decide(inputs)
        var newStatus = outcome.status
        switch outcome.decision {
        case .engage:
            if confirming {
                break
            } else if engageSuppressed || !engage() {
                newStatus = .waitingForPlaybackToStop
            }
        case .release:
            release()
        case .nothing:
            break
        }
        status = newStatus

        let micShouldRun = !confirming
            && QualityPolicy.instantMicShouldRun(inputs: inputs, status: newStatus, micPermissionGranted: InstantMic.permissionGranted)
        if micShouldRun, inputID == kAudioObjectUnknown { inputID = findInput(for: outputID) ?? AudioObjectID(kAudioObjectUnknown) }
        instantMic.update(shouldRun: micShouldRun, device: inputID == kAudioObjectUnknown ? nil : inputID)

        refreshSampleRate()
        let needsPolling = enabled && (newStatus == .on || newStatus == .idleReleased || newStatus == .blockedByBluetoothHID)
        setPolling(needsPolling)
    }

    /// Writes 1 and schedules the confirming re-read. False when the write failed.
    private func engage() -> Bool {
        guard writeMode(outputID, on: true) else {
            engageSuppressed = true
            return false
        }
        engagedBySlide = true
        engagedDevice = outputID
        confirming = true
        generation += 1
        let token = generation
        let device = outputID
        confirmTask?.cancel()
        confirmTask = Task {
            try? await Task.sleep(for: Self.confirmDelay)
            guard !Task.isCancelled, token == generation else { return }
            confirm(device)
        }
        return true
    }

    private func confirm(_ device: AudioObjectID) {
        confirming = false
        if readMode(device) != true {
            // The driver dropped it (audio started, or a keyboard or mouse blocks it): no retry until the output's
            // running state changes.
            engagedBySlide = false
            engageSuppressed = true
        }
        evaluate()
    }

    /// Writes 0 on the device Slide engaged, if Slide engaged it. Stops the microphone stream first: an open
    /// microphone with the mode off would drop the output to call quality.
    private func release() {
        instantMic.stop()
        confirmTask?.cancel()
        confirming = false
        guard engagedBySlide else { return }
        engagedBySlide = false
        if engagedDevice != kAudioObjectUnknown { writeMode(engagedDevice, on: false) }
        engagedDevice = AudioObjectID(kAudioObjectUnknown)
    }

    private func setPolling(_ needed: Bool) {
        if !needed {
            timerTask?.cancel()
            timerTask = nil
        } else if timerTask == nil {
            timerTask = Task { [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: Self.pollInterval)
                    guard !Task.isCancelled else { return }
                    self?.evaluate()
                }
            }
        }
    }

    // MARK: Devices

    private func defaultOutputChanged() {
        let newOutput = Self.defaultOutput()
        // Slide's mode belongs to the device it was written on; give it back before switching away.
        if engagedBySlide, engagedDevice != newOutput { release() }
        engageSuppressed = false
        attach()
        evaluate()
    }

    /// Finds the default output, keeps it if it's Bluetooth and exposes `'btfo'`, and listens to it.
    private func attach() {
        detach(includingSystem: false)
        outputID = AudioObjectID(kAudioObjectUnknown)
        inputID = AudioObjectID(kAudioObjectUnknown)
        outputSampleRate = nil
        outputSupportsHighStereo = false
        guard let device = Self.defaultOutput(), isHighStereoCapable(device) else { return }
        outputSupportsHighStereo = true
        outputID = device
        inputID = findInput(for: device) ?? AudioObjectID(kAudioObjectUnknown)

        watch(device, UInt32(kAudioDevicePropertyDeviceIsRunningSomewhere)) { [weak self] in
            self?.engageSuppressed = false
            self?.evaluate()
        }
        watch(device, Self.modeSelector) { [weak self] in self?.evaluate() }
        watch(device, UInt32(kAudioDevicePropertyNominalSampleRate), scope: UInt32(kAudioDevicePropertyScopeOutput)) { [weak self] in
            self?.refreshSampleRate()
        }
    }

    private func isHighStereoCapable(_ device: AudioObjectID) -> Bool {
        guard getUInt32(device, UInt32(kAudioDevicePropertyTransportType)) == kAudioDeviceTransportTypeBluetooth else { return false }
        var address = Self.address(Self.modeSelector)
        return AudioObjectHasProperty(device, &address)
    }

    /// The input device of the same headset. A Bluetooth headset's devices share an address: the UIDs are
    /// `<address>:output` and `<address>:input`. A device without that suffix falls back to the same model UID and
    /// name. See `HeadsetMatch`.
    private func findInput(for output: AudioObjectID) -> AudioObjectID? {
        guard let outputUID = string(output, UInt32(kAudioDevicePropertyDeviceUID)) else { return nil }
        var address = Self.address(UInt32(kAudioHardwarePropertyDevices))
        var size = UInt32(0)
        let system = AudioObjectID(kAudioObjectSystemObject)
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr, size > 0 else { return nil }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &ids) == noErr else { return nil }

        return ids.first { id in
            guard id != output,
                  getUInt32(id, UInt32(kAudioDevicePropertyTransportType)) == kAudioDeviceTransportTypeBluetooth,
                  hasInputStreams(id),
                  let uid = string(id, UInt32(kAudioDevicePropertyDeviceUID)) else { return false }
            return HeadsetMatch.matches(
                outputUID: outputUID, inputUID: uid,
                outputModelUID: string(output, UInt32(kAudioDevicePropertyModelUID)),
                inputModelUID: string(id, UInt32(kAudioDevicePropertyModelUID)),
                outputName: string(output, UInt32(kAudioObjectPropertyName)),
                inputName: string(id, UInt32(kAudioObjectPropertyName)))
        }
    }

    private func hasInputStreams(_ device: AudioObjectID) -> Bool {
        var address = Self.address(UInt32(kAudioDevicePropertyStreams), scope: UInt32(kAudioDevicePropertyScopeInput))
        var size = UInt32(0)
        return AudioObjectGetPropertyDataSize(device, &address, 0, nil, &size) == noErr && size > 0
    }

    private static func defaultOutput() -> AudioObjectID? {
        var address = address(UInt32(kAudioHardwarePropertyDefaultOutputDevice))
        var id = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &id) == noErr,
              id != kAudioObjectUnknown else { return nil }
        return id
    }

    private func refreshSampleRate() {
        guard outputID != kAudioObjectUnknown else { outputSampleRate = nil; return }
        var address = Self.address(UInt32(kAudioDevicePropertyNominalSampleRate), scope: UInt32(kAudioDevicePropertyScopeOutput))
        var rate = Float64(0)
        var size = UInt32(MemoryLayout<Float64>.size)
        let ok = AudioObjectGetPropertyData(outputID, &address, 0, nil, &size, &rate) == noErr
        let value = ok && rate > 0 ? rate : nil
        if value != outputSampleRate { outputSampleRate = value }
    }

    // MARK: The 'btfo' property

    /// Reads the mode. The value is a `CFDictionary`, read through an 8-byte `Unmanaged` (a 4-byte read fails `'!siz'`).
    private func readMode(_ device: AudioObjectID) -> Bool? {
        var address = Self.address(Self.modeSelector)
        var value: Unmanaged<CFTypeRef>?
        var size = UInt32(MemoryLayout<Unmanaged<CFTypeRef>?>.size)
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &value) == noErr, let value else { return nil }
        let object = value.takeRetainedValue()
        guard let number = (object as? NSDictionary)?[Self.modeKey] as? NSNumber else { return nil }
        return number.intValue != 0
    }

    /// Writes the mode (on the output device only).
    @discardableResult
    private func writeMode(_ device: AudioObjectID, on: Bool) -> Bool {
        var address = Self.address(Self.modeSelector)
        var value = [Self.modeKey: NSNumber(value: on ? 1 : 0)] as CFDictionary
        return withUnsafeMutablePointer(to: &value) {
            AudioObjectSetPropertyData(device, &address, 0, nil, UInt32(MemoryLayout<CFDictionary>.size), $0) == noErr
        }
    }

    // MARK: Environment

    private static func isAirbandRunning() -> Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: airbandBundleID).isEmpty
    }

    /// Seconds since the last keyboard, mouse or trackpad event.
    private static func userIdleSeconds() -> TimeInterval {
        CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: CGEventType(rawValue: ~0)!)
    }

    /// A Bluetooth keyboard or mouse is connected, from the IOKit registry (no Bluetooth permission needed).
    private static func bluetoothHIDConnected() -> Bool {
        var iterator = io_iterator_t()
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOHIDDevice"), &iterator) == KERN_SUCCESS else {
            return false
        }
        defer { IOObjectRelease(iterator) }
        while true {
            let entry = IOIteratorNext(iterator)
            if entry == 0 { return false }
            defer { IOObjectRelease(entry) }
            func property(_ key: String) -> Any? {
                IORegistryEntryCreateCFProperty(entry, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
            }
            if BluetoothHID.isKeyboardOrMouse(transport: property("Transport") as? String,
                                              usagePage: property("PrimaryUsagePage") as? Int,
                                              usage: property("PrimaryUsage") as? Int) {
                return true
            }
        }
    }

    // MARK: Listener plumbing

    /// Observes a notification and runs `action` on the main actor.
    private func observe(_ center: NotificationCenter, _ name: Notification.Name,
                         _ action: @escaping @MainActor @Sendable (HighStereo) -> Void) {
        let token = Self.makeObserver(center, name) { [weak self] in
            guard let self else { return }
            action(self)
            evaluate()
        }
        observers.append((center, token))
    }

    private nonisolated static func makeObserver(_ center: NotificationCenter, _ name: Notification.Name,
                                                 _ action: @escaping @MainActor @Sendable () -> Void) -> NSObjectProtocol {
        center.addObserver(forName: name, object: nil, queue: .main) { _ in
            // Delivered on the main queue: run now, not in a Task, so the quit handler switches High Stereo back off
            // before the app exits.
            MainActor.assumeIsolated { action() }
        }
    }

    private func watch(_ device: AudioObjectID, _ selector: UInt32, scope: UInt32 = HighStereo.globalScope,
                       _ action: @escaping @MainActor @Sendable () -> Void) {
        var address = Self.address(selector, scope: scope)
        guard AudioObjectHasProperty(device, &address) else { return }
        let block = Self.makeListener(action)
        AudioObjectAddPropertyListenerBlock(device, &address, DispatchQueue.main, block)
        listeners.append((device, address, block))
    }

    private func detach(includingSystem: Bool) {
        listeners.removeAll { listener in
            if listener.id == AudioObjectID(kAudioObjectSystemObject), !includingSystem { return false }
            var address = listener.address
            AudioObjectRemovePropertyListenerBlock(listener.id, &address, DispatchQueue.main, listener.block)
            return true
        }
    }

    /// Built outside any actor-isolated closure: a main-actor closure handed to a framework callback is checked at
    /// runtime (see tasks/lessons.md). It hops to the main actor itself.
    private nonisolated static func makeListener(_ action: @escaping @MainActor @Sendable () -> Void) -> AudioObjectPropertyListenerBlock {
        { _, _ in Task { @MainActor in action() } }
    }

    private static func address(_ selector: UInt32, scope: UInt32 = HighStereo.globalScope) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: UInt32(kAudioObjectPropertyElementMain))
    }

    private func getUInt32(_ device: AudioObjectID, _ selector: UInt32) -> UInt32? {
        var address = Self.address(selector)
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(device, &address, 0, nil, &size, &value) == noErr ? value : nil
    }

    private func string(_ device: AudioObjectID, _ selector: UInt32) -> String? {
        var address = Self.address(selector)
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &value) == noErr, let value else { return nil }
        return value.takeRetainedValue() as String
    }
}

/// The preferences `HighStereo` reads, for spotting a change.
private struct QualityPreferences: Equatable {
    var highStereo: Bool
    var instantMic: Bool
    var idleReleaseMinutes: Int
    var releaseOnLockAndSleep: Bool

    @MainActor static var current: QualityPreferences {
        QualityPreferences(highStereo: Prefs.highStereo, instantMic: Prefs.instantMic,
                           idleReleaseMinutes: Prefs.idleReleaseMinutes, releaseOnLockAndSleep: Prefs.releaseOnLockAndSleep)
    }
}
