import AppKit
import SwiftUI

/// Pill geometry at Size 1.0, in points.
enum PillMetrics {
    static let width: CGFloat = 200
    static let height: CGFloat = 39
    static let slimHeight: CGFloat = 8
}

struct PillState: Equatable {
    var kind: HUDKind
    var level: Double
    var muted = false
    var output = AudioOutput.speakers
    var minimized = false
    /// Advances when the icon should bounce (a key press).
    var bounce = 0
    /// Continuous input (scrolling, dragging): the level follows at once instead of gliding.
    var quick = false

    /// A muted speaker shows an empty pill.
    var displayLevel: Double { kind == .volume && muted ? 0 : Level.clamp(level) }
}

struct PillStyle: Equatable {
    var showValue = PrefDefault.showValue
    var bordered = PrefDefault.bordered
    /// 1...5
    var contrast = PrefDefault.contrast
    var size = PrefDefault.size
    var glass = PrefDefault.glass
    /// The glass reacts to presses, as native controls do; only useful while Click & drag is on.
    var interactive = false

    /// Darkening laid over the glass: 0.15 at contrast 1, 0.55 at 5. Plain glass washes out over light wallpapers,
    /// and tinting the glass black makes it lighter, not darker, so the darkening is a layer above it.
    var overlayOpacity: Double { 0.15 + 0.1 * Double(min(5, max(1, contrast)) - 1) }
}

enum PillBackdrop {
    /// Liquid Glass over whatever is behind the panel.
    case live
    /// Snapshot mode: live glass doesn't render offscreen, so a supplied image (the area behind the pill, centred
    /// on the pill) is blurred instead. An approximation of the glass, good for proportions and labels only.
    case image(Image, canvas: CGSize)
}

/// The pill itself, a pure function of its inputs so snapshots and the live HUD render the same thing.
struct PillView: View {
    var state: PillState
    var style: PillStyle
    var backdrop: PillBackdrop = .live

    var body: some View {
        let full = PillMetrics.height * style.size
        let width = PillMetrics.width * style.size
        let height = (state.minimized ? PillMetrics.slimHeight : PillMetrics.height) * style.size
        let shape = Capsule(style: .continuous)
        let level = state.displayLevel
        let symbol = PillIcon.symbol(kind: state.kind, level: level, muted: state.muted, output: state.output)

        ZStack(alignment: .leading) {
            backdropView(width: width, height: height)

            // Icon and number over the empty track: white, only to the right of the fill's edge.
            labels(symbol: symbol, full: full, width: width, height: height)
                .foregroundStyle(.white.opacity(0.8))
                .mask {
                    Rectangle()
                        .frame(width: max(0, (1 - level) * width), height: height)
                        .frame(width: width, height: height, alignment: .trailing)
                }

            // The fill, with the labels cut out of it so the glass shows through them.
            ZStack(alignment: .leading) {
                Color.clear.frame(width: width, height: height)
                Rectangle().fill(.white.opacity(0.95)).frame(width: level * width, height: height)
                // Partly cut out: the glass tints the white, so the labels read as a vibrant grey.
                labels(symbol: symbol, full: full, width: width, height: height)
                    .foregroundStyle(.black.opacity(0.6))
                    .blendMode(.destinationOut)
            }
            .compositingGroup()
        }
        .frame(width: width, height: height)
        .clipShape(shape)
        .overlay {
            // The glass has its own rim, but it vanishes over dark wallpapers; Bordered adds a light edge. It has to
            // be part of the glass's content: inside a GlassEffectContainer, overlays outside the glass are hidden.
            if style.bordered { shape.strokeBorder(.white.opacity(0.3), lineWidth: 1) }
        }
        // Behind everything above; nothing that flattens (blur, compositingGroup, drawingGroup) may wrap this.
        .modifier(PillGlass(enabled: isLive, style: style.glass, interactive: style.interactive))
        // Inner modifier wins when both change: slimming down springs, everything else glides.
        .animation(.spring(duration: 0.4, bounce: 0.15), value: state.minimized)
        .animation(state.quick ? .snappy(duration: 0.12) : .smooth(duration: 0.28), value: state)
    }

    private var isLive: Bool {
        if case .live = backdrop { return true }
        return false
    }

    /// Icon at the left, optional number at the right. Sized from the full height so they don't squash while the
    /// pill slims down; they fade out instead.
    private func labels(symbol: String, full: CGFloat, width: CGFloat, height: CGFloat) -> some View {
        let value = Int((state.displayLevel * 100).rounded())
        return ZStack(alignment: .leading) {
            Image(systemName: symbol)
                .font(.system(size: full * 0.4, weight: .medium))
                .contentTransition(.symbolEffect(.replace))
                .symbolEffect(.bounce.byLayer, options: .speed(1.4), value: state.bounce)
                .frame(width: full * 0.6)
                .padding(.leading, full * 0.3)
            if style.showValue {
                Text("\(value)")
                    .font(.system(size: full * 0.4, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    // No .numericText content transition: here it leaks about 1 MB per change (see tasks/lessons.md).
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.trailing, full * 0.4)
            }
        }
        .frame(width: width, height: height, alignment: .leading)
        .opacity(state.minimized ? 0 : 1)
    }

    @ViewBuilder
    private func backdropView(width: CGFloat, height: CGFloat) -> some View {
        switch backdrop {
        case .live:
            Color.black.opacity(style.overlayOpacity)
                .frame(width: width, height: height)
        case let .image(image, canvas):
            image.resizable()
                .frame(width: canvas.width, height: canvas.height)
                .blur(radius: 14)
                .frame(width: width, height: height)
                .overlay(Color.black.opacity(style.overlayOpacity))
        }
    }
}

/// Liquid Glass behind the pill (live mode only) and the device banner.
struct PillGlass: ViewModifier {
    var enabled: Bool
    var style: GlassStyle
    var interactive: Bool

    func body(content: Content) -> some View {
        if enabled {
            let glass: Glass = style == .clear ? .clear : .regular
            content.glassEffect(glass.interactive(interactive), in: Capsule(style: .continuous))
        } else {
            content
        }
    }
}

/// The pill as shown in the panel: reads the settings, materializes in and out, and handles the drag and the
/// rubber-band squash.
struct LivePillView: View {
    var model: HUDModel

    @AppStorage(PrefKey.showValue) private var showValue = PrefDefault.showValue
    @AppStorage(PrefKey.bordered) private var bordered = PrefDefault.bordered
    @AppStorage(PrefKey.contrast) private var contrast = PrefDefault.contrast
    @AppStorage(PrefKey.size) private var size = PrefDefault.size
    @AppStorage(PrefKey.clickDrag) private var clickDrag = PrefDefault.clickDrag
    @AppStorage(PrefKey.glass) private var glass = PrefDefault.glass
    @AppStorage(PrefKey.bannerStyle) private var bannerStyle = PrefDefault.bannerStyle

    @State private var stretch: CGFloat = 1
    @Namespace private var glassNamespace

    private var style: PillStyle {
        PillStyle(showValue: showValue, bordered: bordered, contrast: contrast, size: size, glass: glass, interactive: clickDrag)
    }

    var body: some View {
        Group {
            if let island = model.island {
                IslandView(content: model.banner.map { .banner($0) } ?? model.power.map { .power($0) }
                                ?? model.status.map { .status($0) } ?? .level(model.pill),
                           isOpen: model.isShown,
                           cutout: island.cutout.size, showValue: showValue, bannerLayout: bannerStyle, stretch: stretch)
                    // Springs open out of the cutout; closes quickly, back into it.
                    .animation(model.isShown ? .spring(duration: 0.45, bounce: 0.3) : .smooth(duration: 0.24), value: model.isShown)
                    .animation(.spring(duration: 0.42, bounce: 0.22), value: model.banner == nil)
                    .animation(.spring(duration: 0.42, bounce: 0.22), value: model.power == nil)
                    .animation(.smooth(duration: 0.3), value: model.status)
                    .animation(model.pill.quick ? .snappy(duration: 0.12) : .smooth(duration: 0.25), value: model.pill)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .padding(.top, island.topInset)
            } else {
                glassPill
            }
        }
        .onChange(of: model.bandPulse) {
            withAnimation(.spring(duration: 0.12, bounce: 0.4)) { stretch = 1.04 }
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(120))
                withAnimation(.spring(duration: 0.35, bounce: 0.45)) { stretch = 1 }
            }
        }
    }

    private var glassPill: some View {
        let width = PillMetrics.width * size
        return GlassEffectContainer {
            if model.isShown {
                // The same glass identity for both, so a key press during the banner morphs it into the pill.
                if let banner = model.banner {
                    DeviceBannerView(banner: banner, style: style, layout: bannerStyle)
                        .glassEffectID("hud", in: glassNamespace)
                        .glassEffectTransition(.materialize)
                        .transition(.scale(scale: 0.85).combined(with: .opacity))
                } else if let power = model.power {
                    PowerBannerView(power: power, style: style, layout: bannerStyle)
                        .glassEffectID("hud", in: glassNamespace)
                        .glassEffectTransition(.materialize)
                        .transition(.scale(scale: 0.85).combined(with: .opacity))
                } else if let status = model.status {
                    StatusPillView(state: status, style: style)
                        .glassEffectID("hud", in: glassNamespace)
                        .glassEffectTransition(.materialize)
                        .transition(.scale(scale: 0.85).combined(with: .opacity))
                } else {
                    PillView(state: model.pill, style: style)
                        .gesture(drag(width: width), isEnabled: clickDrag)
                        // Pressing past an end stretches the pill towards that end and thins it a little, like a
                        // liquid, then springs back.
                        .scaleEffect(x: stretch, y: 2 - stretch, anchor: model.bandDirection == .up ? .leading : .trailing)
                        .glassEffectID("hud", in: glassNamespace)
                        .glassEffectTransition(.materialize)
                        .transition(.scale(scale: 0.85).combined(with: .opacity))
                }
            }
        }
        // Pops in like iOS glass, glides out. HUDController.fadeDuration covers the hide.
        .animation(model.isShown ? .spring(duration: 0.42, bounce: 0.22) : .smooth(duration: 0.25), value: model.isShown)
        .animation(.spring(duration: 0.4, bounce: 0.18), value: model.banner == nil)
        .animation(.spring(duration: 0.4, bounce: 0.18), value: model.status == nil)
        .animation(.spring(duration: 0.4, bounce: 0.18), value: model.power == nil)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .padding(HUDPanel.padding)
    }

    private func drag(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { model.dragChanged(fraction: $0.location.x / width) }
            .onEnded { _ in model.dragEnded() }
    }
}
