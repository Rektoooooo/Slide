import Foundation

/// Battery levels of a Bluetooth audio device, in percent. AirPods report left, right and case; other headphones may
/// report a single level.
struct DeviceBattery: Equatable, Sendable {
    var left: Int?
    var right: Int?
    var `case`: Int?
    var single: Int?

    /// The level to show for the earbuds or headphones: the lower bud (the one that runs out first), or the single level.
    var buds: Int? {
        switch (left, right) {
        case let (l?, r?): min(l, r)
        case let (l?, nil): l
        case let (nil, r?): r
        default: single
        }
    }

    var isEmpty: Bool { buds == nil && `case` == nil }

    /// Reads the device with `address` from `system_profiler SPBluetoothDataType -json`. Nil when the device isn't
    /// listed or reports no battery. Values come formatted for the user's region ("100 %", "100%"), so only the
    /// digits count.
    static func parse(json: Data, address: String) -> DeviceBattery? {
        guard let root = try? JSONSerialization.jsonObject(with: json) as? [String: Any],
              let controllers = root["SPBluetoothDataType"] as? [[String: Any]] else { return nil }
        let wanted = normalize(address)
        for controller in controllers {
            for section in ["device_connected", "device_not_connected"] {
                for entry in controller[section] as? [[String: Any]] ?? [] {
                    for case let properties as [String: Any] in entry.values {
                        guard let found = properties["device_address"] as? String, normalize(found) == wanted else { continue }
                        let battery = DeviceBattery(properties: properties)
                        return battery.isEmpty ? nil : battery
                    }
                }
            }
        }
        return nil
    }

    private init(properties: [String: Any]) {
        func level(_ key: String) -> Int? {
            guard let text = properties[key] as? String else { return nil }
            let digits = text.filter(\.isNumber)
            guard let value = Int(digits), (0...100).contains(value) else { return nil }
            return value
        }
        left = level("device_batteryLevelLeft")
        right = level("device_batteryLevelRight")
        `case` = level("device_batteryLevelCase")
        // A single-battery device: any other battery key, e.g. "device_batteryLevelMain".
        single = properties.keys
            .filter { key in key.hasPrefix("device_batteryLevel") && !["Left", "Right", "Case"].contains { key.hasSuffix($0) } }
            .sorted()
            .lazy.compactMap(level).first
    }

    init(left: Int? = nil, right: Int? = nil, case caseLevel: Int? = nil, single: Int? = nil) {
        self.left = left
        self.right = right
        self.case = caseLevel
        self.single = single
    }

    /// "AA-BB-CC-DD-EE-FF:output" (CoreAudio's device UID for Bluetooth outputs) → "AA:BB:CC:DD:EE:FF"; nil for
    /// anything that isn't a Bluetooth address.
    static func bluetoothAddress(fromDeviceUID uid: String?) -> String? {
        guard let uid else { return nil }
        let candidate = normalize(String(uid.split(separator: ":", maxSplits: 1).first ?? ""))
        let parts = candidate.split(separator: ":")
        guard parts.count == 6, parts.allSatisfy({ $0.count == 2 && $0.allSatisfy(\.isHexDigit) }) else { return nil }
        return candidate
    }

    /// Upper case, colon separated.
    private static func normalize(_ address: String) -> String {
        address.uppercased().replacingOccurrences(of: "-", with: ":")
    }
}

/// Reads battery levels from `system_profiler`. No permission prompt (unlike IOBluetooth's private battery
/// properties), about 0.1 s, run off the main thread.
enum BatteryReader {
    static func read(address: String) async -> DeviceBattery? {
        await Task.detached(priority: .utility) {
            guard let data = runSystemProfiler() else { return nil }
            return DeviceBattery.parse(json: data, address: address)
        }.value
    }

    /// Reads several devices with one `system_profiler` run. The keys are the addresses as passed in; devices that
    /// report no battery are left out.
    static func read(addresses: [String]) async -> [String: DeviceBattery] {
        guard !addresses.isEmpty else { return [:] }
        return await Task.detached(priority: .utility) {
            guard let data = runSystemProfiler() else { return [:] }
            var result: [String: DeviceBattery] = [:]
            for address in addresses {
                if let battery = DeviceBattery.parse(json: data, address: address) { result[address] = battery }
            }
            return result
        }.value
    }

    private static func runSystemProfiler() -> Data? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/system_profiler")
        process.arguments = ["SPBluetoothDataType", "-json", "-detailLevel", "basic"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return nil }
        // Give up after 3 s rather than leave a banner waiting.
        let deadline = DispatchTime.now() + .seconds(3)
        DispatchQueue.global().asyncAfter(deadline: deadline) { [process] in
            if process.isRunning { process.terminate() }
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return process.terminationStatus == 0 ? data : nil
    }
}
