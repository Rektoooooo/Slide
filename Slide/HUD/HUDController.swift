import AppKit
import Observation
import SwiftUI

/// The device banner's content: which device, and its battery once read.
struct BannerState: Equatable {
    var device: DeviceInfo
    var battery: DeviceBattery?
    /// The low battery alert rather than a device switch.
    var isLowBattery = false
}

/// What the pill currently shows, plus the transient bits (visibility, slim bar, stretch pulse, device banner).
@MainActor @Observable
final class HUDModel {
    private(set) var pill = PillState(kind: .volume, level: 0)
    /// Set while the device banner shows instead of the pill; a volume or brightness change replaces it.
    private(set) var banner: BannerState?
    /// Set while a status pill (Caps Lock, microphone) shows; a volume or brightness change replaces it.
    private(set) var status: StatusState?
    /// Set while the power banner (plugged in, unplugged) shows; a volume or brightness change replaces it.
    private(set) var power: PowerState?
    /// Set for a showing in island mode, on a screen with a camera cutout; nil for the bottom pill.
    var island: IslandGeometry?
    var isShown = false
    private(set) var isDragging = false
    /// Increments each time the user presses past an end.
    private(set) var bandPulse = 0
    private(set) var bandDirection: Direction = .up

    @ObservationIgnored private var counter = MinimizeCounter()
    @ObservationIgnored private var bounce = 0
    @ObservationIgnored private var lastBounce = ContinuousClock.now - .seconds(1)
    /// A held key bounces the icon at most this often: a calm rhythm, not a jitter.
    private static let bounceInterval: Duration = .milliseconds(250)
    @ObservationIgnored var onDrag: ((Double) -> Void)?
    @ObservationIgnored var onDragEnd: (() -> Void)?

    func apply(kind: HUDKind, level: Double, muted: Bool, output: AudioOutput, hit: Direction?, countsAsChange: Bool, quick: Bool = false) {
        if countsAsChange {
            counter.threshold = Prefs.minimizeAfter
            counter.registerChange()
        }
        let minimized = Prefs.minimize && counter.isMinimized && !isDragging
        let now = ContinuousClock.now
        if countsAsChange, !isDragging, now - lastBounce >= Self.bounceInterval {
            bounce += 1
            lastBounce = now
        }
        pill = PillState(kind: kind, level: level, muted: muted, output: output, minimized: minimized, bounce: bounce, quick: quick)
        banner = nil
        status = nil
        power = nil
        if let hit {
            bandDirection = hit
            bandPulse += 1
        }
    }

    func showBanner(_ device: DeviceInfo, battery: DeviceBattery? = nil, lowBattery: Bool = false) {
        banner = BannerState(device: device, battery: battery, isLowBattery: lowBattery)
        status = nil
        power = nil
    }

    func showStatus(_ state: StatusState) {
        status = state
        banner = nil
        power = nil
    }

    func showPower(_ state: PowerState) {
        power = state
        banner = nil
        status = nil
    }

    /// Follows the battery while the power banner shows (macOS finishing its estimate, charging starting).
    func updatePower(_ state: PowerState) {
        guard power != nil else { return }
        power = state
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
        status = nil
        power = nil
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
    /// The low battery alert stays a little longer still.
    private static let alertDelay: Duration = .milliseconds(4000)
    /// The power banner, long enough to read the time left.
    private static let powerDelay: Duration = .milliseconds(4500)
    /// A little longer than LivePillView's hide animation, so the teardown never cuts it off.
    private static let fadeDuration: Duration = .milliseconds(300)
    /// Gap between the pill and the bottom of the visible screen area (above the Dock). The settings preview uses it too.
    static let bottomMargin: CGFloat = 24

    init() {
        model.onDragEnd = { [weak self] in self?.scheduleHide(after: Self.idleDelay) }
    }

    func present(kind: HUDKind, level: Double, muted: Bool, output: AudioOutput, hit: Direction? = nil, countsAsChange: Bool = true,
                 quick: Bool = false) {
        model.apply(kind: kind, level: level, muted: muted, output: output, hit: hit, countsAsChange: countsAsChange, quick: quick)
        show(hideAfter: Self.idleDelay)
    }

    /// The device banner, or the low battery alert. The pill underneath is set too, so a key press morphs into the
    /// right level.
    func presentDevice(_ device: DeviceInfo, level: Double, muted: Bool, battery: DeviceBattery? = nil, lowBattery: Bool = false) {
        model.apply(kind: .volume, level: level, muted: muted, output: device.output, hit: nil, countsAsChange: false)
        model.showBanner(device, battery: battery, lowBattery: lowBattery)
        holdsBanner = true
        show(hideAfter: lowBattery ? Self.alertDelay : Self.bannerDelay)
    }

    /// A status pill (Caps Lock, microphone), for as long as a volume pill.
    func presentStatus(_ state: StatusState) {
        model.showStatus(state)
        show(hideAfter: Self.idleDelay)
    }

    /// The power banner (plugged in, unplugged), with the panel sized for a banner like the device banner.
    func presentPower(_ state: PowerState) {
        model.showPower(state)
        holdsBanner = true
        show(hideAfter: Self.powerDelay)
    }

    func updatePower(_ state: PowerState) {
        model.updatePower(state)
    }

    /// Keeps the power banner up a little longer, while its time is still coming in.
    func extendPower(by delay: Duration) {
        guard model.power != nil, model.isShown else { return }
        scheduleHide(after: delay)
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
            // Island or pill is decided once per showing, on the screen with the mouse.
            model.island = Prefs.position == .island ? Self.screenWithMouse().flatMap(IslandGeometry.from(screen:)) : nil
            panel.level = model.island != nil ? Self.islandLevel : .statusBar
            panel.contentView = NSHostingView(rootView: LivePillView(model: model))
            position(panel)
            // The island ignores the mouse: clicks on the menu bar under it keep working.
            panel.ignoresMouseEvents = model.island != nil || !Prefs.clickDrag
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

    /// Above the menu bar, which macOS 27 draws at level 26 (MenuBarAgent).
    private static let islandLevel = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)

    private static func screenWithMouse() -> NSScreen? {
        let mouse = NSEvent.mouseLocation
        return NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
    }

    /// Bottom pill: centred horizontally on the screen with the mouse, a little above the bottom of its visible area
    /// (the Dock). Island: centred on the camera cutout, the panel's top at the top of the screen.
    private func position(_ panel: HUDPanel) {
        let pad = HUDPanel.padding
        if let island = model.island {
            let size = NSSize(width: IslandMetrics.maxSize.width + 2 * pad,
                              height: island.topInset + IslandMetrics.maxSize.height + pad)
            let top = island.cutout.maxY + island.topInset
            panel.setFrame(NSRect(x: island.cutout.midX - size.width / 2, y: top - size.height, width: size.width, height: size.height),
                           display: false)
            return
        }
        guard let screen = Self.screenWithMouse() else { return }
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

extension IslandGeometry {
    @MainActor
    static func from(screen: NSScreen) -> IslandGeometry? {
        from(screenFrame: screen.frame, topLeft: screen.auxiliaryTopLeftArea, topRight: screen.auxiliaryTopRightArea)
    }
}
