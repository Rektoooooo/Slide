import AppKit
import Testing
@testable import Slide

/// Values measured on real devices with CoreAudio on 2026-11-28, plus a few constructed cases.
struct AudioOutputTests {
    private let blue: UInt32 = 0x626C_7565 // 'blue'
    private let usb: UInt32 = 0x7573_6220 // 'usb '
    private let hdmi: UInt32 = 0x6864_6D69 // 'hdmi'
    private let hdph: UInt32 = 0x6864_7068 // 'hdph'

    @Test func builtInSpeakersAsMeasured() {
        // MacBook Pro Speakers: transport 'bltn', data source 'ispk', terminal 0x301, model "Speaker".
        let output = AudioOutput.classify(transport: 0x626C_746E, dataSource: 0x6973_706B, terminalTypes: [0x301],
                                          modelUID: "Speaker", name: "MacBook Pro Speakers")
        #expect(output == .speakers)
    }

    @Test func builtInHeadphoneJack() {
        let output = AudioOutput.classify(transport: 0x626C_746E, dataSource: 0x6864_706E, terminalTypes: [0x301],
                                          modelUID: "Speaker", name: "MacBook Pro Speakers")
        #expect(output == .headphones)
    }

    @Test func airPodsPro3AsMeasured() {
        // A real AirPods Pro 3: transport 'blue', model "2027 4c", terminal 'hdph'.
        let output = AudioOutput.classify(transport: blue, dataSource: nil, terminalTypes: [hdph],
                                          modelUID: "2027 4c", name: "Test AirPods Pro")
        #expect(output == .airPods(.proGen3))
    }

    @Test func airPodsByProductID() {
        let cases: [(String, AirPodsModel)] = [("2024 4c", .pro), ("201b 4c", .gen4), ("200F 4C", .standard),
                                               ("2013 4c", .gen3), ("200e 4c", .proGen1), ("201f 4c", .max)]
        for (uid, model) in cases {
            // The name is deliberately unhelpful: the product ID decides.
            let output = AudioOutput.classify(transport: blue, dataSource: nil, terminalTypes: [hdph], modelUID: uid, name: "Buds")
            #expect(output == .airPods(model), "\(uid)")
        }
    }

    @Test func airPodsByNameWhenTheIDIsUnknown() {
        let unknown = "2fff 4c"
        #expect(AudioOutput.classify(transport: blue, dataSource: nil, terminalTypes: [hdph], modelUID: unknown,
                                     name: "Anna’s AirPods Max") == .airPods(.max))
        #expect(AudioOutput.classify(transport: blue, dataSource: nil, terminalTypes: [hdph], modelUID: unknown,
                                     name: "AirPods Pro") == .airPods(.pro))
        #expect(AudioOutput.classify(transport: blue, dataSource: nil, terminalTypes: [hdph], modelUID: nil,
                                     name: "Kitchen AirPods") == .airPods(.standard))
    }

    @Test func otherBluetoothHeadphones() {
        let output = AudioOutput.classify(transport: blue, dataSource: nil, terminalTypes: [hdph],
                                          modelUID: "0d58 54c", name: "WH-1000XM5")
        #expect(output == .headphones)
    }

    @Test func bluetoothSpeaker() {
        let output = AudioOutput.classify(transport: blue, dataSource: nil, terminalTypes: [0x7370_6B72],
                                          modelUID: nil, name: "Boom 3")
        #expect(output == .speakers)
    }

    @Test func usbFollowsTheTerminalType() {
        #expect(AudioOutput.classify(transport: usb, dataSource: nil, terminalTypes: [0x302], modelUID: nil, name: "DAC") == .headphones)
        #expect(AudioOutput.classify(transport: usb, dataSource: nil, terminalTypes: [0x402], modelUID: nil, name: "Headset") == .headphones)
        #expect(AudioOutput.classify(transport: usb, dataSource: nil, terminalTypes: [0x301], modelUID: nil, name: "Speakers") == .speakers)
        #expect(AudioOutput.classify(transport: usb, dataSource: nil, terminalTypes: [0x404], modelUID: nil, name: "Speakerphone") == .speakers)
    }

    @Test func hdmiIsSpeakers() {
        #expect(AudioOutput.classify(transport: hdmi, dataSource: nil, terminalTypes: [0x6864_6D69], modelUID: nil, name: "LG") == .speakers)
    }

    @Test func everyAirPodsSymbolExists() {
        for model in AirPodsModel.allCases {
            #expect(NSImage(systemSymbolName: model.symbol, accessibilityDescription: nil) != nil, "\(model.symbol)")
        }
    }
}
