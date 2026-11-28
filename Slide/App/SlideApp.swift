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
    init() {
        SlideController.shared.start()
    }

    var body: some Scene {
        MenuBarExtra("Slide", systemImage: "slider.horizontal.3") {
            MenuContent()
        }
        .menuBarExtraStyle(.menu)

        Settings {
            SettingsView()
        }
        .windowResizability(.contentSize)
    }
}

private struct MenuContent: View {
    @Environment(\.openSettings) private var openSettings
    @AppStorage(PrefKey.paused) private var paused = PrefDefault.paused

    var body: some View {
        // An accessory app has to activate itself or the Settings window opens behind other apps.
        Button("Settings…") {
            NSApp.activate()
            openSettings()
        }
        .keyboardShortcut(",")
        Toggle("Pause Slide", isOn: $paused)
        Divider()
        Button("Quit Slide") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }
}
