import SwiftUI

/// The Indicators tab: the microphone mute shortcut and the Caps Lock pill, previewed live like the other pills.
struct IndicatorsSettings: View {
    @AppStorage(PrefKey.capsLockPill) private var capsLockPill = PrefDefault.capsLockPill
    @AppStorage(PrefKey.micShortcutEnabled) private var micShortcutEnabled = PrefDefault.micShortcutEnabled
    @AppStorage(PrefKey.micShortcut) private var micShortcut = PrefDefault.micShortcut
    @AppStorage(PrefKey.micInMenuBar) private var micInMenuBar = PrefDefault.micInMenuBar
    @AppStorage(PrefKey.previewBackdrop) private var backdrop = StageBackdrop.wallpaper
    @AppStorage(PrefKey.position) private var position = PrefDefault.position
    @AppStorage(PrefKey.showValue) private var showValue = PrefDefault.showValue
    @AppStorage(PrefKey.bannerStyle) private var bannerStyle = PrefDefault.bannerStyle
    @AppStorage(PrefKey.glass) private var glass = PrefDefault.glass
    @AppStorage(PrefKey.contrast) private var contrast = PrefDefault.contrast
    @AppStorage(PrefKey.bordered) private var bordered = PrefDefault.bordered
    @AppStorage(PrefKey.size) private var size = PrefDefault.size

    @State private var previewKind = StatusKind.microphone
    @State private var previewActive = true
    @State private var wallpaper: WallpaperCrop?
    @State private var pillBottom = HUDController.bottomMargin
    @State private var island: IslandGeometry?

    private let status = SlideController.shared.status

    private var islandMode: IslandGeometry? { position == .island ? island : nil }
    private var previewState: StatusState { StatusState(kind: previewKind, isActive: previewActive) }

    var body: some View {
        Form {
            Section {
                stage
                HStack {
                    Picker("Indicator", selection: $previewKind) {
                        Image(systemName: "mic.fill").help("Microphone").tag(StatusKind.microphone)
                        Image(systemName: "capslock.fill").help("Caps Lock").tag(StatusKind.capsLock)
                    }
                    .fixedSize()
                    Picker("State", selection: $previewActive) {
                        Text(previewKind == .microphone ? "Muted" : "On").tag(true)
                        Text(previewKind == .microphone ? "On" : "Off").tag(false)
                    }
                    .fixedSize()
                    Spacer()
                    Picker("Background", selection: $backdrop) {
                        ForEach(StageBackdrop.allCases) { item in
                            Image(systemName: item.symbol).help(item.title).tag(item)
                        }
                    }
                    .fixedSize()
                    Button("Show on Screen") { SlideController.shared.previewStatus(previewState) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }

            Section("Microphone") {
                Toggle(isOn: $micShortcutEnabled) {
                    Text("Mute shortcut")
                    Text("Mutes and unmutes the current microphone from any app.")
                }
                if micShortcutEnabled {
                    Picker("Shortcut", selection: $micShortcut) {
                        ForEach(MicShortcut.allCases, id: \.self) { shortcut in
                            Text(shortcut.title).tag(shortcut)
                        }
                    }
                    .pickerStyle(.segmented)
                }
                Toggle(isOn: $micInMenuBar) {
                    Text("Show in the menu bar while muted")
                    Text("A crossed-out mic next to the speaker, so you can see you're muted on calls.")
                }
                if let mic = status.mic {
                    LabeledContent {
                        Button(mic.muted ? "Unmute" : "Mute") { SlideController.shared.toggleMic() }
                            .disabled(mic.strategy == .unsupported)
                    } label: {
                        Text(mic.name)
                        Text(mic.strategy == .unsupported ? "Can't be muted from Slide." : (mic.muted ? "Muted" : "On"))
                    }
                }
            }

            Section("Caps Lock") {
                Toggle(isOn: $capsLockPill) {
                    Text("Caps Lock pill")
                    Text("Shows when Caps Lock turns on or off. macOS also marks it at the text cursor.")
                }
            }
        }
        .formStyle(.grouped)
        // The tab takes its natural height; the window sizes to it instead of scrolling.
        .scrollDisabled(true)
        .fixedSize(horizontal: false, vertical: true)
        .frame(width: 500)
        .animation(.smooth(duration: 0.25), value: micShortcutEnabled)
        .animation(.smooth(duration: 0.3), value: previewState)
        .task(id: position) {
            pillBottom = ScreenGeometry.pillBottom
            island = NSScreen.main.flatMap(IslandGeometry.from(screen:))
            let crop = CGSize(width: 480, height: PreviewStage.height)
            wallpaper = islandMode != nil ? await Wallpaper.topCentre(crop: crop) : await Wallpaper.bottomCentre(crop: crop)
        }
    }

    /// At real size where the HUD puts it: above the Dock, or in the island.
    @ViewBuilder
    private var stage: some View {
        if let islandMode {
            IslandStage(backdrop: backdrop, wallpaper: wallpaper, geometry: islandMode, content: .status(previewState),
                        showValue: showValue, bannerLayout: bannerStyle)
        } else {
            Color.clear
                .frame(height: PreviewStage.height)
                .frame(maxWidth: .infinity)
                .overlay(alignment: .bottom) { StageBackground(backdrop: backdrop, wallpaper: wallpaper) }
                .overlay(alignment: .bottom) {
                    StatusPillView(state: previewState,
                                   style: PillStyle(bordered: bordered, contrast: contrast, size: min(size, 1.2), glass: glass))
                        .padding(.bottom, pillBottom)
                }
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .animation(.smooth(duration: 0.3), value: backdrop)
        }
    }
}
