import Testing
@testable import Slide

struct OnboardingTests {
    @Test func stepsRunInOrder() {
        #expect(OnboardingStep.welcome.previous == nil)
        #expect(OnboardingStep.welcome.next == .access)
        #expect(OnboardingStep.access.next == .look)
        #expect(OnboardingStep.extras.next == .done)
        #expect(OnboardingStep.done.next == nil)
        #expect(OnboardingStep.done.previous == .extras)
    }

    @Test func accessButtonsFollowThePermission() {
        let asking = OnboardingStep.access.primary(trusted: false, askedForAccess: false)
        #expect(asking == OnboardingButton(title: "Allow Access…", action: .requestAccess))
        // macOS shows its prompt only once; the button then opens the Accessibility pane.
        #expect(OnboardingStep.access.primary(trusted: false, askedForAccess: true).title == "Open System Settings")
        #expect(OnboardingStep.access.secondary(trusted: false) == OnboardingButton(title: "Later", action: .next))

        #expect(OnboardingStep.access.primary(trusted: true, askedForAccess: true) == OnboardingButton(title: "Continue", action: .next))
        #expect(OnboardingStep.access.secondary(trusted: true) == nil)
    }

    @Test func otherButtons() {
        #expect(OnboardingStep.welcome.primary(trusted: false, askedForAccess: false).title == "Get Started")
        #expect(OnboardingStep.welcome.secondary(trusted: false) == nil)
        #expect(OnboardingStep.look.primary(trusted: true, askedForAccess: false).action == .next)
        #expect(OnboardingStep.done.primary(trusted: true, askedForAccess: false) == OnboardingButton(title: "Done", action: .finish))
        #expect(OnboardingStep.done.secondary(trusted: true)?.action == .openSettings)
    }

    @Test func showsOnFirstLaunchOnly() {
        #expect(OnboardingLaunch.step(hasOnboarded: false, arguments: ["Slide"]) == .welcome)
        #expect(OnboardingLaunch.step(hasOnboarded: true, arguments: ["Slide"]) == nil)
    }

    @Test func launchArgumentOpensAStep() {
        #expect(OnboardingLaunch.step(hasOnboarded: true, arguments: ["Slide", "--onboarding", "extras"]) == .extras)
        #expect(OnboardingLaunch.step(hasOnboarded: true, arguments: ["Slide", "--onboarding"]) == .welcome)
        #expect(OnboardingLaunch.step(hasOnboarded: true, arguments: ["Slide", "--onboarding", "nope"]) == .welcome)
    }

    @Test func wallpaperOnlyFromUnguardedFolders() {
        let home = "/Users/test"
        #expect(WallpaperPolicy.canRead(path: "/System/Library/Desktop Pictures/Tahoe.heic", home: home))
        #expect(WallpaperPolicy.canRead(path: "/Library/Desktop Pictures/Custom.jpg", home: home))
        #expect(WallpaperPolicy.canRead(path: "/Users/test/Pictures/Trip/beach.jpg", home: home))
        #expect(WallpaperPolicy.canRead(path: "/Users/test/Library/Application Support/com.apple.mobileAssetDesktop/x.heic", home: home))

        #expect(!WallpaperPolicy.canRead(path: "/Users/test/Downloads/wall.png", home: home))
        #expect(!WallpaperPolicy.canRead(path: "/Users/test/Desktop/wall.png", home: home))
        #expect(!WallpaperPolicy.canRead(path: "/Users/test/Library/Mobile Documents/com~apple~CloudDocs/wall.png", home: home))
        #expect(!WallpaperPolicy.canRead(path: "/Volumes/Photos/wall.png", home: home))
        // No escaping an allowed folder with "..".
        #expect(!WallpaperPolicy.canRead(path: "/Users/test/Pictures/../Downloads/wall.png", home: home))
    }
}
