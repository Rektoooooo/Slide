import Testing
@testable import Slide

@Suite("Changes from the Sound panel")
struct PanelChangeGuardTests {
    /// `#expect` can't call a mutating method on a local, so the call happens here.
    private func take(_ changes: inout PanelChangeGuard, uid: String?, at now: Double) -> Bool {
        changes.takeOutput(uid: uid, at: now)
    }

    @Test func quietByDefault() {
        var changes = PanelChangeGuard()
        #expect(!changes.quietsVolume(at: 100))
        #expect(take(&changes, uid: "studio-speakers", at: 100) == false)
    }

    @Test func volumeEchoIsQuietBriefly() {
        var changes = PanelChangeGuard()
        changes.volumeSet(at: 100)
        #expect(changes.quietsVolume(at: 100))
        #expect(changes.quietsVolume(at: 100.9))
        #expect(!changes.quietsVolume(at: 101))
    }

    @Test func eachWriteExtendsTheWindow() {
        var changes = PanelChangeGuard()
        changes.volumeSet(at: 100)
        changes.volumeSet(at: 100.8)
        #expect(changes.quietsVolume(at: 101.5))
        #expect(!changes.quietsVolume(at: 101.8))
    }

    @Test func requestedOutputIsTakenOnce() {
        var changes = PanelChangeGuard()
        changes.outputRequested(uid: "00-00-00-00-00-01:output", at: 100)
        #expect(take(&changes, uid: "00-00-00-00-00-01:output", at: 102.5) == true)
        // The next switch to the same device is the user's own.
        #expect(take(&changes, uid: "00-00-00-00-00-01:output", at: 103) == false)
    }

    @Test func landingKeepsTheNewDevicesVolumeQuiet() {
        var changes = PanelChangeGuard()
        changes.outputRequested(uid: "test-headphones", at: 100)
        #expect(!changes.quietsVolume(at: 103))
        #expect(take(&changes, uid: "test-headphones", at: 103) == true)
        #expect(changes.quietsVolume(at: 103.5))
        #expect(!changes.quietsVolume(at: 104.1))
    }

    @Test func anotherDeviceIsNotTheRequest() {
        var changes = PanelChangeGuard()
        changes.outputRequested(uid: "test-headphones", at: 100)
        #expect(take(&changes, uid: "studio-speakers", at: 100.5) == false)
        #expect(take(&changes, uid: nil, at: 100.6) == false)
        // The request still stands for the device it named.
        #expect(take(&changes, uid: "test-headphones", at: 101) == true)
    }

    @Test func requestExpires() {
        var changes = PanelChangeGuard()
        changes.outputRequested(uid: "test-headphones", at: 100)
        #expect(take(&changes, uid: "test-headphones", at: 105) == false)
        #expect(take(&changes, uid: "test-headphones", at: 105.1) == false)
    }

    @Test func newerRequestReplacesOlder() {
        var changes = PanelChangeGuard()
        changes.outputRequested(uid: "studio-speakers", at: 100)
        changes.outputRequested(uid: "test-headphones", at: 100.2)
        #expect(take(&changes, uid: "studio-speakers", at: 100.5) == false)
        #expect(take(&changes, uid: "test-headphones", at: 100.6) == true)
    }
}
