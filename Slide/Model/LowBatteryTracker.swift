/// Decides when the low battery alert shows: once at 20 %, once more at 10 %, and again only after the battery has
/// been back above 25 % (charged, or another pair).
struct LowBatteryTracker: Equatable, Sendable {
    /// Highest first.
    static let thresholds = [20, 10]
    /// Above this the alerts re-arm; the gap keeps a level hovering around 20 % from alerting twice.
    static let rearmAbove = 25

    /// The lowest threshold already alerted (or passed silently) since the last re-arm.
    private(set) var lastThreshold: Int?

    /// Feeds a new reading; returns the threshold to alert for now, or nil.
    mutating func check(level: Int) -> Int? {
        if level > Self.rearmAbove {
            lastThreshold = nil
            return nil
        }
        guard let reached = Self.thresholds.last(where: { level <= $0 }) else { return nil }
        if let lastThreshold, reached >= lastThreshold { return nil }
        lastThreshold = reached
        return reached
    }

    /// On connect the banner already shows the battery, so the thresholds it is below count as alerted.
    mutating func seed(level: Int) {
        lastThreshold = nil
        _ = check(level: level)
    }
}
