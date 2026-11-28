/// Turns scrolling over the menu bar icon into a volume change: swipe right or up for louder, left or down for
/// quieter. A trackpad changes the volume continuously with finger travel; a notched mouse wheel moves one volume step
/// (1/16) per notch.
enum ScrollMapper {
    /// Volume per point of trackpad travel: 0 to 100 % in about 400 pt, two or three swipes. Tuned by hand on
    /// 2026-11-28 (0.006, then 0.004, still felt too sensitive).
    static let levelPerPoint = 0.0025
    static let wheelNotch = 1.0 / 16

    /// Travel up (positive) or down, and right (positive) or left, by macOS's own convention: deltas arrive in the
    /// scrolling direction the user's setting gives, and `natural` (natural scrolling) flips them back to the fingers'
    /// direction. Checked on 2026-11-28 with natural scrolling off: a swipe to the right arrives as negative deltaX.
    static func up(deltaY: Double, natural: Bool) -> Double { natural ? -deltaY : deltaY }
    static func right(deltaX: Double, natural: Bool) -> Double { natural ? deltaX : -deltaX }

    /// Natural scrolling, from the event or the system setting (on by default). Events Slide only sees through the
    /// global monitor may not carry the flag, so the setting decides too.
    static func isNatural(eventFlag: Bool, setting: Bool?) -> Bool { eventFlag || (setting ?? true) }

    /// The volume change for one event's travel; Option+Shift makes it four times finer.
    static func levelDelta(travel: Double, precise: Bool, fine: Bool) -> Double {
        let delta = precise
            ? travel * levelPerPoint
            : travel > 0 ? wheelNotch : travel < 0 ? -wheelNotch : 0
        return fine ? delta / 4 : delta
    }
}

/// One trackpad gesture locks to the axis it starts along, so the small sideways drift of an up/down swipe (or the
/// up/down drift of a sideways one) can't move the volume the other way.
struct ScrollGesture: Equatable, Sendable {
    enum Axis: Equatable, Sendable { case horizontal, vertical }

    /// Travel needed before the axis is decided.
    static let lockAfter: Double = 3

    private(set) var axis: Axis?
    private var sumRight: Double = 0
    private var sumUp: Double = 0

    /// A new gesture: decide the axis again.
    mutating func begin() {
        axis = nil
        sumRight = 0
        sumUp = 0
    }

    /// Travel along the gesture's axis for one event (right or up positive); 0 until the axis is decided.
    mutating func travel(right: Double, up: Double, precise: Bool) -> Double {
        // A wheel has no gestures: each notch goes by its own direction.
        guard precise else { return abs(right) > abs(up) ? right : up }
        if axis == nil {
            sumRight += abs(right)
            sumUp += abs(up)
            guard max(sumRight, sumUp) >= Self.lockAfter else { return 0 }
            axis = sumRight > sumUp ? .horizontal : .vertical
        }
        return axis == .horizontal ? right : up
    }
}
