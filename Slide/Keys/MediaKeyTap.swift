import AppKit
import CoreGraphics

/// Intercepts the volume, mute and brightness keys. The handler returns true when Slide handled the key, which
/// swallows the event (down and up) so macOS neither changes the level nor shows its own pop-up.
@MainActor
final class MediaKeyTap {
    /// Receives the decoded event and the modifier flags; returns true to consume it.
    var handler: ((MediaKeyEvent, CGEventFlags) -> Bool)?

    private var port: CFMachPort?
    private var source: CFRunLoopSource?

    var isRunning: Bool { port != nil }

    /// Needs Accessibility permission; returns false while the system refuses to create the tap.
    @discardableResult
    func start() -> Bool {
        guard port == nil else { return true }
        let mask: CGEventMask = 1 << 14 // NSSystemDefined
        let info = Unmanaged.passUnretained(self).toOpaque()
        guard let port = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
            eventsOfInterest: mask, callback: mediaKeyTapCallback, userInfo: info
        ) else { return false }
        // The main run loop, so the callback runs on the main thread, where `handle` is allowed to touch main-actor state.
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)
        self.port = port
        self.source = source
        return true
    }

    func stop() {
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        if let port { CGEvent.tapEnable(tap: port, enable: false) }
        port = nil
        source = nil
    }

    /// Returns true when the event should be swallowed.
    fileprivate func handle(type: CGEventType, event: CGEvent) -> Bool {
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            // The system switches slow or interrupted taps off; keys would silently stop working.
            if let port { CGEvent.tapEnable(tap: port, enable: true) }
            return false
        default:
            guard type.rawValue == 14, let ns = NSEvent(cgEvent: event), ns.subtype.rawValue == 8,
                  let media = MediaKeyEvent.decode(data1: ns.data1) else { return false }
            return handler?(media, event.flags) ?? false
        }
    }
}

/// A plain C callback: it captures nothing and reaches the tap through `userInfo`. It runs on the main thread
/// (the run loop source is on the main run loop), which `assumeIsolated` verifies at runtime.
private let mediaKeyTapCallback: CGEventTapCallBack = { _, type, event, info in
    guard let info else { return Unmanaged.passUnretained(event) }
    let tap = Unmanaged<MediaKeyTap>.fromOpaque(info).takeUnretainedValue()
    // CGEvent isn't Sendable, but it never leaves this main-thread call.
    nonisolated(unsafe) let unsafeEvent = event
    let consume = MainActor.assumeIsolated { tap.handle(type: type, event: unsafeEvent) }
    return consume ? nil : Unmanaged.passUnretained(event)
}

/// Accessibility permission, which the event tap needs.
@MainActor @Observable
final class AccessibilityMonitor {
    static let shared = AccessibilityMonitor()

    private(set) var isTrusted = AXIsProcessTrusted()
    /// Whether Slide has shown macOS's prompt during this launch.
    private(set) var hasPrompted = false

    func refresh() { isTrusted = AXIsProcessTrusted() }

    /// Shows macOS's Accessibility prompt, which also adds Slide, switched off, to the list in Privacy & Security.
    func prompt() {
        hasPrompted = true
        // The literal is kAXTrustedCheckOptionPrompt; the C global isn't usable under strict concurrency.
        isTrusted = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
    }

    /// The welcome window's button: macOS's prompt the first time, then the Accessibility pane itself (macOS shows
    /// its prompt only once).
    func requestAccess() {
        if hasPrompted { Self.openSystemSettings() } else { prompt() }
    }

    /// Polls until the user has granted access, after showing the system prompt if `prompt` is set (the first launch
    /// leaves asking to the welcome window). Doesn't return before that, so the caller can create the tap right after.
    func waitUntilTrusted(prompt: Bool) async {
        if prompt { self.prompt() } else { refresh() }
        while !isTrusted {
            try? await Task.sleep(for: .seconds(2))
            if Task.isCancelled { return }
            isTrusted = AXIsProcessTrusted()
        }
    }

    static func openSystemSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") else { return }
        NSWorkspace.shared.open(url)
    }
}
