import Foundation

/// Changes made in the Sound panel are already shown there, so Slide's own pill and device banner stay quiet for them.
/// Times are seconds on any monotonic clock (`ProcessInfo.systemUptime` in the app).
struct PanelChangeGuard: Equatable, Sendable {
    /// How long after the panel's last volume write a change still counts as its echo. CoreAudio reports most echoes
    /// at once, Bluetooth outputs sometimes later or rounded.
    static let volumeWindow: TimeInterval = 1
    /// How long a switch the panel asked for may take to land: a Bluetooth output can take seconds.
    static let outputWindow: TimeInterval = 5

    private var quietUntil: TimeInterval = -.infinity
    private var expectedUID: String?
    private var expectedUntil: TimeInterval = -.infinity

    /// The panel set the volume.
    mutating func volumeSet(at now: TimeInterval) {
        quietUntil = max(quietUntil, now + Self.volumeWindow)
    }

    /// The panel asked for the output with this UID.
    mutating func outputRequested(uid: String, at now: TimeInterval) {
        expectedUID = uid
        expectedUntil = now + Self.outputWindow
        quietUntil = max(quietUntil, now + Self.volumeWindow)
    }

    /// Whether a volume change reported now is the panel's own.
    func quietsVolume(at now: TimeInterval) -> Bool { now < quietUntil }

    /// Whether the output that just became the default is the one the panel asked for. A match uses the request up
    /// (a later switch to the same device is the user's again) and keeps the new device's volume echo quiet briefly.
    mutating func takeOutput(uid: String?, at now: TimeInterval) -> Bool {
        guard let expectedUID else { return false }
        guard now < expectedUntil else {
            self.expectedUID = nil
            return false
        }
        guard uid == expectedUID else { return false }
        self.expectedUID = nil
        quietUntil = max(quietUntil, now + Self.volumeWindow)
        return true
    }
}
