import AppKit

/// Entry point: a plain AppKit app. Every window Slide shows (the HUD panel, Settings) and the menu bar item are
/// AppKit, with SwiftUI content inside. The snapshot flag is handled first, so it never starts the tap or the UI.
@main
enum SlideEntry {
    @MainActor private static let delegate = AppDelegate()

    @MainActor
    static func main() {
        let args = CommandLine.arguments
        if let index = args.firstIndex(of: "--snapshot"), args.indices.contains(index + 1) {
            _ = NSApplication.shared
            exit(SnapshotRenderer.render(to: args[index + 1]) ? 0 : 1)
        }
        let app = NSApplication.shared
        app.delegate = delegate
        app.run()
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        SlideController.shared.start()
        MenuBarController.shared.start()
    }

    /// Launching Slide again while it runs (Spotlight, Finder) opens Settings: there's no Dock icon to click, and
    /// the menu bar icon may be hidden.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        SettingsWindowController.shared.show()
        return false
    }
}
