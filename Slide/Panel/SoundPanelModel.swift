import Foundation
import Observation
import os

/// What the Sound panel shows: the devices, their batteries, the levels and the settings it offers (from
/// `SlideController`, `HighStereo` and `Prefs`).
@MainActor @Observable
final class SoundPanelModel {
    let devices = AudioDevices()
    let prefs = PanelPrefs()
    /// The current output's AirPods listening mode, followed while the panel shows.
    let listeningMode = ListeningModeControl()
    /// Battery levels by Bluetooth address. Read while the panel shows; the last reading is kept, so a reopened panel
    /// starts at the right height.
    private(set) var batteries: [String: DeviceBattery] = [:]

    /// The built-in display's brightness can be set. Read each time the panel opens.
    private(set) var brightnessAvailable = false
    /// This Mac has a battery (the Charging tile is for those).
    private(set) var hasBattery = false
    /// Microphone permission was already granted when the panel opened: the only case the meter runs in.
    private(set) var micPermissionGranted = false
    /// The selected input's level, 0...1, while the meter runs.
    private(set) var meterLevel = 0.0
    @ObservationIgnored private var activeMeter: InputMeter?

    @ObservationIgnored private static let log = Logger(subsystem: "dev.sebkucera.Slide", category: "panel")

    var status: VolumeStatus { SlideController.shared.status }

    /// The default output, as listed.
    var current: OutputDevice? { devices.outputs.first { $0.uid == devices.defaultUID } }

    /// False when the output has no volume Slide can set (HDMI, some DACs), or there is no output at all.
    var volumeSettable: Bool { current?.volumeSettable ?? false }

    var highStereo: HighStereo { SlideController.shared.highStereo }

    /// The selected input, as listed.
    var currentInput: InputDevice? { devices.inputs.first { $0.uid == devices.defaultInputUID } }

    /// The input the meter listens to: only with permission already granted (the meter never asks), and never a
    /// Bluetooth one (opening it would switch the headset to call quality).
    var meterInput: InputDevice? {
        guard micPermissionGranted, let input = currentInput, !input.isBluetooth else { return nil }
        return input
    }

    /// Installs the device listeners on the first showing and reads the current state.
    func panelWillShow() {
        devices.start()
        let controller = SlideController.shared
        brightnessAvailable = controller.brightnessAvailable
        controller.refreshBrightness()
        hasBattery = controller.hasBattery
        micPermissionGranted = InstantMic.permissionGranted
        prefs.start()
    }

    /// The panel closed: stop following settings and give the microphone back, in case the meter's task hasn't
    /// been cancelled yet.
    func panelDidHide() {
        prefs.stop()
        listeningMode.stop()
        activeMeter?.stop()
        activeMeter = nil
        meterLevel = 0
    }

    func setVolume(_ level: Double) {
        SlideController.shared.setVolumeFromPanel(level)
    }

    func setBrightness(_ level: Double) {
        SlideController.shared.setBrightnessFromPanel(level)
    }

    /// The quality badge for an output's caption: only the current Bluetooth output has one.
    func badge(for device: OutputDevice) -> QualityBadge? {
        guard device.uid == devices.defaultUID else { return device.sampleRateText.map { QualityBadge(kind: .plain, text: $0) } }
        let bluetooth = device.bluetoothAddress != nil
        let engine = highStereo
        // High Stereo's own reading of the rate is the fresher one: the device list only reloads on a device change.
        let rate = engine.outputSupportsHighStereo ? engine.outputSampleRate ?? device.sampleRate : device.sampleRate
        return AudioQuality.badge(sampleRate: rate, isBluetooth: bluetooth,
                                  highStereoOn: engine.outputSupportsHighStereo && engine.status == .on)
    }

    // MARK: AirPods

    /// The AirPods section shows for an output with High Stereo or a listening mode.
    var showsAirPodsSection: Bool { highStereo.outputSupportsHighStereo || listeningMode.available }

    /// Follows the current output's listening mode until cancelled. The panel's views own the task, so it ends when
    /// the panel closes or the output changes.
    func followListeningMode() async {
        guard let device = current?.objectID else { return }
        listeningMode.follow(device)
        // Cancelled tasks can end after the next one started following another output: only stop our own.
        defer { listeningMode.stop(ifFollowing: device) }
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(3600))
        }
    }

    func setListeningMode(_ mode: ListeningMode) {
        listeningMode.set(mode)
    }

    func setHighStereo(_ on: Bool) {
        write(PrefKey.highStereo, on)
    }

    /// See `SlideController.setInstantMic(_:)`: it asks for permission or sends the user to System Settings.
    func setInstantMic(_ on: Bool) {
        Task {
            await SlideController.shared.setInstantMic(on)
            micPermissionGranted = InstantMic.permissionGranted
            prefs.refresh()
        }
    }

    // MARK: Microphone

    func toggleMicMute() {
        SlideController.shared.toggleMicFromPanel()
    }

    /// Makes `input` the default input.
    func select(_ input: InputDevice) {
        guard input.uid != devices.defaultInputUID else { return }
        guard devices.setDefaultInput(input) else {
            Self.log.error("switching the input was refused")
            return
        }
        devices.refresh()
    }

    /// Reads the input's level about 15 times a second until cancelled (the panel's views own the task). The device
    /// is opened here and always closed on the way out.
    func runMeter(on input: InputDevice) async {
        guard let meter = InputMeter(device: input.objectID) else { return }
        activeMeter?.stop()
        activeMeter = meter
        defer {
            meter.stop()
            if activeMeter === meter { activeMeter = nil }
            meterLevel = 0
        }
        var level = 0.0
        while !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(66))
            guard !Task.isCancelled else { break }
            level = LevelMeter.smooth(previous: level, target: LevelMeter.position(peak: meter.takePeak()))
            if abs(level - meterLevel) > 0.004 { meterLevel = level }
        }
    }

    // MARK: Quick actions

    func toggleOutputMute() {
        SlideController.shared.toggleOutputMuteFromPanel()
    }

    func setCapsLockPill(_ on: Bool) { write(PrefKey.capsLockPill, on) }
    func setPowerBanner(_ on: Bool) { write(PrefKey.powerBanner, on) }
    func setPaused(_ on: Bool) { write(PrefKey.paused, on) }

    private func write(_ key: String, _ value: Bool) {
        UserDefaults.standard.set(value, forKey: key)
        prefs.refresh()
    }

    /// Makes `device` the default output. Slide's own banner stays quiet for it: the panel already shows the switch.
    func select(_ device: OutputDevice) {
        guard device.uid != devices.defaultUID else { return }
        SlideController.shared.panelWillSwitchOutput(to: device.uid)
        guard devices.setDefaultOutput(device) else {
            Self.log.error("switching the output was refused")
            return
        }
        devices.refresh()
        // Alert sounds follow the output only when Sound settings say "Selected sound output device".
        let systemFollows = devices.systemOutputUID() == device.uid
        Self.log.debug("output switched; alert sounds follow: \(systemFollows)")
    }

    /// Reads the batteries of the Bluetooth outputs, with one retry: right after a pair connects, its levels can take
    /// a second or two to appear. Runs in the panel's `.task`, so it stops when the panel closes.
    func loadBatteries() async {
        let addresses = devices.outputs.compactMap(\.bluetoothAddress)
        guard !addresses.isEmpty else { return }
        for attempt in 0..<2 {
            if attempt > 0 { try? await Task.sleep(for: .milliseconds(1500)) }
            guard !Task.isCancelled else { return }
            let read = await BatteryReader.read(addresses: addresses)
            guard !Task.isCancelled else { return }
            var merged = batteries
            for (address, battery) in read { merged[address] = battery }
            if merged != batteries { batteries = merged }
            if read.count == addresses.count { return }
        }
    }
}
