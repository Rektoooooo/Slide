import Foundation

/// Which AirPods are playing, for the pill's icon.
enum AirPodsModel: Equatable, Sendable, CaseIterable {
    case standard
    case gen3
    case gen4
    case proGen1
    case pro
    case proGen3
    case max

    var symbol: String {
        switch self {
        case .standard: "airpods"
        case .gen3: "airpods.gen3"
        case .gen4: "airpods.gen4"
        case .proGen1: "airpods.pro.gen1"
        case .pro: "airpods.pro"
        case .proGen3: "airpods.pro.gen3"
        case .max: "airpods.max"
        }
    }

    /// The charging case, for the case's battery ring. AirPods Max have no case.
    var caseSymbol: String? {
        switch self {
        case .standard: "airpods.chargingcase.wireless.fill"
        case .gen3: "airpods.gen3.chargingcase.wireless.fill"
        case .gen4: "airpods.gen4.chargingcase.wireless.fill"
        case .proGen1, .pro, .proGen3: "airpods.pro.chargingcase.wireless.fill"
        case .max: nil
        }
    }

    /// Apple's Bluetooth product IDs (vendor 0x004C). 0x2027 was checked on a real pair; the rest come from
    /// community decoder tables (LinuxPods, which cites LibrePods and AirPodsDesktop), so unknown IDs fall back to the
    /// device name.
    static func fromProductID(_ id: Int) -> AirPodsModel? {
        switch id {
        case 0x2002, 0x200F: .standard
        case 0x2013: .gen3
        case 0x2019, 0x201B: .gen4
        case 0x200E: .proGen1
        case 0x2014, 0x2024: .pro
        case 0x2027: .proGen3
        case 0x200A, 0x201F: .max
        default: nil
        }
    }

    /// For AirPods whose product ID isn't known: the name usually still says which kind they are.
    static func fromName(_ name: String) -> AirPodsModel? {
        let name = name.lowercased()
        guard name.contains("airpods") else { return nil }
        if name.contains("max") { return .max }
        if name.contains("pro") { return .pro }
        return .standard
    }
}

/// What the sound plays through, for the pill's icon.
enum AudioOutput: Equatable, Sendable {
    case speakers
    case headphones
    case airPods(AirPodsModel)

    /// Transport types (`kAudioDeviceTransportType*`), as four-character codes.
    enum Transport {
        static let builtIn: UInt32 = 0x626C_746E // 'bltn'
        static let bluetooth: UInt32 = 0x626C_7565 // 'blue'
        static let bluetoothLE: UInt32 = 0x626C_6561 // 'blea'
        static let usb: UInt32 = 0x7573_6220 // 'usb '
    }

    /// The built-in output's data source when something is plugged into the headphone jack ('hdpn').
    static let headphoneJack: UInt32 = 0x6864_706E

    /// Stream terminal types that mean headphones: CoreAudio's 'hdph', and the USB Audio numbers 0x302 (headphones)
    /// and 0x402 (headset). Everything else is a speaker of some kind; 0x403–0x405 are speakerphones.
    static let headphoneTerminals: Set<UInt32> = [0x6864_7068, 0x302, 0x402]

    /// Stream terminal types that mean speakers: CoreAudio's 'spkr', and the USB Audio speaker numbers.
    static let speakerTerminals: Set<UInt32> = [0x7370_6B72, 0x301, 0x304, 0x305, 0x306, 0x307]

    /// Decides from what CoreAudio reports for the default output device.
    /// - Parameters:
    ///   - transport: `kAudioDevicePropertyTransportType`.
    ///   - dataSource: `kAudioDevicePropertyDataSource` (output scope), live.
    ///   - terminalTypes: `kAudioStreamPropertyTerminalType` of the output streams.
    ///   - modelUID: `kAudioDevicePropertyModelUID`; Apple Bluetooth audio reports "pppp 4c" (product, vendor).
    ///   - name: the device name, which the user can rename.
    static func classify(transport: UInt32?, dataSource: UInt32?, terminalTypes: [UInt32], modelUID: String?, name: String?) -> AudioOutput {
        let terminalsSayHeadphones = terminalTypes.contains { headphoneTerminals.contains($0) }
        switch transport {
        case Transport.builtIn:
            return dataSource == headphoneJack ? .headphones : .speakers
        case Transport.bluetooth, Transport.bluetoothLE:
            if let id = appleProductID(modelUID), let model = AirPodsModel.fromProductID(id) { return .airPods(model) }
            if let name, let model = AirPodsModel.fromName(name) { return .airPods(model) }
            let terminalsSaySpeaker = terminalTypes.contains { speakerTerminals.contains($0) }
            return terminalsSaySpeaker && !terminalsSayHeadphones ? .speakers : .headphones
        default:
            // USB, HDMI, DisplayPort, AirPlay, aggregates: speakers unless the device says it's headphones.
            return terminalsSayHeadphones ? .headphones : .speakers
        }
    }

    /// The product ID from an Apple model UID like "2027 4c", or nil for any other vendor or format.
    static func appleProductID(_ modelUID: String?) -> Int? {
        guard let parts = modelUID?.lowercased().split(separator: " "), parts.count == 2,
              let vendor = Int(parts[1], radix: 16), vendor == 0x4C else { return nil }
        return Int(parts[0], radix: 16)
    }
}

/// The output device as the device banner shows it.
struct DeviceInfo: Equatable, Sendable {
    var name: String
    var output: AudioOutput
    var transport: UInt32?
    /// For reading the battery; nil for anything that isn't Bluetooth.
    var bluetoothAddress: String?
    /// CoreAudio's device UID, so a switch the Sound panel asked for can be recognised when it lands.
    var uid: String? = nil

    /// The banner's icon: the AirPods model, headphones, the laptop for its own speakers, a speaker otherwise.
    var symbol: String {
        switch output {
        case let .airPods(model): model.symbol
        case .headphones: "headphones"
        case .speakers: transport == AudioOutput.Transport.builtIn ? "laptopcomputer" : "hifispeaker.fill"
        }
    }

    /// The icon in the case's battery ring.
    var caseSymbol: String? {
        if case let .airPods(model) = output { return model.caseSymbol }
        return nil
    }
}

/// When a switch of the output device shows the banner.
enum BannerRule {
    static func shouldShow(enabled: Bool, onSpeakers: Bool, paused: Bool, output: AudioOutput) -> Bool {
        guard enabled, !paused else { return false }
        return output != .speakers || onSpeakers
    }
}

extension DeviceInfo {
    /// For previews when the current output reports no battery.
    static let sampleAirPods = DeviceInfo(name: "AirPods Pro", output: .airPods(.pro), transport: AudioOutput.Transport.bluetooth,
                                          bluetoothAddress: "00:00:00:00:00:00")
}

extension DeviceBattery {
    static let sample = DeviceBattery(left: 80, right: 85, case: 60)
    static let sampleLow = DeviceBattery(left: 18, right: 19, case: 40)
}
