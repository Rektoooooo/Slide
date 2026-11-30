import SwiftUI

/// What the island shows when open.
enum IslandContent: Equatable {
    /// Volume or brightness: icon on the left of the camera, level bar and number on the right.
    case level(PillState)
    /// The device banner or the low battery alert, below the camera.
    case banner(BannerState)
    /// Caps Lock or the microphone: icon on the left of the camera, state on the right.
    case status(StatusState)
    /// Plugged in or unplugged, below the camera like the device banner.
    case power(PowerState)
}

enum IslandMetrics {
    static let levelWidth: CGFloat = 300
    static let bannerSize = CGSize(width: 360, height: 90)
    static let bannerRadius: CGFloat = 30
    /// The largest the island gets; the HUD panel is sized for it.
    static let maxSize = bannerSize
}

/// The Dynamic Island: black like the camera cutout, so it looks as if the cutout itself opens. Closed it is exactly
/// the cutout's size; open it widens for the level or grows down for the banner.
struct IslandView: View {
    var content: IslandContent
    var isOpen: Bool
    var cutout: CGSize
    var showValue: Bool
    var bannerLayout: BannerStyle
    var stretch: CGFloat = 1

    private var isBanner: Bool {
        switch content {
        case .banner, .power: true
        case .level, .status: false
        }
    }

    private var size: CGSize {
        guard isOpen else { return cutout }
        return isBanner ? IslandMetrics.bannerSize : CGSize(width: IslandMetrics.levelWidth, height: cutout.height)
    }

    var body: some View {
        let size = size
        let shape = RoundedRectangle(cornerRadius: isBanner && isOpen ? IslandMetrics.bannerRadius : cutout.height / 2,
                                     style: .continuous)
        ZStack(alignment: .top) {
            shape.fill(.black)
            if isOpen {
                Group {
                    switch content {
                    case let .level(pill):
                        IslandLevel(pill: pill, cutout: cutout, showValue: showValue)
                    case let .banner(banner):
                        IslandBanner(banner: banner, layout: bannerLayout, cutout: cutout)
                    case let .status(status):
                        IslandStatus(state: status, cutout: cutout)
                    case let .power(power):
                        IslandPowerBanner(power: power, layout: bannerLayout, cutout: cutout)
                    }
                }
                .transition(.opacity)
            }
        }
        .frame(width: size.width, height: size.height)
        .clipShape(shape)
        // Pressing past an end stretches the island sideways, then it springs back.
        .scaleEffect(x: stretch, y: 1)
        .accessibilityElement(children: .combine)
    }
}

/// Icon in the left wing, level bar and number in the right one; the camera sits between them.
private struct IslandLevel: View {
    var pill: PillState
    var cutout: CGSize
    var showValue: Bool

    var body: some View {
        let symbol = PillIcon.symbol(kind: pill.kind, level: pill.displayLevel, muted: pill.muted, output: pill.output)
        HStack(spacing: 0) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
                .contentTransition(.symbolEffect(.replace))
                .symbolEffect(.bounce.byLayer, options: .speed(1.4), value: pill.bounce)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 16)
            Color.clear.frame(width: cutout.width + 10)
            HStack(spacing: 8) {
                IslandBar(level: pill.displayLevel, width: showValue ? 62 : 88)
                if showValue {
                    Text("\(Int((pill.displayLevel * 100).rounded()))")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .frame(width: 28, alignment: .trailing)
                }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.trailing, 16)
        }
        .frame(height: cutout.height)
    }
}

/// Caps Lock or the microphone: the icon in the left wing, the state in the right one.
private struct IslandStatus: View {
    var state: StatusState
    var cutout: CGSize

    var body: some View {
        let color = state.isWarning ? Color.red : Color.white
        HStack(spacing: 0) {
            Image(systemName: state.symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(color)
                .contentTransition(.symbolEffect(.replace))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 16)
            Color.clear.frame(width: cutout.width + 10)
            Text(state.shortState)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(color)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.trailing, 16)
        }
        .frame(height: cutout.height)
    }
}

/// A slim white level bar on a dim track.
private struct IslandBar: View {
    var level: Double
    var width: CGFloat

    var body: some View {
        ZStack(alignment: .leading) {
            Capsule().fill(.white.opacity(0.22))
            Capsule().fill(.white).frame(width: max(6, width * level))
                .opacity(level > 0 ? 1 : 0)
        }
        .frame(width: width, height: 6)
    }
}

/// The island's banner shape, shared by the device and power banners: below the camera, an icon that bounces in, a
/// title over a detail line, and an optional trailing view (the battery rings).
private struct IslandBannerLayout<Detail: View, Trailing: View>: View {
    var symbol: String
    var symbolColor: Color = .white
    var title: String
    var cutout: CGSize
    @ViewBuilder var detail: Detail
    @ViewBuilder var trailing: Trailing

    @State private var bounce = 0

    var body: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: cutout.height)
            HStack(spacing: 12) {
                Image(systemName: symbol)
                    .font(.system(size: 26, weight: .medium))
                    .foregroundStyle(symbolColor)
                    .contentTransition(.symbolEffect(.replace))
                    .symbolEffect(.bounce.up, value: bounce)
                    .frame(width: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    detail
                }
                Spacer(minLength: 6)
                trailing
            }
            .padding(.horizontal, 18)
            .frame(maxHeight: .infinity)
        }
        .task {
            try? await Task.sleep(for: .milliseconds(220))
            bounce += 1
        }
    }
}

/// The device banner below the camera: device icon, name, and the battery as rings or a compact line.
private struct IslandBanner: View {
    var banner: BannerState
    var layout: BannerStyle
    var cutout: CGSize

    var body: some View {
        let device = banner.device
        IslandBannerLayout(symbol: device.symbol, title: device.name, cutout: cutout) {
            switch layout {
            case .rings:
                Text(banner.subtitle)
                    .font(.system(size: 11, weight: banner.isLowBattery ? .semibold : .medium, design: .rounded))
                    .foregroundStyle(banner.isLowBattery ? Color.red : Color.white.opacity(0.6))
            case .compact:
                CompactBattery(battery: banner.battery, fallback: banner.subtitle, lowBattery: banner.isLowBattery, scale: 1)
            }
        } trailing: {
            if layout == .rings, let battery = banner.battery {
                HStack(spacing: 8) {
                    if let buds = battery.buds { BatteryRing(level: buds, symbol: device.symbol, scale: 0.9) }
                    if let caseLevel = battery.case, let caseSymbol = device.caseSymbol {
                        BatteryRing(level: caseLevel, symbol: caseSymbol, scale: 0.9)
                    }
                }
                .transition(.scale(scale: 0.6).combined(with: .opacity))
            }
        }
        .animation(.spring(duration: 0.5, bounce: 0.2), value: banner.battery)
    }
}

/// The power banner below the camera: charging or on battery, the time, and the level.
private struct IslandPowerBanner: View {
    var power: PowerState
    var layout: BannerStyle
    var cutout: CGSize

    var body: some View {
        IslandBannerLayout(symbol: power.symbol, symbolColor: power.symbolColor, title: power.title, cutout: cutout) {
            switch layout {
            case .rings:
                Text(power.subtitle)
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(Color.white.opacity(0.6))
                    .contentTransition(.opacity)
            case .compact:
                CompactPower(power: power, scale: 1)
            }
        } trailing: {
            if layout == .rings {
                BatteryRing(level: power.level, symbol: "laptopcomputer", scale: 0.9, color: power.ringColor)
            }
        }
        .animation(.smooth(duration: 0.3), value: power)
    }
}

extension BannerState {
    /// "Connected", "Sound output", or "Low battery" for the alert.
    var subtitle: String {
        if isLowBattery { return "Low battery" }
        return device.bluetoothAddress != nil ? "Connected" : "Sound output"
    }
}
