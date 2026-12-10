import Testing
@testable import Slide

struct LevelMeterTests {
    @Test func silenceAndNonsenseSitAtZero() {
        #expect(LevelMeter.position(peak: 0) == 0)
        #expect(LevelMeter.position(peak: -1) == 0)
        #expect(LevelMeter.position(peak: .nan) == 0)
        #expect(LevelMeter.position(peak: 0.0001) == 0) // -80 dB, under the floor
    }

    @Test func fullScaleIsOneAndHalfAmplitudeIsAboutMinusSixDB() {
        #expect(LevelMeter.position(peak: 1) == 1)
        #expect(LevelMeter.position(peak: 4) == 1)
        #expect(abs(LevelMeter.position(peak: 0.5) - (60 - 6.02) / 60) < 0.001)
        #expect(abs(LevelMeter.position(peak: 0.001) - 0) < 0.001) // exactly -60 dB
    }

    @Test func attackIsFasterThanRelease() {
        let up = LevelMeter.smooth(previous: 0, target: 1)
        let down = LevelMeter.smooth(previous: 1, target: 0)
        #expect(up == LevelMeter.attack)
        #expect(1 - down == LevelMeter.release)
        #expect(up > 1 - down)
    }

    @Test func settlesOnTheTargetWithoutOvershoot() {
        var level = 0.0
        for _ in 0..<60 { level = LevelMeter.smooth(previous: level, target: 0.6) }
        #expect(abs(level - 0.6) < 0.001)
        for _ in 0..<80 { level = LevelMeter.smooth(previous: level, target: 0.2) }
        #expect(abs(level - 0.2) < 0.001)
        #expect(LevelMeter.smooth(previous: 0.3, target: 0.3) == 0.3)
    }
}
