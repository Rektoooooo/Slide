import Testing
@testable import Slide

struct LowBatteryTests {
    @Test func alertsAtTwentyThenTen() {
        var tracker = LowBatteryTracker()
        #expect(tracker.check(level: 60) == nil)
        #expect(tracker.check(level: 21) == nil)
        #expect(tracker.check(level: 20) == 20)
        #expect(tracker.check(level: 18) == nil)
        #expect(tracker.check(level: 10) == 10)
        #expect(tracker.check(level: 4) == nil)
    }

    @Test func aBigDropAlertsOnceForTheLowestThreshold() {
        var tracker = LowBatteryTracker()
        #expect(tracker.check(level: 8) == 10)
        #expect(tracker.check(level: 15) == nil)
    }

    @Test func hoveringAroundTwentyDoesNotRepeat() {
        var tracker = LowBatteryTracker()
        #expect(tracker.check(level: 20) == 20)
        #expect(tracker.check(level: 22) == nil)
        #expect(tracker.check(level: 19) == nil)
    }

    @Test func rearmsAboveTwentyFive() {
        var tracker = LowBatteryTracker()
        #expect(tracker.check(level: 20) == 20)
        #expect(tracker.check(level: 90) == nil)
        #expect(tracker.check(level: 20) == 20)
    }

    @Test func connectingWhileLowDoesNotAlertAgain() {
        var tracker = LowBatteryTracker()
        tracker.seed(level: 15)
        #expect(tracker.check(level: 14) == nil)
        #expect(tracker.check(level: 9) == 10)
        tracker.seed(level: 80)
        #expect(tracker.check(level: 20) == 20)
    }
}
