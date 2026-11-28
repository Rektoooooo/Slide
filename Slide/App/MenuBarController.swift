import AppKit
import Observation

/// The menu bar item: the live volume icon and the Settings / Pause / Quit menu. AppKit rather than SwiftUI's
/// `MenuBarExtra`, whose `isInserted` didn't hide the item on macOS 27 (neither when changed nor at launch).
@MainActor
final class MenuBarController: NSObject, NSMenuDelegate {
    static let shared = MenuBarController()

    private var item: NSStatusItem?
    private var pauseItem: NSMenuItem?
    private var settingObservation: NSKeyValueObservation?

    func start() {
        settingObservation = Self.observeSetting { [weak self] in self?.update() }
        update()
        trackStatus()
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
        item?.button?.image = MenuBarIcon.image(level: status.level, muted: status.muted)
    }

    /// Redraws the icon whenever the volume moves by a step or the mute changes.
    private func trackStatus() {
        let status = SlideController.shared.status
        withObservationTracking {
            _ = status.level
            _ = status.muted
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
