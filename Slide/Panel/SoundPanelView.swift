import AppKit
import SwiftUI

/// The panel's SwiftUI root: fixed width, natural height, and every size change reported so the window can follow.
struct SoundPanelRoot: View {
    let model: SoundPanelModel
    var close: () -> Void
    var sizeChanged: (CGSize) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SoundSection(model: model)
            PanelDivider()
            OutputSection(model: model)
            PanelDivider()
            if model.showsAirPodsSection {
                AirPodsSection(model: model, close: close)
                PanelDivider()
            }
            MicrophoneSection(model: model)
            PanelDivider()
            QuickActionsSection(model: model)
            PanelDivider()
            PanelFooter(close: close)
        }
        .padding(.top, 12)
        .padding(.bottom, 6)
        .panelDim()
        .frame(width: PanelController.width)
        .fixedSize(horizontal: false, vertical: true)
        .onGeometryChange(for: CGSize.self) { $0.size } action: { sizeChanged($0) }
        // Follows the current output's listening mode; restarted when the output changes, cancelled with the panel.
        .task(id: model.current?.objectID) { await model.followListeningMode() }
    }
}

// MARK: - Sound

struct SoundSection: View {
    let model: SoundPanelModel

    var body: some View {
        let status = model.status
        let settable = model.volumeSettable
        let level = status.muted ? 0 : status.exactLevel
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("Sound")
                    .font(.system(size: 13, weight: .bold))
                Spacer(minLength: 8)
                if settable {
                    Text(status.muted ? "Muted" : "\(Int((level * 100).rounded()))%")
                        .font(.system(size: 12, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }
            PanelSlider(level: settable ? level : 0,
                        glyph: PillIcon.symbol(kind: .volume, level: settable ? level : 0, muted: status.muted, output: .speakers),
                        enabled: settable, label: "Volume",
                        valueText: status.muted ? "Muted" : "\(Int((level * 100).rounded())) percent") { model.setVolume($0) }
            if !settable {
                Text("This output's volume is set on the device.")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
            }
            if model.brightnessAvailable {
                let brightness = status.brightness
                PanelSlider(level: brightness,
                            glyph: PillIcon.symbol(kind: .brightness, level: brightness, muted: false, output: .speakers),
                            enabled: true, label: "Brightness",
                            valueText: "\(Int((brightness * 100).rounded())) percent") { model.setBrightness($0) }
            }
        }
        .padding(.horizontal, PanelMetrics.inset)
    }
}

/// Control Center's slider: a thick track, a white fill ending in a white knob, a glyph at the start.
/// Click or drag anywhere on it; the level follows the pointer at once.
struct PanelSlider: View {
    var level: Double
    /// The SF Symbol at the start of the track.
    var glyph: String
    var enabled: Bool
    var label: String
    var valueText: String
    var onChange: (Double) -> Void

    private static let height: CGFloat = 24

    var body: some View {
        GeometryReader { geometry in
            let knob = Self.height
            let travel = max(geometry.size.width - knob, 1)
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.primary.opacity(0.14))
                Capsule()
                    .fill(PanelPalette.sliderFill)
                    .frame(width: knob + travel * level)
                Circle()
                    .fill(PanelPalette.sliderFill)
                    .shadow(color: .black.opacity(0.28), radius: 2, y: 0.5)
                    .frame(width: knob, height: knob)
                    .offset(x: travel * level)
                Image(systemName: glyph)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(PanelPalette.sliderGlyph)
                    .frame(width: knob, height: knob)
            }
            .contentShape(Capsule())
            .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                onChange(Level.clamp((drag.location.x - knob / 2) / travel))
            })
        }
        .frame(height: Self.height)
        .opacity(enabled ? 1 : 0.45)
        .allowsHitTesting(enabled)
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue(valueText)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: onChange(Level.step(level, .up, fine: false))
            case .decrement: onChange(Level.step(level, .down, fine: false))
            @unknown default: break
            }
        }
    }
}

// MARK: - Output

struct OutputSection: View {
    let model: SoundPanelModel

    var body: some View {
        let devices = model.devices
        VStack(alignment: .leading, spacing: 0) {
            SectionTitle("Output")
            if devices.outputs.isEmpty {
                Text("No output devices")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, PanelMetrics.inset)
            }
            ForEach(devices.outputs) { device in
                OutputRow(device: device, selected: device.uid == devices.defaultUID,
                          battery: device.bluetoothAddress.flatMap { model.batteries[$0] },
                          badge: model.badge(for: device)) {
                    model.select(device)
                }
                if device.uid == devices.defaultUID { CallQualityRow(model: model, device: device) }
            }
        }
        // Re-read when a Bluetooth output comes or goes; cancelled with the panel's views.
        .task(id: devices.outputs.compactMap(\.bluetoothAddress)) { await model.loadBatteries() }
    }
}

/// A device row: round icon, name, an optional line under it, and a checkmark on the selected one.
struct DeviceRow<Caption: View>: View {
    var symbol: String
    var name: String
    var selected: Bool
    var select: () -> Void
    @ViewBuilder var caption: Caption

    var body: some View {
        MenuRow(action: select) {
            HStack(spacing: 10) {
                Image(systemName: symbol)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(selected ? Color.white : Color.primary)
                    .frame(width: 26, height: 26)
                    .background(selected ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(PanelPalette.hover), in: Circle())
                VStack(alignment: .leading, spacing: 1) {
                    Text(name)
                        .font(.system(size: 13))
                        .lineLimit(1)
                    caption
                }
                Spacer(minLength: 4)
                Image(systemName: "checkmark")
                    .font(.system(size: 12, weight: .semibold))
                    .opacity(selected ? 1 : 0)
            }
            .padding(.vertical, 1)
        }
        .animation(.snappy(duration: 0.2), value: selected)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct OutputRow: View {
    var device: OutputDevice
    var selected: Bool
    var battery: DeviceBattery?
    var badge: QualityBadge?
    var select: () -> Void

    var body: some View {
        DeviceRow(symbol: device.symbol, name: device.name, selected: selected, select: select) {
            OutputCaption(device: device, battery: battery, badge: badge)
        }
    }
}

/// The small line under a device: its batteries (AirPods: buds and case), then its sound quality.
struct OutputCaption: View {
    var device: OutputDevice
    var battery: DeviceBattery?
    var badge: QualityBadge?

    var body: some View {
        HStack(spacing: 8) {
            if let buds = battery?.buds {
                BatteryLabel(symbol: device.symbol, percent: buds)
            }
            if let level = battery?.case, let caseSymbol = device.info.caseSymbol {
                BatteryLabel(symbol: caseSymbol, percent: level)
            }
            if let badge {
                Text(badge.text)
                    .foregroundStyle(badge.kind == .callQuality ? AnyShapeStyle(PanelPalette.orange) : AnyShapeStyle(.secondary))
            }
        }
        .font(.system(size: 11))
        .foregroundStyle(.secondary)
        .lineLimit(1)
    }
}

struct BatteryLabel: View {
    var symbol: String
    var percent: Int

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: symbol)
                .font(.system(size: 9, weight: .medium))
            Text("\(percent)%")
                .monospacedDigit()
        }
        .foregroundStyle(percent <= LowBatteryTracker.thresholds.first ?? 20 ? AnyShapeStyle(PanelPalette.red) : AnyShapeStyle(.secondary))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Battery \(percent) percent")
    }
}

// MARK: - AirPods

/// The listening mode, High Stereo and the instant microphone, each while the output offers it.
struct AirPodsSection: View {
    let model: SoundPanelModel
    var close: () -> Void

    var body: some View {
        let prefs = model.prefs
        VStack(alignment: .leading, spacing: 0) {
            SectionTitle("AirPods")
            if model.listeningMode.available {
                ListeningModeRow(control: model.listeningMode) { model.setListeningMode($0) }
            }
            if model.highStereo.outputSupportsHighStereo {
                PanelSwitchRow(title: "High-quality mic mode", caption: model.highStereo.status.panelCaption,
                               isOn: Binding(get: { prefs.highStereo }, set: { model.setHighStereo($0) }))
                PauseBrieflyRow(model: model)
                PanelSwitchRow(title: "Instant mic",
                               caption: "Keeps the AirPods mic ready, so calls start at once. Shows the mic indicator.",
                               isOn: Binding(get: { prefs.instantMic }, set: { model.setInstantMic($0) }),
                               enabled: prefs.highStereo)
            }
            MenuRow(action: {
                close()
                PanelLinks.openBluetoothSettings()
            }) {
                Text("AirPods Settings…").font(.system(size: 13))
            }
        }
    }
}

/// The listening modes the AirPods offer. The selected one is what the AirPods report (or the one just asked for,
/// until they confirm it).
struct ListeningModeRow: View {
    let control: ListeningModeControl
    var select: (ListeningMode) -> Void

    var body: some View {
        if let shown = control.shown {
            VStack(alignment: .leading, spacing: 6) {
                Text("Listening Mode")
                    .font(.system(size: 13))
                CapsuleSwitch(options: control.offered,
                              selection: Binding(get: { shown }, set: { select($0) }),
                              title: \.title, label: "Listening Mode")
            }
            .padding(.horizontal, PanelMetrics.inset)
            .padding(.vertical, 5)
        }
    }
}

// MARK: - Microphone

struct MicrophoneSection: View {
    let model: SoundPanelModel

    var body: some View {
        let devices = model.devices
        let mic = model.status.mic
        let canMute = mic.map { $0.strategy != .unsupported } ?? false
        VStack(alignment: .leading, spacing: 0) {
            SectionTitle(title: "Microphone") {
                PanelPillButton(title: mic?.muted == true ? "Unmute" : "Mute", active: mic?.muted == true, enabled: canMute) {
                    model.toggleMicMute()
                }
            }
            if let mic, mic.strategy == .unsupported {
                Text("This microphone can't be muted")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
                    .padding(.horizontal, PanelMetrics.inset)
                    .padding(.bottom, 4)
            }
            if devices.inputs.isEmpty {
                Text("No input devices")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, PanelMetrics.inset)
            }
            ForEach(devices.inputs) { input in
                let selected = input.uid == devices.defaultInputUID
                DeviceRow(symbol: input.symbol, name: input.name, selected: selected, select: { model.select(input) }) {
                    EmptyView()
                }
                // The meter's task lives and dies with this bar: it opens the device when the bar appears and closes
                // it when the bar goes (another input, the panel closing).
                if selected, model.meterInput?.uid == input.uid {
                    MeterBar(level: model.meterLevel)
                        .task(id: input.objectID) { await model.runMeter(on: input) }
                }
            }
        }
    }
}

/// A thin level bar, lined up with the row's text.
struct MeterBar: View {
    var level: Double

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(PanelPalette.track)
                Capsule()
                    .fill(PanelPalette.green)
                    .frame(width: max(3, geometry.size.width * level))
                    .opacity(level > 0 ? 1 : 0)
            }
        }
        .frame(height: 3)
        .padding(.leading, PanelMetrics.inset + 36)
        .padding(.trailing, PanelMetrics.inset)
        .padding(.top, 1)
        .padding(.bottom, 5)
        .accessibilityHidden(true)
    }
}

// MARK: - Quick actions

/// Two kinds of control, kept apart: capsule buttons for the live actions (mute the output, pause Slide), and switch
/// rows for what Slide shows. A lit "Charging" button would read as "the Mac is charging".
struct QuickActionsSection: View {
    let model: SoundPanelModel

    var body: some View {
        let prefs = model.prefs
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: PanelMetrics.grid) {
                PanelActionButton(title: model.status.muted ? "Muted" : "Mute", symbol: "speaker.slash.fill",
                                  active: model.status.muted, tint: PanelPalette.red, enabled: model.volumeSettable,
                                  label: "Mute") { model.toggleOutputMute() }
                PanelActionButton(title: prefs.paused ? "Paused" : "Pause Slide", symbol: "pause.fill",
                                  active: prefs.paused, tint: PanelPalette.orange, label: "Pause Slide") {
                    model.setPaused(!prefs.paused)
                }
            }
            .padding(.horizontal, PanelMetrics.inset)
            .padding(.bottom, 6)
            PanelSwitchRow(title: "Show Caps Lock pill",
                           isOn: Binding(get: { prefs.capsLockPill }, set: { model.setCapsLockPill($0) }))
            if model.hasBattery {
                PanelSwitchRow(title: "Show charging banner",
                               isOn: Binding(get: { prefs.powerBanner }, set: { model.setPowerBanner($0) }))
            }
        }
    }
}

// MARK: - Footer

struct PanelFooter: View {
    var close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            MenuRow(action: {
                close()
                PanelLinks.openSoundSettings()
            }) {
                Text("Sound Settings…").font(.system(size: 13))
            }
            MenuRow(action: {
                close()
                SettingsWindowController.shared.show()
            }) {
                Text("Slide Settings…").font(.system(size: 13))
            }
            MenuRow(action: { NSApp.terminate(nil) }) {
                Text("Quit Slide").font(.system(size: 13))
            }
        }
    }
}

@MainActor
enum PanelLinks {
    /// System Settings' Sound pane, or System Settings itself if the pane's link doesn't open.
    static func openSoundSettings() {
        open(pane: "x-apple.systempreferences:com.apple.Sound-Settings.extension")
    }

    /// System Settings' Bluetooth pane (where AirPods' own options are), or System Settings itself.
    static func openBluetoothSettings() {
        open(pane: "x-apple.systempreferences:com.apple.BluetoothSettings")
    }

    /// Privacy & Security › Microphone, where Slide's access is turned back on after a refusal.
    static func openMicrophonePrivacy() {
        open(pane: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")
    }

    /// System Settings' Menu Bar pane (Menu Bar Controls), or System Settings itself.
    static func openMenuBarSettings() {
        open(pane: "x-apple.systempreferences:com.apple.ControlCenter-Settings.extension")
    }

    private static func open(pane link: String) {
        if let url = URL(string: link), NSWorkspace.shared.open(url) {
            return
        }
        NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: "/System/Applications/System Settings.app"),
                                           configuration: NSWorkspace.OpenConfiguration())
    }
}
