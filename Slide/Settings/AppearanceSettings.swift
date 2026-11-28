import SwiftUI

/// What the main preview shows.
private enum PreviewKind: String, CaseIterable, Identifiable {
    case volume, airPods, headphones, muted, brightness

    var id: String { rawValue }

    var title: String {
        switch self {
        case .volume: "Volume"
        case .airPods: "AirPods"
        case .headphones: "Headphones"
        case .muted: "Muted"
        case .brightness: "Brightness"
        }
    }

    var symbol: String {
        switch self {
        case .volume: "speaker.wave.2.fill"
        case .airPods: "airpods.pro"
        case .headphones: "headphones"
        case .muted: "speaker.slash.fill"
        case .brightness: "sun.max.fill"
        }
    }

    func state(level: Double) -> PillState {
        switch self {
        case .volume: PillState(kind: .volume, level: level)
        case .airPods: PillState(kind: .volume, level: level, output: .airPods(.pro))
        case .headphones: PillState(kind: .volume, level: level, output: .headphones)
        case .muted: PillState(kind: .volume, level: level, muted: true)
        case .brightness: PillState(kind: .brightness, level: level)
        }
    }
}

/// The Appearance tab: a live preview, one-click style presets, and the individual settings.
struct AppearanceSettings: View {
    @AppStorage(PrefKey.glass) private var glass = PrefDefault.glass
    @AppStorage(PrefKey.contrast) private var contrast = PrefDefault.contrast
    @AppStorage(PrefKey.bordered) private var bordered = PrefDefault.bordered
    @AppStorage(PrefKey.showValue) private var showValue = PrefDefault.showValue
    @AppStorage(PrefKey.size) private var size = PrefDefault.size

    @State private var previewKind = PreviewKind.volume
    @State private var previewLevel = 0.55
    @AppStorage(PrefKey.previewBackdrop) private var backdrop = StageBackdrop.wallpaper
    @State private var wallpaper: WallpaperCrop?
    @State private var pillBottom = HUDController.bottomMargin

    private var look: PillLook {
        PillLook(glass: glass, contrast: contrast, bordered: bordered, showValue: showValue)
    }

    private func style(size: Double, interactive: Bool = false) -> PillStyle {
        PillStyle(showValue: showValue, bordered: bordered, contrast: contrast, size: size, glass: glass, interactive: interactive)
    }

    var body: some View {
        Form {
            Section {
                PreviewStage(backdrop: backdrop, wallpaper: wallpaper, pillBottom: pillBottom,
                             state: previewKind.state(level: previewLevel),
                             style: style(size: size, interactive: true)) { previewLevel = $0 }
                HStack {
                    Picker("Preview", selection: $previewKind) {
                        ForEach(PreviewKind.allCases) { kind in
                            Image(systemName: kind.symbol).help(kind.title).tag(kind)
                        }
                    }
                    .fixedSize()
                    Spacer()
                    Picker("Background", selection: $backdrop) {
                        ForEach(StageBackdrop.allCases) { item in
                            Image(systemName: item.symbol).help(item.title).tag(item)
                        }
                    }
                    .fixedSize()
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                HStack {
                    Label("Drag the pill to try a level", systemImage: "hand.draw")
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Show on Screen") { SlideController.shared.showOnScreen() }
                }
            }

            Section("Style") {
                PresetGrid(current: look, backdrop: backdrop, wallpaper: wallpaper, pillBottom: pillBottom)
            }

            Section("Customize") {
                Picker("Glass", selection: $glass) {
                    Text("Regular").tag(GlassStyle.regular)
                    Text("Clear").tag(GlassStyle.clear)
                }
                .pickerStyle(.segmented)
                Slider(value: Binding(get: { Double(contrast) }, set: { contrast = Int($0.rounded()) }), in: 1...5, step: 1) {
                    Text("Contrast")
                } minimumValueLabel: {
                    Text("Low").font(.caption).foregroundStyle(.secondary)
                } maximumValueLabel: {
                    Text("High").font(.caption).foregroundStyle(.secondary)
                }
                LabeledContent("Size") {
                    HStack {
                        Slider(value: $size, in: 0.8...1.6, step: 0.05)
                        Text("\(Int((size * 100).rounded())) %")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .frame(width: 44, alignment: .trailing)
                    }
                }
                Toggle("Bordered", isOn: $bordered)
                Toggle("Show value", isOn: $showValue)
            }
        }
        .formStyle(.grouped)
        // The tab takes its natural height; the window sizes to it instead of scrolling.
        .scrollDisabled(true)
        .fixedSize(horizontal: false, vertical: true)
        .frame(width: 500)
        .animation(.smooth(duration: 0.3), value: look)
        .task {
            pillBottom = ScreenGeometry.pillBottom
            wallpaper = await Wallpaper.bottomCentre(crop: CGSize(width: 480, height: PreviewStage.height))
        }
    }
}

/// The style presets as cards, each a live mini pill over the same background as the preview. A Custom card
/// appears, selected, when the settings match no preset.
private struct PresetGrid: View {
    var current: PillLook
    var backdrop: StageBackdrop
    var wallpaper: WallpaperCrop?
    var pillBottom: CGFloat

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 12), count: 3)

    var body: some View {
        let selected = PillPreset.matching(current)
        LazyVGrid(columns: columns, spacing: 12) {
            ForEach(PillPreset.allCases) { preset in
                Button {
                    withAnimation(.smooth(duration: 0.3)) { preset.apply(to: .standard) }
                } label: {
                    PresetCard(title: preset.title, look: preset.look, isSelected: selected == preset,
                               backdrop: backdrop, wallpaper: wallpaper, pillBottom: pillBottom)
                }
                .buttonStyle(.plain)
            }
            if selected == nil {
                PresetCard(title: "Custom", look: current, isSelected: true, backdrop: backdrop, wallpaper: wallpaper,
                           pillBottom: pillBottom)
            }
        }
        .padding(.vertical, 4)
    }
}

private struct PresetCard: View {
    var title: String
    var look: PillLook
    var isSelected: Bool
    var backdrop: StageBackdrop
    var wallpaper: WallpaperCrop?
    var pillBottom: CGFloat

    @State private var isHovered = false

    /// A card is the preview stage at this scale: the same spot of the wallpaper, the pill at the same height.
    private static let scale: CGFloat = 0.55

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        VStack(spacing: 6) {
            // Overlays, so the background image can't widen the card past its grid column.
            Color.clear
                .frame(height: 52)
                .frame(maxWidth: .infinity)
                .overlay(alignment: .bottom) { StageBackground(backdrop: backdrop, wallpaper: wallpaper, scale: Self.scale) }
                .overlay(alignment: .bottom) {
                    PillView(
                        state: PillState(kind: .volume, level: 0.55),
                        style: PillStyle(showValue: look.showValue, bordered: look.bordered, contrast: look.contrast,
                                         size: Self.scale, glass: look.glass))
                        .padding(.bottom, pillBottom * Self.scale)
                }
                .clipShape(shape)
            .overlay {
                shape.strokeBorder(isSelected ? Color.accentColor : Color.primary.opacity(isHovered ? 0.25 : 0.1),
                                   lineWidth: isSelected ? 2.5 : 1)
            }
            .scaleEffect(isHovered && !isSelected ? 1.03 : 1)
            HStack(spacing: 4) {
                if isSelected { Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.accentColor) }
                Text(title).fontWeight(isSelected ? .semibold : .regular)
            }
            .font(.callout)
        }
        .contentShape(Rectangle())
        .onHover { hovering in withAnimation(.smooth(duration: 0.2)) { isHovered = hovering } }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
