import Foundation

/// The input level meter's maths: a peak sample to a bar position, and the bar's motion.
enum LevelMeter {
    /// The quietest level the bar shows; everything below sits at 0.
    static let floorDB = -60.0
    /// How far the bar closes the gap to a louder reading each tick (fast: peaks must show).
    static let attack = 0.7
    /// How far it closes the gap to a quieter one (slow: the bar falls gently).
    static let release = 0.12

    /// A linear peak (0...1, full scale = 1) on a -60...0 dB scale, as 0...1.
    static func position(peak: Double) -> Double {
        guard peak.isFinite, peak > 0 else { return 0 }
        return Level.clamp((20 * log10(peak) - floorDB) / -floorDB)
    }

    /// The bar's next position: fast attack, slow release.
    static func smooth(previous: Double, target: Double) -> Double {
        let rate = target > previous ? attack : release
        return Level.clamp(previous + (target - previous) * rate)
    }
}
