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
}
