import AppKit
import Observation
import SwiftUI

/// The device banner's content: which device, and its battery once read.
struct BannerState: Equatable {
    var device: DeviceInfo
    var battery: DeviceBattery?
}

/// What the pill currently shows, plus the transient bits (visibility, slim bar, stretch pulse, device banner).
@MainActor @Observable
final class HUDModel {
    private(set) var pill = PillState(kind: .volume, level: 0)
    /// Set while the device banner shows instead of the pill; a volume or brightness change replaces it.
    private(set) var banner: BannerState?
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
        banner = nil
        if let hit {
            bandDirection = hit
            bandPulse += 1
        }
    }

    func showBanner(_ device: DeviceInfo) {
        banner = BannerState(device: device)
    }

    /// Fills in the battery, if the banner still shows that device.
    func setBattery(_ battery: DeviceBattery, address: String) {
        guard banner?.device.bluetoothAddress == address else { return }
        banner?.battery = battery
    }

    /// Called when the pill hides, so the next showing starts full size.
    func reset() {
        counter.reset()
        pill.minimized = false
        banner = nil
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
    /// The panel is sized for the banner for the rest of a showing that included one, so the morph back to the pill
    /// isn't clipped.
    private var holdsBanner = false

    private static let idleDelay: Duration = .milliseconds(1500)
    /// The banner has more to read, so it stays up longer.
    private static let bannerDelay: Duration = .milliseconds(3000)
    /// A little longer than LivePillView's hide animation, so the teardown never cuts it off.
    private static let fadeDuration: Duration = .milliseconds(300)
    /// Gap between the pill and the bottom of the visible screen area (above the Dock). The settings preview uses it too.
    static let bottomMargin: CGFloat = 24

    init() {
        model.onDragEnd = { [weak self] in self?.scheduleHide(after: Self.idleDelay) }
    }

    func present(kind: HUDKind, level: Double, muted: Bool, output: AudioOutput, hit: Direction? = nil, countsAsChange: Bool = true) {
        model.apply(kind: kind, level: level, muted: muted, output: output, hit: hit, countsAsChange: countsAsChange)
        show(hideAfter: Self.idleDelay)
    }

    /// The device banner. The pill underneath is set too, so a key press morphs into the right level.
    func presentDevice(_ device: DeviceInfo, level: Double, muted: Bool) {
        model.apply(kind: .volume, level: level, muted: muted, output: device.output, hit: nil, countsAsChange: false)
        model.showBanner(device)
        holdsBanner = true
        show(hideAfter: Self.bannerDelay)
    }

    func updateBattery(_ battery: DeviceBattery, for address: String) {
        model.setBattery(battery, address: address)
    }

    private func show(hideAfter delay: Duration) {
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
        scheduleHide(after: delay)
    }

    /// Dragging keeps the pill up; the hide timer restarts when the drag ends.
    private func scheduleHide(after delay: Duration) {
        hideTask?.cancel()
        guard !model.isDragging else { return }
        hideTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: delay)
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
            holdsBanner = false
        }
    }

    /// Centred horizontally on the screen with the mouse, a little above the bottom of its visible area (the Dock).
    private func position(_ panel: HUDPanel) {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
        guard let screen else { return }
        let pad = HUDPanel.padding
        let scale = Prefs.size
        let content = holdsBanner
            ? NSSize(width: max(PillMetrics.width, BannerMetrics.maxWidth), height: max(PillMetrics.height, BannerMetrics.height))
            : NSSize(width: PillMetrics.width, height: PillMetrics.height)
        let size = NSSize(width: content.width * scale + 2 * pad, height: content.height * scale + 2 * pad)
        let visible = screen.visibleFrame
        let origin = NSPoint(x: visible.midX - size.width / 2, y: visible.minY + Self.bottomMargin - pad)
        panel.setFrame(NSRect(origin: origin, size: size), display: false)
    }
}
