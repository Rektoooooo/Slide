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
    @AppStorage(PrefKey.position) private var position = PrefDefault.position
    @AppStorage(PrefKey.bannerStyle) private var bannerStyle = PrefDefault.bannerStyle

    @State private var previewKind = PreviewKind.volume
    @State private var previewLevel = 0.55
    @AppStorage(PrefKey.previewBackdrop) private var backdrop = StageBackdrop.wallpaper
    @State private var wallpaper: WallpaperCrop?
    @State private var topWallpaper: WallpaperCrop?
    @State private var pillBottom = HUDController.bottomMargin
    /// The main screen's camera cutout; nil on a Mac without one, which hides the Position setting.
    @State private var island: IslandGeometry?

    private var islandMode: IslandGeometry? { position == .island ? island : nil }

    private var look: PillLook {
        PillLook(glass: glass, contrast: contrast, bordered: bordered, showValue: showValue)
    }

    private func style(size: Double, interactive: Bool = false) -> PillStyle {
        PillStyle(showValue: showValue, bordered: bordered, contrast: contrast, size: size, glass: glass, interactive: interactive)
    }

    var body: some View {
        Form {
            Section {
                if let islandMode {
                    IslandStage(backdrop: backdrop, wallpaper: topWallpaper, geometry: islandMode,
                                content: .level(previewKind.state(level: previewLevel)), showValue: showValue,
                                bannerLayout: bannerStyle)
                } else {
                    PreviewStage(backdrop: backdrop, wallpaper: wallpaper, pillBottom: pillBottom,
                                 state: previewKind.state(level: previewLevel),
                                 style: style(size: size, interactive: true)) { previewLevel = $0 }
                }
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
                    Button("Show on Screen") { SlideController.shared.showOnScreen() }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }

            if islandMode != nil {
                Section {
                    positionPicker
                    Toggle("Show value", isOn: $showValue)
                } footer: {
                    Text("The island is black like the camera cutout, so the glass styles apply to the bottom pill only. On a screen without a cutout, the bottom pill shows.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            if islandMode == nil {
                pillSections
            }
        }
        .formStyle(.grouped)
        // The tab takes its natural height; the window sizes to it instead of scrolling.
        .scrollDisabled(true)
        .fixedSize(horizontal: false, vertical: true)
        .frame(width: 500)
        .animation(.smooth(duration: 0.3), value: look)
        .animation(.smooth(duration: 0.3), value: position)
        .task(id: position) {
            pillBottom = ScreenGeometry.pillBottom
            island = NSScreen.main.flatMap(IslandGeometry.from(screen:))
            let crop = CGSize(width: 480, height: PreviewStage.height)
            if position == .island, island != nil {
                if topWallpaper == nil { topWallpaper = await Wallpaper.topCentre(crop: crop) }
            } else if wallpaper == nil {
                wallpaper = await Wallpaper.bottomCentre(crop: crop)
            }
        }
    }

    private var positionPicker: some View {
        Picker("Position", selection: $position) {
            Text("Bottom").tag(HUDPosition.bottom)
            Text("Island").tag(HUDPosition.island)
        }
        .pickerStyle(.segmented)
    }

    /// The glass pill's styles and settings; hidden in island mode, where they don't apply.
    @ViewBuilder
    private var pillSections: some View {
            Section("Style") {
                PresetGrid(current: look, backdrop: backdrop, wallpaper: wallpaper, pillBottom: pillBottom)
            }

            Section("Customize") {
                if island != nil { positionPicker }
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
}

/// The style presets as cards, each a live mini pill over the same background as the preview. A Custom card
/// appears, selected, when the settings match no preset. Also on the welcome window's Look step.
struct PresetGrid: View {
    var current: PillLook
    var backdrop: StageBackdrop
    var wallpaper: WallpaperCrop?
    var pillBottom: CGFloat
    var columnCount = 3
    /// The cards' miniature scale; narrower columns need a smaller one.
    var scale: CGFloat = 0.55

    var body: some View {
        let selected = PillPreset.matching(current)
        let columns = Array(repeating: GridItem(.flexible(), spacing: 12), count: columnCount)
        LazyVGrid(columns: columns, spacing: 12) {
            ForEach(PillPreset.allCases) { preset in
                Button {
                    withAnimation(.smooth(duration: 0.3)) { preset.apply(to: .standard) }
                } label: {
                    card(title: preset.title, look: preset.look, isSelected: selected == preset)
                }
                .buttonStyle(.plain)
            }
            if selected == nil {
                card(title: "Custom", look: current, isSelected: true)
            }
        }
        .padding(.vertical, 4)
    }

    private func card(title: String, look: PillLook, isSelected: Bool) -> some View {
        StyleCard(title: title, isSelected: isSelected, backdrop: backdrop, wallpaper: wallpaper, pillBottom: pillBottom,
                  scale: scale) { scale in
            PillView(
                state: PillState(kind: .volume, level: 0.55),
                style: PillStyle(showValue: look.showValue, bordered: look.bordered, contrast: look.contrast,
                                 size: scale, glass: look.glass))
        }
    }
}
