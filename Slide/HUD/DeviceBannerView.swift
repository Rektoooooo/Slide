import SwiftUI

/// Banner geometry at Size 1.0, in points.
enum BannerMetrics {
    static let height: CGFloat = 54
    /// The widest a banner gets (long device names are truncated); the HUD panel is sized for it.
    static let maxWidth: CGFloat = 360
    static let nameWidth: CGFloat = 190
}

/// Shown when the sound moves to another device: its icon and name, and its battery where the device reports it.
/// Same glass, Contrast and border as the pill.
struct DeviceBannerView: View {
    var banner: BannerState
    var style: PillStyle
    var layout: BannerStyle

    @State private var bounce = 0

    private var device: DeviceInfo { banner.device }
    private var scale: CGFloat { style.size }
    private var subtitle: String { banner.subtitle }
    private var subtitleColor: Color { banner.isLowBattery ? .red : .white.opacity(0.6) }

    var body: some View {
        let shape = Capsule(style: .continuous)
        HStack(spacing: 12 * scale) {
            Image(systemName: device.symbol)
                .font(.system(size: 24 * scale, weight: .medium))
                .symbolEffect(.bounce.up, value: bounce)
                .frame(width: 34 * scale)
            VStack(alignment: .leading, spacing: 2 * scale) {
                Text(device.name)
                    .font(.system(size: 14 * scale, weight: .semibold, design: .rounded))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: BannerMetrics.nameWidth * scale, alignment: .leading)
                switch layout {
                case .rings:
                    Text(subtitle)
                        .font(.system(size: 11 * scale, weight: banner.isLowBattery ? .semibold : .medium, design: .rounded))
                        .foregroundStyle(subtitleColor)
                case .compact:
                    CompactBattery(battery: banner.battery, fallback: subtitle, lowBattery: banner.isLowBattery, scale: scale)
                }
            }
            if layout == .rings, let battery = banner.battery {
                Spacer(minLength: 4 * scale)
                HStack(spacing: 8 * scale) {
                    if let buds = battery.buds {
                        BatteryRing(level: buds, symbol: device.symbol, scale: scale)
                    }
                    if let caseLevel = battery.case, let caseSymbol = device.caseSymbol {
                        BatteryRing(level: caseLevel, symbol: caseSymbol, scale: scale)
                    }
                }
                .transition(.scale(scale: 0.6).combined(with: .opacity))
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 16 * scale)
        .frame(height: BannerMetrics.height * scale)
        .fixedSize()
        .background(Color.black.opacity(style.overlayOpacity))
        .clipShape(shape)
        .overlay {
            // Inside the glass's content: a GlassEffectContainer hides overlays outside it.
            if style.bordered { shape.strokeBorder(.white.opacity(0.3), lineWidth: 1) }
        }
        .modifier(PillGlass(enabled: true, style: style.glass, interactive: false))
        .animation(.spring(duration: 0.5, bounce: 0.2), value: banner.battery)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityText)
        .task {
            // After the glass has materialized.
            try? await Task.sleep(for: .milliseconds(180))
            bounce += 1
        }
    }

    private var accessibilityText: String {
        var parts = [device.name, subtitle]
        if let buds = banner.battery?.buds { parts.append("battery \(buds) percent") }
        if let caseLevel = banner.battery?.case { parts.append("case \(caseLevel) percent") }
        return parts.joined(separator: ", ")
    }
}

/// A ring that fills to the battery level when it appears, with the device's or the case's glyph inside.
struct BatteryRing: View {
    var level: Int
    var symbol: String
    var scale: CGFloat

    @State private var shown = 0.0

    var body: some View {
        let width = 3.5 * scale
        VStack(spacing: 2 * scale) {
            ZStack {
                Circle().stroke(.white.opacity(0.18), lineWidth: width)
                Circle()
                    .trim(from: 0, to: shown)
                    .stroke(BatteryColor.of(level), style: StrokeStyle(lineWidth: width, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Image(systemName: symbol)
                    .font(.system(size: 10 * scale, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.85))
            }
            .frame(width: 30 * scale, height: 30 * scale)
            Text("\(level)%")
                .font(.system(size: 9 * scale, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.white.opacity(0.75))
        }
        .onAppear { fill() }
        .onChange(of: level) { fill() }
    }

    private func fill() {
        withAnimation(.smooth(duration: 0.8).delay(0.1)) { shown = Double(level) / 100 }
    }
}

/// The compact layout's second line: a battery icon and the level, then the case.
struct CompactBattery: View {
    var battery: DeviceBattery?
    var fallback: String
    var lowBattery = false
    var scale: CGFloat

    var body: some View {
        HStack(spacing: 10 * scale) {
            if let buds = battery?.buds {
                Label(lowBattery ? "Low battery \(buds)%" : "\(buds)%", systemImage: BatteryColor.symbol(buds))
                    .foregroundStyle(BatteryColor.of(buds))
                    .transition(.opacity)
            }
            if let caseLevel = battery?.case {
                Label("Case \(caseLevel)%", systemImage: BatteryColor.symbol(caseLevel))
                    .foregroundStyle(.white.opacity(0.7))
                    .transition(.opacity)
            }
            if battery?.isEmpty ?? true {
                Text(fallback).foregroundStyle(.white.opacity(0.6))
            }
        }
        .font(.system(size: 11 * scale, weight: .semibold, design: .rounded))
        .monospacedDigit()
        .labelStyle(.titleAndIcon)
    }
}

enum BatteryColor {
    /// Green; orange at 20 % and below; red at 10 % and below.
    static func of(_ level: Int) -> Color {
        switch level {
        case ...10: .red
        case ...20: .orange
        default: .green
        }
    }

    static func symbol(_ level: Int) -> String {
        switch level {
        case ..<13: "battery.0percent"
        case ..<38: "battery.25percent"
        case ..<63: "battery.50percent"
        case ..<88: "battery.75percent"
        default: "battery.100percent"
        }
    }
}
