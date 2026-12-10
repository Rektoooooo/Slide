import Testing
@testable import Slide

/// App names are made up.
struct PauseBrieflyTests {
    private typealias Obs = PauseBriefly.Observation
    private let busy = Obs(outputRunning: true, modeConfirmed: false)
    private let idle = Obs(outputRunning: false, modeConfirmed: false)
    private let confirmed = Obs(outputRunning: false, modeConfirmed: true)

    /// Drives the machine with `observations`, repeating the last one, and returns the steps up to the finish.
    private func run(_ observations: [Obs], limit: Int = 500) -> [PauseBriefly.Step] {
        var machine = PauseBriefly()
        var steps: [PauseBriefly.Step] = []
        for i in 0..<limit {
            let step = machine.next(observations[min(i, observations.count - 1)])
            steps.append(step)
            if case .pressPlayPauseAndFinish = step { break }
        }
        return steps
    }

    private func presses(_ steps: [PauseBriefly.Step]) -> Int {
        steps.filter {
            switch $0 {
            case .pressPlayPause, .pressPlayPauseAndFinish: true
            case .wait: false
            }
        }.count
    }

    @Test func firstStepPauses() {
        var machine = PauseBriefly()
        #expect(machine.next(busy) == .pressPlayPause)
    }

    @Test func switchedWhenIdleThenConfirmed() {
        let steps = run([busy, busy, busy, idle, idle, confirmed])
        #expect(steps.last == .pressPlayPauseAndFinish(.switched))
        #expect(presses(steps) == 2)
    }

    @Test func switchedAtOnceWhenAlreadyConfirmedOnTheIdleTick() {
        let steps = run([busy, confirmed])
        #expect(steps == [.pressPlayPause, .pressPlayPauseAndFinish(.switched)])
    }

    @Test func staysBusyUndoesThePauseAfterFourSeconds() {
        let steps = run([busy])
        #expect(steps.last == .pressPlayPauseAndFinish(.outputStayedBusy))
        // One pause, then 39 waits (4 s at 100 ms), then the undo.
        #expect(steps.count == 1 + PauseBriefly.idleTimeoutTicks)
        #expect(presses(steps) == 2)
    }

    @Test func neverReportsSwitchedWhenItNeverWentIdle() {
        // Even if the mode looks confirmed, a busy output is not a switch.
        let steps = run([busy, Obs(outputRunning: true, modeConfirmed: true)])
        #expect(steps.last == .pressPlayPauseAndFinish(.outputStayedBusy))
    }

    @Test func didNotHoldStillResumes() {
        let steps = run([busy, idle])
        #expect(steps.last == .pressPlayPauseAndFinish(.didNotHold))
        #expect(steps.count == 1 + PauseBriefly.modeTimeoutTicks)
        #expect(presses(steps) == 2)
    }

    @Test func modeWaitStartsWhenTheOutputGoesIdle() {
        // 20 busy ticks, then idle: the 3 s mode wait starts then, not at the first press.
        let observations = [busy] + Array(repeating: busy, count: 20) + [idle]
        let steps = run(observations)
        #expect(steps.last == .pressPlayPauseAndFinish(.didNotHold))
        #expect(steps.count == 1 + 20 + PauseBriefly.modeTimeoutTicks)
    }

    @Test func finishedMachineOnlyWaits() {
        var machine = PauseBriefly()
        _ = machine.next(busy)
        _ = machine.next(confirmed)
        #expect(machine.next(confirmed) == .wait)
    }

    @Test func playKeyPassesThroughSlidesTap() {
        let down = MediaPlayback.data1(down: true)
        let up = MediaPlayback.data1(down: false)
        #expect(down == (16 << 16) | (0xA << 8))
        #expect(up == (16 << 16) | (0xB << 8))
        #expect(MediaKeyEvent.decode(data1: down) == nil)
        #expect(MediaKeyEvent.decode(data1: up) == nil)
    }

    @Test func playingCaptions() {
        #expect(PauseBriefly.playingCaption(names: []) == "Audio is playing, so the switch waits for a pause.")
        #expect(PauseBriefly.playingCaption(names: ["Tunely"]) == "Tunely is playing, so the switch waits for a pause.")
        #expect(PauseBriefly.playingCaption(names: ["Tunely", "Tunely"]) == "Tunely is playing, so the switch waits for a pause.")
        #expect(PauseBriefly.playingCaption(names: ["Tunely", "Clipper"]) == "Tunely and Clipper are playing, so the switch waits for a pause.")
        #expect(PauseBriefly.playingCaption(names: ["Tunely", "Clipper", "Podder"]) == "Tunely and 2 other apps are playing, so the switch waits for a pause.")
    }

    @Test func resultMessages() {
        #expect(PauseBriefly.message(for: .switched, names: ["Tunely"]) == nil)
        #expect(PauseBriefly.message(for: .outputStayedBusy, names: ["Tunely"]) == "Tunely kept the output busy after pausing. Pause it yourself to switch.")
        #expect(PauseBriefly.message(for: .outputStayedBusy, names: []) == "Audio kept the output busy after pausing. Pause it yourself to switch.")
        #expect(PauseBriefly.message(for: .didNotHold, names: []) == "The AirPods didn't take the mode. Try again in a moment.")
    }
}
