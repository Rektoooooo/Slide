import AppKit
import Testing
@testable import Slide

struct PowerTests {
    private func state(onAC: Bool, level: Int = 80, charging: Bool = false, charged: Bool = false,
                       toFull: Int? = nil, toEmpty: Int? = nil, estimate: Int? = nil) -> PowerState {
        PowerState(onAC: onAC, level: level, isCharging: charging, isCharged: charged, minutesToFull: toFull,
                   minutesToEmpty: toEmpty, estimatedMinutesToEmpty: estimate)
    }

    @Test func onlyASourceChangeIsAnEvent() {
        let battery = state(onAC: false)
        let adapter = state(onAC: true, charging: true)
        #expect(PowerEvent.between(old: battery, new: adapter) == .pluggedIn)
        #expect(PowerEvent.between(old: adapter, new: battery) == .unplugged)
        // The first reading, and level or estimate changes, show nothing.
        #expect(PowerEvent.between(old: nil, new: adapter) == nil)
        #expect(PowerEvent.between(old: battery, new: state(onAC: false, level: 79, toEmpty: 120)) == nil)
    }

    @Test func phases() {
        #expect(state(onAC: true, charging: true).phase == .charging)
        // On the adapter, not charging: held at the charge limit.
        #expect(state(onAC: true).phase == .onHold)
        #expect(state(onAC: true, charged: true).phase == .charged)
        #expect(state(onAC: true, level: 100).phase == .charged)
        #expect(state(onAC: false, charging: true).phase == .onBattery)
    }

    @Test func chargingText() {
        let charging = state(onAC: true, charging: true, toFull: 85)
        #expect(charging.title == "Charging")
        #expect(charging.subtitle == "1 h 25 min until full")
        #expect(charging.symbol == "bolt.fill")
        #expect(state(onAC: true, charging: true).subtitle == "Calculating time to full")
        #expect(state(onAC: true).title == "Plugged In")
        #expect(state(onAC: true).subtitle == "Charging on hold")
        #expect(state(onAC: true, charged: true).subtitle == "Fully charged")
    }

    @Test func timeLeftPrefersMacOSThenTheEstimate() {
        #expect(state(onAC: false, toEmpty: 190, estimate: 120).subtitle == "3 h 10 min left")
        #expect(state(onAC: false, estimate: 180).subtitle == "About 3 h left")
        #expect(state(onAC: false).subtitle == "Calculating time left")
        #expect(state(onAC: false).title == "On Battery")
        #expect(state(onAC: false, level: 50).symbol == "battery.50percent")
    }

    @Test func formatting() {
        #expect(PowerTime.format(minutes: 190) == "3 h 10 min")
        #expect(PowerTime.format(minutes: 180) == "3 h")
        #expect(PowerTime.format(minutes: 45) == "45 min")
    }

    @Test func unknownValues() {
        #expect(PowerTime.valid(-1) == nil)
        #expect(PowerTime.valid(65535) == nil)
        #expect(PowerTime.valid(0) == nil)
        #expect(PowerTime.valid(nil) == nil)
        #expect(PowerTime.valid(95) == 95)
    }

    @Test func estimateFromTheCurrentDraw() {
        // 5100 mAh at 1700 mA: 3 h.
        #expect(PowerTime.estimate(remainingmAh: 5100, amperage: -1700) == 180)
        // 3 h 20 min rounds to the half hour.
        #expect(PowerTime.estimate(remainingmAh: 5000, amperage: -1500) == 210)
        // Under an hour: to the 5 minutes.
        #expect(PowerTime.estimate(remainingmAh: 700, amperage: -1000) == 40)
        // No draw, charging, or an implausibly small draw: no estimate.
        #expect(PowerTime.estimate(remainingmAh: 5000, amperage: 0) == nil)
        #expect(PowerTime.estimate(remainingmAh: 5000, amperage: 800) == nil)
        #expect(PowerTime.estimate(remainingmAh: 5000, amperage: -100) == nil)
    }

    @Test func everyPowerSymbolExists() {
        for pluggedIn in [true, false] {
            let symbol = PowerState.sample(pluggedIn: pluggedIn).symbol
            #expect(NSImage(systemSymbolName: symbol, accessibilityDescription: nil) != nil, "\(symbol)")
        }
        for symbol in [state(onAC: true).symbol, state(onAC: true, charged: true).symbol] {
            #expect(NSImage(systemSymbolName: symbol, accessibilityDescription: nil) != nil, "\(symbol)")
        }
    }
}
