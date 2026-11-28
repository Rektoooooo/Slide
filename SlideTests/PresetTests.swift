import Foundation
import Testing
@testable import Slide

struct PresetTests {
    @Test func presetsAreDistinct() {
        #expect(Set(PillPreset.allCases.map(\.look)).count == PillPreset.allCases.count)
    }

    @Test func matchingFindsEachPreset() {
        for preset in PillPreset.allCases {
            #expect(PillPreset.matching(preset.look) == preset)
        }
    }

    @Test func customCombinationMatchesNothing() {
        #expect(PillPreset.matching(PillLook(glass: .clear, contrast: 5, bordered: false, showValue: false)) == nil)
    }

    @Test func defaultsMatchSmoked() {
        let defaults = PillLook(glass: PrefDefault.glass, contrast: PrefDefault.contrast,
                                bordered: PrefDefault.bordered, showValue: PrefDefault.showValue)
        #expect(PillPreset.matching(defaults) == .smoked)
    }

    /// The click path: applying a preset writes settings that read back as that preset. Uses a throwaway suite, so
    /// the app-hosted tests never touch the real settings.
    @Test func applyThenMatchRoundTrips() throws {
        let name = "SlideTests.\(UUID().uuidString)"
        let suite = try #require(UserDefaults(suiteName: name))
        defer { suite.removePersistentDomain(forName: name) }

        for preset in PillPreset.allCases {
            preset.apply(to: suite)
            let look = PillLook(
                glass: GlassStyle(rawValue: suite.string(forKey: PrefKey.glass) ?? "") ?? .regular,
                contrast: suite.integer(forKey: PrefKey.contrast),
                bordered: suite.bool(forKey: PrefKey.bordered),
                showValue: suite.bool(forKey: PrefKey.showValue))
            #expect(PillPreset.matching(look) == preset)
        }
    }
}
