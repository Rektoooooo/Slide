import SwiftUI

// The Sound panel's design system, from Juice's panel so the two apps feel like one family. Sections live in
// SoundPanelView.
//
// Design rules (kept in one place so the sections stay consistent):
//   - 8 pt grid; 14 pt side inset like Apple's Control Center menus.
//   - Dividers only between groups.
//   - One radius scale: 22 panel, 12 tiles, 8 row highlights, 6 icons.
//   - 13 pt body, 13 pt semibold grey section titles, 11 pt captions.
//   - No `.numericText` transitions: they leaked ~1.3 MB per change in the pill.

enum PanelMetrics {
    static let grid: CGFloat = 8
    static let inset: CGFloat = 14
    static let corner: CGFloat = 22
    static let tileCorner: CGFloat = 12
    static let rowCorner: CGFloat = 8
    static let iconCorner: CGFloat = 6
    static let sectionSpacing: CGFloat = 16
}

/// Fixed colours: inside glass, semantic colours pick up vibrancy and drift.
enum PanelPalette {
    static let green = Color(red: 0.20, green: 0.80, blue: 0.36)
    static let red = Color(red: 1.00, green: 0.27, blue: 0.23)
    static let yellow = Color(red: 1.00, green: 0.80, blue: 0.00)
    static let orange = Color(red: 1.00, green: 0.58, blue: 0.00)
    static let track = Color.primary.opacity(0.09)
    static let platter = Color.primary.opacity(0.07)
    static let hover = Color.primary.opacity(0.12)
    /// The volume slider: Control Center's white fill and knob, with a dark glyph that stays readable on both.
    static let sliderFill = Color.white
    static let sliderGlyph = Color(white: 0.32)
}

// MARK: - Dim layer

extension View {
    /// A layer above the glass that keeps text readable over bright or busy wallpapers. Inside the glass's own content
    /// (`NSGlassEffectView.contentView`), never on a parent of it.
    func panelDim() -> some View { modifier(PanelDim()) }
}

private struct PanelDim: ViewModifier {
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        content.background(scheme == .dark ? Color.black.opacity(0.3) : Color.white.opacity(0.36),
                           in: RoundedRectangle(cornerRadius: PanelMetrics.corner, style: .continuous))
    }
}

// MARK: - Building blocks

struct PanelDivider: View {
    var body: some View {
        Rectangle()
            .fill(Color.primary.opacity(0.1))
            .frame(height: 1)
            .padding(.horizontal, PanelMetrics.inset)
            .padding(.vertical, 10)
    }
}

struct SectionTitle<Trailing: View>: View {
    var title: String
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .center) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.secondary)
            Spacer(minLength: 8)
            trailing
        }
        .frame(minHeight: 20)
        .padding(.horizontal, PanelMetrics.inset)
        .padding(.bottom, 6)
    }
}

extension SectionTitle where Trailing == EmptyView {
    init(_ title: String) { self.init(title: title) { EmptyView() } }
}

/// A full-width clickable row with Apple's rounded hover highlight.
struct MenuRow<Content: View>: View {
    /// Rows that do nothing keep full contrast but get no hover highlight, instead of the dimmed look of a disabled
    /// button.
    var interactive = true
    var action: () -> Void
    @ViewBuilder var content: Content
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            content
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .background(hovering && interactive ? PanelPalette.hover : .clear,
                            in: RoundedRectangle(cornerRadius: PanelMetrics.rowCorner, style: .continuous))
        }
        .buttonStyle(.plain)
        .allowsHitTesting(interactive)
        .onHover { hovering = $0 }
        .padding(.horizontal, PanelMetrics.inset - 8)
    }
}

/// A small capsule button for a section's trailing corner ("Mute"); filled red while `active`.
struct PanelPillButton: View {
    var title: String
    var active = false
    var enabled = true
    var action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(active ? AnyShapeStyle(Color.white) : AnyShapeStyle(.primary))
                .padding(.horizontal, 10)
                .padding(.vertical, 3)
                .background(active ? AnyShapeStyle(PanelPalette.red) : AnyShapeStyle(hovering ? PanelPalette.hover : PanelPalette.platter),
                            in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(PressableStyle())
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.45)
        .onHover { hovering = $0 }
        .animation(.snappy(duration: 0.2), value: active)
    }
}

/// A row with a title, a one-line caption and a compact switch at the end.
struct PanelSwitchRow: View {
    var title: String
    var caption: String
    @Binding var isOn: Bool
    var enabled = true

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 13))
                Text(caption)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 4)
            Toggle(title, isOn: $isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.mini)
        }
        .padding(.horizontal, PanelMetrics.inset)
        .padding(.vertical, 5)
        .opacity(enabled ? 1 : 0.45)
        .disabled(!enabled)
    }
}

/// Plain button whose label dims slightly while pressed, for platter tiles.
struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.75 : 1)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}

/// A Control Center-style tile: glyph over label, accent fill when selected.
struct ModeTile: View {
    var title: String
    var symbol: String
    var selected: Bool
    var busy = false
    var action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 7) {
                ZStack {
                    if busy {
                        ProgressView().controlSize(.mini).tint(.white)
                    } else {
                        Image(systemName: symbol)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(selected ? Color.white : Color.primary)
                    }
                }
                .frame(height: 16)
                Text(title)
                    .font(.system(size: 11, weight: selected ? .semibold : .medium))
                    .foregroundStyle(selected ? AnyShapeStyle(Color.white) : AnyShapeStyle(.primary))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(selected ? AnyShapeStyle(Color.accentColor)
                                 : AnyShapeStyle(hovering ? PanelPalette.hover : PanelPalette.platter),
                        in: RoundedRectangle(cornerRadius: PanelMetrics.tileCorner, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: PanelMetrics.tileCorner, style: .continuous))
        }
        .buttonStyle(PressableStyle())
        .onHover { hovering = $0 }
        .animation(.snappy(duration: 0.2), value: selected)
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// A quiet capsule switch with a sliding thumb, for choices inside the panel, instead of the blue system segmented
/// control, which shouts louder than what it switches.
struct CapsuleSwitch<Option: Hashable>: View {
    var options: [Option]
    @Binding var selection: Option
    var title: (Option) -> String
    var label: String
    @Namespace private var thumb
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options, id: \.self) { option in
                let selected = selection == option
                Button {
                    withAnimation(.snappy(duration: 0.28)) { selection = option }
                } label: {
                    Text(title(option))
                        .font(.system(size: 11, weight: selected ? .semibold : .medium))
                        .foregroundStyle(selected ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background {
                            if selected {
                                Capsule()
                                    .fill(scheme == .dark ? Color.white.opacity(0.18) : Color.white)
                                    .shadow(color: .black.opacity(scheme == .dark ? 0 : 0.12), radius: 1.5, y: 0.5)
                                    .matchedGeometryEffect(id: "thumb", in: thumb)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(2)
        .background(Capsule().fill(PanelPalette.track))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }
}
