import Testing
@testable import Slide

/// Synthetic values only.
struct ListeningModeTests {
    @Test func rawValuesFollowTheProperty() {
        #expect(ListeningMode(rawValue: 3) == .transparency)
        #expect(ListeningMode(rawValue: 2) == .noiseCancellation)
        #expect(ListeningMode(rawValue: 4) == .adaptive)
        #expect(ListeningMode(rawValue: 1) == .off)
        #expect(ListeningMode(rawValue: 0) == nil)
        #expect(ListeningMode(rawValue: 5) == nil)
    }

    /// Mask 7 with Transparency on: what AirPods Pro 3 report, and the three modes their menu shows.
    @Test func offersTheThreeModesInMenuOrder() {
        #expect(ListeningMode.offered(supportedMask: 7, current: .transparency) == [.transparency, .adaptive, .noiseCancellation])
    }

    @Test func offersOffOnlyWhileInIt() {
        #expect(!ListeningMode.offered(supportedMask: 7, current: .adaptive).contains(.off))
        #expect(ListeningMode.offered(supportedMask: 7, current: .off) == [.off, .transparency, .adaptive, .noiseCancellation])
    }

    @Test func leavesOutModesTheMaskDoesNotHave() {
        // Noise Cancellation and Transparency only (no Adaptive).
        #expect(ListeningMode.offered(supportedMask: 3, current: .noiseCancellation) == [.transparency, .noiseCancellation])
    }

    @Test func alwaysOffersTheCurrentMode() {
        #expect(ListeningMode.offered(supportedMask: 3, current: .adaptive) == [.transparency, .adaptive, .noiseCancellation])
    }

    @Test func missingMaskOffersTheThree() {
        #expect(ListeningMode.offered(supportedMask: nil, current: nil) == [.transparency, .adaptive, .noiseCancellation])
        #expect(ListeningMode.offered(supportedMask: 0, current: .transparency) == [.transparency, .adaptive, .noiseCancellation])
    }
}
