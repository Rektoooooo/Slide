import AudioToolbox
import CoreAudio

struct VolumeState: Equatable, Sendable {
    var level: Double
    var muted: Bool
    var headphones: Bool
}

/// Reads and writes the default output device's volume and mute, and reports changes made elsewhere (Control
/// Center, other apps, a device switch).
@MainActor
final class VolumeController {
    /// Called when the state changed without Slide having caused it.
    var onExternalChange: ((VolumeState) -> Void)?

    private var deviceID = AudioObjectID(kAudioObjectUnknown)
    private var deviceListeners: [(address: AudioObjectPropertyAddress, block: AudioObjectPropertyListenerBlock)] = []
    private var systemListener: AudioObjectPropertyListenerBlock?
    /// The last state we saw or wrote; a listener callback that matches it is our own echo.
    private var lastState: VolumeState?

    private static let volumeSelector = UInt32(kAudioHardwareServiceDeviceProperty_VirtualMainVolume)
    private static let muteSelector = UInt32(kAudioDevicePropertyMute)
    private static let dataSourceSelector = UInt32(kAudioDevicePropertyDataSource)
    private static let transportSelector = UInt32(kAudioDevicePropertyTransportType)
    private static let defaultDeviceSelector = UInt32(kAudioHardwarePropertyDefaultOutputDevice)
    /// 'hdpn': the built-in output's data source when headphones are plugged in.
    private static let headphonesDataSource: UInt32 = 0x6864_706E

    func start() {
        var address = Self.address(Self.defaultDeviceSelector, scope: UInt32(kAudioObjectPropertyScopeGlobal))
        let block = Self.makeListener { [weak self] in self?.defaultDeviceChanged() }
        systemListener = block
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, DispatchQueue.main, block)
        attachToDefaultDevice()
        lastState = readState()
    }

    // MARK: Reading and writing

    /// True when the current output device has a volume Slide can set (HDMI and some DACs don't).
    var canControl: Bool {
        var address = Self.address(Self.volumeSelector)
        guard deviceID != kAudioObjectUnknown, AudioObjectHasProperty(deviceID, &address) else { return false }
        var settable: DarwinBoolean = false
        return AudioObjectIsPropertySettable(deviceID, &address, &settable) == noErr && settable.boolValue
    }

    func readState() -> VolumeState? {
        guard let level = getFloat(Self.volumeSelector) else { return nil }
        return VolumeState(level: Double(level), muted: getMuted(), headphones: isHeadphones())
    }

    func setLevel(_ level: Double) {
        setFloat(Self.volumeSelector, Float32(Level.clamp(level)))
        remember()
    }

    func setMuted(_ muted: Bool) {
        var address = Self.address(Self.muteSelector)
        guard AudioObjectHasProperty(deviceID, &address) else { return }
        var value: UInt32 = muted ? 1 : 0
        AudioObjectSetPropertyData(deviceID, &address, 0, nil, UInt32(MemoryLayout<UInt32>.size), &value)
        remember()
    }

    private func remember() { lastState = readState() }

    private func getFloat(_ selector: UInt32) -> Float32? {
        var address = Self.address(selector)
        guard AudioObjectHasProperty(deviceID, &address) else { return nil }
        var value: Float32 = 0
        var size = UInt32(MemoryLayout<Float32>.size)
        guard AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &value) == noErr else { return nil }
        return value
    }

    private func setFloat(_ selector: UInt32, _ value: Float32) {
        var address = Self.address(selector)
        var value = value
        AudioObjectSetPropertyData(deviceID, &address, 0, nil, UInt32(MemoryLayout<Float32>.size), &value)
    }

    private func getUInt32(_ selector: UInt32, scope: UInt32 = UInt32(kAudioDevicePropertyScopeOutput)) -> UInt32? {
        var address = Self.address(selector, scope: scope)
        guard deviceID != kAudioObjectUnknown, AudioObjectHasProperty(deviceID, &address) else { return nil }
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &value) == noErr else { return nil }
        return value
    }

    private func getMuted() -> Bool { (getUInt32(Self.muteSelector) ?? 0) != 0 }

    /// Headphones: the built-in jack reports 'hdpn'; Bluetooth and USB outputs are treated as headphones too.
    private func isHeadphones() -> Bool {
        if getUInt32(Self.dataSourceSelector) == Self.headphonesDataSource { return true }
        switch getUInt32(Self.transportSelector, scope: UInt32(kAudioObjectPropertyScopeGlobal)) {
        case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE, kAudioDeviceTransportTypeUSB:
            return true
        default:
            return false
        }
    }

    // MARK: Listeners

    private func defaultDeviceChanged() {
        detachFromDevice()
        attachToDefaultDevice()
        let state = readState()
        lastState = state
        if let state { onExternalChange?(state) }
    }

    private func deviceStateChanged() {
        guard let state = readState(), state != lastState else { return }
        lastState = state
        onExternalChange?(state)
    }

    private func attachToDefaultDevice() {
        var address = Self.address(Self.defaultDeviceSelector, scope: UInt32(kAudioObjectPropertyScopeGlobal))
        var id = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &id) == noErr,
              id != kAudioObjectUnknown else {
            deviceID = AudioObjectID(kAudioObjectUnknown)
            return
        }
        deviceID = id
        for selector in [Self.volumeSelector, Self.muteSelector, Self.dataSourceSelector] {
            var watched = Self.address(selector)
            guard AudioObjectHasProperty(id, &watched) else { continue }
            let block = Self.makeListener { [weak self] in self?.deviceStateChanged() }
            AudioObjectAddPropertyListenerBlock(id, &watched, DispatchQueue.main, block)
            deviceListeners.append((watched, block))
        }
    }

    private func detachFromDevice() {
        for var listener in deviceListeners {
            AudioObjectRemovePropertyListenerBlock(deviceID, &listener.address, DispatchQueue.main, listener.block)
        }
        deviceListeners.removeAll()
    }

    /// Built outside any actor-isolated closure on purpose: a main-actor closure handed to a framework callback is
    /// checked at runtime, and a callback on another queue crashes (see tasks/lessons.md). It hops to the main actor itself.
    private nonisolated static func makeListener(_ action: @escaping @MainActor @Sendable () -> Void) -> AudioObjectPropertyListenerBlock {
        { _, _ in Task { @MainActor in action() } }
    }

    private static func address(_ selector: UInt32, scope: UInt32 = UInt32(kAudioDevicePropertyScopeOutput)) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: UInt32(kAudioObjectPropertyElementMain))
    }
}
