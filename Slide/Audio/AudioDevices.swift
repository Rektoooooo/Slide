import AudioToolbox
import CoreAudio
import Observation

/// The output devices and the default output, kept current by CoreAudio listeners, for the Sound panel.
@MainActor @Observable
final class AudioDevices {
    private(set) var outputs: [OutputDevice] = []
    private(set) var defaultUID: String?

    @ObservationIgnored private var listeners: [AudioObjectPropertyListenerBlock] = []
    @ObservationIgnored private var started = false

    private nonisolated static let system = AudioObjectID(kAudioObjectSystemObject)
    private nonisolated static let global = UInt32(kAudioObjectPropertyScopeGlobal)
    private nonisolated static let output = UInt32(kAudioDevicePropertyScopeOutput)

    /// Installs the listeners once (a second call only refreshes) and reads the current state.
    func start() {
        if !started {
            started = true
            for selector in [kAudioHardwarePropertyDevices, kAudioHardwarePropertyDefaultOutputDevice] {
                var address = Self.address(UInt32(selector), scope: Self.global)
                let block = Self.makeListener { [weak self] in self?.refresh() }
                AudioObjectAddPropertyListenerBlock(Self.system, &address, DispatchQueue.main, block)
                listeners.append(block)
            }
        }
        refresh()
    }

    /// Re-reads the list and the default device, and publishes only what changed.
    func refresh() {
        let devices = OutputDeviceList.sorted(Self.deviceIDs().compactMap(Self.readOutput))
        if devices != outputs { outputs = devices }
        let uid = Self.defaultOutputID(UInt32(kAudioHardwarePropertyDefaultOutputDevice)).flatMap { Self.getString($0, UInt32(kAudioDevicePropertyDeviceUID)) }
        if uid != defaultUID { defaultUID = uid }
    }

    /// Makes `device` the default output. False when CoreAudio refused; the listener updates the state on success.
    @discardableResult
    func setDefaultOutput(_ device: OutputDevice) -> Bool {
        var address = Self.address(UInt32(kAudioHardwarePropertyDefaultOutputDevice), scope: Self.global)
        var id = AudioObjectID(device.objectID)
        return AudioObjectSetPropertyData(Self.system, &address, 0, nil, UInt32(MemoryLayout<AudioObjectID>.size), &id) == noErr
    }

    /// The UID of the device alert sounds play through, for diagnostics.
    func systemOutputUID() -> String? {
        Self.defaultOutputID(UInt32(kAudioHardwarePropertyDefaultSystemOutputDevice)).flatMap { Self.getString($0, UInt32(kAudioDevicePropertyDeviceUID)) }
    }

    // MARK: Reading

    private nonisolated static func makeListener(_ action: @escaping @MainActor @Sendable () -> Void) -> AudioObjectPropertyListenerBlock {
        { _, _ in Task { @MainActor in action() } }
    }

    private nonisolated static func address(_ selector: UInt32, scope: UInt32 = output) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: UInt32(kAudioObjectPropertyElementMain))
    }

    private nonisolated static func deviceIDs() -> [AudioObjectID] {
        var address = address(UInt32(kAudioHardwarePropertyDevices), scope: global)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &ids) == noErr else { return [] }
        return ids
    }

    private nonisolated static func defaultOutputID(_ selector: UInt32) -> AudioObjectID? {
        var address = address(selector, scope: global)
        var id = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &id) == noErr, id != kAudioObjectUnknown else { return nil }
        return id
    }

    /// The device as an output, or nil when it has no output stream, is hidden, can't be the default, or has no UID.
    private nonisolated static func readOutput(_ id: AudioObjectID) -> OutputDevice? {
        let streams = outputStreams(of: id)
        guard !streams.isEmpty,
              getUInt32(id, UInt32(kAudioDevicePropertyIsHidden), scope: global) ?? 0 == 0,
              getUInt32(id, UInt32(kAudioDevicePropertyDeviceCanBeDefaultDevice), scope: output) ?? 1 != 0,
              let uid = getString(id, UInt32(kAudioDevicePropertyDeviceUID)) else { return nil }
        let name = getString(id, UInt32(kAudioObjectPropertyName)) ?? "Output"
        let transport = getUInt32(id, UInt32(kAudioDevicePropertyTransportType), scope: global)
        let terminalTypes = streams.compactMap { getUInt32($0, UInt32(kAudioStreamPropertyTerminalType), scope: global) }
        let kind = AudioOutput.classify(transport: transport, dataSource: getUInt32(id, UInt32(kAudioDevicePropertyDataSource), scope: output),
                                        terminalTypes: terminalTypes, modelUID: getString(id, UInt32(kAudioDevicePropertyModelUID)), name: name)
        return OutputDevice(objectID: id, uid: uid, name: name, transport: transport, output: kind,
                            sampleRate: getFloat64(id, UInt32(kAudioDevicePropertyNominalSampleRate)), volumeSettable: volumeSettable(id))
    }

    private nonisolated static func outputStreams(of id: AudioObjectID) -> [AudioObjectID] {
        var address = address(UInt32(kAudioDevicePropertyStreams))
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(id, &address, 0, nil, &size) == noErr, size > 0 else { return [] }
        var streams = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &streams) == noErr else { return [] }
        return streams
    }

    private nonisolated static func volumeSettable(_ id: AudioObjectID) -> Bool {
        var address = address(UInt32(kAudioHardwareServiceDeviceProperty_VirtualMainVolume))
        guard AudioObjectHasProperty(id, &address) else { return false }
        var settable: DarwinBoolean = false
        return AudioObjectIsPropertySettable(id, &address, &settable) == noErr && settable.boolValue
    }

    private nonisolated static func getUInt32(_ id: AudioObjectID, _ selector: UInt32, scope: UInt32) -> UInt32? {
        var address = address(selector, scope: scope)
        guard AudioObjectHasProperty(id, &address) else { return nil }
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr else { return nil }
        return value
    }

    private nonisolated static func getFloat64(_ id: AudioObjectID, _ selector: UInt32) -> Double? {
        var address = address(selector, scope: global)
        guard AudioObjectHasProperty(id, &address) else { return nil }
        var value: Float64 = 0
        var size = UInt32(MemoryLayout<Float64>.size)
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr else { return nil }
        return value
    }

    private nonisolated static func getString(_ id: AudioObjectID, _ selector: UInt32) -> String? {
        var address = address(selector, scope: global)
        guard AudioObjectHasProperty(id, &address) else { return nil }
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr, let value else { return nil }
        return value.takeRetainedValue() as String
    }
}
