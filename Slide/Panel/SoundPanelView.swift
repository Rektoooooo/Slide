import AppKit
import SwiftUI

/// The panel's SwiftUI root: fixed width, natural height, and every size change reported so the window can follow.
struct SoundPanelRoot: View {
    let model: SoundPanelModel
    var close: () -> Void
    var sizeChanged: (CGSize) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VolumeSection(model: model)
            PanelDivider()
            OutputSection(model: model)
            PanelDivider()
            PanelFooter(close: close)
        }
        .padding(.top, 12)
        .padding(.bottom, 6)
        .panelDim()
        .frame(width: PanelController.width)
        .fixedSize(horizontal: false, vertical: true)
        .onGeometryChange(for: CGSize.self) { $0.size } action: { sizeChanged($0) }
    }
}

// MARK: - Sound

struct VolumeSection: View {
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
            VolumeSlider(level: settable ? level : 0, muted: status.muted, enabled: settable) { model.setVolume($0) }
            if !settable {
                Text("This output's volume is set on the device.")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.horizontal, PanelMetrics.inset)
    }
}

/// Control Center's volume slider: a thick track, a white fill ending in a white knob, the speaker glyph at the start.
/// Click or drag anywhere on it; the level follows the pointer at once.
struct VolumeSlider: View {
    var level: Double
    var muted: Bool
    var enabled: Bool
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
                Image(systemName: PillIcon.symbol(kind: .volume, level: level, muted: muted, output: .speakers))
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
        .accessibilityLabel("Volume")
        .accessibilityValue(muted ? "Muted" : "\(Int((level * 100).rounded())) percent")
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
                          battery: device.bluetoothAddress.flatMap { model.batteries[$0] }) {
                    model.select(device)
                }
            }
        }
        // Re-read when a Bluetooth output comes or goes; cancelled with the panel's views.
        .task(id: devices.outputs.compactMap(\.bluetoothAddress)) { await model.loadBatteries() }
    }
}

struct OutputRow: View {
    var device: OutputDevice
    var selected: Bool
    var battery: DeviceBattery?
    var select: () -> Void

    var body: some View {
        MenuRow(action: select) {
            HStack(spacing: 10) {
                Image(systemName: device.symbol)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(selected ? Color.white : Color.primary)
                    .frame(width: 26, height: 26)
                    .background(selected ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(PanelPalette.hover), in: Circle())
                VStack(alignment: .leading, spacing: 1) {
                    Text(device.name)
                        .font(.system(size: 13))
                        .lineLimit(1)
                    OutputCaption(device: device, battery: battery)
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

/// The small line under a device: its batteries (AirPods: buds and case), then its sample rate.
struct OutputCaption: View {
    var device: OutputDevice
    var battery: DeviceBattery?

    var body: some View {
        HStack(spacing: 8) {
            if let buds = battery?.buds {
                BatteryLabel(symbol: device.symbol, percent: buds)
            }
            if let level = battery?.case, let caseSymbol = device.info.caseSymbol {
                BatteryLabel(symbol: caseSymbol, percent: level)
            }
            if let rate = device.sampleRateText {
                Text(rate)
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
        if let url = URL(string: "x-apple.systempreferences:com.apple.Sound-Settings.extension"), NSWorkspace.shared.open(url) {
            return
        }
        NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: "/System/Applications/System Settings.app"),
                                           configuration: NSWorkspace.OpenConfiguration())
    }
}
