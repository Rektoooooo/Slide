import AppKit
import SwiftUI

/// Borderless window that hosts the glass panel. Key (so Esc and the controls work) without activating the app, like
/// Apple's menu bar menus.
final class GlassPanel: NSPanel {
    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        isFloatingPanel = true
        level = .popUpMenu
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isMovable = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    /// Esc in a key window arrives here (the standard route, whatever SwiftUI control has focus).
    var onCancel: (() -> Void)?
    override func cancelOperation(_ sender: Any?) { onCancel?() }
}

/// The Sound panel under the menu bar icon, dropped down the way Apple's menu bar menus are: no arrow, right edge lined
/// up with the item, a few points below the bar. Ported from Juice's panel.
@MainActor
final class PanelController {
    static let width: CGFloat = 340
    private static let gapBelowBar: CGFloat = 6
    private static let screenMargin: CGFloat = 8

    weak var anchor: NSStatusBarButton?
    /// Testing aid (`--keep-panel-open`): focus changes and outside clicks don't close it, so it can be captured.
    var keepOpen = false

    /// What the panel shows. Long-lived and cheap: its device listeners are installed once, its views only exist
    /// while the panel shows.
    let model = SoundPanelModel()

    private var panel: GlassPanel?
    /// Retained for as long as the panel shows; dropped on hide.
    private var hosting: NSHostingController<SoundPanelRoot>?
    private var glass: NSGlassEffectView?
    private var monitors: [Any] = []
    private var resignObserver: NSObjectProtocol?
    private var top: CGFloat = 0
    private var bottomLimit: CGFloat = 0
    /// Our own state, not `panel.isVisible`: during the fade-out the window is still visible, and a click then must
    /// reopen, not close again.
    private var shown = false
    /// Bumped on every show and hide, so a fade-out finishing late can't tear down a panel reopened in the meantime.
    private var generation = 0
    /// When focus loss or an outside click last closed the panel.
    private var lastAutoHide: Date?
    private var pendingSize: CGSize?

    var isShown: Bool { shown }

    func toggle() {
        // Clicking the icon while the panel is open first takes focus from the panel, which closes it; the same click
        // then arrives here. Treat that as the close it was meant to be, not a reopen.
        if !shown, let last = lastAutoHide, Date().timeIntervalSince(last) < 0.4 {
            lastAutoHide = nil
            return
        }
        shown ? hide() : show()
    }

    /// Closed by something other than the user's own toggle.
    private func autoHide() {
        guard shown, !keepOpen else { return }
        lastAutoHide = Date()
        hide()
    }

    func show() {
        guard !shown, let button = anchor, let buttonWindow = button.window else { return }
        shown = true
        generation += 1
        let panel = self.panel ?? GlassPanel()
        self.panel = panel
        panel.onCancel = { [weak self] in self?.hide() }
        model.panelWillShow()

        let itemRect = buttonWindow.convertToScreen(button.convert(button.bounds, to: nil))
        let screen = buttonWindow.screen ?? NSScreen.main ?? NSScreen.screens[0]
        let barBottom = min(screen.visibleFrame.maxY, itemRect.minY)
        top = barBottom - Self.gapBelowBar
        bottomLimit = screen.visibleFrame.minY + Self.screenMargin

        // The SwiftUI tree exists only while the panel is on screen: a hidden window's hosting view keeps rendering
        // otherwise. Its size is asked of SwiftUI directly (NSHostingView.fittingSize is 0x0 without sizing options),
        // before showing, so the panel never opens empty.
        let hosting = NSHostingController(rootView: SoundPanelRoot(
            model: model,
            close: { [weak self] in self?.hide() },
            sizeChanged: { [weak self] size in self?.scheduleResize(to: size) }))
        hosting.sizingOptions = []
        let size = hosting.sizeThatFits(in: CGSize(width: Self.width, height: .greatestFiniteMagnitude))
        let height = min(ceil(size.height), top - bottomLimit)
        self.hosting = hosting

        // AppKit's glass inside a rounded, clipping container. The window shadow is computed from the window's shape,
        // and glass alone counts as a full rectangle, which draws a square-cornered shadow around the rounded panel.
        // The clip makes the shape rounded; the shadow is recomputed once the first frame has drawn. Every level is
        // sized explicitly and follows its parent: the glass doesn't resize its content view by itself.
        let bounds = NSRect(x: 0, y: 0, width: Self.width, height: height)
        let container = NSView(frame: bounds)
        container.wantsLayer = true
        container.layer?.cornerRadius = PanelMetrics.corner
        container.layer?.cornerCurve = .continuous
        container.layer?.masksToBounds = true
        let glass = NSGlassEffectView(frame: bounds)
        glass.cornerRadius = PanelMetrics.corner
        glass.autoresizingMask = [.width, .height]
        hosting.view.frame = bounds
        hosting.view.autoresizingMask = [.width, .height]
        glass.contentView = hosting.view
        container.addSubview(glass)
        panel.contentView = container
        self.glass = glass

        var x = itemRect.maxX - Self.width
        x = min(x, screen.frame.maxX - Self.width - Self.screenMargin)
        x = max(x, screen.frame.minX + Self.screenMargin)
        panel.setFrame(NSRect(x: x, y: top - height, width: Self.width, height: height), display: true)

        panel.alphaValue = 0
        panel.orderFrontRegardless()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { [weak panel] in
            MainActor.assumeIsolated { panel?.invalidateShadow() }
        }
        panel.makeKey()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.12
            panel.animator().alphaValue = 1
        }
        installMonitors()
        button.highlight(true)
    }

    func hide() {
        guard shown, let panel else { return }
        shown = false
        generation += 1
        let token = generation
        removeMonitors()
        model.panelDidHide()
        anchor?.highlight(false)
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.1
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.generation == token else { return }
                panel.orderOut(nil)
                panel.contentView = nil
                self.hosting = nil
                self.glass = nil
            }
        })
    }

    // MARK: Resizing

    /// The size arrives from inside SwiftUI's layout pass. Resizing the window right there lays the hosting view out
    /// again while it is still rendering, which SwiftUI refuses ("laid out reentrantly"), and the panel stops drawing.
    /// So: remember the latest size and apply it once, on the next turn of the run loop.
    private func scheduleResize(to size: CGSize) {
        let first = pendingSize == nil
        pendingSize = size
        guard first else { return }
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated {
                guard let self, let size = self.pendingSize else { return }
                self.pendingSize = nil
                self.resize(to: size)
            }
        }
    }

    /// Content grew or shrank (a device came or went, a battery arrived): keep the top edge pinned under the bar.
    private func resize(to size: CGSize) {
        guard shown, let panel, size.height > 0 else { return }
        let height = min(ceil(size.height), top - bottomLimit)
        guard abs(panel.frame.height - height) >= 0.5 else { return }
        var frame = panel.frame
        frame.origin.y = top - height
        frame.size.height = height
        panel.setFrame(frame, display: true)
        if let glass, let container = glass.superview, let view = hosting?.view {
            glass.frame = container.bounds
            view.frame = glass.bounds
        }
        panel.invalidateShadow()
    }

    // MARK: Closing

    private func installMonitors() {
        // A click anywhere outside the app closes the panel, like a menu.
        if let global = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown],
                                                          handler: Self.globalHandler { [weak self] in self?.autoHide() }) {
            monitors.append(global)
        }
        // Esc closes; clicks inside the app but outside the panel (only the status item exists) are left to the
        // status item's own toggle.
        if let local = NSEvent.addLocalMonitorForEvents(matching: [.keyDown], handler: Self.escapeHandler { [weak self] in self?.hide() }) {
            monitors.append(local)
        }
        // Cmd-Tab or a click on another app's window takes key status away.
        resignObserver = NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: panel,
                                                                queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.autoHide() }
        }
    }

    private func removeMonitors() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors.removeAll()
        if let resignObserver { NotificationCenter.default.removeObserver(resignObserver) }
        resignObserver = nil
    }

    /// Built outside any actor-isolated closure: event monitors call back on the main thread, which `assumeIsolated`
    /// checks (see tasks/lessons.md).
    private nonisolated static func globalHandler(_ action: @escaping @MainActor () -> Void) -> (NSEvent) -> Void {
        { _ in MainActor.assumeIsolated { action() } }
    }

    /// Esc (key code 53) runs `action` and is used up; every other key passes through.
    private nonisolated static func escapeHandler(_ action: @escaping @MainActor () -> Void) -> (NSEvent) -> NSEvent? {
        { event in
            guard event.keyCode == 53 else { return event }
            MainActor.assumeIsolated { action() }
            return nil
        }
    }
}
