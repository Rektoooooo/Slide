import Testing
@testable import Slide

struct LevelTests {
    // MARK: Key decoding

    /// data1 as macOS builds it: key code << 16, state << 8, repeat in bit 0.
    private func data1(key: Int, state: Int, repeat isRepeat: Bool = false) -> Int {
        (key << 16) | (state << 8) | (isRepeat ? 1 : 0)
    }

    @Test func decodesKeyDown() {
        let event = MediaKeyEvent.decode(data1: data1(key: 0, state: 0xA))
        #expect(event == MediaKeyEvent(key: .soundUp, isDown: true, isRepeat: false))
    }

    @Test func decodesKeyUpAndRepeat() {
        #expect(MediaKeyEvent.decode(data1: data1(key: 7, state: 0xB))?.isDown == false)
        #expect(MediaKeyEvent.decode(data1: data1(key: 1, state: 0xA, repeat: true))?.isRepeat == true)
    }

    @Test(arguments: [(0, MediaKey.soundUp), (1, .soundDown), (7, .mute), (2, .brightnessUp), (3, .brightnessDown)])
    func decodesAllHandledKeys(code: Int, key: MediaKey) {
        #expect(MediaKeyEvent.decode(data1: data1(key: code, state: 0xA))?.key == key)
    }

    @Test func ignoresOtherKeysAndStates() {
        #expect(MediaKeyEvent.decode(data1: data1(key: 16, state: 0xA)) == nil) // play/pause
        #expect(MediaKeyEvent.decode(data1: data1(key: 0, state: 0x5)) == nil)
    }

    // MARK: Steps

    @Test func coarseStepsSnapToSixteenths() {
        #expect(Level.step(0, .up, fine: false) == 1.0 / 16)
        #expect(Level.step(0.43, .up, fine: false) == 7.0 / 16)
        #expect(Level.step(0.43, .down, fine: false) == 6.0 / 16)
        #expect(Level.step(7.0 / 16, .up, fine: false) == 8.0 / 16)
        #expect(Level.step(7.0 / 16, .down, fine: false) == 6.0 / 16)
    }

    @Test func gridValuesFromFloat32StayOnGrid() {
        let noisy = Double(Float32(7.0 / 16)) + 1e-8
        #expect(Level.step(noisy, .up, fine: false) == 8.0 / 16)
        #expect(Level.step(noisy, .down, fine: false) == 6.0 / 16)
    }

    @Test func fineStepsUseSixtyFourths() {
        #expect(Level.step(0.5, .up, fine: true) == 33.0 / 64)
        #expect(Level.step(0.5, .down, fine: true) == 31.0 / 64)
        #expect(Level.step(0.43, .up, fine: true) == 28.0 / 64)
    }

    @Test func stepsClamp() {
        #expect(Level.step(1, .up, fine: false) == 1)
        #expect(Level.step(0, .down, fine: false) == 0)
        #expect(Level.step(63.0 / 64, .up, fine: true) == 1)
        #expect(Level.step(1.5, .down, fine: false) == 15.0 / 16)
        #expect(Level.clamp(-0.2) == 0)
        #expect(Level.clamp(1.2) == 1)
    }

    // MARK: Rubber band

    @Test func rubberBandTriggersOnlyPastTheEnds() {
        #expect(RubberBand.triggers(level: 1, direction: .up))
        #expect(RubberBand.triggers(level: 0, direction: .down))
        #expect(!RubberBand.triggers(level: 1, direction: .down))
        #expect(!RubberBand.triggers(level: 0, direction: .up))
        #expect(!RubberBand.triggers(level: 0.5, direction: .up))
        #expect(RubberBand.triggers(level: Double(Float32(1)), direction: .up))
    }

    // MARK: Minimize

    @Test func minimizesAfterNChanges() {
        var counter = MinimizeCounter(threshold: 4)
        for _ in 0..<4 {
            counter.registerChange()
            #expect(!counter.isMinimized)
        }
        counter.registerChange()
        #expect(counter.isMinimized)
    }

    @Test func resetStartsOver() {
        var counter = MinimizeCounter(threshold: 1)
        counter.registerChange()
        counter.registerChange()
        #expect(counter.isMinimized)
        counter.reset()
        #expect(!counter.isMinimized)
        #expect(counter.count == 0)
    }

    // MARK: Icons

    @Test func iconsFollowStateAndLevel() {
        #expect(PillIcon.symbol(kind: .volume, level: 0.5, muted: true, output: .headphones) == "speaker.slash.fill")
        #expect(PillIcon.symbol(kind: .volume, level: 0.5, muted: true, output: .airPods(.pro)) == "speaker.slash.fill")
        #expect(PillIcon.symbol(kind: .volume, level: 0.5, muted: false, output: .headphones) == "headphones")
        #expect(PillIcon.symbol(kind: .volume, level: 0.5, muted: false, output: .airPods(.proGen3)) == "airpods.pro.gen3")
        #expect(PillIcon.symbol(kind: .volume, level: 0.5, muted: false, output: .airPods(.max)) == "airpods.max")
        #expect(PillIcon.symbol(kind: .volume, level: 0, muted: false, output: .speakers) == "speaker.fill")
        #expect(PillIcon.symbol(kind: .volume, level: 0.2, muted: false, output: .speakers) == "speaker.wave.1.fill")
        #expect(PillIcon.symbol(kind: .volume, level: 0.5, muted: false, output: .speakers) == "speaker.wave.2.fill")
        #expect(PillIcon.symbol(kind: .volume, level: 0.9, muted: false, output: .speakers) == "speaker.wave.3.fill")
        #expect(PillIcon.symbol(kind: .brightness, level: 0.2, muted: false, output: .airPods(.pro)) == "sun.min.fill")
        #expect(PillIcon.symbol(kind: .brightness, level: 0.7, muted: false, output: .speakers) == "sun.max.fill")
    }
}
