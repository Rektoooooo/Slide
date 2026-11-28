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
    var headphones = false
    var minimized = false

    /// A muted speaker shows an empty pill.
    var displayLevel: Double { kind == .volume && muted ? 0 : Level.clamp(level) }
}

struct PillStyle: Equatable {
    var showValue = PrefDefault.showValue
    var bordered = PrefDefault.bordered
    /// 1...5
    var contrast = PrefDefault.contrast
    var size = PrefDefault.size

    /// Darkening laid over the blur: 0.15 at contrast 1, 0.55 at 5.
    var overlayOpacity: Double { 0.15 + 0.1 * Double(min(5, max(1, contrast)) - 1) }
}

enum PillBackdrop {
    /// The live blur of whatever is behind the panel.
    case live
    /// Snapshot mode: live materials don't render offscreen, so a supplied image (the area behind the pill, centred
    /// on the pill) is blurred instead.
    case image(Image, canvas: CGSize)
}

/// The pill itself, a pure function of its inputs so snapshots and the live HUD render the same thing.
struct PillView: View {
    var state: PillState
    var style: PillStyle
    var backdrop: PillBackdrop = .live

    private var fill: Color { Color(red: 0xEC / 255, green: 0xEA / 255, blue: 0xE7 / 255) }

    var body: some View {
        let full = PillMetrics.height * style.size
        let width = PillMetrics.width * style.size
        let height = (state.minimized ? PillMetrics.slimHeight : PillMetrics.height) * style.size
        let radius = state.minimized ? height / 2 : 0.3 * height
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let level = state.displayLevel
        let symbol = PillIcon.symbol(kind: state.kind, level: level, muted: state.muted, headphones: state.headphones)

        ZStack(alignment: .leading) {
            backdropView(width: width, height: height)

            // Icon and number over the empty track: translucent white, only to the right of the fill's edge.
            labels(symbol: symbol, full: full, width: width, height: height)
                .foregroundStyle(.white.opacity(0.55))
                .mask {
                    Rectangle()
                        .frame(width: max(0, (1 - level) * width), height: height)
                        .frame(width: width, height: height, alignment: .trailing)
                }

            // The fill, with the labels cut out of it so the backdrop shows through them.
            ZStack(alignment: .leading) {
                Color.clear.frame(width: width, height: height)
                Rectangle().fill(fill).frame(width: level * width, height: height)
                // Partly cut out: the backdrop tints the white, so the labels read as a lighter wallpaper colour.
                labels(symbol: symbol, full: full, width: width, height: height)
                    .foregroundStyle(.black.opacity(0.6))
                    .blendMode(.destinationOut)
            }
            .compositingGroup()
        }
        .frame(width: width, height: height)
        .clipShape(shape)
        .overlay {
            if style.bordered { shape.strokeBorder(.white.opacity(0.35), lineWidth: 1) }
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.78), value: state)
    }

    /// Icon at the left, optional number at the right. Sized from the full height so they don't squash while the
    /// pill slims down; they fade out instead.
    private func labels(symbol: String, full: CGFloat, width: CGFloat, height: CGFloat) -> some View {
        ZStack(alignment: .leading) {
            Image(systemName: symbol)
                .font(.system(size: full * 0.4, weight: .medium))
                .frame(width: full * 0.6)
                .padding(.leading, full * 0.3)
            if style.showValue {
                Text("\(Int((state.displayLevel * 100).rounded()))")
                    .font(.system(size: full * 0.4, weight: .semibold, design: .rounded))
                    .monospacedDigit()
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
            VisualEffectBlur()
                .frame(width: width, height: height)
                .overlay(Color.black.opacity(style.overlayOpacity))
        case let .image(image, canvas):
            image.resizable()
                .frame(width: canvas.width, height: canvas.height)
                .blur(radius: 14)
                .frame(width: width, height: height)
                .overlay(Color.black.opacity(style.overlayOpacity))
        }
    }
}

/// `NSVisualEffectView` as the pill's blur; SwiftUI materials don't blur behind a borderless panel reliably.
struct VisualEffectBlur: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

/// The pill as shown in the panel: reads the settings, animates in and out, and handles the drag and the
/// rubber-band stretch.
struct LivePillView: View {
    var model: HUDModel

    @AppStorage(PrefKey.showValue) private var showValue = PrefDefault.showValue
    @AppStorage(PrefKey.bordered) private var bordered = PrefDefault.bordered
    @AppStorage(PrefKey.contrast) private var contrast = PrefDefault.contrast
    @AppStorage(PrefKey.size) private var size = PrefDefault.size
    @AppStorage(PrefKey.clickDrag) private var clickDrag = PrefDefault.clickDrag

    @State private var stretch: CGFloat = 1

    private var style: PillStyle {
        PillStyle(showValue: showValue, bordered: bordered, contrast: contrast, size: size)
    }

    var body: some View {
        let width = PillMetrics.width * size
        PillView(state: model.pill, style: style)
            .gesture(drag(width: width), isEnabled: clickDrag)
            // Pressing past an end stretches the pill a little towards that end, then springs back.
            .scaleEffect(x: stretch, anchor: model.bandDirection == .up ? .leading : .trailing)
            .scaleEffect(model.isShown ? 1 : 0.94)
            .opacity(model.isShown ? 1 : 0)
            .animation(.spring(response: 0.35, dampingFraction: 0.75), value: model.isShown)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            .padding(HUDPanel.padding)
            .onChange(of: model.bandPulse) {
                withAnimation(.spring(response: 0.12, dampingFraction: 0.6)) { stretch = 1.03 }
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(120))
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.5)) { stretch = 1 }
                }
            }
    }

    private func drag(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { model.dragChanged(fraction: $0.location.x / width) }
            .onEnded { _ in model.dragEnded() }
    }
}
