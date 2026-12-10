import Testing
@testable import Slide

/// Device names and UIDs are made up.
struct InputDeviceTests {
    private func input(_ name: String, uid: String? = nil, transport: UInt32? = nil) -> InputDevice {
        InputDevice(objectID: 1, uid: uid ?? name, name: name, transport: transport)
    }

    @Test func builtInComesFirstThenNameThenUID() {
        let builtIn = input("Zeta Built-in", uid: "builtin", transport: AudioOutput.Transport.builtIn)
        let a = input("studio mic", uid: "b")
        let b = input("Studio Mic", uid: "a")
        let c = input("Test Headset", uid: "c")
        #expect(InputDeviceList.sorted([c, a, builtIn, b]) == [builtIn, b, a, c])
    }

    @Test func symbolFollowsTheTransport() {
        #expect(InputDeviceList.symbol(transport: AudioOutput.Transport.builtIn, name: "Built-in Mic") == "mic")
        #expect(InputDeviceList.symbol(transport: AudioOutput.Transport.usb, name: "Desk Mic") == "mic.fill")
        #expect(InputDeviceList.symbol(transport: AudioOutput.Transport.bluetooth, name: "Test AirPods Pro") == "airpods.pro")
        #expect(InputDeviceList.symbol(transport: AudioOutput.Transport.bluetoothLE, name: "Test Headset") == "headphones")
        #expect(InputDeviceList.symbol(transport: nil, name: "Virtual Mic") == "mic")
    }

    @Test func onlyBluetoothInputsAreBluetooth() {
        #expect(input("A", transport: AudioOutput.Transport.bluetooth).isBluetooth)
        #expect(input("A", transport: AudioOutput.Transport.bluetoothLE).isBluetooth)
        #expect(!input("A", transport: AudioOutput.Transport.usb).isBluetooth)
        #expect(!input("A").isBluetooth)
    }
}
