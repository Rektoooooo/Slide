import CoreAudio

/// The default input device, as the microphone pill and the menu bar see it.
struct MicState: Equatable, Sendable {
    var name: String
    var muted: Bool
    var strategy: MicMuteStrategy
}

/// Mutes and unmutes the default input device, and reports mute changes made elsewhere (System Settings, other apps).
/// Uses the device's own mute when it has a settable one, otherwise its input volume (0, then back).
@MainActor
final class MicrophoneController {
    /// The mute state changed without Slide causing it. A switch to another input device only updates `state`.
    var onExternalChange: ((MicState) -> Void)?
    /// The default input became another device (no mute change shown; the new device's state).
    var onDeviceChange: ((MicState?) -> Void)?

    private var deviceID = AudioObjectID(kAudioObjectUnknown)
    private var listeners: [(id: AudioObjectID, address: AudioObjectPropertyAddress, block: AudioObjectPropertyListenerBlock)] = []
    private var lastState: MicState?
    /// The input volume before a volume-style mute, to restore.
    private var savedVolume: Float32?

    private static let muteSelector = UInt32(kAudioDevicePropertyMute)
    private static let volumeSelector = UInt32(kAudioDevicePropertyVolumeScalar)
    private static let defaultInputSelector = UInt32(kAudioHardwarePropertyDefaultInputDevice)
    private static let globalScope = UInt32(kAudioObjectPropertyScopeGlobal)

    func start() {
        var address = Self.address(Self.defaultInputSelector, scope: Self.globalScope)
        let block = Self.makeListener { [weak self] in self?.defaultDeviceChanged() }
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, DispatchQueue.main, block)
        listeners.append((AudioObjectID(kAudioObjectSystemObject), address, block))
        attach()
        lastState = state
    }

    var state: MicState? {
        guard deviceID != kAudioObjectUnknown else { return nil }
        let strategy = MicMuteStrategy.choose(muteSettable: isSettable(Self.muteSelector),
                                              volumeSettable: isSettable(Self.volumeSelector))
        let muted: Bool
        switch strategy {
        case .mute: muted = (getUInt32(Self.muteSelector) ?? 0) != 0
        case .volume: muted = (getFloat(Self.volumeSelector) ?? 1) == 0
        case .unsupported: muted = false
        }
        return MicState(name: name ?? "Microphone", muted: muted, strategy: strategy)
    }

    /// Mutes or unmutes; returns the new state (unchanged for a microphone that can't be muted).
    @discardableResult
    func toggle() -> MicState? {
        guard let current = state else { return nil }
        switch current.strategy {
        case .mute:
            setUInt32(Self.muteSelector, current.muted ? 0 : 1)
        case .volume:
            if current.muted {
                setFloat(Self.volumeSelector, savedVolume ?? 0.75)
            } else {
                savedVolume = getFloat(Self.volumeSelector)
                setFloat(Self.volumeSelector, 0)
            }
        case .unsupported:
            return current
        }
        lastState = state
        return lastState
    }

    // MARK: Device

    private var name: String? {
        var address = Self.address(UInt32(kAudioObjectPropertyName), scope: Self.globalScope)
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &value) == noErr, let value else { return nil }
        return value.takeRetainedValue() as String
    }

    private func defaultDeviceChanged() {
        detach()
        attach()
        lastState = state
        onDeviceChange?(lastState)
    }

    private func deviceStateChanged() {
        guard let state, state != lastState else { return }
        lastState = state
        onExternalChange?(state)
    }

    private func attach() {
        var address = Self.address(Self.defaultInputSelector, scope: Self.globalScope)
        var id = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &id) == noErr,
              id != kAudioObjectUnknown else {
            deviceID = AudioObjectID(kAudioObjectUnknown)
            return
        }
        deviceID = id
        savedVolume = nil
        for selector in [Self.muteSelector, Self.volumeSelector] {
            var watched = Self.address(selector)
            guard AudioObjectHasProperty(id, &watched) else { continue }
            let block = Self.makeListener { [weak self] in self?.deviceStateChanged() }
            AudioObjectAddPropertyListenerBlock(id, &watched, DispatchQueue.main, block)
            listeners.append((id, watched, block))
        }
    }

    /// Removes the device listeners; the default-device listener (on the system object) stays.
    private func detach() {
        listeners.removeAll { listener in
            guard listener.id != AudioObjectID(kAudioObjectSystemObject) else { return false }
            var address = listener.address
            AudioObjectRemovePropertyListenerBlock(listener.id, &address, DispatchQueue.main, listener.block)
            return true
        }
    }

    // MARK: Properties

    private func isSettable(_ selector: UInt32) -> Bool {
        var address = Self.address(selector)
        guard deviceID != kAudioObjectUnknown, AudioObjectHasProperty(deviceID, &address) else { return false }
        var settable: DarwinBoolean = false
        return AudioObjectIsPropertySettable(deviceID, &address, &settable) == noErr && settable.boolValue
    }

    private func getUInt32(_ selector: UInt32) -> UInt32? {
        var address = Self.address(selector)
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &value) == noErr ? value : nil
    }

    private func setUInt32(_ selector: UInt32, _ value: UInt32) {
        var address = Self.address(selector)
        var value = value
        AudioObjectSetPropertyData(deviceID, &address, 0, nil, UInt32(MemoryLayout<UInt32>.size), &value)
    }

    private func getFloat(_ selector: UInt32) -> Float32? {
        var address = Self.address(selector)
        var value: Float32 = 0
        var size = UInt32(MemoryLayout<Float32>.size)
        return AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &value) == noErr ? value : nil
    }

    private func setFloat(_ selector: UInt32, _ value: Float32) {
        var address = Self.address(selector)
        var value = value
        AudioObjectSetPropertyData(deviceID, &address, 0, nil, UInt32(MemoryLayout<Float32>.size), &value)
    }

    /// Built outside any actor-isolated closure: a main-actor closure handed to a framework callback is checked at
    /// runtime (see tasks/lessons.md). It hops to the main actor itself.
    private nonisolated static func makeListener(_ action: @escaping @MainActor @Sendable () -> Void) -> AudioObjectPropertyListenerBlock {
        { _, _ in Task { @MainActor in action() } }
    }

    private static func address(_ selector: UInt32, scope: UInt32 = UInt32(kAudioDevicePropertyScopeInput)) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: UInt32(kAudioObjectPropertyElementMain))
    }
}
