/// What a status pill reports.
enum StatusKind: Equatable, Sendable {
    case capsLock
    case microphone
}

/// A status pill: Caps Lock on or off, the microphone muted or not.
struct StatusState: Equatable, Sendable {
    var kind: StatusKind
    /// Caps Lock on, or the microphone muted: the pill's filled, attention-drawing state.
    var isActive: Bool
    /// The microphone's name, when Slide can't mute it.
    var unsupportedDevice: String?

    init(kind: StatusKind, isActive: Bool, unsupportedDevice: String? = nil) {
        self.kind = kind
        self.isActive = isActive
        self.unsupportedDevice = unsupportedDevice
    }

    var symbol: String {
        switch kind {
        case .capsLock:
            return isActive ? "capslock.fill" : "capslock"
        case .microphone:
            if unsupportedDevice != nil { return "mic.badge.xmark" }
            return isActive ? "mic.slash.fill" : "mic.fill"
        }
    }

    /// The bottom pill's label.
    var title: String {
        if let name = unsupportedDevice { return "Can't mute \(name)" }
        switch kind {
        case .capsLock: return isActive ? "Caps Lock On" : "Caps Lock Off"
        case .microphone: return isActive ? "Microphone Off" : "Microphone On"
        }
    }

    /// The island's right wing.
    var shortState: String {
        if unsupportedDevice != nil { return "Can't mute" }
        switch kind {
        case .capsLock: return isActive ? "On" : "Off"
        case .microphone: return isActive ? "Muted" : "On"
        }
    }

    /// A muted (or unmutable) microphone is drawn red.
    var isWarning: Bool { kind == .microphone && (isActive || unsupportedDevice != nil) }
}

/// How Slide mutes the current microphone.
enum MicMuteStrategy: Equatable, Sendable {
    /// The device's own mute.
    case mute
    /// Input volume to 0, restored on unmute, for devices without a settable mute.
    case volume
    /// Neither is settable (e.g. an iPhone's Continuity microphone).
    case unsupported

    static func choose(muteSettable: Bool, volumeSettable: Bool) -> MicMuteStrategy {
        if muteSettable { return .mute }
        if volumeSettable { return .volume }
        return .unsupported
    }
}

/// The microphone mute shortcut, as Carbon hotkey key code and modifiers.
enum MicShortcut: String, CaseIterable, Sendable {
    case controlOptionM
    case controlOptionCommandM
    case optionShiftM

    var title: String {
        switch self {
        case .controlOptionM: "⌃⌥M"
        case .controlOptionCommandM: "⌃⌥⌘M"
        case .optionShiftM: "⌥⇧M"
        }
    }

    /// kVK_ANSI_M.
    var keyCode: UInt32 { 0x2E }

    /// Carbon's cmdKey (256), shiftKey (512), optionKey (2048) and controlKey (4096).
    var carbonModifiers: UInt32 {
        switch self {
        case .controlOptionM: 4096 | 2048
        case .controlOptionCommandM: 4096 | 2048 | 256
        case .optionShiftM: 2048 | 512
        }
    }
}
