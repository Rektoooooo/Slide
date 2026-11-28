import Foundation

/// The welcome window's steps, in order.
enum OnboardingStep: Int, CaseIterable, Sendable {
    case welcome
    case access
    case look
    case extras
    case done

    var next: OnboardingStep? { OnboardingStep(rawValue: rawValue + 1) }
    var previous: OnboardingStep? { OnboardingStep(rawValue: rawValue - 1) }

    /// The step named on the command line (`--onboarding look`), for testing.
    init?(argument: String) {
        switch argument {
        case "welcome": self = .welcome
        case "access": self = .access
        case "look": self = .look
        case "extras": self = .extras
        case "done": self = .done
        default: return nil
        }
    }

    /// The button on the right of the bottom bar.
    func primary(trusted: Bool, askedForAccess: Bool) -> OnboardingButton {
        switch self {
        case .welcome: OnboardingButton(title: "Get Started", action: .next)
        case .access where !trusted:
            OnboardingButton(title: askedForAccess ? "Open System Settings" : "Allow Access…", action: .requestAccess)
        case .access, .look, .extras: OnboardingButton(title: "Continue", action: .next)
        case .done: OnboardingButton(title: "Done", action: .finish)
        }
    }

    /// The quieter button next to it, if the step has one.
    func secondary(trusted: Bool) -> OnboardingButton? {
        switch self {
        case .access where !trusted: OnboardingButton(title: "Later", action: .next)
        case .done: OnboardingButton(title: "Open Settings", action: .openSettings)
        default: nil
        }
    }
}

struct OnboardingButton: Equatable, Sendable {
    var title: String
    var action: OnboardingAction
}

enum OnboardingAction: Equatable, Sendable {
    case next
    case requestAccess
    case finish
    case openSettings
}

enum OnboardingLaunch {
    /// The step to open the welcome window at when Slide launches, or nil to not show it: on the first launch, or
    /// at the step `--onboarding <step>` names (any unknown name opens the first step).
    static func step(hasOnboarded: Bool, arguments: [String]) -> OnboardingStep? {
        if let index = arguments.firstIndex(of: "--onboarding") {
            let name = arguments.indices.contains(index + 1) ? arguments[index + 1] : ""
            return OnboardingStep(argument: name) ?? .welcome
        }
        return hasOnboarded ? nil : .welcome
    }
}

enum WallpaperPolicy {
    /// Whether the wallpaper file can be read without a privacy prompt. macOS guards Desktop, Documents, Downloads,
    /// iCloud Drive and other volumes; the welcome window opens on the first launch, so it must not raise one there.
    /// Allowed: the system's own wallpapers and the user's Library and Pictures.
    static func canRead(path: String, home: String) -> Bool {
        let path = (path as NSString).standardizingPath
        let home = (home as NSString).standardizingPath
        if path.hasPrefix(home + "/Library/Mobile Documents/") { return false }
        let allowed = ["/System/Library/", "/Library/", home + "/Library/", home + "/Pictures/"]
        return allowed.contains { path.hasPrefix($0) }
    }
}
