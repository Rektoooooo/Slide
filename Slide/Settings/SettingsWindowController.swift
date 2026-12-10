import AppKit
import SwiftUI

/// The settings window: native toolbar tabs (Appearance, General), each a SwiftUI view.
///
/// AppKit rather than SwiftUI's `Settings` scene, because that scene can only be opened from inside a view, so
/// relaunching Slide (Spotlight, Finder) couldn't open it. The window's content exists only while it's open: the
/// previews and the Accessibility polling stop when it closes (tasks/lessons.md).
@MainActor
final class SettingsWindowController: NSObject, NSWindowDelegate {
    static let shared = SettingsWindowController()

    private var window: NSWindow?

    func show() {
        let window = self.window ?? makeWindow()
        self.window = window
        // An accessory app has to activate itself, or the window opens behind other apps.
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    private func makeWindow() -> NSWindow {
        let tabs = SettingsTabsController()
        tabs.tabStyle = .toolbar
        tabs.addTab(AppearanceSettings(), label: "Appearance", symbol: "paintbrush")
        tabs.addTab(DevicesSettings(), label: "Devices", symbol: "headphones")
        tabs.addTab(AirPodsSettings(), label: "AirPods", symbol: "airpods.pro")
        tabs.addTab(IndicatorsSettings(), label: "Indicators", symbol: "capslock")
        tabs.addTab(GeneralSettings(), label: "General", symbol: "gearshape")
        let saved = UserDefaults.standard.integer(forKey: PrefKey.settingsTab)
        tabs.selectedTabViewItemIndex = tabs.tabViewItems.indices.contains(saved) ? saved : 0

        let window = NSWindow(contentViewController: tabs)
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        window.setFrameAutosaveName("SlideSettings")
        return window
    }

    func windowWillClose(_ notification: Notification) {
        // Drop the window and its hosting views; show() builds fresh ones next time.
        window = nil
    }
}

/// Remembers the selected tab across openings.
private final class SettingsTabsController: NSTabViewController {
    func addTab(_ view: some View, label: String, symbol: String) {
        let host = NSHostingController(rootView: view)
        // The window takes each tab's natural size and resizes when switching tabs.
        host.sizingOptions = [.preferredContentSize]
        // The tab controller passes the selected tab's title on to the window.
        host.title = label
        let item = NSTabViewItem(viewController: host)
        item.label = label
        item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)
        addTabViewItem(item)
    }

    override func tabView(_ tabView: NSTabView, didSelect tabViewItem: NSTabViewItem?) {
        super.tabView(tabView, didSelect: tabViewItem)
        UserDefaults.standard.set(selectedTabViewItemIndex, forKey: PrefKey.settingsTab)
    }
}
