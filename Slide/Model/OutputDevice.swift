import Foundation

extension AudioOutput.Transport {
    static let hdmi: UInt32 = 0x6864_6D69 // 'hdmi'
    static let displayPort: UInt32 = 0x6470_7274 // 'dprt'
    static let airPlay: UInt32 = 0x6169_7270 // 'airp'
}

/// One output device as the Sound panel lists it.
struct OutputDevice: Identifiable, Equatable, Sendable {
    /// CoreAudio's `AudioObjectID`.
    var objectID: UInt32
    /// `kAudioDevicePropertyDeviceUID`.
    var uid: String
    var name: String
    var transport: UInt32?
    var output: AudioOutput
    /// The nominal sample rate in hertz; nil when unknown.
    var sampleRate: Double?
    /// The device has a volume Slide can set (HDMI and some DACs don't).
    var volumeSettable: Bool

    var id: String { uid }

    /// For reading the battery; nil for anything that isn't Bluetooth.
    var bluetoothAddress: String? {
        guard transport == AudioOutput.Transport.bluetooth || transport == AudioOutput.Transport.bluetoothLE else { return nil }
        return DeviceBattery.bluetoothAddress(fromDeviceUID: uid)
    }

    var info: DeviceInfo {
        DeviceInfo(name: name, output: output, transport: transport, bluetoothAddress: bluetoothAddress, uid: uid)
    }

    /// The row's icon: a display for HDMI and DisplayPort, AirPlay's own, otherwise the banner's.
    var symbol: String {
        switch transport {
        case AudioOutput.Transport.hdmi, AudioOutput.Transport.displayPort: "display"
        case AudioOutput.Transport.airPlay: "airplayaudio"
        default: info.symbol
        }
    }

    var sampleRateText: String? { SampleRateText.text(sampleRate) }
}

enum OutputDeviceList {
    /// A stable order that doesn't depend on the default device, so rows don't jump when one is clicked: the
    /// built-in output first, then by name (case-insensitive, not locale-dependent), then by UID.
    static func sorted(_ devices: [OutputDevice]) -> [OutputDevice] {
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

enum SampleRateText {
    /// 48000 → "48 kHz", 44100 → "44.1 kHz", 22050 → "22.05 kHz". Always a "." decimal separator, whatever the
    /// region. Nil for nil, zero, negative and non-finite rates.
    static func text(_ hertz: Double?) -> String? {
        guard let hertz, hertz.isFinite, hertz > 0 else { return nil }
        let hundredths = Int((hertz / 10).rounded())
        guard hundredths > 0 else { return nil }
        var text = String(hundredths / 100)
        let fraction = hundredths % 100
        if fraction != 0 {
            let digits = String(fraction)
            let padded = String(repeating: "0", count: 2 - digits.count) + digits
            text += "." + (padded.hasSuffix("0") ? String(padded.dropLast()) : padded)
        }
        return text + " kHz"
    }
}
