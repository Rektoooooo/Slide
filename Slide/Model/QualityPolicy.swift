import Foundation

/// Everything the High Stereo policy looks at, as plain values. The controller samples the Mac into this; the policy
/// itself touches nothing.
struct QualityInputs: Equatable, Sendable {
    /// The user's "High Stereo" setting.
    var enabled: Bool
    /// The default output is a Bluetooth device that exposes the `'btfo'` property.
    var outputIsBluetoothWithHighStereo: Bool
    /// The property's current value; nil when it can't be read.
    var currentlyOn: Bool?
    /// `DeviceIsRunningSomewhere` on the output: something is playing through it.
    var outputRunning: Bool
    var userIdleSeconds: TimeInterval
    /// Seconds of inactivity before the mode is released; 0 = never.
    var idleLimitSeconds: TimeInterval
    /// Already `false` unless the user wants a release on lock and sleep.
    var screenLocked: Bool
    var asleep: Bool
    var airbandRunning: Bool
    var bluetoothHIDConnected: Bool
    var instantMicEnabled: Bool
}

enum QualityDecision: Equatable, Sendable {
    /// Write `'btfo'` = 1.
    case engage
    /// Write `'btfo'` = 0 (the controller only does it when Slide owns the mode; see `adoptsExistingMode`).
    case release
    /// No write.
    case nothing
}

/// What a future UI shows.
enum QualityStatus: Equatable, Sendable {
    case off
    /// High Stereo is on, or about to be (an engage decision reports `.on`; the controller corrects it if the
    /// re-read doesn't confirm).
    case on
    /// The output is playing, or the driver dropped the mode: Slide waits for it to go idle.
    case waitingForPlaybackToStop
    case blockedByAirband
    case blockedByBluetoothHID
    /// Released (or held back) because of inactivity, a locked screen or sleep.
    case idleReleased
    /// The default output isn't AirPods-like Bluetooth audio with High Stereo.
    case notAirPods
}

enum QualityPolicy {
    /// The decision and the status that goes with it. In order:
    /// 1. Disabled: release if on. Status off.
    /// 2. Output without High Stereo: nothing. Status notAirPods.
    /// 3. Airband running: nothing, never a write.
    /// 4. Asleep, locked or idle past the limit: release if on. Status idleReleased.
    /// 5. A Bluetooth keyboard or mouse: no engage.
    /// 6. Already on: nothing.
    /// 7. Output running: wait (the mode only takes while the output is idle).
    /// 8. Otherwise engage.
    static func decide(_ i: QualityInputs) -> (decision: QualityDecision, status: QualityStatus) {
        let on = i.currentlyOn == true
        guard i.enabled else {
            // Airband owns the property while it runs.
            return (on && !i.airbandRunning ? .release : .nothing, .off)
        }
        guard i.outputIsBluetoothWithHighStereo else { return (.nothing, .notAirPods) }
        if i.airbandRunning { return (.nothing, .blockedByAirband) }

        let idle = i.idleLimitSeconds > 0 && i.userIdleSeconds >= i.idleLimitSeconds
        if i.asleep || i.screenLocked || idle {
            return (on ? .release : .nothing, .idleReleased)
        }
        if i.bluetoothHIDConnected { return (.nothing, on ? .on : .blockedByBluetoothHID) }
        if on { return (.nothing, .on) }
        if i.outputRunning { return (.nothing, .waitingForPlaybackToStop) }
        return (.engage, .on)
    }

    /// Slide takes over a mode it finds on while the setting is on, so that switching the setting off, or quitting,
    /// switches it off. That's the state after a reinstall or a crash: the copy that switched the mode on was killed
    /// rather than quit, so it never gave it back, and the new copy didn't see it being switched on. Never while Airband
    /// runs (it owns the property then), and never with the setting off: a mode someone else switched on is left alone.
    static func adoptsExistingMode(_ i: QualityInputs) -> Bool {
        i.enabled && i.outputIsBluetoothWithHighStereo && i.currentlyOn == true && !i.airbandRunning
    }

    /// The silent microphone stream may run only while High Stereo is confirmed on (reading 1), the option is on,
    /// permission is granted and nothing blocks the mode. With the mode off it would force the output down to call
    /// quality.
    static func instantMicShouldRun(inputs i: QualityInputs, status: QualityStatus, micPermissionGranted: Bool) -> Bool {
        i.instantMicEnabled
            && micPermissionGranted
            && i.currentlyOn == true
            && status == .on
            && !i.airbandRunning
            && !i.bluetoothHIDConnected
            && !i.screenLocked
            && !i.asleep
    }
}

/// Pairs a Bluetooth headset's output device with its input device.
enum HeadsetMatch {
    /// A Bluetooth device's UID is `<address>:output` or `<address>:input`; the part before the last colon is shared.
    static func baseUID(_ uid: String) -> String? {
        guard let colon = uid.lastIndex(of: ":") else { return nil }
        let base = String(uid[..<colon])
        return base.isEmpty ? nil : base
    }

    /// Same address in the UID; failing that (no `:` suffix), same model UID and same name.
    static func matches(outputUID: String, inputUID: String,
                        outputModelUID: String?, inputModelUID: String?,
                        outputName: String?, inputName: String?) -> Bool {
        if let out = baseUID(outputUID), let inn = baseUID(inputUID) { return out == inn }
        guard let outputModelUID, !outputModelUID.isEmpty, outputModelUID == inputModelUID,
              let outputName, let inputName else { return false }
        return outputName == inputName
    }
}

/// Reads a registry entry's HID properties into "is this a Bluetooth keyboard or mouse".
enum BluetoothHID {
    static func isKeyboardOrMouse(transport: String?, usagePage: Int?, usage: Int?) -> Bool {
        guard let transport, transport == "Bluetooth" || transport == "Bluetooth Low Energy" else { return false }
        return usagePage == 1 && (usage == 2 || usage == 6)
    }
}
