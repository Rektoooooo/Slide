import AVFoundation
import CoreAudio

/// Holds the AirPods microphone open with a silent IOProc, so calls and dictation start without the output switching
/// to call quality first. It only makes sense while High Stereo is on: with the mode off, an open microphone forces
/// the output down to 24 kHz. `HighStereo` decides when (`QualityPolicy.instantMicShouldRun`); this type only holds
/// the stream. It needs Microphone permission.
@MainActor
final class InstantMic {
    private(set) var deviceID = AudioObjectID(kAudioObjectUnknown)
    private var procID: AudioDeviceIOProcID?
    private let queue = DispatchQueue(label: "dev.sebkucera.Slide.InstantMic", qos: .utility)

    var isRunning: Bool { procID != nil }

    static var permissionGranted: Bool { AVCaptureDevice.authorizationStatus(for: .audio) == .authorized }

    /// Refused earlier (or by a profile): macOS won't ask again, only System Settings can turn it on.
    static var permissionRefused: Bool {
        let status = AVCaptureDevice.authorizationStatus(for: .audio)
        return status == .denied || status == .restricted
    }

    /// Asks for Microphone permission. Call it only when the user turns the option on.
    static func requestPermission() async -> Bool {
        await AVCaptureDevice.requestAccess(for: .audio)
    }

    /// Runs on `device` when `shouldRun` and the device is known, otherwise stops. A different device restarts it.
    func update(shouldRun: Bool, device: AudioObjectID?) {
        guard shouldRun, let device, device != kAudioObjectUnknown else { stop(); return }
        if procID != nil, deviceID == device { return }
        stop()
        start(device)
    }

    /// Stops the stream and gives the microphone back. Safe to call any time.
    func stop() {
        guard let procID else { return }
        AudioDeviceStop(deviceID, procID)
        AudioDeviceDestroyIOProcID(deviceID, procID)
        self.procID = nil
        deviceID = AudioObjectID(kAudioObjectUnknown)
    }

    private func start(_ device: AudioObjectID) {
        var id: AudioDeviceIOProcID?
        guard AudioDeviceCreateIOProcIDWithBlock(&id, device, queue, Self.noOpBlock()) == noErr, let id else { return }
        guard AudioDeviceStart(device, id) == noErr else {
            AudioDeviceDestroyIOProcID(device, id)
            return
        }
        procID = id
        deviceID = device
    }

    /// Built outside any actor-isolated context: the block runs on the audio queue, and a main-actor closure there
    /// is checked at runtime (see tasks/lessons.md).
    private nonisolated static func noOpBlock() -> AudioDeviceIOBlock {
        { _, _, _, _, _ in }
    }
}
