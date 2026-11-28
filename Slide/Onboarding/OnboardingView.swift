import ServiceManagement
import SwiftUI

/// The welcome window: an animated hero over the wallpaper, the step's text and choices, and a bottom bar with the
/// page dots and buttons. The choices write the same settings as the Settings window, so they apply at once. On the
/// first step it opens with a short intro: the backdrop blooms, the app icon pops in and slides open into the pill,
/// and the text rises in after it.
struct OnboardingView: View {
    @Bindable var model: OnboardingModel
    var onFinish: (_ openSettings: Bool) -> Void

    @AppStorage(PrefKey.position) private var position = PrefDefault.position
    @AppStorage(PrefKey.glass) private var glass = PrefDefault.glass
    @AppStorage(PrefKey.contrast) private var contrast = PrefDefault.contrast
    @AppStorage(PrefKey.bordered) private var bordered = PrefDefault.bordered
    @AppStorage(PrefKey.showValue) private var showValue = PrefDefault.showValue
    @AppStorage(PrefKey.size) private var size = PrefDefault.size
    @AppStorage(PrefKey.bannerStyle) private var bannerStyle = PrefDefault.bannerStyle
    @AppStorage(PrefKey.deviceBanner) private var deviceBanner = PrefDefault.deviceBanner
    @AppStorage(PrefKey.micShortcutEnabled) private var micShortcutEnabled = PrefDefault.micShortcutEnabled
    @AppStorage(PrefKey.micShortcut) private var micShortcut = PrefDefault.micShortcut
    @AppStorage(PrefKey.capsLockPill) private var capsLockPill = PrefDefault.capsLockPill
    @AppStorage(PrefKey.showMenuBarIcon) private var showMenuBarIcon = PrefDefault.showMenuBarIcon
    @AppStorage(PrefKey.clickDrag) private var clickDrag = PrefDefault.clickDrag
    @Environment(\.colorScheme) private var colorScheme

    @State private var scene = HeroScene()
    /// Pre-checked on the first run; applied when leaving the Extras step.
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
        || (!Prefs.hasOnboarded && OnboardingView.canLaunchAtLogin)
    /// The intro: the backdrop has bloomed in, and how many pieces of the first step have risen in.
    @State private var bloomed: Bool
    @State private var revealed: Int

    private let access = AccessibilityMonitor.shared

    static let width: CGFloat = 540
    static let heroHeight: CGFloat = 190
    private static let contentHeight: CGFloat = 262
    private static let barHeight: CGFloat = 56
    static let size = CGSize(width: width, height: heroHeight + contentHeight + barHeight)
    /// Title, subtitle, three tiles, the bottom bar.
    private static let introPieces = 6

    init(model: OnboardingModel, onFinish: @escaping (_ openSettings: Bool) -> Void) {
        self.model = model
        self.onFinish = onFinish
        _bloomed = State(initialValue: !model.playIntro)
        _revealed = State(initialValue: model.playIntro ? 0 : Self.introPieces)
    }

    /// A login item pointing into the mounted DMG (or Downloads) would break once it's ejected or moved.
    static var canLaunchAtLogin: Bool { Bundle.main.bundleURL.path.hasPrefix("/Applications/") }

    private var islandHero: IslandGeometry? { position == .island ? scene.island : nil }

    private var backdrop: StageBackdrop {
        scene.usesWallpaper ? .wallpaper : (colorScheme == .dark ? .dark : .light)
    }

    private var look: PillLook {
        PillLook(glass: glass, contrast: contrast, bordered: bordered, showValue: showValue)
    }

    private func pillStyle(size: Double) -> PillStyle {
        PillStyle(showValue: showValue, bordered: bordered, contrast: contrast, size: size, glass: glass)
    }

    var body: some View {
        VStack(spacing: 0) {
            hero
            ZStack {
                content(for: model.step)
                    .id(model.step)
                    .transition(.asymmetric(
                        insertion: .move(edge: model.forward ? .trailing : .leading).combined(with: .opacity),
                        removal: .move(edge: model.forward ? .leading : .trailing).combined(with: .opacity)))
            }
            .frame(width: Self.width, height: Self.contentHeight, alignment: .top)
            .clipped()
            bottomBar
                .rise(revealed >= Self.introPieces)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .ignoresSafeArea()
        .animation(.smooth(duration: 0.45), value: model.step)
        .animation(.smooth(duration: 0.3), value: position)
        .animation(.smooth(duration: 0.3), value: access.isTrusted)
        .task { scene = await HeroScene.load() }
        .task { await playIntro() }
        // While a step shows the permission, follow it closely (the controller's own check is slower).
        .task(id: model.step) {
            guard model.step == .access || model.step == .done else { return }
            while !Task.isCancelled {
                access.refresh()
                try? await Task.sleep(for: .seconds(1))
            }
        }
        .onChange(of: access.isTrusted) { _, trusted in
            // Back from System Settings, so the check is seen.
            if trusted { OnboardingWindowController.shared.bringToFront() }
        }
    }

    /// The text rises in, piece by piece, while the hero's icon opens into the pill (`HUDDemo` times that part).
    private func playIntro() async {
        guard model.playIntro else { return }
        withAnimation(.smooth(duration: 1.1)) { bloomed = true }
        try? await Task.sleep(for: .seconds(0.9))
        for piece in 1...Self.introPieces {
            withAnimation(.spring(duration: 0.6, bounce: 0.2)) { revealed = piece }
            try? await Task.sleep(for: .seconds(piece == Self.introPieces - 1 ? 0.45 : 0.11))
        }
        model.playIntro = false
    }

    // MARK: Hero

    /// The wallpaper (the top of the screen in island mode, the bottom otherwise) with the step's animation on it.
    private var hero: some View {
        let island = islandHero
        let wallpaper = island != nil ? scene.top : scene.bottom
        return ZStack {
            Group {
                if scene.usesWallpaper, wallpaper != nil {
                    StageBackground(backdrop: .wallpaper, wallpaper: wallpaper)
                        .frame(width: Self.width, height: Self.heroHeight, alignment: island != nil ? .top : .bottom)
                } else {
                    BrandBackdrop()
                }
            }
            .scaleEffect(bloomed ? 1 : 1.2)
            .blur(radius: bloomed ? 0 : 28)
            .opacity(bloomed ? 1 : 0)
            if let island {
                // The menu bar strip, slightly darkened like the real one over a wallpaper.
                Rectangle().fill(.black.opacity(0.18))
                    .frame(height: island.stripHeight)
                    .frame(maxHeight: .infinity, alignment: .top)
            }
            if model.step == .access || model.step == .done {
                Color.black.opacity(0.28).transition(.opacity)
            }
            heroForeground(island: island)
                .id(model.step)
                .transition(.blurReplace)
        }
        .frame(width: Self.width, height: Self.heroHeight)
        .clipped()
        .overlay(alignment: .bottom) {
            LinearGradient(colors: [.clear, Color(nsColor: .windowBackgroundColor)], startPoint: .top, endPoint: .bottom)
                .frame(height: 30)
        }
    }

    @ViewBuilder
    private func heroForeground(island: IslandGeometry?) -> some View {
        let style = pillStyle(size: min(size, 1.1))
        switch model.step {
        case .welcome:
            HUDDemo(frames: HUDDemo.welcome, interval: 1.3, island: island, style: style, showValue: showValue,
                    bannerLayout: bannerStyle, intro: model.playIntro)
        case .access:
            AccessHero(trusted: access.isTrusted)
        case .look:
            HUDDemo(frames: HUDDemo.look, interval: 1.8, island: island, style: style, showValue: showValue,
                    bannerLayout: bannerStyle)
        case .extras:
            HUDDemo(frames: HUDDemo.extras, interval: 2.4, island: island, style: style, showValue: showValue,
                    bannerLayout: bannerStyle)
        case .done:
            KeysHero()
        }
    }

    // MARK: Content

    private func content(for step: OnboardingStep) -> some View {
        VStack(spacing: 0) {
            Text(title(step))
                .font(.system(size: 24, weight: .bold))
                .rise(revealed >= 1)
            Text(subtitle(step))
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 440)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
                .rise(revealed >= 2)
            detail(step)
                .padding(.top, 16)
        }
        .padding(.top, 4)
        .padding(.horizontal, 32)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private func title(_ step: OnboardingStep) -> String {
        switch step {
        case .welcome: "Welcome to Slide"
        case .access: "Let Slide use the keys"
        case .look: scene.island != nil ? "Choose where it appears" : "Pick a style"
        case .extras: "A few extras"
        case .done: access.isTrusted ? "You're all set" : "Almost there"
        }
    }

    private func subtitle(_ step: OnboardingStep) -> String {
        switch step {
        case .welcome:
            "Volume and brightness in Liquid Glass: a pill that shows where you look, knows your AirPods, and stays out of the way."
        case .access:
            "Slide needs Accessibility access to take over the volume and brightness keys. It uses it for nothing else, and nothing leaves your Mac."
        case .look:
            "You can change this any time in Settings."
        case .extras:
            "Turn on what you like. All of it is in Settings later."
        case .done:
            access.isTrusted
                ? "Press a volume key to try it. A few things worth knowing:"
                : "One permission left, then the keys are Slide's."
        }
    }

    @ViewBuilder
    private func detail(_ step: OnboardingStep) -> some View {
        switch step {
        case .welcome: features
        case .access: accessStatus
        case .look: lookChoices
        case .extras: extras
        case .done: tips
        }
    }

    private var features: some View {
        HStack(spacing: 10) {
            FeatureTile(symbol: "speaker.wave.2.fill", title: "Volume & brightness", text: "A glass pill you can drag")
                .rise(revealed >= 3)
            FeatureTile(symbol: "airpods.pro", title: "Your devices", text: "A banner with the battery")
                .rise(revealed >= 4)
            FeatureTile(symbol: "mic.slash.fill", title: "Indicators", text: "Mic mute and Caps Lock")
                .rise(revealed >= 5)
        }
    }

    private var accessStatus: some View {
        HStack(spacing: 8) {
            if access.isTrusted {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                Text("Access granted").fontWeight(.medium)
            } else {
                ProgressView().controlSize(.small)
                Text(access.hasPrompted
                     ? "Waiting… Switch on Slide in Privacy & Security → Accessibility."
                     : "Click Allow Access, then switch on Slide in the list.")
            }
        }
        .font(.callout)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.quaternary.opacity(0.6), in: Capsule())
    }

    private var lookChoices: some View {
        VStack(spacing: 12) {
            if let island = scene.island {
                HStack(spacing: 12) {
                    Button { position = .bottom } label: {
                        StyleCard(title: "Bottom", isSelected: position == .bottom, backdrop: backdrop,
                                  wallpaper: scene.bottom, pillBottom: 28, scale: 0.42, height: 46) { scale in
                            PillView(state: PillState(kind: .volume, level: 0.55), style: pillStyle(size: scale))
                        }
                    }
                    .buttonStyle(.plain)
                    Button { position = .island } label: {
                        StyleCard(title: "Island", isSelected: position == .island, backdrop: backdrop,
                                  wallpaper: scene.top, pillBottom: island.topInset, scale: 0.42, height: 46,
                                  anchorTop: true) { scale in
                            IslandView(content: .level(PillState(kind: .volume, level: 0.55)), isOpen: true,
                                       cutout: island.cutout.size, showValue: showValue, bannerLayout: bannerStyle)
                                .scaleEffect(scale, anchor: .top)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            if islandHero == nil {
                PresetGrid(current: look, backdrop: backdrop, wallpaper: scene.bottom, pillBottom: 50,
                           columnCount: 5, scale: 0.37)
            } else {
                Text("The island is black like the camera cutout, so the glass styles apply to the bottom pill only. On a screen without a cutout, the bottom pill shows.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var extras: some View {
        VStack(spacing: 0) {
            ExtraRow(symbol: "power", tint: .green, title: "Launch at login",
                     text: Self.canLaunchAtLogin ? "Start Slide when you log in." : "Move Slide to Applications first.",
                     isOn: $launchAtLogin)
                .disabled(!Self.canLaunchAtLogin)
            Divider().padding(.leading, 52)
            ExtraRow(symbol: "airpods.pro", tint: .blue, title: "Device banner",
                     text: "When AirPods or headphones connect, with their battery.", isOn: $deviceBanner)
            Divider().padding(.leading, 52)
            ExtraRow(symbol: "mic.slash.fill", tint: .red, title: "Microphone shortcut",
                     text: "\(micShortcut.title) mutes and unmutes the mic from any app.", isOn: $micShortcutEnabled)
            Divider().padding(.leading, 52)
            ExtraRow(symbol: "capslock.fill", tint: .purple, title: "Caps Lock pill",
                     text: "Shows when Caps Lock turns on or off.", isOn: $capsLockPill)
        }
        .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var tips: some View {
        VStack(spacing: 10) {
            if !access.isTrusted {
                HStack(spacing: 12) {
                    IconSquare(symbol: "lock.open.fill", tint: .orange)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Allow Accessibility access").font(.system(size: 13, weight: .semibold))
                        Text("Until then, macOS keeps its own pop-ups.")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 8)
                    Button(access.hasPrompted ? "Open Settings" : "Allow Access…") { access.requestAccess() }
                        .buttonStyle(.glassProminent)
                        .tint(.orange)
                }
                .padding(10)
                .background(.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.orange.opacity(0.3), lineWidth: 1)
                }
            }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                if clickDrag {
                    TipCard(symbol: "hand.draw.fill", tint: .blue, title: "Drag the pill", text: "Slide along it to set the level.")
                }
                if showMenuBarIcon {
                    TipCard(symbol: "menubar.arrow.up.rectangle", tint: .indigo, title: "Scroll the icon",
                            text: "In the menu bar, for the volume.")
                }
                if micShortcutEnabled {
                    TipCard(symbol: "mic.slash.fill", tint: .red, title: "Mute the mic",
                            text: "Press \(micShortcut.title) in any app.")
                }
                TipCard(symbol: "gearshape.fill", tint: .gray, title: "Settings",
                        text: showMenuBarIcon ? "In the menu bar icon's menu." : "Open Slide again to get there.")
            }
        }
    }

    // MARK: Bottom bar

    private var bottomBar: some View {
        let trusted = access.isTrusted
        let primary = model.step.primary(trusted: trusted, askedForAccess: access.hasPrompted)
        let secondary = model.step.secondary(trusted: trusted)
        return HStack(spacing: 8) {
            PageDots(current: model.step)
            Spacer()
            if let previous = model.step.previous {
                Button("Back") { model.go(to: previous) }
                    .buttonStyle(.glass)
            }
            if let secondary {
                Button(secondary.title) { perform(secondary.action) }
                    .buttonStyle(.glass)
            }
            Button(primary.title) { perform(primary.action) }
                .buttonStyle(.glassProminent)
                .keyboardShortcut(.defaultAction)
        }
        .controlSize(.large)
        .padding(.horizontal, 20)
        .frame(width: Self.width, height: Self.barHeight)
    }

    private func perform(_ action: OnboardingAction) {
        switch action {
        case .next:
            if model.step == .extras { applyLaunchAtLogin() }
            if let next = model.step.next { model.go(to: next) }
        case .requestAccess:
            access.requestAccess()
        case .finish:
            onFinish(false)
        case .openSettings:
            onFinish(true)
        }
    }

    private func applyLaunchAtLogin() {
        guard Self.canLaunchAtLogin else { return }
        let enabled = SMAppService.mainApp.status == .enabled
        do {
            if launchAtLogin, !enabled { try SMAppService.mainApp.register() }
            if !launchAtLogin, enabled { try SMAppService.mainApp.unregister() }
        } catch {
            // General settings shows the real status.
        }
    }
}

/// What the heroes draw on: the wallpaper behind the bottom and the top of the screen, and the camera cutout.
struct HeroScene {
    var bottom: WallpaperCrop?
    var top: WallpaperCrop?
    var island: IslandGeometry?
    /// False when the wallpaper can't be read without a privacy prompt: the brand backdrop shows instead.
    var usesWallpaper = false

    @MainActor
    static func load() async -> HeroScene {
        var scene = HeroScene()
        scene.island = NSScreen.main.flatMap(IslandGeometry.from(screen:))
        guard Wallpaper.canReadWithoutPrompt else { return scene }
        scene.usesWallpaper = true
        let crop = CGSize(width: OnboardingView.width, height: OnboardingView.heroHeight)
        scene.bottom = await Wallpaper.bottomCentre(crop: crop)
        scene.top = await Wallpaper.topCentre(crop: crop)
        return scene
    }
}

private extension View {
    /// Rises into place (fading and sharpening) once `visible`: the intro's text.
    func rise(_ visible: Bool) -> some View {
        opacity(visible ? 1 : 0)
            .offset(y: visible ? 0 : 14)
            .blur(radius: visible ? 0 : 6)
    }
}

/// The page indicator: a dot per step, the current one a wider capsule.
private struct PageDots: View {
    var current: OnboardingStep

    var body: some View {
        HStack(spacing: 6) {
            ForEach(OnboardingStep.allCases, id: \.self) { step in
                Capsule()
                    .fill(step == current ? Color.accentColor : Color.secondary.opacity(0.35))
                    .frame(width: step == current ? 18 : 7, height: 7)
            }
        }
        .animation(.smooth(duration: 0.35), value: current)
        .accessibilityElement()
        .accessibilityLabel("Step \(current.rawValue + 1) of \(OnboardingStep.allCases.count)")
    }
}

/// A symbol on a coloured rounded square, like the icons in System Settings.
private struct IconSquare: View {
    var symbol: String
    var tint: Color

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 28, height: 28)
            .background(tint.gradient, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
    }
}

private struct FeatureTile: View {
    var symbol: String
    var title: String
    var text: String

    var body: some View {
        VStack(spacing: 5) {
            Image(systemName: symbol)
                .font(.system(size: 19, weight: .semibold))
                .foregroundStyle(.tint)
                .frame(height: 24)
            Text(title).font(.system(size: 12.5, weight: .semibold))
            Text(text)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .padding(.horizontal, 6)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

/// A switch row of the Extras step: icon, title and a line of help, then the switch.
private struct ExtraRow: View {
    var symbol: String
    var tint: Color
    var title: String
    var text: String
    @Binding var isOn: Bool

    var body: some View {
        HStack(spacing: 12) {
            IconSquare(symbol: symbol, tint: tint)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 13, weight: .medium))
                Text(text)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            Toggle(title, isOn: $isOn)
                .toggleStyle(.switch)
                .controlSize(.small)
                .labelsHidden()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }
}

/// One of the last step's tips: a small card with a coloured icon.
private struct TipCard: View {
    var symbol: String
    var tint: Color
    var title: String
    var text: String

    var body: some View {
        HStack(spacing: 10) {
            IconSquare(symbol: symbol, tint: tint)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 12.5, weight: .semibold))
                Text(text)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}
