import AppKit

/// Posts the play/pause media key, as the keyboard would. Needs Accessibility (Slide has it for its event tap).
/// Slide's own tap ignores this key: `MediaKeyEvent.decode` returns nil for it, so the event passes through.
enum MediaPlayback {
    /// `NX_KEYTYPE_PLAY`.
    static let playKeyCode = 16

    /// `NSEvent.data1` for a play/pause key event: key code in bits 16-31, state in bits 8-15 (0xA down, 0xB up).
    static func data1(down: Bool) -> Int {
        (playKeyCode << 16) | ((down ? 0xA : 0xB) << 8)
    }

    /// Key down, then key up.
    @MainActor
    static func postPlayPause() {
        for down in [true, false] {
            let flags = NSEvent.ModifierFlags(rawValue: UInt((down ? 0xA : 0xB) << 8))
            NSEvent.otherEvent(with: .systemDefined, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0,
                               context: nil, subtype: 8, data1: data1(down: down), data2: -1)?
                .cgEvent?.post(tap: .cghidEventTap)
        }
    }
}
