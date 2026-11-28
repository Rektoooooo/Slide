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
        ])
    }

    static var paused: Bool { UserDefaults.standard.bool(forKey: PrefKey.paused) }
    static var clickDrag: Bool { UserDefaults.standard.bool(forKey: PrefKey.clickDrag) }
    static var minimize: Bool { UserDefaults.standard.bool(forKey: PrefKey.minimize) }
    static var minimizeAfter: Int { max(1, UserDefaults.standard.integer(forKey: PrefKey.minimizeAfter)) }
    static var brightnessHUD: Bool { UserDefaults.standard.bool(forKey: PrefKey.brightnessHUD) }
    static var size: Double {
        let value = UserDefaults.standard.double(forKey: PrefKey.size)
        return value > 0 ? value : PrefDefault.size
    }
}
