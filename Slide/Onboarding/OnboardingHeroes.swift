import AppKit
import SwiftUI

/// The real HUD playing a short loop over the wallpaper: the glass pill at the bottom, or the island at the top.
/// The loop is a `.task`, so it stops with the window.
struct HUDDemo: View {
    var frames: [IslandContent]
    var interval: Double
    /// The camera cutout, in island mode.
    var island: IslandGeometry?
    var style: PillStyle
    var showValue: Bool
    var bannerLayout: BannerStyle

    @State private var index = 0
    @State private var stage: IntroStage
    /// The pill's mask has widened from a dot to the full pill (the island has opened).
    @State private var opened: Bool

    /// The intro, when the window opens: nothing, then the app icon pops in, then the pill slides open from the
    /// centre at 0 and glides to the first frame, then the loop.
    private enum IntroStage { case blank, icon, opening, done }

    init(frames: [IslandContent], interval: Double, island: IslandGeometry?, style: PillStyle, showValue: Bool,
         bannerLayout: BannerStyle, intro: Bool = false) {
        self.frames = frames
        self.interval = interval
        self.island = island
        self.style = style
        self.showValue = showValue
        self.bannerLayout = bannerLayout
        _stage = State(initialValue: intro ? .blank : .done)
        _opened = State(initialValue: !intro)
    }

    /// The frame on show: during the intro, the first frame at 0.
    private var content: IslandContent {
        let first = frames[index % frames.count]
        guard stage != .done, case var .level(pill) = first else { return first }
        pill.level = 0
        return .level(pill)
    }

    /// Key presses: the volume rising, AirPods, then brightness.
    static let welcome: [IslandContent] = [
        .level(PillState(kind: .volume, level: 0.31)),
        .level(PillState(kind: .volume, level: 0.5, bounce: 1)),
        .level(PillState(kind: .volume, level: 0.69, bounce: 2)),
        .level(PillState(kind: .volume, level: 0.56, output: .airPods(.pro), bounce: 3)),
        .level(PillState(kind: .volume, level: 0.75, output: .airPods(.pro), bounce: 4)),
        .level(PillState(kind: .brightness, level: 0.44, bounce: 5)),
        .level(PillState(kind: .brightness, level: 0.81, bounce: 6)),
    ]

    /// A slow glide, so the chosen style is seen moving.
    static let look: [IslandContent] = [
        .level(PillState(kind: .volume, level: 0.45)),
        .level(PillState(kind: .volume, level: 0.7, bounce: 1)),
    ]

    /// What the extras show: the device banner (sample AirPods), the muted mic, Caps Lock.
    static let extras: [IslandContent] = [
        .banner(BannerState(device: .sampleAirPods, battery: .sample)),
        .status(StatusState(kind: .microphone, isActive: true)),
        .status(StatusState(kind: .capsLock, isActive: true)),
    ]

    var body: some View {
        let content = content
        ZStack {
            if stage == .icon {
                IntroIcon()
                    .transition(.asymmetric(insertion: .scale(scale: 0.3).combined(with: .opacity),
                                            removal: .scale(scale: 0.6).combined(with: .opacity)))
            }
            if let island {
                IslandView(content: content, isOpen: opened, cutout: island.cutout.size, showValue: showValue,
                           bannerLayout: bannerLayout)
                    .padding(.top, island.topInset)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .animation(.spring(duration: 0.42, bounce: 0.22), value: content)
            } else if stage == .opening || stage == .done {
                bottom(content)
                    .mask {
                        if stage == .done {
                            // Nothing clipped once the intro is over: the banner is wider and taller than the pill.
                            Rectangle().frame(width: OnboardingView.width, height: OnboardingView.heroHeight)
                        } else {
                            // Slides open from a dot in the middle.
                            Capsule().frame(width: (opened ? PillMetrics.width : PillMetrics.height) * style.size + 4,
                                            height: PillMetrics.height * style.size + 4)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .offset(y: 10)
                    .transition(.opacity)
            }
        }
        .task {
            if stage == .blank {
                try? await Task.sleep(for: .seconds(0.3))
                withAnimation(.spring(duration: 0.7, bounce: 0.45)) { stage = .icon }
                try? await Task.sleep(for: .seconds(1.05))
                withAnimation(.smooth(duration: 0.35)) { stage = .opening }
                try? await Task.sleep(for: .seconds(0.12))
                withAnimation(.spring(duration: 0.7, bounce: 0.25)) { opened = true }
                try? await Task.sleep(for: .seconds(0.5))
                withAnimation(.smooth(duration: 0.9)) { stage = .done }
            }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(interval))
                guard !Task.isCancelled else { return }
                withAnimation(.smooth(duration: 0.5)) { index += 1 }
            }
        }
    }

    @ViewBuilder
    private func bottom(_ content: IslandContent) -> some View {
        switch content {
        case let .level(pill):
            PillView(state: pill, style: style)
                .transition(.blurReplace)
        case let .banner(banner):
            DeviceBannerView(banner: banner, style: style, layout: bannerLayout)
                .transition(.blurReplace)
        case let .status(status):
            StatusPillView(state: status, style: style)
                .id(status.kind)
                .transition(.blurReplace)
        case let .power(power):
            PowerBannerView(power: power, style: style, layout: bannerLayout)
                .transition(.blurReplace)
        }
    }
}

/// The Accessibility step: a glass copy of Slide's row in Privacy & Security, its switch flipping on until access
/// arrives; then it stays on and a check bounces in.
struct AccessHero: View {
    var trusted: Bool

    @State private var switchOn = false

    var body: some View {
        VStack(spacing: 14) {
            if trusted {
                Image(systemName: "checkmark.circle.fill")
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(.white, .green)
                    .font(.system(size: 40, weight: .semibold))
                    .symbolEffect(.bounce, value: trusted)
                    .transition(.scale.combined(with: .opacity))
            }
            row
        }
        .offset(y: 8)
        .animation(.spring(duration: 0.45, bounce: 0.3), value: trusted)
        .task(id: trusted) {
            guard !trusted else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1.2))
                guard !Task.isCancelled else { return }
                withAnimation(.spring(duration: 0.35)) { switchOn.toggle() }
            }
        }
    }

    private var row: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        return HStack(spacing: 12) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 40, height: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text("Slide").font(.system(size: 15, weight: .semibold))
                Text("Privacy & Security › Accessibility")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.7))
            }
            Spacer(minLength: 20)
            FakeSwitch(isOn: trusted || switchOn)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(width: 340)
        .background(Color.black.opacity(0.25), in: shape)
        .glassEffect(.regular, in: shape)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(trusted ? "Accessibility access granted" : "Switch on Slide in Privacy & Security, Accessibility")
    }
}

/// A drawing of a switch (not a control): the hero only illustrates where to click.
private struct FakeSwitch: View {
    var isOn: Bool

    var body: some View {
        Capsule()
            .fill(isOn ? Color.accentColor : Color.white.opacity(0.25))
            .frame(width: 38, height: 22)
            .overlay(alignment: isOn ? .trailing : .leading) {
                Circle().fill(.white).padding(2).shadow(color: .black.opacity(0.2), radius: 1, y: 0.5)
            }
    }
}

/// The last step: the three volume keys as glass key caps. A real key press (any volume change) lights its cap, while
/// the real HUD shows on screen.
struct KeysHero: View {
    @State private var lit: VolumeKey?
    @State private var hint = 0
    @State private var tried = false
    @State private var flash: Task<Void, Never>?

    private let status = SlideController.shared.status

    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 12) {
                ForEach(VolumeKey.allCases) { key in
                    KeyCap(key: key, lit: lit == key, hinted: !tried && VolumeKey.allCases[hint % 3] == key)
                }
            }
            Text(tried ? "That's Slide." : "Try a volume key")
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(.white.opacity(0.9))
                .contentTransition(.opacity)
        }
        .offset(y: 8)
        .onChange(of: status.level) { old, new in press(new > old ? .up : .down) }
        .onChange(of: status.muted) { press(.mute) }
        .task {
            // A soft highlight wanders across the keys until one is pressed.
            while !Task.isCancelled, !tried {
                try? await Task.sleep(for: .seconds(1.1))
                withAnimation(.smooth(duration: 0.5)) { hint += 1 }
            }
        }
    }

    private func press(_ key: VolumeKey) {
        withAnimation(.spring(duration: 0.25)) {
            lit = key
            tried = true
        }
        flash?.cancel()
        flash = Task {
            try? await Task.sleep(for: .seconds(0.35))
            guard !Task.isCancelled else { return }
            withAnimation(.spring(duration: 0.35)) { lit = nil }
        }
    }
}

private enum VolumeKey: CaseIterable, Identifiable {
    case mute, down, up

    var id: Self { self }

    var symbol: String {
        switch self {
        case .mute: "speaker.slash.fill"
        case .down: "speaker.wave.1.fill"
        case .up: "speaker.wave.3.fill"
        }
    }

    var label: String {
        switch self {
        case .mute: "F10"
        case .down: "F11"
        case .up: "F12"
        }
    }
}

private struct KeyCap: View {
    var key: VolumeKey
    var lit: Bool
    var hinted: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        VStack(spacing: 6) {
            Image(systemName: key.symbol).font(.system(size: 20, weight: .semibold))
            Text(key.label).font(.system(size: 10, weight: .medium))
        }
        .foregroundStyle(lit ? Color.black.opacity(0.7) : Color.white)
        .frame(width: 70, height: 62)
        .background(lit ? Color.white.opacity(0.95) : Color.black.opacity(hinted ? 0.08 : 0.25), in: shape)
        .glassEffect(.regular, in: shape)
        .scaleEffect(lit ? 0.93 : 1)
        .accessibilityHidden(true)
    }
}

/// The heroes' background when the wallpaper can't be used: an indigo mesh like the app icon's, lighter in Light
/// mode, for the glass to pick up.
struct BrandBackdrop: View {
    @Environment(\.colorScheme) private var colorScheme

    private static let points: [SIMD2<Float>] = [
        [0, 0], [0.5, 0], [1, 0],
        [0, 0.5], [0.58, 0.42], [1, 0.5],
        [0, 1], [0.5, 1], [1, 1],
    ]

    private static let dark: [Color] = [
        Color(red: 0.15, green: 0.16, blue: 0.43), Color(red: 0.23, green: 0.18, blue: 0.55), Color(red: 0.11, green: 0.13, blue: 0.34),
        Color(red: 0.29, green: 0.23, blue: 0.69), Color(red: 0.42, green: 0.31, blue: 0.84), Color(red: 0.18, green: 0.23, blue: 0.62),
        Color(red: 0.11, green: 0.13, blue: 0.38), Color(red: 0.17, green: 0.16, blue: 0.47), Color(red: 0.08, green: 0.09, blue: 0.26),
    ]

    private static let light: [Color] = [
        Color(red: 0.79, green: 0.80, blue: 0.98), Color(red: 0.72, green: 0.69, blue: 0.98), Color(red: 0.84, green: 0.86, blue: 1),
        Color(red: 0.66, green: 0.61, blue: 0.96), Color(red: 0.61, green: 0.55, blue: 0.94), Color(red: 0.72, green: 0.76, blue: 0.98),
        Color(red: 0.87, green: 0.89, blue: 1), Color(red: 0.81, green: 0.78, blue: 0.98), Color(red: 0.90, green: 0.91, blue: 1),
    ]

    var body: some View {
        MeshGradient(width: 3, height: 3, points: Self.points, colors: colorScheme == .dark ? Self.dark : Self.light)
    }
}

/// The app icon as the intro shows it: lifted off the backdrop with a soft glow behind it.
private struct IntroIcon: View {
    var body: some View {
        ZStack {
            Circle()
                .fill(.white.opacity(0.35))
                .frame(width: 110, height: 110)
                .blur(radius: 30)
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 92, height: 92)
                .shadow(color: .black.opacity(0.35), radius: 16, y: 8)
        }
        .accessibilityHidden(true)
    }
}
