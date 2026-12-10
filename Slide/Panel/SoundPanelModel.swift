import Observation
import os

/// What the Sound panel shows: the output devices and their batteries, and the volume (from `SlideController`).
@MainActor @Observable
final class SoundPanelModel {
    let devices = AudioDevices()
    /// Battery levels by Bluetooth address. Read while the panel shows; the last reading is kept, so a reopened panel
    /// starts at the right height.
    private(set) var batteries: [String: DeviceBattery] = [:]

    @ObservationIgnored private static let log = Logger(subsystem: "dev.sebkucera.Slide", category: "panel")

    var status: VolumeStatus { SlideController.shared.status }

    /// The default output, as listed.
    var current: OutputDevice? { devices.outputs.first { $0.uid == devices.defaultUID } }

    /// False when the output has no volume Slide can set (HDMI, some DACs), or there is no output at all.
    var volumeSettable: Bool { current?.volumeSettable ?? false }

    /// Installs the device listeners on the first showing and reads the current state.
    func panelWillShow() {
        devices.start()
    }

    func setVolume(_ level: Double) {
        SlideController.shared.setVolumeFromPanel(level)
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
