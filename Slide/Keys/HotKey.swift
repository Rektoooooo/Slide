import Carbon.HIToolbox

/// A global keyboard shortcut through Carbon's hotkeys: cheap, no extra permission, and the key press is consumed.
@MainActor
final class HotKey {
    var onPress: (() -> Void)?

    private var hotKeyRef: EventHotKeyRef?
    private var handlerRef: EventHandlerRef?
    private static let signature: OSType = 0x534C_4445 // 'SLDE'

    func register(keyCode: UInt32, modifiers: UInt32) {
        unregister()
        if handlerRef == nil {
            var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            let userData = Unmanaged.passUnretained(self).toOpaque()
            InstallEventHandler(GetApplicationEventTarget(), hotKeyCallback, 1, &eventType, userData, &handlerRef)
        }
        let id = EventHotKeyID(signature: Self.signature, id: 1)
        RegisterEventHotKey(keyCode, modifiers, id, GetApplicationEventTarget(), 0, &hotKeyRef)
    }

    func unregister() {
        if let hotKeyRef { UnregisterEventHotKey(hotKeyRef) }
        hotKeyRef = nil
    }

    fileprivate func pressed() { onPress?() }
}

/// A plain C callback that captures nothing. Carbon delivers hotkeys on the main thread's event loop, which
/// `assumeIsolated` checks.
private let hotKeyCallback: EventHandlerUPP = { _, _, userData in
    guard let userData else { return noErr }
    let hotKey = Unmanaged<HotKey>.fromOpaque(userData).takeUnretainedValue()
    MainActor.assumeIsolated { hotKey.pressed() }
    return noErr
}
