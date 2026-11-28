import AppKit
import Observation
import os

/// The menu bar item: the live volume icon and the Settings / Pause / Quit menu. AppKit rather than SwiftUI's
/// `MenuBarExtra`, whose `isInserted` didn't hide the item on macOS 27 (neither when changed nor at launch).
@MainActor
final class MenuBarController: NSObject, NSMenuDelegate {
    static let shared = MenuBarController()

    private var item: NSStatusItem?
    private var pauseItem: NSMenuItem?
    private var settingObservation: NSKeyValueObservation?
    private var scrollMonitors: [Any] = []
    private var gesture = ScrollGesture()
    private static let log = Logger(subsystem: "dev.sebkucera.Slide", category: "scroll")

    func start() {
        settingObservation = Self.observeSetting { [weak self] in self?.update() }
        update()
        trackStatus()
        // Settings such as "show the muted mic" change the drawing without changing the volume.
        NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.render() }
        }
        startScrollMonitors()
    }

    // MARK: Scrolling over the icon

    /// One scroll event, copied out of the NSEvent so it can cross to the main actor.
    struct ScrollSample: Sendable {
        var deltaX: Double
        var deltaY: Double
        var precise: Bool
        var inverted: Bool
        var momentum: Bool
        var began: Bool
        var fine: Bool

        init(_ event: NSEvent) {
            deltaX = event.scrollingDeltaX
            deltaY = event.scrollingDeltaY
            precise = event.hasPreciseScrollingDeltas
            inverted = event.isDirectionInvertedFromDevice
            momentum = event.momentumPhase != []
            began = event.phase.contains(.began) || event.phase.contains(.mayBegin)
            fine = event.modifierFlags.contains(.option) && event.modifierFlags.contains(.shift)
        }
    }

    /// The menu bar is drawn by the system on macOS 27, so a scroll over the icon may reach Slide's own item (direct)
    /// or only show up as an event for another app (global, which Accessibility allows). The global monitor never
    /// sees events delivered to Slide, so nothing is counted twice.
    private func startScrollMonitors() {
        if let local = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel, handler: Self.localScrollHandler { [weak self] sample, window in
            guard let self, let button = item?.button, let window, window === button.window else { return false }
            handleScroll(sample, path: "direct")
            return true
        }) { scrollMonitors.append(local) }
        if let global = NSEvent.addGlobalMonitorForEvents(matching: .scrollWheel, handler: Self.globalScrollHandler { [weak self] sample in
            guard let self, let frame = item?.button?.window?.frame, frame.contains(NSEvent.mouseLocation) else { return }
            handleScroll(sample, path: "global")
        }) { scrollMonitors.append(global) }
    }

    private func handleScroll(_ sample: ScrollSample, path: String) {
        guard Prefs.scrollOnIcon else { return }
        if sample.began {
            gesture.begin()
            SlideController.shared.scrollGestureBegan()
        }
        let natural = ScrollMapper.isNatural(eventFlag: sample.inverted,
                                             setting: UserDefaults.standard.object(forKey: "com.apple.swipescrolldirection") as? Bool)
        let right = ScrollMapper.right(deltaX: sample.deltaX, natural: natural)
        let up = ScrollMapper.up(deltaY: sample.deltaY, natural: natural)
        let travel = gesture.travel(right: right, up: up, precise: sample.precise)
        let delta = ScrollMapper.levelDelta(travel: travel, precise: sample.precise, fine: sample.fine)
        Self.log.debug("scroll via \(path, privacy: .public): dx \(sample.deltaX) dy \(sample.deltaY) began \(sample.began) axis \(String(describing: self.gesture.axis), privacy: .public) -> level \(delta)")
        SlideController.shared.scrollVolume(by: delta)
    }

    /// Built outside any actor-isolated closure: the monitors call back on the main thread, which `assumeIsolated`
    /// checks. Returns nil (event used) when the handler took it.
    private nonisolated static func localScrollHandler(
        _ action: @escaping @MainActor (ScrollSample, NSWindow?) -> Bool
    ) -> (NSEvent) -> NSEvent? {
        { event in
            let sample = ScrollSample(event)
            let window = event.window
            let used = MainActor.assumeIsolated { action(sample, window) }
            return used ? nil : event
        }
    }

    private nonisolated static func globalScrollHandler(_ action: @escaping @MainActor @Sendable (ScrollSample) -> Void) -> (NSEvent) -> Void {
        { event in
            let sample = ScrollSample(event)
            Task { @MainActor in action(sample) }
        }
    }

    /// Adds or removes the item to match the setting.
    private func update() {
        let show = UserDefaults.standard.bool(forKey: PrefKey.showMenuBarIcon)
        if show, item == nil {
            // No autosave name of our own: AppKit's default ("Item-0") is the one the system already remembers a
            // menu bar position for. A new name starts at the far left, which a full menu bar hides behind the notch.
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            item.menu = makeMenu()
            self.item = item
            render()
        } else if !show, let item {
            NSStatusBar.system.removeStatusItem(item)
            self.item = nil
        }
    }

    private func render() {
        let status = SlideController.shared.status
        let micMuted = Prefs.micInMenuBar && status.mic?.muted == true
        item?.button?.image = MenuBarIcon.image(level: status.level, muted: status.muted, micMuted: micMuted)
    }

    /// Redraws the icon whenever the volume moves by a step or the mute changes.
    private func trackStatus() {
        let status = SlideController.shared.status
        withObservationTracking {
            _ = status.level
            _ = status.muted
            _ = status.mic
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.render()
                self?.trackStatus()
            }
        }
        render()
    }

    private func makeMenu() -> NSMenu {
        let menu = NSMenu()
        menu.delegate = self
        let settings = NSMenuItem(title: "Settings…", action: #selector(openSettings), keyEquivalent: ",")
        let pause = NSMenuItem(title: "Pause Slide", action: #selector(togglePause), keyEquivalent: "")
        let quit = NSMenuItem(title: "Quit Slide", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        for menuItem in [settings, pause] { menuItem.target = self }
        menu.items = [settings, pause, .separator(), quit]
        pauseItem = pause
        return menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        pauseItem?.state = Prefs.paused ? .on : .off
    }

    @objc private func openSettings() { SettingsWindowController.shared.show() }

    @objc private func togglePause() {
        UserDefaults.standard.set(!Prefs.paused, forKey: PrefKey.paused)
    }

    /// KVO on the setting, which also reports changes made outside Slide. Built outside any actor-isolated closure:
    /// the callback may arrive on another thread (see tasks/lessons.md), so it hops to the main actor itself.
    private nonisolated static func observeSetting(_ action: @escaping @MainActor @Sendable () -> Void) -> NSKeyValueObservation {
        UserDefaults.standard.observe(\.showMenuBarIcon, options: [.new]) { _, _ in
            Task { @MainActor in action() }
        }
    }
}

extension UserDefaults {
    /// For KVO: the property name has to match the key (`PrefKey.showMenuBarIcon`).
    @objc dynamic var showMenuBarIcon: Bool { bool(forKey: PrefKey.showMenuBarIcon) }
}
