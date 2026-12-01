import Foundation
import IOKit
import IOKit.ps
import os

/// Watches the internal battery and the power adapter (IOKit power sources, public and permission-free). Reports
/// plugging in and unplugging as events; every other change (the level, macOS's estimates) as updates, so a banner on
/// screen can follow. Does nothing on a Mac without a battery.
@MainActor
final class PowerMonitor {
    var onEvent: ((PowerEvent, PowerState) -> Void)?
    var onUpdate: ((PowerState) -> Void)?

    private(set) var state: PowerState?
    private var source: CFRunLoopSource?
    private static let log = Logger(subsystem: "dev.sebkucera.Slide", category: "power")

    func start() {
        guard source == nil, let first = Self.read() else { return }
        state = first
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
        guard let new = Self.read() else { return }
        let old = state
        state = new
        if new != old {
            // Public numbers only, for checking the timing after plugging in (`log stream --predicate 'subsystem ==
            // "dev.sebkucera.Slide" AND category == "power"'`).
            Self.log.notice("""
                power: AC \(new.onAC) level \(new.level) charging \(new.isCharging) limit \(new.chargeLimit ?? 0) \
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

    /// The internal battery now, or nil without one.
    static func read() -> PowerState? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for source in sources {
            guard let description = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  description[kIOPSTypeKey] as? String == kIOPSInternalBatteryType else { continue }
            let current = description[kIOPSCurrentCapacityKey] as? Int ?? 0
            let maximum = description[kIOPSMaxCapacityKey] as? Int ?? 100
            let onAC = description[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue
            let battery = SmartBattery.read()
            let limit = onAC ? ChargeLimit.read() : nil
            // macOS's figures first, then the battery's own (macOS reports none while a charge limit is set).
            return PowerState(
                onAC: onAC,
                level: maximum > 0 ? Int((Double(current) / Double(maximum) * 100).rounded()) : current,
                isCharging: description[kIOPSIsChargingKey] as? Bool ?? false,
                isCharged: description[kIOPSIsChargedKey] as? Bool ?? false,
                minutesToFull: PowerTime.valid(description[kIOPSTimeToFullChargeKey] as? Int) ?? PowerTime.valid(battery?.minutesToFull),
                minutesToEmpty: onAC ? nil
                    : PowerTime.valid(description[kIOPSTimeToEmptyKey] as? Int) ?? PowerTime.valid(battery?.minutesToEmpty),
                estimatedMinutesToEmpty: onAC ? nil
                    : battery.flatMap { PowerTime.estimate(remainingmAh: $0.remainingmAh, amperage: $0.amperage) },
                chargeLimit: limit,
                estimatedMinutesToLimit: limit.flatMap { limit in
                    battery.flatMap {
                        PowerTime.estimateToCharge(currentmAh: $0.remainingmAh, fullmAh: $0.fullmAh, targetPercent: limit,
                                                   amperage: $0.amperage)
                    }
                })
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

/// The battery's own readings from the AppleSmartBattery registry entry: the charge (mAh), its full capacity, the
/// live current (signed, negative while discharging, but stored as an unsigned 64-bit number), and the gauge's
/// average times to full and to empty (65535 while unknown).
struct SmartBattery {
    var remainingmAh: Int
    var fullmAh: Int
    var amperage: Int
    var minutesToFull: Int?
    var minutesToEmpty: Int?

    static func read() -> SmartBattery? {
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
        return SmartBattery(remainingmAh: remaining.intValue, fullmAh: full?.intValue ?? 0,
                            amperage: Int(instant != 0 ? instant : average),
                            minutesToFull: number("AvgTimeToFull")?.intValue,
                            minutesToEmpty: number("AvgTimeToEmpty")?.intValue)
    }
}
