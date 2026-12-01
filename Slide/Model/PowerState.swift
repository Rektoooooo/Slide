import Foundation

/// The internal battery and the power adapter, as the charging banner shows them.
struct PowerState: Equatable, Sendable {
    /// On the power adapter.
    var onAC: Bool
    /// 0...100.
    var level: Int
    var isCharging: Bool
    var isCharged: Bool
    /// macOS's (or, once settled, the battery's) estimates, in minutes; nil while they're still calculating. The time
    /// to full counts to 100 %, so it's not used under a charge limit.
    var minutesToFull: Int?
    var minutesToEmpty: Int?
    /// Slide's own estimates from the current: the live one once it has settled, the learned one before that.
    var estimatedMinutesToEmpty: Int?
    /// The charge limit set in Battery settings (80 % here), when one is active; nil charges to 100 %.
    var chargeLimit: Int?
    var estimatedMinutesToLimit: Int?
    var estimatedMinutesToFull: Int?

    enum Phase: Equatable, Sendable {
        case charging
        /// On the adapter but not charging: macOS holds it at the charge limit (Optimized Charging, a set limit).
        case onHold
        case charged
        case onBattery
    }

    /// macOS's own rule (powerd's charging state, which Control Center shows): on the adapter and below the target
    /// (the charge limit, or 100 %) is charging. IOKit's "Is Charging" flag lags for several seconds after plugging
    /// in, until current flows, so it only decides at or above the target.
    var phase: Phase {
        if !onAC { return .onBattery }
        if isCharged || level >= 100 { return .charged }
        if isCharging || level < (activeLimit ?? 100) { return .charging }
        return .onHold
    }

    /// Whether the subtitle has its time yet, or is still waiting for the charging current or an estimate.
    var hasTime: Bool {
        switch phase {
        case .charging: activeLimit != nil ? estimatedMinutesToLimit != nil : (minutesToFull ?? estimatedMinutesToFull) != nil
        case .onBattery: minutesToEmpty != nil || estimatedMinutesToEmpty != nil
        case .onHold, .charged: true
        }
    }

    var title: String {
        switch phase {
        case .charging: "Charging"
        case .onHold: "Plugged In"
        case .charged: "Charged"
        case .onBattery: "On Battery"
        }
    }

    /// The time to full or the time left: macOS's figure when it has one, otherwise Slide's rounded estimate.
    var subtitle: String {
        switch phase {
        case .charging:
            if let limit = activeLimit {
                if let minutes = estimatedMinutesToLimit { return "About \(PowerTime.format(minutes: minutes)) until \(limit) %" }
                return "Charging to \(limit) %"
            }
            if let minutes = minutesToFull { return "\(PowerTime.format(minutes: minutes)) until full" }
            if let minutes = estimatedMinutesToFull { return "About \(PowerTime.format(minutes: minutes)) until full" }
            return "Calculating time to full"
        case .onHold:
            if let limit = activeLimit, level >= limit - 1 { return "Held at your \(limit) % limit" }
            return "Charging on hold"
        case .charged:
            return "Fully charged"
        case .onBattery:
            if let minutes = minutesToEmpty { return "\(PowerTime.format(minutes: minutes)) left" }
            if let minutes = estimatedMinutesToEmpty { return "About \(PowerTime.format(minutes: minutes)) left" }
            return "Calculating time left"
        }
    }

    /// A charge limit below 100 %.
    private var activeLimit: Int? { chargeLimit.flatMap { $0 < 100 ? $0 : nil } }

    var symbol: String {
        switch phase {
        case .charging: "bolt.fill"
        case .onHold: "powerplug.fill"
        case .charged: "battery.100percent.bolt"
        case .onBattery: BatteryGlyph.symbol(level: level)
        }
    }

    /// A realistic state for the settings preview and `--demo-power`, so they don't depend on the real battery.
    static func sample(pluggedIn: Bool) -> PowerState {
        pluggedIn
            ? PowerState(onAC: true, level: 80, isCharging: true, isCharged: false, minutesToFull: 85)
            : PowerState(onAC: false, level: 80, isCharging: false, isCharged: false, minutesToEmpty: 190)
    }
}

/// One raw reading of the battery: IOKit's power-source description and the battery gauge.
struct PowerReading: Equatable, Sendable {
    var onAC: Bool
    var level: Int
    var isCharging: Bool
    var isCharged: Bool
    /// IOKit's estimates in minutes, as reported (-1 while macOS calculates).
    var timeToFull: Int?
    var timeToEmpty: Int?
    var gauge: BatteryGauge?
}

/// The battery gauge's own readings (AppleSmartBattery): the charge (mAh), its full capacity, the current (mA,
/// negative while discharging), and its average time to full (65535 while unknown).
struct BatteryGauge: Equatable, Sendable {
    var remainingmAh: Int
    var fullmAh: Int
    var amperage: Int
    var minutesToFull: Int?
}

/// The battery's typical charging and discharging currents, learned from settled readings. Right after plugging in
/// or out, the live current takes 10 s or more to ramp up and the gauge's averages still describe the previous state,
/// so a time worked out then is badly wrong ("16 h until 80 %", "15 h left"); the learned currents stand in.
struct PowerRates: Equatable, Sendable {
    var chargingmA: Int?
    var dischargingmA: Int?

    /// After plugging in or out, readings count as settled after this long.
    static let settleSeconds: Double = 60
    /// Weaker currents (a trickle near the limit, a sleeping Mac) are skipped.
    static let minimummA = 300

    /// Folds a settled reading into the averages.
    mutating func learn(_ reading: PowerReading) {
        guard let amperage = reading.gauge?.amperage else { return }
        if reading.onAC, reading.isCharging, amperage >= Self.minimummA {
            chargingmA = Self.blend(chargingmA, amperage)
        } else if !reading.onAC, -amperage >= Self.minimummA {
            dischargingmA = Self.blend(dischargingmA, -amperage)
        }
    }

    private static func blend(_ old: Int?, _ new: Int) -> Int {
        guard let old else { return new }
        return Int((Double(old) * 0.7 + Double(new) * 0.3).rounded())
    }
}

extension PowerState {
    /// The banner's state from a reading. Before the readings settle (`settled` false: within a minute of plugging in
    /// or out), the live current and the gauge's averages are ignored for the learned currents; macOS's own estimates
    /// are always used, because it withholds them (-1) until they're sound.
    init(reading: PowerReading, rates: PowerRates, settled: Bool, chargeLimit: Int?) {
        let gauge = reading.gauge
        let live = settled ? gauge?.amperage : nil
        self.init(onAC: reading.onAC, level: reading.level, isCharging: reading.isCharging, isCharged: reading.isCharged)
        if reading.onAC {
            self.chargeLimit = chargeLimit
            let current = live.flatMap { $0 >= PowerRates.minimummA ? $0 : nil } ?? rates.chargingmA
            minutesToFull = PowerTime.valid(reading.timeToFull) ?? (settled ? PowerTime.valid(gauge?.minutesToFull) : nil)
            if let gauge, let current {
                if let chargeLimit {
                    estimatedMinutesToLimit = PowerTime.estimateToCharge(currentmAh: gauge.remainingmAh, fullmAh: gauge.fullmAh,
                                                                         targetPercent: chargeLimit, amperage: current)
                }
                estimatedMinutesToFull = PowerTime.estimateToCharge(currentmAh: gauge.remainingmAh, fullmAh: gauge.fullmAh,
                                                                    targetPercent: 100, amperage: current)
            }
        } else {
            let drain = live.flatMap { -$0 >= PowerRates.minimummA ? -$0 : nil } ?? rates.dischargingmA
            minutesToEmpty = PowerTime.valid(reading.timeToEmpty)
            if let gauge, let drain {
                estimatedMinutesToEmpty = PowerTime.estimate(remainingmAh: gauge.remainingmAh, amperage: -drain)
            }
        }
    }
}

/// Plugging in or unplugging, the only power changes that show the banner.
enum PowerEvent: Equatable, Sendable {
    case pluggedIn
    case unplugged

    /// The first reading (no `old`) and changes that keep the same source (the level, the estimates) aren't events.
    static func between(old: PowerState?, new: PowerState) -> PowerEvent? {
        guard let old, old.onAC != new.onAC else { return nil }
        return new.onAC ? .pluggedIn : .unplugged
    }
}

enum PowerTime {
    /// "3 h 10 min", "3 h", "45 min".
    static func format(minutes: Int) -> String {
        let hours = minutes / 60
        let rest = minutes % 60
        if hours == 0 { return "\(rest) min" }
        return rest == 0 ? "\(hours) h" : "\(hours) h \(rest) min"
    }

    /// IOKit's minutes, or nil for its "unknown" values: -1 while calculating, 65535 from the battery itself, and 0.
    static func valid(_ minutes: Int?) -> Int? {
        guard let minutes, minutes > 0, minutes < 24 * 60 else { return nil }
        return minutes
    }

    /// Minutes until the battery reaches `targetPercent` of its full charge, from the charge now (mAh) and the charging
    /// current (mA, positive while charging): to the 5 minutes. Below the limit macOS charges at a near-constant
    /// current, so this stays close; the battery's own time to full counts the slow last stretch to 100 % instead.
    static func estimateToCharge(currentmAh: Int, fullmAh: Int, targetPercent: Int, amperage: Int) -> Int? {
        let target = Double(fullmAh) * Double(targetPercent) / 100
        guard amperage > 0, fullmAh > 0, Double(currentmAh) < target else { return nil }
        let minutes = (target - Double(currentmAh)) / Double(amperage) * 60
        guard minutes < 24 * 60 else { return nil }
        return max(5, Int((minutes / 5).rounded() * 5))
    }

    /// Minutes until empty from the remaining charge (mAh) and the current draw (mA, negative while discharging):
    /// to the 5 minutes under an hour, to the half hour above. Nil without a draw, or for more than a day.
    static func estimate(remainingmAh: Int, amperage: Int) -> Int? {
        guard amperage < 0, remainingmAh > 0 else { return nil }
        let minutes = Double(remainingmAh) / Double(-amperage) * 60
        guard minutes < 24 * 60 else { return nil }
        let step = minutes < 60 ? 5.0 : 30.0
        return max(Int(step), Int((minutes / step).rounded() * step))
    }
}

/// The SF Symbol of a battery at a level, shared by the device banner and the power banner.
enum BatteryGlyph {
    static func symbol(level: Int) -> String {
        switch level {
        case ..<13: "battery.0percent"
        case ..<38: "battery.25percent"
        case ..<63: "battery.50percent"
        case ..<88: "battery.75percent"
        default: "battery.100percent"
        }
    }
}

/// The charge limit from Battery settings, which powerd keeps as a keyed archive of policies in
/// /Library/Preferences/com.apple.powerd.charging.plist (readable by every user; no API publishes it). An active policy
/// carries `soclimit` (the state-of-charge limit, in %) and `terminated == false`. Any other shape gives nil, and the
/// banner falls back to "until full".
enum ChargeLimit {
    static let path = "/Library/Preferences/com.apple.powerd.charging.plist"

    static func parse(policies: Data) -> Int? {
        guard let archive = try? PropertyListSerialization.propertyList(from: policies, format: nil) as? [String: Any],
              let objects = archive["$objects"] as? [Any] else { return nil }
        let limits = objects.compactMap { object -> Int? in
            guard let policy = object as? [String: Any], let limit = policy["soclimit"] as? Int,
                  (policy["terminated"] as? Bool) != true, (1...100).contains(limit) else { return nil }
            return limit
        }
        return limits.min()
    }

    static func read(from url: URL = URL(fileURLWithPath: path)) -> Int? {
        guard let data = try? Data(contentsOf: url),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let policies = plist["policies"] as? Data else { return nil }
        return parse(policies: policies)
    }
}
