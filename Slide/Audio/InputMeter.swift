import CoreAudio
import os

/// The loudest sample the audio thread has seen since the main actor last asked. The only thing the two share.
final class PeakBox: Sendable {
    private let value = OSAllocatedUnfairLock(initialState: Float(0))

    /// Audio thread.
    func record(_ peak: Float) {
        value.withLock { $0 = max($0, peak) }
    }

    /// The peak since the last call, and starts over.
    func take() -> Float {
        value.withLock { current in
            defer { current = 0 }
            return current
        }
    }
}

/// Reads the level of one input device through an IOProc, for the panel's meter. Opening a microphone shows the
/// system's mic indicator and, for a Bluetooth headset, drops it to call quality: the caller only meters wired and
/// built-in inputs, and only once Microphone permission is granted. `stop()` (or releasing the meter) gives the
/// device back.
@MainActor
final class InputMeter {
    private let device: AudioObjectID
    private var procID: AudioDeviceIOProcID?
    private let box = PeakBox()
    private let queue = DispatchQueue(label: "dev.sebkucera.Slide.InputMeter", qos: .userInteractive)

    /// Starts reading `device`; nil when CoreAudio refuses.
    init?(device: AudioObjectID) {
        guard device != kAudioObjectUnknown else { return nil }
        self.device = device
        var id: AudioDeviceIOProcID?
        guard AudioDeviceCreateIOProcIDWithBlock(&id, device, queue, Self.makeBlock(box)) == noErr, let id else { return nil }
        guard AudioDeviceStart(device, id) == noErr else {
            AudioDeviceDestroyIOProcID(device, id)
            return nil
        }
        procID = id
    }

    /// The peak (0...1) since the last call.
    func takePeak() -> Double { Double(box.take()) }

    /// Stops the stream and gives the microphone back. Safe to call any time, more than once.
    func stop() {
        guard let procID else { return }
        AudioDeviceStop(device, procID)
        AudioDeviceDestroyIOProcID(device, procID)
        self.procID = nil
    }

    /// Built outside any actor-isolated context: the block runs on the audio queue, and a main-actor closure there is
    /// checked at runtime (see tasks/lessons.md). It touches only the lock-protected box.
    private nonisolated static func makeBlock(_ box: PeakBox) -> AudioDeviceIOBlock {
        { _, input, _, _, _ in
            var peak: Float = 0
            let buffers = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
            for buffer in buffers {
                guard let data = buffer.mData else { continue }
                let samples = data.assumingMemoryBound(to: Float.self)
                for index in 0..<Int(buffer.mDataByteSize) / MemoryLayout<Float>.size {
                    peak = max(peak, abs(samples[index]))
                }
            }
            box.record(peak)
        }
    }
}
