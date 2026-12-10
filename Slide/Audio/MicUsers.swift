import AppKit
import AudioToolbox
import CoreAudio

/// A process that has an input device open.
struct MicUser: Equatable, Sendable {
    var pid: Int32
    var bundleID: String?
    var name: String
}

/// Which processes hold an input device open, or play to an output, from CoreAudio's process
/// objects (no permission needed). Everything here only reads; the calls are fast but kept off the main actor.
enum MicUsers {
    /// The processes running input on `inputDevice`, Slide itself excluded, in pid order.
    @concurrent
    nonisolated static func read(inputDevice: UInt32) async -> [MicUser] {
        users(device: inputDevice, running: UInt32(kAudioProcessPropertyIsRunningInput), scope: UInt32(kAudioObjectPropertyScopeInput))
    }

    /// The processes playing to `outputDevice` (the apps behind "something is playing"), Slide excluded, in pid order.
    @concurrent
    nonisolated static func read(outputDevice: UInt32) async -> [MicUser] {
        users(device: outputDevice, running: UInt32(kAudioProcessPropertyIsRunningOutput), scope: UInt32(kAudioObjectPropertyScopeOutput))
    }

    private nonisolated static func users(device: UInt32, running runningSelector: UInt32, scope: UInt32) -> [MicUser] {
        let ownPID = ProcessInfo.processInfo.processIdentifier
        var users: [MicUser] = []
        for process in processObjects() {
            guard let pid: Int32 = scalar(process, UInt32(kAudioProcessPropertyPID)), pid != ownPID,
                  let running: UInt32 = scalar(process, runningSelector), running != 0,
                  objects(process, UInt32(kAudioProcessPropertyDevices), scope: scope).contains(device)
            else { continue }
            let bundleID = string(process, UInt32(kAudioProcessPropertyBundleID))
            users.append(MicUser(pid: pid, bundleID: bundleID, name: displayName(pid: pid, bundleID: bundleID)))
        }
        return users.sorted { $0.pid < $1.pid }
    }

    /// The output's nominal sample rate right now.
    @concurrent
    nonisolated static func outputSampleRate(of device: UInt32) async -> Double? {
        var address = address(UInt32(kAudioDevicePropertyNominalSampleRate), scope: UInt32(kAudioDevicePropertyScopeOutput))
        var rate = Float64(0)
        var size = UInt32(MemoryLayout<Float64>.size)
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &rate) == noErr, rate > 0 else { return nil }
        return rate
    }

    /// The app's name. A helper (a browser's audio process, say) usually isn't a regular app, so this walks up to the
    /// app that launched it.
    private nonisolated static func displayName(pid: Int32, bundleID: String?) -> String {
        name(for: pid, bundleID: bundleID,
             app: { pid in
                 NSRunningApplication(processIdentifier: pid).map { (name: $0.localizedName, regular: $0.activationPolicy == .regular) }
             },
             parent: parentPID(of:))
    }

    /// The first regular app up the parent chain (at most four steps, never launchd), else the name the process itself
    /// has, else its bundle ID's last meaningful component, else the pid.
    nonisolated static func name(for pid: Int32, bundleID: String?,
                                 app: (Int32) -> (name: String?, regular: Bool)?,
                                 parent: (Int32) -> Int32?) -> String {
        var current = pid
        for _ in 0..<4 {
            if let found = app(current), found.regular, let name = found.name, !name.isEmpty { return name }
            guard let next = parent(current), next > 1, next != current else { break }
            current = next
        }
        if let name = app(pid)?.name, !name.isEmpty { return name }
        let parts = bundleID?.split(separator: ".").map(String.init) ?? []
        if let last = parts.last {
            // "….sidebar-browser.helper" says more as "sidebar-browser".
            if last.lowercased().hasSuffix("helper"), parts.count >= 2 { return parts[parts.count - 2] }
            return last
        }
        return "pid \(pid)"
    }

    private nonisolated static func parentPID(of pid: Int32) -> Int32? {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size else { return nil }
        return Int32(bitPattern: info.pbi_ppid)
    }

    // MARK: Reading

    private nonisolated static func address(_ selector: UInt32, scope: UInt32 = UInt32(kAudioObjectPropertyScopeGlobal)) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: UInt32(kAudioObjectPropertyElementMain))
    }

    private nonisolated static func processObjects() -> [AudioObjectID] {
        objects(AudioObjectID(kAudioObjectSystemObject), UInt32(kAudioHardwarePropertyProcessObjectList))
    }

    private nonisolated static func objects(_ id: AudioObjectID, _ selector: UInt32,
                                            scope: UInt32 = UInt32(kAudioObjectPropertyScopeGlobal)) -> [AudioObjectID] {
        var address = address(selector, scope: scope)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(id, &address, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &ids) == noErr else { return [] }
        return ids
    }

    private nonisolated static func scalar<T: FixedWidthInteger>(_ id: AudioObjectID, _ selector: UInt32) -> T? {
        var address = address(selector)
        var value: T = 0
        var size = UInt32(MemoryLayout<T>.size)
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr else { return nil }
        return value
    }

    private nonisolated static func string(_ id: AudioObjectID, _ selector: UInt32) -> String? {
        var address = address(selector)
        guard AudioObjectHasProperty(id, &address) else { return nil }
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr, let value else { return nil }
        return value.takeRetainedValue() as String
    }
}
