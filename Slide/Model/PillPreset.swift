import Foundation

/// The settings that make up the pill's look, compared as a whole to tell which preset is active.
struct PillLook: Hashable, Sendable {
    var glass: GlassStyle
    var contrast: Int
    var bordered: Bool
    var showValue: Bool
}

/// One-click looks for the pill. Each sets Glass, Contrast, Bordered and Show value together; Size stays as it is.
enum PillPreset: String, CaseIterable, Identifiable, Sendable {
    case frosted
    case smoked
    case midnight
    case clear
    case minimal

    var id: String { rawValue }

    var title: String {
        switch self {
        case .frosted: "Frosted"
        case .smoked: "Smoked"
        case .midnight: "Midnight"
        case .clear: "Clear"
        case .minimal: "Minimal"
        }
    }

    var look: PillLook {
        switch self {
        case .frosted: PillLook(glass: .regular, contrast: 2, bordered: true, showValue: true)
        // The defaults, so a fresh install starts on a preset.
        case .smoked: PillLook(glass: .regular, contrast: 3, bordered: true, showValue: true)
        case .midnight: PillLook(glass: .regular, contrast: 5, bordered: false, showValue: true)
        case .clear: PillLook(glass: .clear, contrast: 2, bordered: true, showValue: true)
        case .minimal: PillLook(glass: .regular, contrast: 3, bordered: false, showValue: false)
        }
    }

    /// The preset these settings make up, or nil for a custom combination.
    static func matching(_ look: PillLook) -> PillPreset? {
        allCases.first { $0.look == look }
    }

    /// Writes the preset's settings into `defaults` (the app passes `.standard`; tests pass a throwaway suite).
    func apply(to defaults: UserDefaults) {
        defaults.set(look.glass.rawValue, forKey: PrefKey.glass)
        defaults.set(look.contrast, forKey: PrefKey.contrast)
        defaults.set(look.bordered, forKey: PrefKey.bordered)
        defaults.set(look.showValue, forKey: PrefKey.showValue)
    }
}
