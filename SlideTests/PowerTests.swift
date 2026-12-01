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
        // Right after plugging in, IOKit's flag still says not charging: below the target it's charging anyway.
        #expect(state(onAC: true, level: 60).phase == .charging)
        var limited = state(onAC: true, level: 60)
        limited.chargeLimit = 80
        #expect(limited.phase == .charging)
        // At the charge limit and not charging: held.
        limited.level = 80
        #expect(limited.phase == .onHold)
        #expect(state(onAC: true, charged: true).phase == .charged)
        #expect(state(onAC: true, level: 100).phase == .charged)
        #expect(state(onAC: false, charging: true).phase == .onBattery)
    }

    @Test func hasTime() {
        #expect(!state(onAC: true, level: 60).hasTime)
        #expect(state(onAC: true, level: 60, toFull: 90).hasTime)
        var limited = state(onAC: true, level: 60)
        limited.chargeLimit = 80
        #expect(!limited.hasTime)
        limited.estimatedMinutesToLimit = 20
        #expect(limited.hasTime)
        #expect(!state(onAC: false).hasTime)
        #expect(state(onAC: false, estimate: 300).hasTime)
    }

    @Test func chargingText() {
        let charging = state(onAC: true, charging: true, toFull: 85)
        #expect(charging.title == "Charging")
        #expect(charging.subtitle == "1 h 25 min until full")
        #expect(charging.symbol == "bolt.fill")
        #expect(state(onAC: true, charging: true).subtitle == "Calculating time to full")
        var held = state(onAC: true, level: 70)
        held.chargeLimit = 70
        #expect(held.title == "Plugged In")
        #expect(held.subtitle == "Held at your 70 % limit")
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

    @Test func chargingToALimit() {
        var charging = state(onAC: true, level: 50, charging: true, toFull: 77)
        charging.chargeLimit = 80
        charging.estimatedMinutesToLimit = 20
        // The battery's time to full counts to 100 %: under a limit, the time to the limit shows instead.
        #expect(charging.subtitle == "About 20 min until 80 %")
        charging.estimatedMinutesToLimit = nil
        #expect(charging.subtitle == "Charging to 80 %")
        // A 100 % limit is no limit.
        charging.chargeLimit = 100
        #expect(charging.subtitle == "1 h 17 min until full")

        var held = state(onAC: true, level: 80)
        held.chargeLimit = 80
        #expect(held.title == "Plugged In")
        #expect(held.subtitle == "Held at your 80 % limit")
    }

    @Test func estimateToTheLimit() {
        // 3152 of 6418 mAh, charging at 5690 mA, to 80 %: (5134 - 3152) / 5690 h = 21 min, to the 5 minutes.
        #expect(PowerTime.estimateToCharge(currentmAh: 3152, fullmAh: 6418, targetPercent: 80, amperage: 5690) == 20)
        // Already there, not charging, or no capacity: nothing.
        #expect(PowerTime.estimateToCharge(currentmAh: 5200, fullmAh: 6418, targetPercent: 80, amperage: 5690) == nil)
        #expect(PowerTime.estimateToCharge(currentmAh: 3152, fullmAh: 6418, targetPercent: 80, amperage: 0) == nil)
        #expect(PowerTime.estimateToCharge(currentmAh: 3152, fullmAh: 0, targetPercent: 80, amperage: 5690) == nil)
        // Almost there still says at least 5 minutes.
        #expect(PowerTime.estimateToCharge(currentmAh: 5100, fullmAh: 6418, targetPercent: 80, amperage: 5690) == 5)
    }

    @Test func chargeLimitFromPowerdsArchive() throws {
        func archive(_ policy: [String: Any]) throws -> Data {
            let root: [String: Any] = ["$archiver": "NSKeyedArchiver", "$version": 100000,
                                       "$objects": ["$null", policy, "manualChargeLimit"]]
            return try PropertyListSerialization.data(fromPropertyList: root, format: .binary, options: 0)
        }
        #expect(ChargeLimit.parse(policies: try archive(["soclimit": 80, "terminated": false, "drain": true])) == 80)
        #expect(ChargeLimit.parse(policies: try archive(["soclimit": 80, "terminated": true])) == nil)
        #expect(ChargeLimit.parse(policies: try archive(["reason": "other"])) == nil)
        #expect(ChargeLimit.parse(policies: Data("not a plist".utf8)) == nil)
    }

    private func reading(onAC: Bool, level: Int = 64, charging: Bool = false, amperage: Int, timeToFull: Int? = -1,
                         timeToEmpty: Int? = -1, gaugeToFull: Int? = 65535) -> PowerReading {
        PowerReading(onAC: onAC, level: level, isCharging: charging, isCharged: false, timeToFull: timeToFull,
                     timeToEmpty: timeToEmpty,
                     gauge: BatteryGauge(remainingmAh: 4100, fullmAh: 6418, amperage: amperage, minutesToFull: gaugeToFull))
    }

    @Test func learnsSettledCurrents() {
        var rates = PowerRates()
        rates.learn(reading(onAC: true, charging: true, amperage: 5600))
        #expect(rates.chargingmA == 5600)
        // A running average, so one odd reading doesn't swing it.
        rates.learn(reading(onAC: true, charging: true, amperage: 4600))
        #expect(rates.chargingmA == 5300)
        rates.learn(reading(onAC: false, amperage: -1500))
        #expect(rates.dischargingmA == 1500)
        // A trickle, or plugged in but not charging yet, teaches nothing.
        rates.learn(reading(onAC: true, charging: true, amperage: 120))
        rates.learn(reading(onAC: true, charging: false, amperage: 5000))
        #expect(rates.chargingmA == 5300)
    }

    @Test func rightAfterPluggingInTheLearnedCurrentStandsIn() {
        let rates = PowerRates(chargingmA: 5700, dischargingmA: 1500)
        // Plugged in seconds ago: the current is still ramping (a trickle here) and must not be used.
        let ramping = reading(onAC: true, charging: false, amperage: 150, gaugeToFull: 78)
        var state = PowerState(reading: ramping, rates: rates, settled: false, chargeLimit: 80)
        // 64 % to 80 % of 6418 mAh (4100 → 5134) at 5700 mA: 11 min, to the 5 minutes.
        #expect(state.subtitle == "About 10 min until 80 %")
        // Without a limit, the gauge's stale average isn't used either: the learned current gives the estimate.
        state = PowerState(reading: ramping, rates: rates, settled: false, chargeLimit: nil)
        #expect(state.minutesToFull == nil)
        #expect(state.subtitle == "About 25 min until full")

        // Settled: the live current and the gauge count again.
        let settled = reading(onAC: true, charging: true, amperage: 2850, gaugeToFull: 78)
        state = PowerState(reading: settled, rates: rates, settled: true, chargeLimit: 80)
        #expect(state.estimatedMinutesToLimit == 20)
        state = PowerState(reading: settled, rates: rates, settled: true, chargeLimit: nil)
        #expect(state.subtitle == "1 h 18 min until full")
    }

    @Test func rightAfterUnpluggingTheLearnedDrainStandsIn() {
        let rates = PowerRates(chargingmA: 5700, dischargingmA: 1500)
        // Unplugged seconds ago: the current still reads as charging.
        let unplugged = reading(onAC: false, amperage: 2000)
        var state = PowerState(reading: unplugged, rates: rates, settled: false, chargeLimit: nil)
        // 4100 mAh at 1500 mA: 2 h 44 min, to the half hour.
        #expect(state.subtitle == "About 2 h 30 min left")
        // macOS's own estimate wins as soon as it has one.
        state = PowerState(reading: reading(onAC: false, amperage: 2000, timeToEmpty: 170), rates: rates, settled: false,
                           chargeLimit: nil)
        #expect(state.subtitle == "2 h 50 min left")
        // Nothing learned yet: still calculating, never a made-up figure.
        state = PowerState(reading: unplugged, rates: PowerRates(), settled: false, chargeLimit: nil)
        #expect(state.subtitle == "Calculating time left")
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
