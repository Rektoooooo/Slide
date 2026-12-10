import SwiftUI
import os

/// Under the current output while it is in call quality and High Stereo isn't on ("Pause briefly" covers the state
/// where it is waiting for playback to stop): who holds the AirPods mic, and a
/// button that moves the default input elsewhere so the headset can return to 48 kHz. Owns its own state; the polling
/// task lives and dies with the row.
struct CallQualityRow: View {
    let model: SoundPanelModel
    let device: OutputDevice

    private enum Phase: Equatable {
        case idle
        /// The input was switched; waiting a moment to read the rate again.
        case checking
        /// The rate is still low: something else holds the mic.
        case stillBusy
        case refused
    }

    @State private var users: [MicUser] = []
    @State private var phase = Phase.idle

    private static let log = Logger(subsystem: "dev.sebkucera.Slide", category: "panel")

    private var visible: Bool {
        model.badge(for: device)?.kind == .callQuality
            && model.highStereo.status != .on && model.highStereo.status != .waitingForPlaybackToStop
    }

    /// The headset's own input, for finding who uses it.
    private var headsetInput: InputDevice? {
        model.devices.inputs.first { input in
            input.isBluetooth && HeadsetMatch.matches(outputUID: device.uid, inputUID: input.uid,
                                                      outputModelUID: nil, inputModelUID: nil,
                                                      outputName: device.name, inputName: input.name)
        }
    }

    /// The input a press would switch to; nil when there is none or it already is the default (switching would
    /// change nothing).
    private var restoreTarget: InputDevice? {
        guard let target = CallQuality.restoreInput(from: model.devices.inputs),
              target.uid != model.devices.defaultInputUID else { return nil }
        return target
    }

    var body: some View {
        if visible {
            VStack(alignment: .leading, spacing: 6) {
                Text(caption)
                    .foregroundStyle(.secondary)
                if phase == .idle || phase == .checking, let target = restoreTarget {
                    HStack(spacing: 8) {
                        PanelPillButton(title: "Restore 48 kHz", enabled: phase == .idle) { restore(to: target) }
                        Text("Switches the input to \(target.name).")
                            .foregroundStyle(.tertiary)
                            .lineLimit(2)
                    }
                }
            }
            .font(.system(size: 11))
            .padding(.leading, PanelMetrics.inset + 36)
            .padding(.trailing, PanelMetrics.inset)
            .padding(.top, 2)
            .padding(.bottom, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .task { await pollUsers() }
            .task(id: phase) { await checkRate() }
        }
    }

    private var caption: String {
        let names = users.map(\.name)
        return switch phase {
        case .stillBusy: CallQuality.stillUsingCaption(names: names)
        case .refused: "Couldn't switch the input."
        case .idle, .checking: CallQuality.usageCaption(names: names)
        }
    }

    private func restore(to target: InputDevice) {
        guard model.devices.setDefaultInput(target) else {
            Self.log.error("restoring 48 kHz: switching the input was refused")
            phase = .refused
            return
        }
        model.devices.refresh()
        phase = .checking
    }

    /// About once a second while the row shows.
    private func pollUsers() async {
        while !Task.isCancelled {
            var read: [MicUser] = []
            if let input = headsetInput { read = await MicUsers.read(inputDevice: input.objectID) }
            if read != users { users = read }
            try? await Task.sleep(for: .seconds(1))
        }
    }

    /// After a switch: look at the rate again once the headset has had time to change format.
    private func checkRate() async {
        guard phase == .checking else { return }
        try? await Task.sleep(for: .milliseconds(1500))
        guard !Task.isCancelled else { return }
        let rate = await MicUsers.outputSampleRate(of: device.objectID)
        guard !Task.isCancelled else { return }
        if let rate, rate >= AudioQuality.callQualityBelow {
            // The badge follows the rate; refresh the list too in case this output isn't watched by High Stereo.
            model.devices.refresh()
            phase = .idle
        } else {
            phase = .stillBusy
        }
    }
}

/// Under the High-quality mic mode switch while the mode waits for playback to stop: the button pauses the player for
/// a few seconds so the mode can engage, then resumes it. Never automatic.
struct PauseBrieflyRow: View {
    let model: SoundPanelModel

    @State private var playing: [MicUser] = []
    @State private var running = false
    @State private var failure: PauseOutcome?

    var body: some View {
        if model.highStereo.status == .waitingForPlaybackToStop {
            let names = playing.map(\.name)
            VStack(alignment: .leading, spacing: 6) {
                Text(PauseBriefly.playingCaption(names: names))
                    .foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    PanelPillButton(title: running ? "Switching…" : "Pause briefly", enabled: !running) { start() }
                    Text("Pauses for a few seconds, switches, then resumes.")
                        .foregroundStyle(.tertiary)
                        .lineLimit(2)
                }
                if let failure, let message = PauseBriefly.message(for: failure, names: names) {
                    Text(message).foregroundStyle(PanelPalette.orange)
                }
            }
            .font(.system(size: 11))
            .padding(.horizontal, PanelMetrics.inset)
            .padding(.top, 2)
            .padding(.bottom, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .task { await pollPlayers() }
        }
    }

    /// An unstructured task on purpose: closing the panel mid-run must not cancel the wait or skip the resume press.
    private func start() {
        running = true
        failure = nil
        Task {
            let outcome = await model.highStereo.pauseBrieflyToSwitch()
            running = false
            if outcome != .switched { failure = outcome }
        }
    }

    /// About once a second while the row shows.
    private func pollPlayers() async {
        while !Task.isCancelled {
            var read: [MicUser] = []
            if let output = model.current { read = await MicUsers.read(outputDevice: output.objectID) }
            if read != playing { playing = read }
            try? await Task.sleep(for: .seconds(1))
        }
    }
}
