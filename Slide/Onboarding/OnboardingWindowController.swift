import AppKit
import Observation
import SwiftUI

/// Which step the welcome window shows, and which way it last moved (for the slide transition).
@MainActor @Observable
final class OnboardingModel {
    var step = OnboardingStep.welcome
    var forward = true
    /// The opening animation plays when the window opens on the first step (not with Reduce Motion).
    var playIntro = false

    func go(to step: OnboardingStep) {
        let forward = step.rawValue >= self.step.rawValue
        guard forward != self.forward else {
            self.step = step
            return
        }
        // The outgoing step leaves with the transition it last rendered, so it renders once with the new direction
        // before the step changes.
        self.forward = forward
        Task { @MainActor in self.step = step }
    }
}

/// The welcome window shown on the first launch (and from General → Show Welcome). Like Settings, its content exists
/// only while it's open, so the animated heroes stop when it closes. Closing it counts as finishing it.
@MainActor
final class OnboardingWindowController: NSObject, NSWindowDelegate {
    static let shared = OnboardingWindowController()

    private var window: NSWindow?
    private let model = OnboardingModel()

    var isShowing: Bool { window != nil }

    /// Opens the window, at `step` if given; an open window stays where it is otherwise.
    func show(at step: OnboardingStep? = nil) {
        if window == nil {
            model.step = step ?? .welcome
            model.forward = true
            model.playIntro = model.step == .welcome && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            window = makeWindow()
        } else if let step {
            model.go(to: step)
        }
        bringToFront()
    }

    /// An accessory app has to activate itself, or the window stays behind System Settings.
    func bringToFront() {
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }

    func finish(openSettings: Bool) {
        window?.close()
        if openSettings { SettingsWindowController.shared.show() }
    }

    private func makeWindow() -> NSWindow {
        let view = OnboardingView(model: model) { [weak self] openSettings in self?.finish(openSettings: openSettings) }
        let host = NSHostingController(rootView: view)
        // A fixed size: the preferred size would add the hidden title bar's height again.
        host.sizingOptions = []
        let window = NSWindow(contentViewController: host)
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        window.setContentSize(OnboardingView.size)
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.title = "Welcome to Slide"
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        return window
    }

    func windowWillClose(_ notification: Notification) {
        window = nil
        UserDefaults.standard.set(true, forKey: PrefKey.hasOnboarded)
        // Closed before granting access, and never asked: show macOS's prompt, so the keys don't just stay dead.
        let access = AccessibilityMonitor.shared
        access.refresh()
        if !access.isTrusted, !access.hasPrompted { access.prompt() }
    }
}
