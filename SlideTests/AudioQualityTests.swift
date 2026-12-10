import Testing
@testable import Slide

struct AudioQualityTests {
    @Test func highStereoOnShowsTheModeAt48() {
        let badge = AudioQuality.badge(sampleRate: 48000, isBluetooth: true, highStereoOn: true)
        #expect(badge == QualityBadge(kind: .highStereo, text: "High Stereo · 48 kHz"))
    }

    @Test(arguments: [(16000.0, "16 kHz"), (24000.0, "24 kHz"), (8000.0, "8 kHz"), (44099.0, "44.1 kHz")])
    func bluetoothBelow44kIsCallQuality(hertz: Double, rate: String) {
        let badge = AudioQuality.badge(sampleRate: hertz, isBluetooth: true, highStereoOn: false)
        #expect(badge == QualityBadge(kind: .callQuality, text: "Call quality · \(rate)"))
    }

    @Test(arguments: [(44100.0, "44.1 kHz"), (48000.0, "48 kHz"), (96000.0, "96 kHz")])
    func bluetoothAtMusicRatesIsPlain(hertz: Double, rate: String) {
        #expect(AudioQuality.badge(sampleRate: hertz, isBluetooth: true, highStereoOn: false) == QualityBadge(kind: .plain, text: rate))
    }

    @Test func wiredLowRatesAreNotCallQuality() {
        #expect(AudioQuality.badge(sampleRate: 24000, isBluetooth: false, highStereoOn: false)
                == QualityBadge(kind: .plain, text: "24 kHz"))
        #expect(AudioQuality.badge(sampleRate: 48000, isBluetooth: false, highStereoOn: false)
                == QualityBadge(kind: .plain, text: "48 kHz"))
    }

    @Test func highStereoOnlyAppliesToBluetooth() {
        #expect(AudioQuality.badge(sampleRate: 48000, isBluetooth: false, highStereoOn: true)
                == QualityBadge(kind: .plain, text: "48 kHz"))
    }

    @Test func unknownRateHasNoBadgeUnlessHighStereo() {
        #expect(AudioQuality.badge(sampleRate: nil, isBluetooth: true, highStereoOn: false) == nil)
        #expect(AudioQuality.badge(sampleRate: 0, isBluetooth: false, highStereoOn: false) == nil)
        #expect(AudioQuality.badge(sampleRate: nil, isBluetooth: true, highStereoOn: true)?.kind == .highStereo)
    }

    @Test func everyStatusHasACaption() {
        let all: [QualityStatus] = [.off, .on, .waitingForPlaybackToStop, .blockedByAirband, .blockedByBluetoothHID,
                                    .idleReleased, .notAirPods]
        #expect(all.allSatisfy { !$0.panelCaption.isEmpty })
        #expect(QualityStatus.on.panelCaption == "48 kHz stereo, even while the mic is in use")
    }
}

struct IdleReleaseOptionTests {
    @Test func offersNeverAndTheFiveChoices() {
        #expect(IdleReleaseOption.minutes == [0, 5, 10, 15, 30])
        #expect(IdleReleaseOption.title(0) == "Never")
        #expect(IdleReleaseOption.title(15) == "15 minutes")
    }

    @Test func keepsAStoredValueThatIsNotAChoice() {
        #expect(IdleReleaseOption.options(including: 10) == [0, 5, 10, 15, 30])
        #expect(IdleReleaseOption.options(including: 7) == [0, 5, 7, 10, 15, 30])
    }
}
