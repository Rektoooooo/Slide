import Testing
@testable import Slide

/// Device names and UIDs are made up.
struct OutputDeviceTests {
    private func device(_ name: String, uid: String? = nil, transport: UInt32? = nil,
                        output: AudioOutput = .speakers) -> OutputDevice {
        OutputDevice(objectID: 1, uid: uid ?? name, name: name, transport: transport, output: output,
                     sampleRate: nil, volumeSettable: true)
    }

    @Test(arguments: [
        (48000.0, "48 kHz"), (44100.0, "44.1 kHz"), (88200.0, "88.2 kHz"), (96000.0, "96 kHz"),
        (192000.0, "192 kHz"), (22050.0, "22.05 kHz"), (8000.0, "8 kHz"),
    ])
    func sampleRateText(hertz: Double, expected: String) {
        #expect(SampleRateText.text(hertz) == expected)
    }

    @Test func sampleRateTextRejectsNonsense() {
        #expect(SampleRateText.text(nil) == nil)
        #expect(SampleRateText.text(0) == nil)
        #expect(SampleRateText.text(-44100) == nil)
        #expect(SampleRateText.text(.nan) == nil)
        #expect(SampleRateText.text(.infinity) == nil)
    }

    @Test func sampleRateTextUsesADotWhateverTheRegion() {
        #expect(SampleRateText.text(44100)?.contains(",") == false)
        #expect(OutputDevice(objectID: 1, uid: "a", name: "Studio Speakers", transport: nil, output: .speakers,
                             sampleRate: 44100, volumeSettable: true).sampleRateText == "44.1 kHz")
    }

    @Test func builtInComesFirstThenNameThenUID() {
        let builtIn = device("Zeta Built-in", uid: "builtin", transport: AudioOutput.Transport.builtIn)
        let a = device("studio speakers", uid: "b")
        let b = device("Studio Speakers", uid: "a")
        let c = device("Test Headphones", uid: "c")
        let expected = [builtIn, b, a, c]
        #expect(OutputDeviceList.sorted([c, a, builtIn, b]) == expected)
        #expect(OutputDeviceList.sorted([b, c, a, builtIn]) == expected)
        #expect(OutputDeviceList.sorted(expected.reversed()) == expected)
    }

    @Test func symbols() {
        #expect(device("Studio Speakers", transport: AudioOutput.Transport.hdmi).symbol == "display")
        #expect(device("Studio Speakers", transport: AudioOutput.Transport.displayPort).symbol == "display")
        #expect(device("Studio Speakers", transport: AudioOutput.Transport.airPlay).symbol == "airplayaudio")
        #expect(device("Built-in", transport: AudioOutput.Transport.builtIn).symbol == "laptopcomputer")
        #expect(device("AirPods Pro", transport: AudioOutput.Transport.bluetooth, output: .airPods(.pro)).symbol == "airpods.pro")
        #expect(device("Test Headphones", output: .headphones).symbol == "headphones")
    }

    @Test func bluetoothAddress() {
        let bluetooth = device("Test Headphones", uid: "00-00-00-00-00-01:output", transport: AudioOutput.Transport.bluetooth)
        #expect(bluetooth.bluetoothAddress == "00:00:00:00:00:01")
        #expect(bluetooth.info.bluetoothAddress == "00:00:00:00:00:01")
        let usb = device("Studio Speakers", uid: "00-00-00-00-00-01:output", transport: 0x7573_6220)
        #expect(usb.bluetoothAddress == nil)
    }

    @Test func infoCarriesTheUID() {
        let item = device("Studio Speakers", uid: "synthetic-uid")
        #expect(item.info.uid == "synthetic-uid")
        #expect(item.info.name == "Studio Speakers")
        #expect(item.id == "synthetic-uid")
    }
}
