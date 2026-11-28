import ServiceManagement
import SwiftUI

/// The welcome window: an animated hero over the wallpaper, the step's text and choices, and a bottom bar with the
/// page dots and buttons. The choices write the same settings as the Settings window, so they apply at once.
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

    private let access = AccessibilityMonitor.shared

    static let width: CGFloat = 600
    static let heroHeight: CGFloat = 220
    private static let contentHeight: CGFloat = 300
    private static let barHeight: CGFloat = 62
    static let size = CGSize(width: width, height: heroHeight + contentHeight + barHeight)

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
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .ignoresSafeArea()
        .animation(.smooth(duration: 0.45), value: model.step)
        .animation(.smooth(duration: 0.3), value: position)
        .animation(.smooth(duration: 0.3), value: access.isTrusted)
        .task { scene = await HeroScene.load() }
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

    // MARK: Hero

    /// The wallpaper (the top of the screen in island mode, the bottom otherwise) with the step's animation on it.
    private var hero: some View {
        let island = islandHero
        let wallpaper = island != nil ? scene.top : scene.bottom
        return ZStack {
            if scene.usesWallpaper, wallpaper != nil {
                StageBackground(backdrop: .wallpaper, wallpaper: wallpaper)
                    .frame(width: Self.width, height: Self.heroHeight, alignment: island != nil ? .top : .bottom)
            } else {
                BrandBackdrop()
            }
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
                .frame(height: 34)
        }
    }

    @ViewBuilder
    private func heroForeground(island: IslandGeometry?) -> some View {
        let style = pillStyle(size: min(size, 1.2))
        switch model.step {
        case .welcome:
            HUDDemo(frames: HUDDemo.welcome, interval: 1.3, island: island, style: style, showValue: showValue,
                    bannerLayout: bannerStyle)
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
                .font(.system(size: 26, weight: .bold))
            Text(subtitle(step))
                .font(.system(size: 13.5))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 470)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
            detail(step)
                .padding(.top, 20)
        }
        .padding(.top, 8)
        .padding(.horizontal, 36)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private func title(_ step: OnboardingStep) -> String {
        switch step {
        case .welcome: "Welcome to Slide"
        case .access: "Let Slide use the keys"
        case .look: scene.island != nil ? "Choose where it appears" : "Pick a style"
        case .extras: "A few extras"
        case .done: "You're all set"
        }
    }

    private func subtitle(_ step: OnboardingStep) -> String {
        switch step {
        case .welcome:
            "Volume and brightness in Liquid Glass: a pill that shows where you look, knows your AirPods, and stays out of the way."
        case .access:
            "Slide needs Accessibility access to take over the volume and brightness keys and show its pill instead of macOS's. It's used only for its keys and gestures, and nothing leaves your Mac."
        case .look:
            "You can change this any time in Settings."
        case .extras:
            "Turn on what you like. All of it is in Settings later."
        case .done:
            "Press a volume key to try it."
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
        HStack(spacing: 12) {
            FeatureTile(symbol: "speaker.wave.2.fill", title: "Volume & brightness", text: "A glass pill you can drag")
            FeatureTile(symbol: "airpods.pro", title: "Your devices", text: "A banner with the battery")
            FeatureTile(symbol: "mic.slash.fill", title: "Indicators", text: "Mic mute and Caps Lock")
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

    @ViewBuilder
    private var lookChoices: some View {
        VStack(spacing: 14) {
            if let island = scene.island {
                HStack(spacing: 14) {
                    Button { position = .bottom } label: {
                        StyleCard(title: "Bottom", isSelected: position == .bottom, backdrop: backdrop,
                                  wallpaper: scene.bottom, pillBottom: 40, scale: 0.5, height: 60) { scale in
                            PillView(state: PillState(kind: .volume, level: 0.55), style: pillStyle(size: scale))
                        }
                    }
                    .buttonStyle(.plain)
                    Button { position = .island } label: {
                        StyleCard(title: "Island", isSelected: position == .island, backdrop: backdrop,
                                  wallpaper: scene.top, pillBottom: island.topInset, scale: 0.5, height: 60,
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
                PresetGrid(current: look, backdrop: backdrop, wallpaper: scene.bottom, pillBottom: 45,
                           columnCount: 5, scale: 0.4)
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
        Form {
            Toggle(isOn: $launchAtLogin) {
                Text("Launch at login")
                Text(Self.canLaunchAtLogin ? "Start Slide when you log in." : "Move Slide to Applications first.")
            }
            .disabled(!Self.canLaunchAtLogin)
            Toggle(isOn: $deviceBanner) {
                Text("Device banner")
                Text("When AirPods or headphones connect, with their battery.")
            }
            Toggle(isOn: $micShortcutEnabled) {
                Text("Microphone shortcut")
                Text("\(micShortcut.title) mutes and unmutes the mic from any app.")
            }
            Toggle(isOn: $capsLockPill) {
                Text("Caps Lock pill")
                Text("Shows when Caps Lock turns on or off.")
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .scrollDisabled(true)
        .padding(.horizontal, -20)
        .padding(.top, -24)
    }

    private var tips: some View {
        VStack(alignment: .leading, spacing: 11) {
            if !access.isTrusted {
                HStack(spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                        .frame(width: 22)
                    Text("The keys need Accessibility access.")
                    Spacer(minLength: 8)
                    Button(access.hasPrompted ? "Open System Settings" : "Allow Access…") { access.requestAccess() }
                }
                .padding(.vertical, 8)
                .padding(.horizontal, 10)
                .background(.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .padding(.horizontal, -10)
                .padding(.bottom, 2)
            }
            if clickDrag { Tip(symbol: "hand.draw.fill", text: "Drag along the pill to set the level.") }
            if showMenuBarIcon { Tip(symbol: "menubar.rectangle", text: "Scroll on Slide's menu bar icon to change the volume.") }
            if micShortcutEnabled { Tip(symbol: "mic.slash.fill", text: "Press \(micShortcut.title) to mute the microphone in any app.") }
            Tip(symbol: "gearshape.fill", text: showMenuBarIcon
                ? "Settings are in the menu bar icon's menu."
                : "Open Slide again from Spotlight or Finder for Settings.")
        }
        .font(.callout)
        .frame(maxWidth: 460, alignment: .leading)
    }

    // MARK: Bottom bar

    private var bottomBar: some View {
        let trusted = access.isTrusted
        let primary = model.step.primary(trusted: trusted, askedForAccess: access.hasPrompted)
        let secondary = model.step.secondary(trusted: trusted)
        return HStack(spacing: 10) {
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
        .padding(.horizontal, 24)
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
    /// False when the wallpaper can't be read without a privacy prompt: the sample backdrop shows instead.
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

private struct FeatureTile: View {
    var symbol: String
    var title: String
    var text: String

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(.tint)
                .frame(height: 26)
            Text(title).font(.callout.weight(.semibold))
            Text(text)
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
        .padding(.horizontal, 8)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

private struct Tip: View {
    var symbol: String
    var text: String

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .foregroundStyle(.tint)
                .frame(width: 22)
            Text(text)
        }
    }
}
