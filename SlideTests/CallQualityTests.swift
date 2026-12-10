import Testing
@testable import Slide

/// Device and app names are made up.
struct CallQualityTests {
    private func input(_ name: String, transport: UInt32?) -> InputDevice {
        InputDevice(objectID: 1, uid: name, name: name, transport: transport)
    }

    private let builtIn = AudioOutput.Transport.builtIn
    private let usb = AudioOutput.Transport.usb
    private let bluetooth = AudioOutput.Transport.bluetooth

    @Test func prefersBuiltInThenUSBThenAnyOtherNonBluetooth() {
        let pods = input("Test Pods", transport: bluetooth)
        let desk = input("Desk Mic", transport: usb)
        let mac = input("Test Built-in", transport: builtIn)
        let virtual = input("Virtual", transport: nil)
        #expect(CallQuality.restoreInput(from: [pods, desk, mac, virtual]) == mac)
        #expect(CallQuality.restoreInput(from: [pods, virtual, desk]) == desk)
        #expect(CallQuality.restoreInput(from: [pods, virtual]) == virtual)
    }

    @Test func noRestoreInputWhenOnlyBluetooth() {
        #expect(CallQuality.restoreInput(from: [input("Test Pods", transport: bluetooth)]) == nil)
        #expect(CallQuality.restoreInput(from: [input("Test Pods LE", transport: AudioOutput.Transport.bluetoothLE)]) == nil)
        #expect(CallQuality.restoreInput(from: []) == nil)
    }

    @Test func usageCaptions() {
        #expect(CallQuality.usageCaption(names: []) == "An app is using the AirPods mic.")
        #expect(CallQuality.usageCaption(names: ["Chatty"]) == "Chatty is using the AirPods mic.")
        #expect(CallQuality.usageCaption(names: ["Chatty", "Meetly"]) == "Chatty and Meetly are using the AirPods mic.")
        #expect(CallQuality.usageCaption(names: ["Chatty", "Meetly", "Recorder"]) == "Chatty and 2 other apps are using the AirPods mic.")
    }

    @Test func repeatedNamesCountOnce() {
        #expect(CallQuality.usageCaption(names: ["Chatty", "Chatty"]) == "Chatty is using the AirPods mic.")
        #expect(CallQuality.usageCaption(names: ["Chatty", "Meetly", "Chatty", "Recorder"]) == "Chatty and 2 other apps are using the AirPods mic.")
    }

    @Test func stillUsingCaption() {
        #expect(CallQuality.stillUsingCaption(names: ["Chatty", "Meetly"]) == "Chatty is still using the AirPods mic.")
        #expect(CallQuality.stillUsingCaption(names: []) == "An app is still using the AirPods mic.")
    }

    // MARK: Naming the process (made-up pids, names and bundle IDs)

    @Test func helperIsNamedAfterTheAppThatLaunchedIt() {
        let apps: [Int32: (name: String?, regular: Bool)] = [20: ("Tunely", true), 21: (nil, false)]
        let parents: [Int32: Int32] = [21: 20, 20: 1]
        #expect(MicUsers.name(for: 21, bundleID: "com.example.tunely.helper", app: { apps[$0] }, parent: { parents[$0] })
                == "Tunely")
    }

    @Test func aRegularAppKeepsItsOwnName() {
        #expect(MicUsers.name(for: 5, bundleID: "com.example.chatty", app: { $0 == 5 ? ("Chatty", true) : nil },
                              parent: { _ in 1 }) == "Chatty")
    }

    @Test func aServiceLaunchedByLaunchdKeepsItsOwnName() {
        #expect(MicUsers.name(for: 40, bundleID: "com.example.audio.service",
                              app: { $0 == 40 ? ("Example Audio", false) : nil }, parent: { _ in 1 }) == "Example Audio")
    }

    @Test func withoutAnAppTheBundleIDNamesIt() {
        #expect(MicUsers.name(for: 30, bundleID: "com.example.sidebar-browser.helper", app: { _ in nil },
                              parent: { _ in 1 }) == "sidebar-browser")
        #expect(MicUsers.name(for: 31, bundleID: "com.example.player", app: { _ in nil }, parent: { _ in nil }) == "player")
        #expect(MicUsers.name(for: 32, bundleID: nil, app: { _ in nil }, parent: { _ in nil }) == "pid 32")
    }

    @Test func aParentLoopStops() {
        #expect(MicUsers.name(for: 50, bundleID: "com.example.loop", app: { _ in nil },
                              parent: { $0 == 50 ? 51 : 50 }) == "loop")
    }
}
