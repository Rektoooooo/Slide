import AppKit
import Testing
@testable import Slide

/// The fixture copies the shape of `system_profiler SPBluetoothDataType -json` on macOS 27 (checked 2026-11-28),
/// including the non-breaking space some regions put before "%". Names and addresses are made up.
struct DeviceBatteryTests {
    private let fixture = """
    {
      "SPBluetoothDataType": [
        {
          "controller_properties": { "controller_address": "00:00:00:00:00:01" },
          "device_connected": [
            { "Test AirPods Pro": {
                "device_address": "AA:BB:CC:DD:EE:01",
                "device_batteryLevelLeft": "80\u{00A0}%",
                "device_batteryLevelRight": "95\u{00A0}%",
                "device_batteryLevelCase": "47\u{00A0}%",
                "device_minorType": "Headphones",
                "device_productID": "0x2027",
                "device_vendorID": "0x004C" } },
            { "Test Headphones": {
                "device_address": "AA:BB:CC:DD:EE:02",
                "device_batteryLevelMain": "60%",
                "device_minorType": "Headphones" } }
          ],
          "device_not_connected": [
            { "Test Keyboard": { "device_address": "AA:BB:CC:DD:EE:03" } }
          ]
        }
      ]
    }
    """

    private var data: Data { Data(fixture.utf8) }

    @Test func readsAirPodsBudsAndCase() {
        let battery = DeviceBattery.parse(json: data, address: "AA:BB:CC:DD:EE:01")
        #expect(battery == DeviceBattery(left: 80, right: 95, case: 47))
        #expect(battery?.buds == 80)
    }

    @Test func matchesCoreAudioStyleAddresses() {
        // CoreAudio writes Bluetooth addresses with dashes, in either case.
        #expect(DeviceBattery.parse(json: data, address: "aa-bb-cc-dd-ee-01")?.case == 47)
    }

    @Test func readsASingleBattery() {
        let battery = DeviceBattery.parse(json: data, address: "AA:BB:CC:DD:EE:02")
        #expect(battery?.single == 60)
        #expect(battery?.buds == 60)
        #expect(battery?.case == nil)
    }

    @Test func noBatteryOrUnknownDeviceIsNil() {
        #expect(DeviceBattery.parse(json: data, address: "AA:BB:CC:DD:EE:03") == nil)
        #expect(DeviceBattery.parse(json: data, address: "AA:BB:CC:DD:EE:99") == nil)
        #expect(DeviceBattery.parse(json: Data("not json".utf8), address: "AA:BB:CC:DD:EE:01") == nil)
    }

    @Test func budsUseTheLowerBud() {
        #expect(DeviceBattery(left: 30, right: 70).buds == 30)
        #expect(DeviceBattery(right: 70).buds == 70)
        #expect(DeviceBattery(case: 50).buds == nil)
    }

    @Test func bluetoothAddressFromDeviceUID() {
        #expect(DeviceBattery.bluetoothAddress(fromDeviceUID: "aa-bb-cc-dd-ee-01:output") == "AA:BB:CC:DD:EE:01")
        #expect(DeviceBattery.bluetoothAddress(fromDeviceUID: "BuiltInSpeakerDevice") == nil)
        #expect(DeviceBattery.bluetoothAddress(fromDeviceUID: nil) == nil)
    }

    @Test func bannerGlyphs() {
        let builtIn = AudioOutput.Transport.builtIn
        #expect(DeviceInfo(name: "", output: .airPods(.proGen3)).symbol == "airpods.pro.gen3")
        #expect(DeviceInfo(name: "", output: .headphones).symbol == "headphones")
        #expect(DeviceInfo(name: "", output: .speakers, transport: builtIn).symbol == "laptopcomputer")
        #expect(DeviceInfo(name: "", output: .speakers, transport: 0x6864_6D69).symbol == "hifispeaker.fill")
        #expect(DeviceInfo(name: "", output: .airPods(.max)).caseSymbol == nil)
        for symbol in AirPodsModel.allCases.compactMap(\.caseSymbol) + ["laptopcomputer", "hifispeaker.fill"] {
            #expect(NSImage(systemSymbolName: symbol, accessibilityDescription: nil) != nil, "\(symbol)")
        }
    }

    @Test func bannerRule() {
        #expect(BannerRule.shouldShow(enabled: true, onSpeakers: true, paused: false, output: .speakers))
        #expect(!BannerRule.shouldShow(enabled: true, onSpeakers: false, paused: false, output: .speakers))
        #expect(BannerRule.shouldShow(enabled: true, onSpeakers: false, paused: false, output: .airPods(.pro)))
        #expect(!BannerRule.shouldShow(enabled: false, onSpeakers: true, paused: false, output: .headphones))
        #expect(!BannerRule.shouldShow(enabled: true, onSpeakers: true, paused: true, output: .headphones))
    }
}
