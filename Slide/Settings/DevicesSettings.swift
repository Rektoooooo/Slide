import SwiftUI

/// The Devices tab: the banner shown when the sound switches device, previewed live like the pill's styles.
struct DevicesSettings: View {
    @AppStorage(PrefKey.deviceBanner) private var deviceBanner = PrefDefault.deviceBanner
    @AppStorage(PrefKey.bannerStyle) private var bannerStyle = PrefDefault.bannerStyle
    @AppStorage(PrefKey.bannerOnSpeakers) private var bannerOnSpeakers = PrefDefault.bannerOnSpeakers
    @AppStorage(PrefKey.previewBackdrop) private var backdrop = StageBackdrop.wallpaper
    @AppStorage(PrefKey.glass) private var glass = PrefDefault.glass
    @AppStorage(PrefKey.contrast) private var contrast = PrefDefault.contrast
    @AppStorage(PrefKey.bordered) private var bordered = PrefDefault.bordered
    @AppStorage(PrefKey.size) private var size = PrefDefault.size

    @State private var wallpaper: WallpaperCrop?
    @State private var pillBottom = HUDController.bottomMargin
    @State private var sample = BannerSample.airPods

    var body: some View {
        Form {
            Section {
                Toggle(isOn: $deviceBanner) {
                    Text("Show device banner")
                    Text("When the sound switches device, with the battery of AirPods and headphones that report it.")
                }
            }

            if deviceBanner {
                Section {
                    // At real size, where the HUD puts it, like the Appearance preview. Capped so it fits the stage.
                    Color.clear
                        .frame(height: PreviewStage.height)
                        .frame(maxWidth: .infinity)
                        .overlay(alignment: .bottom) { StageBackground(backdrop: backdrop, wallpaper: wallpaper) }
                        .overlay(alignment: .bottom) {
                            DeviceBannerView(banner: sample.banner, style: style(size: min(size, 1.2)), layout: bannerStyle)
                                .id(bannerStyle)
                                .padding(.bottom, pillBottom)
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .animation(.smooth(duration: 0.3), value: backdrop)
                    HStack {
                        Label(sample.caption, systemImage: sample.isReal ? "checkmark.circle" : "sparkles")
                            .foregroundStyle(.secondary)
                        Spacer()
                        Picker("Background", selection: $backdrop) {
                            ForEach(StageBackdrop.allCases) { item in
                                Image(systemName: item.symbol).help(item.title).tag(item)
                            }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .fixedSize()
                    }
                    HStack {
                        Text("Plays the banner for the current output.").foregroundStyle(.secondary)
                        Spacer()
                        Button("Show on Screen") { SlideController.shared.previewBanner() }
                    }
                }

                Section("Style") {
                    HStack(spacing: 12) {
                        ForEach(BannerStyle.allCases, id: \.self) { layout in
                            Button {
                                withAnimation(.smooth(duration: 0.3)) { bannerStyle = layout }
                            } label: {
                                StyleCard(title: layout.title, isSelected: bannerStyle == layout, backdrop: backdrop,
                                          wallpaper: wallpaper, pillBottom: pillBottom, scale: 0.5, height: 56) { scale in
                                    DeviceBannerView(banner: sample.banner, style: style(size: scale), layout: layout)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)
                }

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
        .task {
            pillBottom = ScreenGeometry.pillBottom
            async let crop = Wallpaper.bottomCentre(crop: CGSize(width: 480, height: PreviewStage.height))
            sample = await BannerSample.current()
            wallpaper = await crop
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

    static let airPods = BannerSample(
        banner: BannerState(
            device: DeviceInfo(name: "AirPods Pro", output: .airPods(.pro), transport: AudioOutput.Transport.bluetooth,
                               bluetoothAddress: "00:00:00:00:00:00"),
            battery: DeviceBattery(left: 80, right: 85, case: 60)),
        isReal: false)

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
