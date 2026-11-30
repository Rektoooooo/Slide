/// The internal battery and the power adapter, as the charging banner shows them.
struct PowerState: Equatable, Sendable {
    /// On the power adapter.
    var onAC: Bool
    /// 0...100.
    var level: Int
    var isCharging: Bool
    var isCharged: Bool
    /// macOS's estimates, in minutes; nil while it's still calculating.
    var minutesToFull: Int?
    var minutesToEmpty: Int?
    /// Slide's own estimate from the battery's live current draw, for the moments before macOS has one.
    var estimatedMinutesToEmpty: Int?

    enum Phase: Equatable, Sendable {
        case charging
        /// On the adapter but not charging: macOS holds it at the charge limit (Optimized Charging, a set limit).
        case onHold
        case charged
        case onBattery
    }

    var phase: Phase {
        if !onAC { return .onBattery }
        if isCharged || level >= 100 { return .charged }
        return isCharging ? .charging : .onHold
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
            if let minutes = minutesToFull { return "\(PowerTime.format(minutes: minutes)) until full" }
            return "Calculating time to full"
        case .onHold:
            return "Charging on hold"
        case .charged:
            return "Fully charged"
        case .onBattery:
            if let minutes = minutesToEmpty { return "\(PowerTime.format(minutes: minutes)) left" }
            if let minutes = estimatedMinutesToEmpty { return "About \(PowerTime.format(minutes: minutes)) left" }
            return "Calculating time left"
        }
    }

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
