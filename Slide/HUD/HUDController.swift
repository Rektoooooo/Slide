import AppKit
import Observation
import SwiftUI

/// What the pill currently shows, plus the transient bits (visibility, slim bar, stretch pulse).
@MainActor @Observable
final class HUDModel {
    private(set) var pill = PillState(kind: .volume, level: 0)
    var isShown = false
    private(set) var isDragging = false
    /// Increments each time the user presses past an end.
    private(set) var bandPulse = 0
    private(set) var bandDirection: Direction = .up

    @ObservationIgnored private var counter = MinimizeCounter()
    @ObservationIgnored var onDrag: ((Double) -> Void)?
    @ObservationIgnored var onDragEnd: (() -> Void)?

    func apply(kind: HUDKind, level: Double, muted: Bool, output: AudioOutput, hit: Direction?, countsAsChange: Bool) {
        if countsAsChange {
            counter.threshold = Prefs.minimizeAfter
            counter.registerChange()
        }
        let minimized = Prefs.minimize && counter.isMinimized && !isDragging
        pill = PillState(kind: kind, level: level, muted: muted, output: output, minimized: minimized)
        if let hit {
            bandDirection = hit
            bandPulse += 1
        }
    }

    /// Called when the pill hides, so the next showing starts full size.
    func reset() {
        counter.reset()
        pill.minimized = false
    }

    func dragChanged(fraction: Double) {
        isDragging = true
        onDrag?(Level.clamp(fraction))
    }

    func dragEnded() {
        isDragging = false
        onDragEnd?()
    }
}

/// Borderless, non-activating panel that floats above everything without taking focus.
final class HUDPanel: NSPanel {
    /// Room around the pill for the stretch animation.
    static let padding: CGFloat = 16

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        animationBehavior = .none
    }
}

/// Owns the panel and its lifetime: the SwiftUI content exists only while the pill is visible, because a hidden
/// hosting view keeps rendering (Airflow's leak).
@MainActor
final class HUDController {
    let model = HUDModel()

    private var panel: HUDPanel?
    private var hideTask: Task<Void, Never>?
    private var teardownTask: Task<Void, Never>?

    private static let idleDelay: Duration = .milliseconds(1500)
    /// A little longer than LivePillView's hide animation, so the teardown never cuts it off.
    private static let fadeDuration: Duration = .milliseconds(300)
    /// Gap between the pill and the bottom of the visible screen area (above the Dock). The settings preview uses it too.
    static let bottomMargin: CGFloat = 24

    init() {
        model.onDragEnd = { [weak self] in self?.scheduleHide() }
    }

    func present(kind: HUDKind, level: Double, muted: Bool, output: AudioOutput, hit: Direction? = nil, countsAsChange: Bool = true) {
        model.apply(kind: kind, level: level, muted: muted, output: output, hit: hit, countsAsChange: countsAsChange)
        hideTask?.cancel()
        teardownTask?.cancel()
        let panel = self.panel ?? HUDPanel()
        self.panel = panel
        if panel.contentView == nil || !panel.isVisible {
            model.isShown = false
            panel.contentView = NSHostingView(rootView: LivePillView(model: model))
            position(panel)
            panel.ignoresMouseEvents = !Prefs.clickDrag
            panel.orderFrontRegardless()
            // One render at the hidden state first, so the appear spring has something to animate from.
            Task { @MainActor [model] in
                try? await Task.sleep(for: .milliseconds(20))
                model.isShown = true
            }
        } else {
            model.isShown = true
            if !model.isDragging { position(panel) }
        }
        scheduleHide()
    }

    /// Dragging keeps the pill up; the hide timer restarts when the drag ends.
    private func scheduleHide() {
        hideTask?.cancel()
        guard !model.isDragging else { return }
        hideTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: Self.idleDelay)
            guard !Task.isCancelled else { return }
            self?.hide()
        }
    }

    private func hide() {
        model.isShown = false
        teardownTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: Self.fadeDuration)
            guard !Task.isCancelled, let self else { return }
            panel?.orderOut(nil)
            panel?.contentView = nil
            model.reset()
        }
    }

    /// Centred horizontally on the screen with the mouse, a little above the bottom of its visible area (the Dock).
    private func position(_ panel: HUDPanel) {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
        guard let screen else { return }
        let pad = HUDPanel.padding
        let size = NSSize(width: PillMetrics.width * Prefs.size + 2 * pad, height: PillMetrics.height * Prefs.size + 2 * pad)
        let visible = screen.visibleFrame
        let origin = NSPoint(x: visible.midX - size.width / 2, y: visible.minY + Self.bottomMargin - pad)
        panel.setFrame(NSRect(origin: origin, size: size), display: false)
    }
}
