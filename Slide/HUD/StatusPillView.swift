import SwiftUI

/// The status pill (Caps Lock, microphone) at the bottom: the same glass pill, with an icon and a label. The active
/// state (Caps Lock on, microphone muted) fills it white with dark content; off it stays plain glass.
struct StatusPillView: View {
    var state: StatusState
    var style: PillStyle
    var backdrop: PillBackdrop = .live

    var body: some View {
        let full = PillMetrics.height * style.size
        let width = PillMetrics.width * style.size
        let shape = Capsule(style: .continuous)
        let filled = state.isActive && state.unsupportedDevice == nil
        ZStack(alignment: .leading) {
            Color.black.opacity(style.overlayOpacity)
            // The fill sweeps in from the left when the state turns on.
            Rectangle().fill(.white.opacity(0.95)).frame(width: filled ? width : 0)
            HStack(spacing: full * 0.22) {
                Image(systemName: state.symbol)
                    .font(.system(size: full * 0.4, weight: .semibold))
                    .foregroundStyle(state.isWarning ? Self.warningRed : (filled ? Color.black.opacity(0.6) : Color.white))
                    .contentTransition(.symbolEffect(.replace))
                    // Its own layer, so the glass doesn't wash the red out to pink.
                    .compositingGroup()
                Text(state.title)
                    .font(.system(size: full * 0.36, weight: .semibold, design: .rounded))
                    .foregroundStyle(filled ? Color.black.opacity(0.65) : Color.white.opacity(0.9))
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .padding(.horizontal, full * 0.4)
            .frame(width: width)
        }
        .frame(width: width, height: full)
        .clipShape(shape)
        .overlay {
            // Inside the glass's content: a GlassEffectContainer hides overlays outside it.
            if style.bordered { shape.strokeBorder(.white.opacity(0.3), lineWidth: 1) }
        }
        .modifier(PillGlass(enabled: isLive, style: style.glass, interactive: false))
        .animation(.smooth(duration: 0.3), value: state)
        .accessibilityElement(children: .combine)
    }

    /// A fixed red: the system red came out pale pink on the glass.
    static let warningRed = Color(red: 0.86, green: 0.12, blue: 0.15)

    private var isLive: Bool {
        if case .live = backdrop { return true }
        return false
    }
}
