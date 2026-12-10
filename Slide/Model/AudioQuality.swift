import Foundation

/// What the current output's caption says about its sound quality.
struct QualityBadge: Equatable, Sendable {
    enum Kind: Equatable, Sendable {
        /// Just the sample rate.
        case plain
        /// High Stereo is keeping a Bluetooth headset at 48 kHz stereo.
        case highStereo
        /// A Bluetooth headset dropped to the narrow call (hands-free) format.
        case callQuality
    }

    var kind: Kind
    var text: String
}

enum AudioQuality {
    /// The rate below which a Bluetooth output is in its call format: the music format runs at 44.1 or 48 kHz, the
    /// call formats at 16 or 24 kHz.
    static let callQualityBelow = 44_100.0

    /// The badge for an output: "High Stereo · 48 kHz" while the mode is on, an orange "Call quality · 16 kHz" for a
    /// Bluetooth output below 44.1 kHz, otherwise the plain rate. Nil when there is nothing to say (no rate known).
    static func badge(sampleRate: Double?, isBluetooth: Bool, highStereoOn: Bool) -> QualityBadge? {
        if isBluetooth, highStereoOn { return QualityBadge(kind: .highStereo, text: "High Stereo · 48 kHz") }
        guard let rate = SampleRateText.text(sampleRate) else { return nil }
        if isBluetooth, let hertz = sampleRate, hertz < callQualityBelow {
            return QualityBadge(kind: .callQuality, text: "Call quality · \(rate)")
        }
        return QualityBadge(kind: .plain, text: rate)
    }
}

extension QualityStatus {
    /// The one-line caption under the High-quality mic mode switch.
    var panelCaption: String {
        switch self {
        case .on: "48 kHz stereo, even while the mic is in use"
        case .waitingForPlaybackToStop: "Switches on when playback pauses"
        case .blockedByAirband: "Airband is managing this"
        case .blockedByBluetoothHID: "Not available while a Bluetooth keyboard or mouse is connected"
        case .idleReleased: "Paused while you're away"
        case .off, .notAirPods: "Call quality drops to 24 kHz while an app uses the AirPods mic"
        }
    }
}

/// The choices for "Switch off after" in the AirPods tab, in minutes of inactivity. 0 means never.
enum IdleReleaseOption {
    static let minutes = [0, 5, 10, 15, 30]

    /// The choices, plus `current` when a stored value isn't one of them (so the picker never shows an empty selection).
    static func options(including current: Int) -> [Int] {
        minutes.contains(current) ? minutes : (minutes + [current]).sorted()
    }

    static func title(_ minutes: Int) -> String {
        minutes == 0 ? "Never" : "\(minutes) minutes"
    }
}
