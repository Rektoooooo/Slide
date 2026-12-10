import SwiftUI

// The Sound panel's design system, from Juice's panel so the two apps feel like one family. Sections live in
// SoundPanelView.
//
// Design rules (kept in one place so the sections stay consistent):
//   - 8 pt grid; 14 pt side inset like Apple's Control Center menus.
//   - Dividers only between groups.
//   - One radius scale: 22 panel, 12 notices, 8 row highlights, 6 icons; buttons are capsules.
//   - Buttons act, switches set: a live action is a capsule button, a setting of the current device is a switch row.
//     Settings of Slide itself stay in the Settings window.
//   - 13 pt body, 13 pt semibold grey section titles, 11 pt captions. A section title is the only label a group
//     gets; captions are one line where the wording allows.
//   - Something that needs attention now (call quality, a mode waiting) is a notice: a platter with the reason, at
//     most one button, and the result of pressing it.
//   - No `.numericText` transitions: they leaked ~1.3 MB per change in the pill.

enum PanelMetrics {
    static let grid: CGFloat = 8
    static let inset: CGFloat = 14
    static let corner: CGFloat = 22
    static let noticeCorner: CGFloat = 12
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
    /// Orange as text on the light panel, where the bright one has too little contrast.
    static let orangeOnLight = Color(red: 0.76, green: 0.34, blue: 0.00)
    static let track = Color.primary.opacity(0.09)
    static let platter = Color.primary.opacity(0.07)
    static let hover = Color.primary.opacity(0.12)
    /// The volume slider: Control Center's white fill and knob, with a dark glyph that stays readable on both.
    static let sliderFill = Color.white
    static let sliderGlyph = Color(white: 0.32)
    /// A lit (on) action button: Control Center's white platter with dark text, in both appearances.
    static let lit = Color.white
    static let litHover = Color(white: 0.90)
    static let litText = Color(white: 0.11)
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

// MARK: - Warning text

extension View {
    /// Orange text for something that went wrong or runs degraded. The glass's vibrancy washes plain orange out in the
    /// light appearance, so it gets a deeper shade there and is drawn as its own group (on the text itself, never on a
    /// parent of the glass).
    func panelWarning() -> some View { modifier(PanelWarning()) }
}

private struct PanelWarning: ViewModifier {
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        content
            .foregroundStyle(scheme == .dark ? PanelPalette.orange : PanelPalette.orangeOnLight)
            .compositingGroup()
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

/// A row with a title, an optional caption and a compact switch at the end.
struct PanelSwitchRow: View {
    var title: String
    var caption: String?
    @Binding var isOn: Bool
    var enabled = true

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 13))
                if let caption {
                    Text(caption)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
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

/// A notice for a state that needs attention now: the reason, an optional line on what the button will do, the
/// button itself, and an orange line when pressing it didn't work. On a platter, so it reads as one thing.
struct PanelNotice<Action: View>: View {
    var text: String
    var detail: String?
    var warning: String?
    @ViewBuilder var action: Action

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(text)
                    if let detail {
                        Text(detail).foregroundStyle(.secondary)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                action
                    .fixedSize()
            }
            if let warning {
                Text(warning)
                    .panelWarning()
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .font(.system(size: 11))
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PanelPalette.platter, in: RoundedRectangle(cornerRadius: PanelMetrics.noticeCorner, style: .continuous))
        .padding(.horizontal, PanelMetrics.inset)
        .padding(.top, 2)
        .padding(.bottom, 6)
    }
}

/// Plain button whose label dims slightly while pressed, for platter buttons.
struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.75 : 1)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}

/// A capsule button for a live action ("Mute", "Pause Slide"): glyph beside label on a platter. While `active` it is
/// lit like a Control Center control: a white platter, dark text and the glyph in `tint`.
struct PanelActionButton: View {
    var title: String
    var symbol: String
    var active = false
    var tint = PanelPalette.red
    var enabled = true
    /// What VoiceOver reads; the title may change with the state ("Paused"), this doesn't.
    var label: String
    var action: () -> Void
    @State private var hovering = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(active ? AnyShapeStyle(tint) : AnyShapeStyle(.primary))
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(active ? AnyShapeStyle(PanelPalette.litText) : AnyShapeStyle(.primary))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 28)
            .background {
                Capsule()
                    .fill(fill)
                    .shadow(color: .black.opacity(active && scheme == .light ? 0.14 : 0), radius: 1.5, y: 0.5)
            }
            .contentShape(Capsule())
        }
        .buttonStyle(PressableStyle())
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.45)
        .onHover { hovering = $0 }
        .animation(.snappy(duration: 0.2), value: active)
        .accessibilityLabel(label)
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    private var fill: Color {
        if active { return hovering ? PanelPalette.litHover : PanelPalette.lit }
        return hovering ? PanelPalette.hover : PanelPalette.platter
    }
}

/// A capsule switch with a sliding thumb, for a choice inside the panel, instead of the blue system segmented control,
/// which shouts louder than what it switches. It spans the width it is given; the thumb is lit like an action button
/// that is on, so the current choice reads at a glance.
struct CapsuleSwitch<Option: Hashable>: View {
    var options: [Option]
    @Binding var selection: Option
    var title: (Option) -> String
    var label: String
    @Namespace private var thumb
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        SegmentLayout {
            ForEach(options, id: \.self) { option in
                let selected = selection == option
                CapsuleSegment(title: title(option), selected: selected) {
                    withAnimation(.snappy(duration: 0.28)) { selection = option }
                } thumb: {
                    Capsule()
                        .fill(PanelPalette.lit)
                        .shadow(color: .black.opacity(scheme == .dark ? 0 : 0.14), radius: 1.5, y: 0.5)
                        .matchedGeometryEffect(id: "thumb", in: thumb)
                }
            }
        }
        .padding(2)
        .background(Capsule().fill(PanelPalette.track))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }
}

private struct CapsuleSegment<Thumb: View>: View {
    var title: String
    var selected: Bool
    var action: () -> Void
    @ViewBuilder var thumb: Thumb
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(selected ? AnyShapeStyle(PanelPalette.litText) : AnyShapeStyle(.primary))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity)
                .frame(height: 24)
                .background {
                    if selected {
                        thumb
                    } else if hovering {
                        Capsule().fill(PanelPalette.hover)
                    }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(PressableStyle())
        .onHover { hovering = $0 }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Lays segments out in a row that fills the offered width: each gets its own width plus an equal share of what is
/// left, so a long title ("Noise Cancellation") isn't squeezed by short ones. Too little room shrinks all in proportion.
private struct SegmentLayout: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let ideal = subviews.map { $0.sizeThatFits(.unspecified) }
        let width = ideal.reduce(0) { $0 + $1.width }
        let offered = proposal.width.flatMap { $0.isFinite ? $0 : nil }
        return CGSize(width: offered ?? width, height: ideal.map(\.height).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard !subviews.isEmpty else { return }
        let ideal = subviews.map { $0.sizeThatFits(.unspecified).width }
        let total = ideal.reduce(0, +)
        let spare = bounds.width - total
        var x = bounds.minX
        for (subview, natural) in zip(subviews, ideal) {
            let width = spare >= 0 ? natural + spare / CGFloat(subviews.count) : natural * bounds.width / max(total, 1)
            subview.place(at: CGPoint(x: x, y: bounds.minY), proposal: ProposedViewSize(width: width, height: bounds.height))
            x += width
        }
    }
}
