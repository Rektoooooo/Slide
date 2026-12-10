import Testing
@testable import Slide

/// Synthetic values only.
struct QualityPolicyTests {
    /// Enabled, capable output, idle output, off, nobody blocking: the engage case.
    private func inputs(_ edit: (inout QualityInputs) -> Void = { _ in }) -> QualityInputs {
        var i = QualityInputs(
            enabled: true, outputIsBluetoothWithHighStereo: true, currentlyOn: false, outputRunning: false,
            userIdleSeconds: 5, idleLimitSeconds: 600, screenLocked: false, asleep: false,
            airbandRunning: false, bluetoothHIDConnected: false, instantMicEnabled: true)
        edit(&i)
        return i
    }

    private func decide(_ edit: (inout QualityInputs) -> Void = { _ in }) -> (decision: QualityDecision, status: QualityStatus) {
        QualityPolicy.decide(inputs(edit))
    }

    // MARK: Engage and wait

    @Test func engagesWhenIdleAndOff() {
        let result = decide()
        #expect(result.decision == .engage)
        #expect(result.status == .on)
    }

    @Test func engagesWhenTheValueIsUnreadable() {
        #expect(decide { $0.currentlyOn = nil }.decision == .engage)
    }

    @Test func waitsWhilePlaying() {
        let result = decide { $0.outputRunning = true }
        #expect(result.decision == .nothing)
        #expect(result.status == .waitingForPlaybackToStop)
    }

    @Test func doesNothingWhenAlreadyOn() {
        let result = decide { $0.currentlyOn = true }
        #expect(result.decision == .nothing)
        #expect(result.status == .on)
    }

    @Test func staysOnWhilePlaying() {
        let result = decide { $0.currentlyOn = true; $0.outputRunning = true }
        #expect(result.decision == .nothing)
        #expect(result.status == .on)
    }

    @Test func idleLimitZeroMeansNever() {
        #expect(decide { $0.idleLimitSeconds = 0; $0.userIdleSeconds = 100_000 }.decision == .engage)
    }

    // MARK: Release

    @Test func releasesWhenDisabled() {
        let result = decide { $0.enabled = false; $0.currentlyOn = true }
        #expect(result.decision == .release)
        #expect(result.status == .off)
    }

    // MARK: Ownership

    /// After a reinstall the mode is still on from the killed copy: the new copy must own it, or the switch can't turn
    /// it off.
    @Test func adoptsAModeFoundOnWhileEnabled() {
        #expect(QualityPolicy.adoptsExistingMode(inputs { $0.currentlyOn = true }))
        #expect(QualityPolicy.adoptsExistingMode(inputs { $0.currentlyOn = true; $0.outputRunning = true }))
    }

    @Test func leavesOtherModesAlone() {
        #expect(!QualityPolicy.adoptsExistingMode(inputs { $0.currentlyOn = true; $0.enabled = false }))
        #expect(!QualityPolicy.adoptsExistingMode(inputs { $0.currentlyOn = true; $0.airbandRunning = true }))
        #expect(!QualityPolicy.adoptsExistingMode(inputs { $0.currentlyOn = true; $0.outputIsBluetoothWithHighStereo = false }))
        #expect(!QualityPolicy.adoptsExistingMode(inputs { $0.currentlyOn = false }))
        #expect(!QualityPolicy.adoptsExistingMode(inputs { $0.currentlyOn = nil }))
    }

    @Test func disabledAndOffDoesNothing() {
        let result = decide { $0.enabled = false }
        #expect(result.decision == .nothing)
        #expect(result.status == .off)
    }

    @Test func releasesWhenIdlePastTheLimit() {
        let result = decide { $0.currentlyOn = true; $0.userIdleSeconds = 600 }
        #expect(result.decision == .release)
        #expect(result.status == .idleReleased)
    }

    @Test func staysOnJustBeforeTheLimit() {
        #expect(decide { $0.currentlyOn = true; $0.userIdleSeconds = 599 }.decision == .nothing)
    }

    @Test func idleAndOffDoesNotEngage() {
        let result = decide { $0.userIdleSeconds = 900 }
        #expect(result.decision == .nothing)
        #expect(result.status == .idleReleased)
    }

    @Test func releasesWhenLocked() {
        let result = decide { $0.currentlyOn = true; $0.screenLocked = true }
        #expect(result.decision == .release)
        #expect(result.status == .idleReleased)
    }

    @Test func releasesWhenAsleep() {
        let result = decide { $0.currentlyOn = true; $0.asleep = true }
        #expect(result.decision == .release)
        #expect(result.status == .idleReleased)
    }

    @Test func lockedOrAsleepAndOffDoesNotEngage() {
        #expect(decide { $0.screenLocked = true }.decision == .nothing)
        #expect(decide { $0.asleep = true }.decision == .nothing)
    }

    // MARK: Blocks

    @Test func airbandBlocksEveryWrite() {
        let engage = decide { $0.airbandRunning = true }
        #expect(engage.decision == .nothing)
        #expect(engage.status == .blockedByAirband)

        let idle = decide { $0.airbandRunning = true; $0.currentlyOn = true; $0.userIdleSeconds = 9_999 }
        #expect(idle.decision == .nothing)
        let disabled = decide { $0.airbandRunning = true; $0.currentlyOn = true; $0.enabled = false }
        #expect(disabled.decision == .nothing)
        #expect(disabled.status == .off)
    }

    @Test func bluetoothHIDBlocksEngaging() {
        let result = decide { $0.bluetoothHIDConnected = true }
        #expect(result.decision == .nothing)
        #expect(result.status == .blockedByBluetoothHID)
    }

    @Test func bluetoothHIDDoesNotStopAReleaseOrAnOnMode() {
        #expect(decide { $0.bluetoothHIDConnected = true; $0.currentlyOn = true }.status == .on)
        #expect(decide { $0.bluetoothHIDConnected = true; $0.currentlyOn = true; $0.enabled = false }.decision == .release)
    }

    @Test func otherOutputsAreNotAirPods() {
        let result = decide { $0.outputIsBluetoothWithHighStereo = false; $0.currentlyOn = nil }
        #expect(result.decision == .nothing)
        #expect(result.status == .notAirPods)
    }

    @Test func disabledWinsOverNotAirPods() {
        #expect(decide { $0.enabled = false; $0.outputIsBluetoothWithHighStereo = false }.status == .off)
    }

    // MARK: Instant mic

    private func micRuns(permission: Bool = true, _ edit: (inout QualityInputs) -> Void = { _ in }) -> Bool {
        let i = inputs { $0.currentlyOn = true; edit(&$0) }
        let status = QualityPolicy.decide(i).status
        return QualityPolicy.instantMicShouldRun(inputs: i, status: status, micPermissionGranted: permission)
    }

    @Test func instantMicRunsWhenConfirmedOn() {
        #expect(micRuns())
    }

    @Test func instantMicNeedsTheModeConfirmedOn() {
        #expect(!micRuns { $0.currentlyOn = false })
        #expect(!micRuns { $0.currentlyOn = nil })
        // An engage decision alone (still reading 0) must not open the microphone.
        let pending = inputs()
        let status = QualityPolicy.decide(pending).status
        #expect(!QualityPolicy.instantMicShouldRun(inputs: pending, status: status, micPermissionGranted: true))
    }

    @Test func instantMicNeedsTheOptionAndPermission() {
        #expect(!micRuns { $0.instantMicEnabled = false })
        #expect(!micRuns(permission: false))
    }

    @Test func instantMicStopsForEveryBlockAndRelease() {
        #expect(!micRuns { $0.airbandRunning = true })
        #expect(!micRuns { $0.bluetoothHIDConnected = true })
        #expect(!micRuns { $0.enabled = false })
        #expect(!micRuns { $0.screenLocked = true })
        #expect(!micRuns { $0.asleep = true })
        #expect(!micRuns { $0.userIdleSeconds = 9_999 })
        #expect(!micRuns { $0.outputIsBluetoothWithHighStereo = false })
    }

    // MARK: Matching and HID

    @Test func headsetDevicesShareTheAddress() {
        #expect(HeadsetMatch.matches(outputUID: "AA-BB-CC-00-11-22:output", inputUID: "AA-BB-CC-00-11-22:input",
                                     outputModelUID: "m", inputModelUID: "m", outputName: "A", inputName: "A"))
        #expect(!HeadsetMatch.matches(outputUID: "AA-BB-CC-00-11-22:output", inputUID: "AA-BB-CC-00-11-33:input",
                                      outputModelUID: "m", inputModelUID: "m", outputName: "A", inputName: "A"))
    }

    @Test func headsetFallsBackToModelAndName() {
        #expect(HeadsetMatch.matches(outputUID: "out", inputUID: "in",
                                     outputModelUID: "m", inputModelUID: "m", outputName: "A", inputName: "A"))
        #expect(!HeadsetMatch.matches(outputUID: "out", inputUID: "in",
                                      outputModelUID: "m", inputModelUID: "m", outputName: "A", inputName: "B"))
        #expect(!HeadsetMatch.matches(outputUID: "out", inputUID: "in",
                                      outputModelUID: nil, inputModelUID: nil, outputName: "A", inputName: "A"))
    }

    @Test func hidClassification() {
        #expect(BluetoothHID.isKeyboardOrMouse(transport: "Bluetooth", usagePage: 1, usage: 6))
        #expect(BluetoothHID.isKeyboardOrMouse(transport: "Bluetooth Low Energy", usagePage: 1, usage: 2))
        #expect(!BluetoothHID.isKeyboardOrMouse(transport: "USB", usagePage: 1, usage: 6))
        #expect(!BluetoothHID.isKeyboardOrMouse(transport: "Bluetooth", usagePage: 12, usage: 1))
        #expect(!BluetoothHID.isKeyboardOrMouse(transport: "Bluetooth", usagePage: 1, usage: 4))
        #expect(!BluetoothHID.isKeyboardOrMouse(transport: nil, usagePage: 1, usage: 6))
    }
}
