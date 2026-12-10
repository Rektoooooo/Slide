import CoreAudio
import Foundation
import Observation
import os

/// Reads and sets AirPods' listening mode through BTAudioHALPlugin's `'lstm'` property on the output device, the same
/// way `HighStereo` drives `'btfo'`. The driver passes the change on to bluetoothd, which holds the entitlements Slide
/// doesn't have. `'lsms'` says which modes the AirPods offer (see `ListeningMode.offered`).
///
/// The Sound panel follows one output at a time, from its views' task (`SoundPanelModel.followListeningMode`). A
/// listener keeps `mode` current when it changes elsewhere: the AirPods' stem, Control Center, macOS's AirPods menu.
@MainActor @Observable
final class ListeningModeControl {
    /// The mode the AirPods report.
    private(set) var mode: ListeningMode?
    /// `'lsms'`.
    private(set) var supportedMask: UInt32?
    /// The followed output has a listening mode.
    private(set) var available = false
    /// A mode Slide just asked for, shown until the AirPods report it (or `confirmTimeout` passes).
    private(set) var requested: ListeningMode?

    /// The modes to offer.
    var offered: [ListeningMode] { ListeningMode.offered(supportedMask: supportedMask, current: mode) }
    /// What a control shows: the pending request, else what the AirPods report.
    var shown: ListeningMode? { requested ?? mode }

    @ObservationIgnored private var device = AudioObjectID(kAudioObjectUnknown)
    @ObservationIgnored private var listeners: [(address: AudioObjectPropertyAddress, block: AudioObjectPropertyListenerBlock)] = []
    @ObservationIgnored private var confirmTask: Task<Void, Never>?
    /// `--demo-airpods`: a pretend pair, for checking the panel on a Mac without AirPods. Nothing is written.
    @ObservationIgnored private var demo = false

    @ObservationIgnored private static let log = Logger(subsystem: "dev.sebkucera.Slide", category: "listening-mode")
    private static let modeSelector: UInt32 = 0x6C73_746D // 'lstm'
    private static let supportedSelector: UInt32 = 0x6C73_6D73 // 'lsms'
    private static let confirmTimeout: Duration = .seconds(2)

    /// Testing aid: shows AirPods with Transparency on, whatever the output is.
    func startDemo() {
        demo = true
        available = true
        mode = .transparency
        supportedMask = 7
    }

    /// Follows `device` until `stop()` or the next `follow`: reads it and listens for changes. A device without the
    /// property leaves the control unavailable.
    func follow(_ device: AudioObjectID) {
        guard !demo else { return }
        stop()
        var address = Self.address(Self.modeSelector)
        guard device != kAudioObjectUnknown, AudioObjectHasProperty(device, &address) else { return }
        self.device = device
        available = true
        read()
        for selector in [Self.modeSelector, Self.supportedSelector] {
            var address = Self.address(selector)
            guard AudioObjectHasProperty(device, &address) else { continue }
            let block = Self.makeListener { [weak self] in self?.read() }
            AudioObjectAddPropertyListenerBlock(device, &address, DispatchQueue.main, block)
            listeners.append((address, block))
        }
    }

    /// `stop()`, but only while still following `device`. A panel task that ends late (the output changed) must not
    /// tear down the next task's device.
    func stop(ifFollowing device: AudioObjectID) {
        if self.device == device { stop() }
    }

    /// Removes the listeners and forgets the device.
    func stop() {
        guard !demo else { return }
        for listener in listeners {
            var address = listener.address
            AudioObjectRemovePropertyListenerBlock(device, &address, DispatchQueue.main, listener.block)
        }
        listeners.removeAll()
        confirmTask?.cancel()
        confirmTask = nil
        device = AudioObjectID(kAudioObjectUnknown)
        available = false
        mode = nil
        supportedMask = nil
        requested = nil
    }

    /// Asks the AirPods for `newMode`. The control shows it at once, then whatever the AirPods report: if they don't
    /// take it within `confirmTimeout`, it falls back to their real mode.
    func set(_ newMode: ListeningMode) {
        guard available, newMode != shown else { return }
        if demo {
            mode = newMode
            return
        }
        var address = Self.address(Self.modeSelector)
        var value = newMode.rawValue
        let status = AudioObjectSetPropertyData(device, &address, 0, nil, UInt32(MemoryLayout<UInt32>.size), &value)
        guard status == noErr else {
            Self.log.error("setting the listening mode failed: \(status)")
            read()
            return
        }
        requested = newMode
        confirmTask?.cancel()
        confirmTask = Task { [weak self] in
            try? await Task.sleep(for: Self.confirmTimeout)
            guard !Task.isCancelled, let self else { return }
            if requested != nil { Self.log.notice("the AirPods didn't confirm the listening mode") }
            requested = nil
            read()
        }
    }

    private func read() {
        guard device != kAudioObjectUnknown else { return }
        let newMode = readUInt32(Self.modeSelector).flatMap(ListeningMode.init(rawValue:))
        if newMode != mode { mode = newMode }
        let mask = readUInt32(Self.supportedSelector)
        if mask != supportedMask { supportedMask = mask }
        if let requested, requested == newMode {
            self.requested = nil
            confirmTask?.cancel()
            confirmTask = nil
        }
    }

    private func readUInt32(_ selector: UInt32) -> UInt32? {
        var address = Self.address(selector)
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(device, &address, 0, nil, &size, &value) == noErr ? value : nil
    }

    private static func address(_ selector: UInt32) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal,
                                   mElement: kAudioObjectPropertyElementMain)
    }

    /// Built outside any actor-isolated closure: a main-actor closure handed to a framework callback is checked at
    /// runtime (see tasks/lessons.md). It hops to the main actor itself.
    private nonisolated static func makeListener(_ action: @escaping @MainActor @Sendable () -> Void) -> AudioObjectPropertyListenerBlock {
        { _, _ in Task { @MainActor in action() } }
    }
}
