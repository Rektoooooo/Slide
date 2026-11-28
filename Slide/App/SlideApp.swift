import AppKit
import SwiftUI

/// Entry point: the snapshot flag is handled before SwiftUI creates any scene, so it never starts the tap or the UI.
@main
enum SlideEntry {
    @MainActor
    static func main() {
        let args = CommandLine.arguments
        if let index = args.firstIndex(of: "--snapshot"), args.indices.contains(index + 1) {
            _ = NSApplication.shared
            exit(SnapshotRenderer.render(to: args[index + 1]) ? 0 : 1)
        }
        SlideApp.main()
    }
}

struct SlideApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    init() {
        SlideController.shared.start()
    }

    var body: some Scene {
        MenuBarExtra("Slide", systemImage: "slider.horizontal.3") {
            MenuContent()
        }
        .menuBarExtraStyle(.menu)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Launching Slide again while it runs (Spotlight, Finder) opens Settings: there's no Dock icon to click.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        SettingsWindowController.shared.show()
        return false
    }
}

private struct MenuContent: View {
    @AppStorage(PrefKey.paused) private var paused = PrefDefault.paused

    var body: some View {
        Button("Settings…") { SettingsWindowController.shared.show() }
            .keyboardShortcut(",")
        Toggle("Pause Slide", isOn: $paused)
        Divider()
        Button("Quit Slide") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }
}
