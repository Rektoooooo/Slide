import SwiftUI

/// The AirPods tab: High-quality mic mode (High Stereo), Instant mic and when they switch off. `HighStereo` follows
/// these preferences by itself, so the tab only writes them.
struct AirPodsSettings: View {
    @AppStorage(PrefKey.highStereo) private var highStereo = PrefDefault.highStereo
    @AppStorage(PrefKey.instantMic) private var instantMic = PrefDefault.instantMic
    @AppStorage(PrefKey.idleReleaseMinutes) private var idleMinutes = PrefDefault.idleReleaseMinutes
    @AppStorage(PrefKey.releaseOnLockAndSleep) private var releaseOnLockAndSleep = PrefDefault.releaseOnLockAndSleep

    /// What the Instant mic switch shows. It follows the preference, and snaps back after a refused request.
    @State private var instantMicShown = PrefDefault.instantMic
    /// Turning it on was tried and Microphone access is off.
    @State private var instantMicRefused = false

    private let engine = SlideController.shared.highStereo

    private var showsAccessRow: Bool {
        InstantMic.permissionRefused && (instantMic || instantMicRefused)
    }

    var body: some View {
        Form {
            Section {
                Toggle(isOn: $highStereo) {
                    Text("High-quality mic mode")
                    Text("Keeps AirPods at 48 kHz stereo while an app uses their mic, instead of dropping to 24 kHz call quality. Slide switches it on while nothing is playing.")
                }
                Toggle(isOn: Binding(get: { instantMicShown }, set: setInstantMic)) {
                    Text("Instant mic")
                    Text("Keeps the AirPods mic open so calls and dictation start at once. macOS shows the mic indicator while it's on.")
                }
                .disabled(!highStereo)

                if showsAccessRow {
                    LabeledContent("Microphone access is off") {
                        Button("Open Privacy Settings") { PanelLinks.openMicrophonePrivacy() }
                    }
                }

                Text(engine.outputSupportsHighStereo ? engine.status.panelCaption : "Connect AirPods to use these.")
                    .foregroundStyle(.secondary)
            }

            Section("Battery") {
                Picker(selection: $idleMinutes) {
                    ForEach(IdleReleaseOption.options(including: idleMinutes), id: \.self) { minutes in
                        Text(IdleReleaseOption.title(minutes)).tag(minutes)
                    }
                } label: {
                    Text("Switch off after")
                    Text("Saves AirPods battery while you're away from the Mac. It switches back on when you return.")
                }
                Toggle("Switch off when the screen locks or the Mac sleeps", isOn: $releaseOnLockAndSleep)
            }
            .disabled(!highStereo)

            Section {
                Button("AirPods Settings…") { PanelLinks.openBluetoothSettings() }
                VStack(alignment: .leading, spacing: 4) {
                    Button("Hide Apple's Sound icon…") { PanelLinks.openMenuBarSettings() }
                    Text("Slide's menu bar icon now has a full Sound panel. You can untick Sound under System Settings › Menu Bar › Menu Bar Controls.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .scrollDisabled(true)
        .fixedSize(horizontal: false, vertical: true)
        .frame(width: 500)
        .onAppear { instantMicShown = instantMic }
        .onChange(of: instantMic) { _, value in instantMicShown = value }
    }

    private func setInstantMic(_ on: Bool) {
        instantMicShown = on
        Task {
            let result = await SlideController.shared.setInstantMic(on)
            instantMicShown = result
            instantMicRefused = on && !result && InstantMic.permissionRefused
        }
    }
}
