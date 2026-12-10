import AudioToolbox
import CoreAudio

struct VolumeState: Equatable, Sendable {
    var level: Double
    var muted: Bool
    var output: AudioOutput
}

/// What doesn't change while a device stays the default output, read once when Slide attaches to it.
private struct DeviceIdentity {
    var transport: UInt32?
    var terminalTypes: [UInt32]
    var modelUID: String?
    var name: String?
    var uid: String?
}

/// Reads and writes the default output device's volume and mute, and reports changes made elsewhere (Control
/// Center, other apps, a device switch).
@MainActor
final class VolumeController {
    /// Called when the state changed without Slide having caused it.
    var onExternalChange: ((VolumeState) -> Void)?
    /// Called when the sound moves to another output device, with that device and its volume.
    var onDeviceChange: ((DeviceInfo, VolumeState) -> Void)?

    /// The current output device, for the device banner.
    var currentDevice: DeviceInfo? {
        guard deviceID != kAudioObjectUnknown else { return nil }
        let isBluetooth = identity.transport == AudioOutput.Transport.bluetooth || identity.transport == AudioOutput.Transport.bluetoothLE
        return DeviceInfo(name: identity.name ?? "Output", output: currentOutput(), transport: identity.transport,
                          bluetoothAddress: isBluetooth ? DeviceBattery.bluetoothAddress(fromDeviceUID: identity.uid) : nil,
                          uid: identity.uid)
    }

    private var deviceID = AudioObjectID(kAudioObjectUnknown)
    private var identity = DeviceIdentity(terminalTypes: [])
    private var deviceListeners: [(address: AudioObjectPropertyAddress, block: AudioObjectPropertyListenerBlock)] = []
    private var systemListener: AudioObjectPropertyListenerBlock?
    /// The last state we saw or wrote; a listener callback that matches it is our own echo.
    private var lastState: VolumeState?

    private static let volumeSelector = UInt32(kAudioHardwareServiceDeviceProperty_VirtualMainVolume)
    private static let muteSelector = UInt32(kAudioDevicePropertyMute)
    private static let dataSourceSelector = UInt32(kAudioDevicePropertyDataSource)
    private static let transportSelector = UInt32(kAudioDevicePropertyTransportType)
    private static let defaultDeviceSelector = UInt32(kAudioHardwarePropertyDefaultOutputDevice)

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
        return VolumeState(level: Double(level), muted: getMuted(), output: currentOutput())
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

    /// Speakers, headphones or which AirPods. The data source is read live: plugging into the jack switches it.
    private func currentOutput() -> AudioOutput {
        AudioOutput.classify(transport: identity.transport, dataSource: getUInt32(Self.dataSourceSelector),
                             terminalTypes: identity.terminalTypes, modelUID: identity.modelUID, name: identity.name)
    }

    private func readIdentity(of id: AudioObjectID) -> DeviceIdentity {
        DeviceIdentity(
            transport: getUInt32(Self.transportSelector, scope: UInt32(kAudioObjectPropertyScopeGlobal)),
            terminalTypes: outputStreams(of: id).compactMap { stream in
                var address = Self.address(UInt32(kAudioStreamPropertyTerminalType), scope: UInt32(kAudioObjectPropertyScopeGlobal))
                var value: UInt32 = 0
                var size = UInt32(MemoryLayout<UInt32>.size)
                return AudioObjectGetPropertyData(stream, &address, 0, nil, &size, &value) == noErr ? value : nil
            },
            modelUID: getString(id, UInt32(kAudioDevicePropertyModelUID)),
            name: getString(id, UInt32(kAudioObjectPropertyName)),
            uid: getString(id, UInt32(kAudioDevicePropertyDeviceUID)))
    }

    private func outputStreams(of id: AudioObjectID) -> [AudioObjectID] {
        var address = Self.address(UInt32(kAudioDevicePropertyStreams))
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(id, &address, 0, nil, &size) == noErr, size > 0 else { return [] }
        var streams = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &streams) == noErr else { return [] }
        return streams
    }

    private func getString(_ id: AudioObjectID, _ selector: UInt32) -> String? {
        var address = Self.address(selector, scope: UInt32(kAudioObjectPropertyScopeGlobal))
        guard AudioObjectHasProperty(id, &address) else { return nil }
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr, let value else { return nil }
        return value.takeRetainedValue() as String
    }

    // MARK: Listeners

    private func defaultDeviceChanged() {
        detachFromDevice()
        attachToDefaultDevice()
        let state = readState()
        lastState = state
        guard let state else { return }
        if let device = currentDevice, let onDeviceChange {
            onDeviceChange(device, state)
        } else {
            onExternalChange?(state)
        }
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
            identity = DeviceIdentity(terminalTypes: [])
            return
        }
        deviceID = id
        identity = readIdentity(of: id)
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
