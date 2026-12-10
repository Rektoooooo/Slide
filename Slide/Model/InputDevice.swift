import Foundation

/// One input device as the Sound panel lists it.
struct InputDevice: Identifiable, Equatable, Sendable {
    /// CoreAudio's `AudioObjectID`.
    var objectID: UInt32
    /// `kAudioDevicePropertyDeviceUID`.
    var uid: String
    var name: String
    var transport: UInt32?

    var id: String { uid }

    /// Bluetooth microphones switch the headset to call quality as soon as they are opened, so Slide never meters one.
    var isBluetooth: Bool { transport == AudioOutput.Transport.bluetooth || transport == AudioOutput.Transport.bluetoothLE }

    var symbol: String { InputDeviceList.symbol(transport: transport, name: name) }
}

enum InputDeviceList {
    /// The row's icon: the headset's own for Bluetooth (AirPods by name, otherwise headphones), a filled microphone
    /// for USB, a plain one for everything else (built-in, aggregate, virtual).
    static func symbol(transport: UInt32?, name: String) -> String {
        switch transport {
        case AudioOutput.Transport.bluetooth, AudioOutput.Transport.bluetoothLE:
            AirPodsModel.fromName(name)?.symbol ?? "headphones"
        case AudioOutput.Transport.usb: "mic.fill"
        default: "mic"
        }
    }

    /// Same order as the outputs: the built-in microphone first, then by name (case-insensitive, not
    /// locale-dependent), then by UID.
    static func sorted(_ devices: [InputDevice]) -> [InputDevice] {
        devices.sorted { a, b in
            let aBuiltIn = a.transport == AudioOutput.Transport.builtIn
            let bBuiltIn = b.transport == AudioOutput.Transport.builtIn
            if aBuiltIn != bBuiltIn { return aBuiltIn }
            let aName = a.name.lowercased()
            let bName = b.name.lowercased()
            if aName != bName { return aName.unicodeScalars.lexicographicallyPrecedes(bName.unicodeScalars) }
            return a.uid.unicodeScalars.lexicographicallyPrecedes(b.uid.unicodeScalars)
        }
    }
}
