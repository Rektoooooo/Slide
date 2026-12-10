import Foundation
import Observation

/// The settings the Sound panel shows, mirrored into observable properties so a change made elsewhere (the Settings
/// window, a key) reaches the open panel without polling. Listens to `UserDefaults` only while the panel shows.
@MainActor @Observable
final class PanelPrefs {
    private(set) var highStereo = false
    private(set) var instantMic = false
    private(set) var capsLockPill = false
    private(set) var powerBanner = false
    private(set) var paused = false

    @ObservationIgnored private var observer: NSObjectProtocol?

    /// Reads the settings and follows them until `stop()`.
    func start() {
        refresh()
        guard observer == nil else { return }
        observer = Self.makeObserver { [weak self] in self?.refresh() }
    }

    func stop() {
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
    }

    func refresh() {
        // Each property is only written when it changed, so the views that read one aren't redrawn for another.
        if Prefs.highStereo != highStereo { highStereo = Prefs.highStereo }
        if Prefs.instantMic != instantMic { instantMic = Prefs.instantMic }
        if Prefs.capsLockPill != capsLockPill { capsLockPill = Prefs.capsLockPill }
        if Prefs.powerBanner != powerBanner { powerBanner = Prefs.powerBanner }
        if Prefs.paused != paused { paused = Prefs.paused }
    }

    /// Built outside any actor-isolated closure (see tasks/lessons.md); delivered on the main queue.
    private nonisolated static func makeObserver(_ action: @escaping @MainActor @Sendable () -> Void) -> NSObjectProtocol {
        NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { action() }
        }
    }
}
