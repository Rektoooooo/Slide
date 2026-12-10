import Foundation

/// How a "Pause briefly" run ended.
enum PauseOutcome: Equatable, Sendable {
    /// The mode is on and confirmed; playback was resumed.
    case switched
    /// The output never went idle after pausing, so the pause was undone.
    case outputStayedBusy
    /// The output went idle but the mode didn't take (or confirm); playback was resumed anyway.
    case didNotHold
    /// The key reached another app (it started playing) instead of pausing what holds the output: pressed again at
    /// once to undo.
    case reachedAnotherApp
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
        /// An app that wasn't playing to the output before the press now is: the key started it.
        var anotherAppStarted = false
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
            if observation.anotherAppStarted { return finish(.reachedAnotherApp) }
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

    /// The line next to the button. The play/pause key reaches the app macOS considers "now playing", so a single app
    /// playing is named; with none or several, it stays general.
    static func buttonCaption(names: [String]) -> String {
        let unique = Array(Set(names))
        let what = unique.count == 1 ? unique[0] : "playback"
        return "Pauses \(what) for a few seconds, switches, then resumes."
    }

    /// The result line for a failed run; nil for `.switched` (the row disappears).
    static func message(for outcome: PauseOutcome, names: [String]) -> String? {
        switch outcome {
        case .switched: nil
        case .outputStayedBusy:
            "\(names.first ?? "Audio") kept the output busy after pausing. Pause it yourself to switch."
        case .didNotHold: "The AirPods didn't take the mode. Try again in a moment."
        case .reachedAnotherApp:
            "The pause key reached another app, not \(names.first ?? "what's playing"). Pause it yourself to switch."
        }
    }
}
