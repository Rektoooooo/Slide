import Foundation

/// What the pill is showing.
enum HUDKind: Equatable, Sendable {
    case volume
    case brightness
}

enum Direction: Equatable, Sendable {
    case up
    case down
}

/// The keys Slide takes over.
enum MediaKey: Int, Sendable {
    case soundUp = 0
    case soundDown = 1
    case brightnessUp = 2
    case brightnessDown = 3
    case mute = 7

    var direction: Direction? {
        switch self {
        case .soundUp, .brightnessUp: .up
        case .soundDown, .brightnessDown: .down
        case .mute: nil
        }
    }
}

/// A decoded NSSystemDefined (subtype 8) media key event.
struct MediaKeyEvent: Equatable, Sendable {
    var key: MediaKey
    var isDown: Bool
    var isRepeat: Bool

    /// Decodes `NSEvent.data1`: key code in bits 16-31, state in bits 8-15 (0xA down, 0xB up), repeat flag in bit 0.
    /// Returns nil for keys Slide doesn't handle and for unknown states.
    static func decode(data1: Int) -> MediaKeyEvent? {
        let code = (data1 & 0xFFFF_0000) >> 16
        let state = (data1 & 0xFF00) >> 8
        guard let key = MediaKey(rawValue: code), state == 0xA || state == 0xB else { return nil }
        return MediaKeyEvent(key: key, isDown: state == 0xA, isRepeat: data1 & 0x1 != 0)
    }
}

/// Step and clamp math. Levels are 0...1.
enum Level {
    static let coarseSteps = 16.0
    static let fineSteps = 64.0
    /// Hardware levels come back as Float32, so a value just off a grid line still counts as on it.
    private static let tolerance = 1e-4

    static func clamp(_ value: Double) -> Double { min(1, max(0, value)) }

    /// The next grid line above or below `value`: 1/16 normally, 1/64 for fine steps (Option+Shift). Snapping to the
    /// grid, rather than adding 1/16, is how macOS gets back on the grid after an off-grid change.
    static func step(_ value: Double, _ direction: Direction, fine: Bool) -> Double {
        let n = fine ? fineSteps : coarseSteps
        let scaled = clamp(value) * n
        let target = switch direction {
        case .up: (scaled + tolerance).rounded(.down) + 1
        case .down: (scaled - tolerance).rounded(.up) - 1
        }
        return clamp(target / n)
    }
}

/// When pressing past an end should stretch the pill.
enum RubberBand {
    static func triggers(level: Double, direction: Direction) -> Bool {
        switch direction {
        case .up: level >= 1 - 1e-4
        case .down: level <= 1e-4
        }
    }
}

/// Counts changes in one showing; after `threshold` of them the pill shrinks to a slim bar.
struct MinimizeCounter: Equatable, Sendable {
    var threshold: Int
    private(set) var count = 0

    init(threshold: Int = 4) { self.threshold = threshold }

    /// More than `threshold` changes in one showing: the first N are shown full size, the next one slims down.
    var isMinimized: Bool { count > threshold }

    mutating func registerChange() { count += 1 }
    mutating func reset() { count = 0 }
}

/// Which SF Symbol the pill shows.
enum PillIcon {
    static func symbol(kind: HUDKind, level: Double, muted: Bool, output: AudioOutput) -> String {
        switch kind {
        case .brightness:
            return level < 0.5 ? "sun.min.fill" : "sun.max.fill"
        case .volume:
            if muted { return "speaker.slash.fill" }
            switch output {
            case let .airPods(model): return model.symbol
            case .headphones: return "headphones"
            case .speakers: break
            }
            if level <= 0 { return "speaker.fill" }
            if level < 1.0 / 3 { return "speaker.wave.1.fill" }
            if level < 2.0 / 3 { return "speaker.wave.2.fill" }
            return "speaker.wave.3.fill"
        }
    }
}
