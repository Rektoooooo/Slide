import Foundation

/// `UserDefaults` / `@AppStorage` keys.
enum PrefKey {
    static let paused = "paused"
    static let showValue = "showValue"
    static let clickDrag = "clickDrag"
    static let minimize = "minimize"
    static let minimizeAfter = "minimizeAfter"
    static let contrast = "contrast"
    static let bordered = "bordered"
    static let size = "size"
    static let brightnessHUD = "brightnessHUD"
    static let glass = "glass"
    /// The settings window's last selected tab.
    static let settingsTab = "settingsTab"
    /// The settings preview's background (wallpaper, light, dark).
    static let previewBackdrop = "previewBackdrop"
    static let showMenuBarIcon = "showMenuBarIcon"
    static let deviceBanner = "deviceBanner"
    static let bannerStyle = "bannerStyle"
    static let bannerOnSpeakers = "bannerOnSpeakers"
    static let lowBatteryAlert = "lowBatteryAlert"
    static let position = "position"
    static let scrollOnIcon = "scrollOnIcon"
    static let haptics = "haptics"
    static let capsLockPill = "capsLockPill"
    static let micShortcutEnabled = "micShortcutEnabled"
    static let micShortcut = "micShortcut"
    static let micInMenuBar = "micInMenuBar"
    /// The welcome window has been finished or closed.
    static let hasOnboarded = "hasOnboarded"
    /// The banner for plugging in and unplugging the charger.
    static let powerBanner = "powerBanner"
    /// Keep AirPods in High Stereo (48 kHz stereo even while the microphone is in use).
    static let highStereo = "highStereo"
    /// Hold the AirPods microphone open with a silent stream so calls start instantly.
    static let instantMic = "instantMic"
    /// Minutes of inactivity before High Stereo is released; 0 = never.
    static let idleReleaseMinutes = "idleReleaseMinutes"
    /// Release High Stereo while the screen is locked or the Mac sleeps.
    static let releaseOnLockAndSleep = "releaseOnLockAndSleep"
}

/// Which Liquid Glass the pill's track uses.
enum GlassStyle: String, CaseIterable, Sendable {
    /// Frosted: blurs and lightens what's behind it.
    case regular
    /// More see-through, like iOS's clear glass.
    case clear
}

/// How the device banner shows the battery.
enum BannerStyle: String, CaseIterable, Sendable {
    /// Rings for the buds and the case.
    case rings
    /// A line of text with battery icons.
    case compact
}

/// Where the HUD shows.
enum HUDPosition: String, CaseIterable, Sendable {
    /// The glass pill above the Dock.
    case bottom
    /// A black island growing out of the camera cutout, on screens that have one.
    case island
}

/// One source for the defaults, shared by `@AppStorage` and `Prefs`.
enum PrefDefault {
    static let paused = false
    static let showValue = true
    static let clickDrag = true
    static let minimize = false
    static let minimizeAfter = 4
    static let contrast = 3
    static let bordered = true
    static let size = 1.0
    static let brightnessHUD = true
    static let glass = GlassStyle.regular
    static let showMenuBarIcon = true
    static let deviceBanner = true
    static let bannerStyle = BannerStyle.rings
    static let bannerOnSpeakers = true
    static let lowBatteryAlert = true
    static let position = HUDPosition.bottom
    static let scrollOnIcon = true
    static let haptics = true
    static let capsLockPill = true
    static let micShortcutEnabled = true
    static let micShortcut = MicShortcut.controlOptionM
    static let micInMenuBar = true
    static let hasOnboarded = false
    static let powerBanner = true
    static let highStereo = false
    static let instantMic = false
    static let idleReleaseMinutes = 10
    static let releaseOnLockAndSleep = true
}

/// Reads settings outside SwiftUI (the key handler and the panel).
enum Prefs {
    static func register() {
        UserDefaults.standard.register(defaults: [
            PrefKey.paused: PrefDefault.paused,
            PrefKey.showValue: PrefDefault.showValue,
            PrefKey.clickDrag: PrefDefault.clickDrag,
            PrefKey.minimize: PrefDefault.minimize,
            PrefKey.minimizeAfter: PrefDefault.minimizeAfter,
            PrefKey.contrast: PrefDefault.contrast,
            PrefKey.bordered: PrefDefault.bordered,
            PrefKey.size: PrefDefault.size,
            PrefKey.brightnessHUD: PrefDefault.brightnessHUD,
            PrefKey.glass: PrefDefault.glass.rawValue,
            PrefKey.showMenuBarIcon: PrefDefault.showMenuBarIcon,
            PrefKey.deviceBanner: PrefDefault.deviceBanner,
            PrefKey.bannerStyle: PrefDefault.bannerStyle.rawValue,
            PrefKey.bannerOnSpeakers: PrefDefault.bannerOnSpeakers,
            PrefKey.lowBatteryAlert: PrefDefault.lowBatteryAlert,
            PrefKey.position: PrefDefault.position.rawValue,
            PrefKey.scrollOnIcon: PrefDefault.scrollOnIcon,
            PrefKey.haptics: PrefDefault.haptics,
            PrefKey.capsLockPill: PrefDefault.capsLockPill,
            PrefKey.micShortcutEnabled: PrefDefault.micShortcutEnabled,
            PrefKey.micShortcut: PrefDefault.micShortcut.rawValue,
            PrefKey.micInMenuBar: PrefDefault.micInMenuBar,
            PrefKey.hasOnboarded: PrefDefault.hasOnboarded,
            PrefKey.powerBanner: PrefDefault.powerBanner,
            PrefKey.highStereo: PrefDefault.highStereo,
            PrefKey.instantMic: PrefDefault.instantMic,
            PrefKey.idleReleaseMinutes: PrefDefault.idleReleaseMinutes,
            PrefKey.releaseOnLockAndSleep: PrefDefault.releaseOnLockAndSleep,
        ])
    }

    static var paused: Bool { UserDefaults.standard.bool(forKey: PrefKey.paused) }
    static var clickDrag: Bool { UserDefaults.standard.bool(forKey: PrefKey.clickDrag) }
    static var minimize: Bool { UserDefaults.standard.bool(forKey: PrefKey.minimize) }
    static var minimizeAfter: Int { max(1, UserDefaults.standard.integer(forKey: PrefKey.minimizeAfter)) }
    static var brightnessHUD: Bool { UserDefaults.standard.bool(forKey: PrefKey.brightnessHUD) }
    static var deviceBanner: Bool { UserDefaults.standard.bool(forKey: PrefKey.deviceBanner) }
    static var bannerOnSpeakers: Bool { UserDefaults.standard.bool(forKey: PrefKey.bannerOnSpeakers) }
    static var lowBatteryAlert: Bool { UserDefaults.standard.bool(forKey: PrefKey.lowBatteryAlert) }
    static var scrollOnIcon: Bool { UserDefaults.standard.bool(forKey: PrefKey.scrollOnIcon) }
    static var haptics: Bool { UserDefaults.standard.bool(forKey: PrefKey.haptics) }
    static var capsLockPill: Bool { UserDefaults.standard.bool(forKey: PrefKey.capsLockPill) }
    static var micShortcutEnabled: Bool { UserDefaults.standard.bool(forKey: PrefKey.micShortcutEnabled) }
    static var micInMenuBar: Bool { UserDefaults.standard.bool(forKey: PrefKey.micInMenuBar) }
    static var hasOnboarded: Bool { UserDefaults.standard.bool(forKey: PrefKey.hasOnboarded) }
    static var powerBanner: Bool { UserDefaults.standard.bool(forKey: PrefKey.powerBanner) }
    static var highStereo: Bool { UserDefaults.standard.bool(forKey: PrefKey.highStereo) }
    static var instantMic: Bool { UserDefaults.standard.bool(forKey: PrefKey.instantMic) }
    static var idleReleaseMinutes: Int { max(0, UserDefaults.standard.integer(forKey: PrefKey.idleReleaseMinutes)) }
    static var releaseOnLockAndSleep: Bool { UserDefaults.standard.bool(forKey: PrefKey.releaseOnLockAndSleep) }
    static var micShortcut: MicShortcut {
        MicShortcut(rawValue: UserDefaults.standard.string(forKey: PrefKey.micShortcut) ?? "") ?? PrefDefault.micShortcut
    }
    static var position: HUDPosition {
        HUDPosition(rawValue: UserDefaults.standard.string(forKey: PrefKey.position) ?? "") ?? PrefDefault.position
    }
    static var size: Double {
        let value = UserDefaults.standard.double(forKey: PrefKey.size)
        return value > 0 ? value : PrefDefault.size
    }
}
