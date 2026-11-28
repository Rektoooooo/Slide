import AppKit
import Carbon.HIToolbox
import Testing
@testable import Slide

struct StatusTests {
    @Test func capsLockLabels() {
        let on = StatusState(kind: .capsLock, isActive: true)
        #expect(on.title == "Caps Lock On")
        #expect(on.shortState == "On")
        #expect(on.symbol == "capslock.fill")
        #expect(!on.isWarning)
        #expect(StatusState(kind: .capsLock, isActive: false).title == "Caps Lock Off")
    }

    @Test func microphoneLabels() {
        let muted = StatusState(kind: .microphone, isActive: true)
        #expect(muted.title == "Microphone Off")
        #expect(muted.shortState == "Muted")
        #expect(muted.symbol == "mic.slash.fill")
        #expect(muted.isWarning)
        #expect(StatusState(kind: .microphone, isActive: false).title == "Microphone On")
    }

    @Test func unmutableMicrophone() {
        let state = StatusState(kind: .microphone, isActive: false, unsupportedDevice: "iPhone Microphone")
        #expect(state.title == "Can't mute iPhone Microphone")
        #expect(state.shortState == "Can't mute")
        #expect(state.isWarning)
    }

    @Test func everyStatusSymbolExists() {
        let states = [StatusState(kind: .capsLock, isActive: true), StatusState(kind: .capsLock, isActive: false),
                      StatusState(kind: .microphone, isActive: true), StatusState(kind: .microphone, isActive: false),
                      StatusState(kind: .microphone, isActive: false, unsupportedDevice: "x")]
        for state in states {
            #expect(NSImage(systemSymbolName: state.symbol, accessibilityDescription: nil) != nil, "\(state.symbol)")
        }
    }

    @Test func muteStrategy() {
        // As measured: the MacBook Pro microphone has a settable mute; an iPhone's Continuity mic has nothing.
        #expect(MicMuteStrategy.choose(muteSettable: true, volumeSettable: true) == .mute)
        #expect(MicMuteStrategy.choose(muteSettable: false, volumeSettable: true) == .volume)
        #expect(MicMuteStrategy.choose(muteSettable: false, volumeSettable: false) == .unsupported)
    }

    @Test func shortcutsMatchCarbon() {
        #expect(MicShortcut.controlOptionM.keyCode == UInt32(kVK_ANSI_M))
        #expect(MicShortcut.controlOptionM.carbonModifiers == UInt32(controlKey | optionKey))
        #expect(MicShortcut.controlOptionCommandM.carbonModifiers == UInt32(controlKey | optionKey | cmdKey))
        #expect(MicShortcut.optionShiftM.carbonModifiers == UInt32(optionKey | shiftKey))
    }
}
