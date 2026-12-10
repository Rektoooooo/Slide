import Foundation

/// Pure helpers behind the "Restore 48 kHz" row.
enum CallQuality {
    /// The input to switch to so the headset's microphone is no longer the default: the built-in one, then a USB one,
    /// then any other that isn't Bluetooth. Within a kind the list's order wins. Nil when there is none.
    static func restoreInput(from inputs: [InputDevice]) -> InputDevice? {
        let usable = inputs.filter { !$0.isBluetooth }
        return usable.first { $0.transport == AudioOutput.Transport.builtIn }
            ?? usable.first { $0.transport == AudioOutput.Transport.usb }
            ?? usable.first
    }

    /// Who is using the AirPods mic: "Discord is using…", "Discord and Zoom are using…",
    /// "Discord and 2 other apps are using…". Repeated names count once.
    static func usageCaption(names: [String]) -> String {
        let unique = uniqued(names)
        switch unique.count {
        case 0: return "An app is using the AirPods mic."
        case 1: return "\(unique[0]) is using the AirPods mic."
        case 2: return "\(unique[0]) and \(unique[1]) are using the AirPods mic."
        default: return "\(unique[0]) and \(unique.count - 1) other apps are using the AirPods mic."
        }
    }

    /// Shown after the switch didn't bring the rate back.
    static func stillUsingCaption(names: [String]) -> String {
        guard let first = uniqued(names).first else { return "An app is still using the AirPods mic." }
        return "\(first) is still using the AirPods mic."
    }

    private static func uniqued(_ names: [String]) -> [String] {
        var seen = Set<String>()
        return names.filter { seen.insert($0).inserted }
    }
}
