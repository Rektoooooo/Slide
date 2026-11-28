import AppKit

/// Reports Caps Lock turning on or off, from `flagsChanged` events: through the global monitor (Accessibility) while
/// other apps are in front, and the local one while Slide's own windows are.
@MainActor
final class CapsLockMonitor {
    var onChange: ((Bool) -> Void)?

    private var monitors: [Any] = []
    private var isOn = NSEvent.modifierFlags.contains(.capsLock)

    func start() {
        if let global = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged, handler: Self.globalHandler { [weak self] on in
            self?.update(on)
        }) { monitors.append(global) }
        if let local = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged, handler: Self.localHandler { [weak self] on in
            self?.update(on)
        }) { monitors.append(local) }
    }

    private func update(_ on: Bool) {
        guard on != isOn else { return }
        isOn = on
        onChange?(on)
    }

    /// Built outside any actor-isolated closure; reads the flag on the calling thread, then hops to the main actor.
    private nonisolated static func globalHandler(_ action: @escaping @MainActor @Sendable (Bool) -> Void) -> (NSEvent) -> Void {
        { event in
            let on = event.modifierFlags.contains(.capsLock)
            Task { @MainActor in action(on) }
        }
    }

    private nonisolated static func localHandler(_ action: @escaping @MainActor @Sendable (Bool) -> Void) -> (NSEvent) -> NSEvent? {
        { event in
            let on = event.modifierFlags.contains(.capsLock)
            Task { @MainActor in action(on) }
            return event
        }
    }
}
