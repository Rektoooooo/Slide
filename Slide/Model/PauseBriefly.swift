import Foundation

/// How a "Pause briefly" run ended.
enum PauseOutcome: Equatable, Sendable {
    /// The mode is on and confirmed; playback was resumed.
    case switched
    /// The output never went idle after pausing, so the pause was undone.
    case outputStayedBusy
    /// The output went idle but the mode didn't take (or confirm); playback was resumed anyway.
    case didNotHold
}

/// "Pause briefly" as a pure state machine: the runner presses play/pause, then asks `next` every `tick` with what it
/// sees, and does what the step says. Every run presses play/pause exactly twice: once to pause, and once at the end to
/// resume (or, when the output never went idle, to undo the first press). It never ends without the second press.
struct PauseBriefly {
    /// What the runner observes on each tick.
    struct Observation: Equatable, Sendable {
        /// `DeviceIsRunningSomewhere` on the output.
        var outputRunning: Bool
        /// High Stereo's status is `.on` and its confirming re-read is done.
        var modeConfirmed: Bool
    }

    enum Step: Equatable, Sendable {
        /// Press play/pause now, then keep ticking.
        case pressPlayPause
        /// Nothing yet; observe again after a tick.
        case wait
        /// Press play/pause once more (resume, or undo), then report the outcome.
        case pressPlayPauseAndFinish(PauseOutcome)
    }

    static let tick: Duration = .milliseconds(100)
    static let idleTimeoutTicks = 40
    static let modeTimeoutTicks = 30

    private enum Phase: Equatable {
        case start
        case waitingForIdle(ticks: Int)
        case waitingForMode(ticks: Int)
        case finished
    }

    private var phase = Phase.start

    /// The next step for this observation. The first call (any observation) asks for the pause.
    mutating func next(_ observation: Observation) -> Step {
        switch phase {
        case .start:
            phase = .waitingForIdle(ticks: 0)
            return .pressPlayPause
        case .waitingForIdle(let ticks):
            if observation.outputRunning {
                if ticks + 1 >= Self.idleTimeoutTicks { return finish(.outputStayedBusy) }
                phase = .waitingForIdle(ticks: ticks + 1)
                return .wait
            }
            return waitForMode(observation, ticks: 0)
        case .waitingForMode(let ticks):
            return waitForMode(observation, ticks: ticks)
        case .finished:
            return .wait
        }
    }

    private mutating func waitForMode(_ observation: Observation, ticks: Int) -> Step {
        if observation.modeConfirmed { return finish(.switched) }
        if ticks + 1 >= Self.modeTimeoutTicks { return finish(.didNotHold) }
        phase = .waitingForMode(ticks: ticks + 1)
        return .wait
    }

    private mutating func finish(_ outcome: PauseOutcome) -> Step {
        phase = .finished
        return .pressPlayPauseAndFinish(outcome)
    }

    // MARK: Captions

    /// The line above the button: who is playing, and why the switch waits.
    static func playingCaption(names: [String]) -> String {
        var seen = Set<String>()
        let unique = names.filter { seen.insert($0).inserted }
        switch unique.count {
        case 0: return "Audio is playing, so the switch waits for a pause."
        case 1: return "\(unique[0]) is playing, so the switch waits for a pause."
        case 2: return "\(unique[0]) and \(unique[1]) are playing, so the switch waits for a pause."
        default: return "\(unique[0]) and \(unique.count - 1) other apps are playing, so the switch waits for a pause."
        }
    }

    /// The result line for a failed run; nil for `.switched` (the row disappears).
    static func message(for outcome: PauseOutcome, names: [String]) -> String? {
        switch outcome {
        case .switched: nil
        case .outputStayedBusy:
            "\(names.first ?? "Audio") kept the output busy after pausing. Pause it yourself to switch."
        case .didNotHold: "The AirPods didn't take the mode. Try again in a moment."
        }
    }
}
