import SwiftUI

/// The Devices tab: the banner shown when the sound switches device.
struct DevicesSettings: View {
    @AppStorage(PrefKey.deviceBanner) private var deviceBanner = PrefDefault.deviceBanner
    @AppStorage(PrefKey.bannerStyle) private var bannerStyle = PrefDefault.bannerStyle
    @AppStorage(PrefKey.bannerOnSpeakers) private var bannerOnSpeakers = PrefDefault.bannerOnSpeakers

    var body: some View {
        Form {
            Section {
                Toggle(isOn: $deviceBanner) {
                    Text("Show device banner")
                    Text("When the sound switches device, with the battery of AirPods and headphones that report it.")
                }
            }

            if deviceBanner {
                Section("Banner") {
                    Picker("Style", selection: $bannerStyle) {
                        Text("Rings").tag(BannerStyle.rings)
                        Text("Compact").tag(BannerStyle.compact)
                    }
                    .pickerStyle(.segmented)
                    Toggle(isOn: $bannerOnSpeakers) {
                        Text("Also when switching to speakers")
                        Text("Off: only AirPods and headphones show it.")
                    }
                    LabeledContent("Try it with the current output") {
                        Button("Show Banner") { SlideController.shared.previewBanner() }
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
    }
}
