import SwiftUI

/// The Devices tab: the banner shown when the sound switches device and the low battery alert, previewed live like
/// the pill's styles, at the bottom or in the island.
struct DevicesSettings: View {
    @AppStorage(PrefKey.deviceBanner) private var deviceBanner = PrefDefault.deviceBanner
    @AppStorage(PrefKey.bannerStyle) private var bannerStyle = PrefDefault.bannerStyle
    @AppStorage(PrefKey.bannerOnSpeakers) private var bannerOnSpeakers = PrefDefault.bannerOnSpeakers
    @AppStorage(PrefKey.lowBatteryAlert) private var lowBatteryAlert = PrefDefault.lowBatteryAlert
    @AppStorage(PrefKey.previewBackdrop) private var backdrop = StageBackdrop.wallpaper
    @AppStorage(PrefKey.position) private var position = PrefDefault.position
    @AppStorage(PrefKey.showValue) private var showValue = PrefDefault.showValue
    @AppStorage(PrefKey.glass) private var glass = PrefDefault.glass
    @AppStorage(PrefKey.contrast) private var contrast = PrefDefault.contrast
    @AppStorage(PrefKey.bordered) private var bordered = PrefDefault.bordered
    @AppStorage(PrefKey.size) private var size = PrefDefault.size

    @State private var wallpaper: WallpaperCrop?
    @State private var pillBottom = HUDController.bottomMargin
    @State private var island: IslandGeometry?
    @State private var sample = BannerSample.airPods
    @State private var previewLow = false

    private var islandMode: IslandGeometry? { position == .island ? island : nil }

    /// The banner the previews show: the device switch, or the low battery alert with sample levels.
    private var previewBanner: BannerState {
        previewLow
            ? BannerState(device: sample.banner.device, battery: .sampleLow, isLowBattery: true)
            : sample.banner
    }

    var body: some View {
        Form {
            Section {
                Toggle(isOn: $deviceBanner) {
                    Text("Show device banner")
                    Text("When the sound switches device, with the battery of AirPods and headphones that report it.")
                }
                Toggle(isOn: $lowBatteryAlert) {
                    Text("Low battery alert")
                    Text("Shows the banner when AirPods or headphones drop to 20 %, and again at 10 %.")
                }
            }

            if deviceBanner || lowBatteryAlert {
                Section {
                    stage
                    HStack {
                        Picker("Preview", selection: $previewLow) {
                            Text("Connected").tag(false)
                            Text("Low battery").tag(true)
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
                        Label(sample.caption, systemImage: sample.isReal ? "checkmark.circle" : "sparkles")
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Show on Screen") { SlideController.shared.previewBanner(lowBattery: previewLow) }
                    }
                }

                Section("Style") {
                    HStack(spacing: 12) {
                        ForEach(BannerStyle.allCases, id: \.self) { layout in
                            Button {
                                withAnimation(.smooth(duration: 0.3)) { bannerStyle = layout }
                            } label: {
                                card(layout)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }

            if deviceBanner {
                Section {
                    Toggle(isOn: $bannerOnSpeakers) {
                        Text("Also when switching to speakers")
                        Text("Off: only AirPods and headphones show it.")
                    }
                }
            }
        }
        .formStyle(.grouped)
        // The tab takes its natural height; the window sizes to it instead of scrolling.
        .scrollDisabled(true)
        .fixedSize(horizontal: false, vertical: true)
        .frame(width: 500)
        .animation(.smooth(duration: 0.25), value: deviceBanner)
        .animation(.smooth(duration: 0.25), value: lowBatteryAlert)
        .animation(.smooth(duration: 0.3), value: previewLow)
        .task(id: position) {
            pillBottom = ScreenGeometry.pillBottom
            island = NSScreen.main.flatMap(IslandGeometry.from(screen:))
            let crop = CGSize(width: 480, height: PreviewStage.height)
            async let loaded = islandMode != nil ? Wallpaper.topCentre(crop: crop) : Wallpaper.bottomCentre(crop: crop)
            sample = await BannerSample.current()
            wallpaper = await loaded
        }
    }

    /// At real size where the HUD puts it: above the Dock, or in the island.
    @ViewBuilder
    private var stage: some View {
        if let islandMode {
            IslandStage(backdrop: backdrop, wallpaper: wallpaper, geometry: islandMode, content: .banner(previewBanner),
                        showValue: showValue, bannerLayout: bannerStyle)
        } else {
            Color.clear
                .frame(height: PreviewStage.height)
                .frame(maxWidth: .infinity)
                .overlay(alignment: .bottom) { StageBackground(backdrop: backdrop, wallpaper: wallpaper) }
                .overlay(alignment: .bottom) {
                    // Capped so it fits the stage.
                    DeviceBannerView(banner: previewBanner, style: style(size: min(size, 1.2)), layout: bannerStyle)
                        .id("\(bannerStyle)-\(previewLow)")
                        .padding(.bottom, pillBottom)
                }
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .animation(.smooth(duration: 0.3), value: backdrop)
        }
    }

    private func card(_ layout: BannerStyle) -> some View {
        StyleCard(title: layout.title, isSelected: bannerStyle == layout, backdrop: backdrop, wallpaper: wallpaper,
                  pillBottom: islandMode?.topInset ?? pillBottom, scale: 0.5, height: islandMode == nil ? 56 : 52,
                  anchorTop: islandMode != nil) { scale in
            if let islandMode {
                IslandView(content: .banner(previewBanner), isOpen: true, cutout: islandMode.cutout.size,
                           showValue: showValue, bannerLayout: layout)
                    .scaleEffect(scale, anchor: .top)
            } else {
                DeviceBannerView(banner: previewBanner, style: style(size: scale), layout: layout)
            }
        }
    }

    private func style(size: Double) -> PillStyle {
        PillStyle(bordered: bordered, contrast: contrast, size: size, glass: glass)
    }
}

/// What the Devices preview shows: the connected AirPods or headphones with their real battery, or sample AirPods
/// when the current output reports no battery.
private struct BannerSample {
    var banner: BannerState
    var isReal: Bool

    var caption: String { isReal ? "Your \(banner.device.name)" : "Sample AirPods" }

    static let airPods = BannerSample(banner: BannerState(device: .sampleAirPods, battery: .sample), isReal: false)

    @MainActor
    static func current() async -> BannerSample {
        guard let device = SlideController.shared.currentDevice, let address = device.bluetoothAddress,
              let battery = await BatteryReader.read(address: address) else { return airPods }
        return BannerSample(banner: BannerState(device: device, battery: battery), isReal: true)
    }
}

extension BannerStyle {
    var title: String {
        switch self {
        case .rings: "Rings"
        case .compact: "Compact"
        }
    }
}
