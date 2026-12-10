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
        Prefs.register()
        // The welcome window: on the first launch, or at the step `--onboarding <step>` names (a testing aid). While it
        // shows, it asks for Accessibility itself, so the system prompt doesn't jump in first.
        let welcome = OnboardingLaunch.step(hasOnboarded: Prefs.hasOnboarded, arguments: CommandLine.arguments)
        SlideController.shared.start(promptForAccess: welcome == nil)
        MenuBarController.shared.start()
        if let welcome { OnboardingWindowController.shared.show(at: welcome) }
        // Testing aid: `--demo-banner low-battery` (or `connected`) shows that banner once after launch.
        let args = CommandLine.arguments
        if let index = args.firstIndex(of: "--demo-banner"), args.indices.contains(index + 1) {
            let lowBattery = args[index + 1] == "low-battery"
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(1))
                SlideController.shared.previewBanner(lowBattery: lowBattery)
            }
        }
        // Testing aid: `--demo-power plugged` (or `unplugged`) shows the power banner once, with sample values.
        if let index = args.firstIndex(of: "--demo-power"), args.indices.contains(index + 1) {
            let pluggedIn = args[index + 1] == "plugged"
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(1))
                SlideController.shared.previewPower(pluggedIn: pluggedIn)
            }
        }
        startPanelTestingAids(args)
    }

    /// Testing aids for the Sound panel. `--open-panel` opens it once after launch (`--open-panel light` or `dark`
    /// forces the app's appearance), `--keep-panel-open` stops focus changes and outside clicks from closing it,
    /// `--cycle-panel N` opens and closes it N times (for `footprint`), and `--demo-airpods` shows a pretend pair's
    /// listening mode (nothing is written to any device).
    private func startPanelTestingAids(_ args: [String]) {
        let panel = MenuBarController.shared.panel
        panel.keepOpen = args.contains("--keep-panel-open")
        if args.contains("--demo-airpods") { panel.model.listeningMode.startDemo() }
        if let index = args.firstIndex(of: "--open-panel") {
            let appearances: [String: NSAppearance.Name] = ["light": .aqua, "dark": .darkAqua]
            if args.indices.contains(index + 1), let name = appearances[args[index + 1]] {
                NSApp.appearance = NSAppearance(named: name)
            }
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(1))
                panel.show()
            }
        }
        if let index = args.firstIndex(of: "--cycle-panel"), args.indices.contains(index + 1), let cycles = Int(args[index + 1]) {
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(1))
                for _ in 0..<(cycles * 2) {
                    try? await Task.sleep(for: .milliseconds(400))
                    panel.toggle()
                }
            }
        }
    }

    /// Launching Slide again while it runs (Spotlight, Finder) opens Settings, or the welcome window until that's
    /// finished: there's no Dock icon to click, and the menu bar icon may be hidden.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if OnboardingWindowController.shared.isShowing || !Prefs.hasOnboarded {
            OnboardingWindowController.shared.show()
        } else {
            SettingsWindowController.shared.show()
        }
        return false
    }
}
