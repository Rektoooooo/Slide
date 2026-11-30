import Foundation
import IOKit
import IOKit.ps

/// Watches the internal battery and the power adapter (IOKit power sources, public and permission-free). Reports
/// plugging in and unplugging as events; every other change (the level, macOS's estimates) as updates, so a banner on
/// screen can follow. Does nothing on a Mac without a battery.
@MainActor
final class PowerMonitor {
    var onEvent: ((PowerEvent, PowerState) -> Void)?
    var onUpdate: ((PowerState) -> Void)?

    private(set) var state: PowerState?
    private var source: CFRunLoopSource?

    func start() {
        guard source == nil, let first = Self.read() else { return }
        state = first
        let context = Unmanaged.passUnretained(self).toOpaque()
        guard let source = IOPSNotificationCreateRunLoopSource(powerSourceCallback, context)?.takeRetainedValue() else { return }
        // Common modes, so plugging in while a menu is open still counts.
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        self.source = source
    }

    fileprivate func changed() {
        guard let new = Self.read() else { return }
        let old = state
        state = new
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
            let draw = onAC ? nil : SmartBattery.read()
            return PowerState(
                onAC: onAC,
                level: maximum > 0 ? Int((Double(current) / Double(maximum) * 100).rounded()) : current,
                isCharging: description[kIOPSIsChargingKey] as? Bool ?? false,
                isCharged: description[kIOPSIsChargedKey] as? Bool ?? false,
                minutesToFull: PowerTime.valid(description[kIOPSTimeToFullChargeKey] as? Int),
                minutesToEmpty: PowerTime.valid(description[kIOPSTimeToEmptyKey] as? Int),
                estimatedMinutesToEmpty: draw.flatMap { PowerTime.estimate(remainingmAh: $0.remainingmAh, amperage: $0.amperage) })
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

/// The battery's remaining charge and live current draw, from the AppleSmartBattery registry entry, for Slide's own
/// time-left estimate. The current is signed (negative while discharging) but stored as an unsigned 64-bit number.
enum SmartBattery {
    static func read() -> (remainingmAh: Int, amperage: Int)? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        func property(_ key: String) -> Any? {
            IORegistryEntryCreateCFProperty(service, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
        }
        let data = property("BatteryData") as? [String: Any]
        guard let remaining = (property("AppleRawCurrentCapacity") ?? data?["AppleRawCurrentCapacity"] ?? data?["RemainingCapacity"])
                as? NSNumber else { return nil }
        let instant = (property("InstantAmperage") as? NSNumber)?.int64Value ?? 0
        let average = (property("Amperage") as? NSNumber)?.int64Value ?? 0
        return (remaining.intValue, Int(instant != 0 ? instant : average))
    }
}
