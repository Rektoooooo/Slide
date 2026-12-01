import Foundation
import IOKit
import IOKit.ps
import os

/// Watches the internal battery and the power adapter (IOKit power sources, public and permission-free). Reports
/// plugging in and unplugging as events; every other change (the level, macOS's estimates) as updates, so a banner on
/// screen can follow. Learns the battery's typical charging and discharging currents from settled readings, for the
/// time shown right after plugging in or out. Does nothing on a Mac without a battery.
@MainActor
final class PowerMonitor {
    var onEvent: ((PowerEvent, PowerState) -> Void)?
    var onUpdate: ((PowerState) -> Void)?

    private(set) var state: PowerState?
    private var source: CFRunLoopSource?
    private var rates = PowerMonitor.savedRates
    /// The last plug-in or unplug; readings within `PowerRates.settleSeconds` of it don't count as settled.
    private var lastTransition = Date.distantPast
    private static let log = Logger(subsystem: "dev.sebkucera.Slide", category: "power")
    private static let chargingKey = "learnedChargingCurrent"
    private static let dischargingKey = "learnedDischargingCurrent"

    func start() {
        guard source == nil, let reading = Self.reading() else { return }
        state = makeState(reading)
        let context = Unmanaged.passUnretained(self).toOpaque()
        guard let source = IOPSNotificationCreateRunLoopSource(powerSourceCallback, context)?.takeRetainedValue() else { return }
        // Common modes, so plugging in while a menu is open still counts.
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        self.source = source
    }

    /// Reads the battery again, for a banner on screen: right after plugging in, the charging current and the
    /// estimates settle within seconds, without IOKit posting a change.
    func refresh() { changed() }

    fileprivate func changed() {
        guard let reading = Self.reading() else { return }
        let old = state
        if let old, old.onAC != reading.onAC { lastTransition = Date() }
        let new = makeState(reading)
        state = new
        if new != old {
            // Public numbers only, for checking the timing after plugging in (`log stream --predicate 'subsystem ==
            // "dev.sebkucera.Slide" AND category == "power"'`).
            Self.log.notice("""
                power: AC \(new.onAC) level \(new.level) charging \(new.isCharging) limit \(new.chargeLimit ?? 0) \
                current \(reading.gauge?.amperage ?? 0) learned \(self.rates.chargingmA ?? 0)/\(self.rates.dischargingmA ?? 0) \
                full \(new.minutesToFull ?? -1) toLimit \(new.estimatedMinutesToLimit ?? -1) \
                empty \(new.minutesToEmpty ?? -1) estimate \(new.estimatedMinutesToEmpty ?? -1) -> \(new.subtitle, privacy: .public)
                """)
        }
        if let event = PowerEvent.between(old: old, new: new) {
            onEvent?(event, new)
        } else if new != old {
            onUpdate?(new)
        }
    }

    /// The banner's state for a reading, learning from it first if it's settled.
    private func makeState(_ reading: PowerReading) -> PowerState {
        let settled = Date().timeIntervalSince(lastTransition) >= PowerRates.settleSeconds
        if settled {
            var learned = rates
            learned.learn(reading)
            if learned != rates {
                rates = learned
                UserDefaults.standard.set(learned.chargingmA, forKey: Self.chargingKey)
                UserDefaults.standard.set(learned.dischargingmA, forKey: Self.dischargingKey)
            }
        }
        return PowerState(reading: reading, rates: rates, settled: settled,
                          chargeLimit: reading.onAC ? ChargeLimit.read() : nil)
    }

    private static var savedRates: PowerRates {
        PowerRates(chargingmA: UserDefaults.standard.object(forKey: chargingKey) as? Int,
                   dischargingmA: UserDefaults.standard.object(forKey: dischargingKey) as? Int)
    }

    /// The internal battery now, or nil without one.
    static func reading() -> PowerReading? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for source in sources {
            guard let description = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  description[kIOPSTypeKey] as? String == kIOPSInternalBatteryType else { continue }
            let current = description[kIOPSCurrentCapacityKey] as? Int ?? 0
            let maximum = description[kIOPSMaxCapacityKey] as? Int ?? 100
            return PowerReading(
                onAC: description[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue,
                level: maximum > 0 ? Int((Double(current) / Double(maximum) * 100).rounded()) : current,
                isCharging: description[kIOPSIsChargingKey] as? Bool ?? false,
                isCharged: description[kIOPSIsChargedKey] as? Bool ?? false,
                timeToFull: description[kIOPSTimeToFullChargeKey] as? Int,
                timeToEmpty: description[kIOPSTimeToEmptyKey] as? Int,
                gauge: BatteryGauge.read())
        }
        return nil
    }
}

/// A plain C callback: it captures nothing and reaches the monitor through the context. IOKit calls it on the main
/// run loop, which `assumeIsolated` verifies at runtime.
private let powerSourceCallback: IOPowerSourceCallbackType = { context in
    guard let context else { return }
    let monitor = Unmanaged<PowerMonitor>.fromOpaque(context).takeUnretainedValue()
    MainActor.assumeIsolated { monitor.changed() }
}

extension BatteryGauge {
    /// From the AppleSmartBattery registry entry. The current is signed but stored as an unsigned 64-bit number;
    /// `InstantAmperage` is preferred over the averaged `Amperage`.
    static func read() -> BatteryGauge? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        func property(_ key: String) -> Any? {
            IORegistryEntryCreateCFProperty(service, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
        }
        let data = property("BatteryData") as? [String: Any]
        func number(_ key: String) -> NSNumber? { (property(key) ?? data?[key]) as? NSNumber }
        guard let remaining = number("AppleRawCurrentCapacity") ?? (data?["RemainingCapacity"] as? NSNumber) else { return nil }
        let full = number("AppleRawMaxCapacity") ?? (data?["FullChargeCapacity"] as? NSNumber)
        let instant = number("InstantAmperage")?.int64Value ?? 0
        let average = number("Amperage")?.int64Value ?? 0
        return BatteryGauge(remainingmAh: remaining.intValue, fullmAh: full?.intValue ?? 0,
                            amperage: Int(instant != 0 ? instant : average),
                            minutesToFull: number("AvgTimeToFull")?.intValue)
    }
}
