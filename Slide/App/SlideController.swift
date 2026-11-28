import AppKit

/// Wires keys, controllers and the pill together.
@MainActor
final class SlideController {
    static let shared = SlideController()

    private let tap = MediaKeyTap()
    private let volume = VolumeController()
    private let brightness = BrightnessController()
    private let hud = HUDController()
    private var started = false

    func start() {
        guard !started else { return }
        started = true
        Prefs.register()

        volume.onExternalChange = { [weak self] state in
            self?.hud.present(kind: .volume, level: state.level, muted: state.muted, headphones: state.headphones)
        }
        volume.start()

        hud.model.onDrag = { [weak self] fraction in self?.dragged(to: fraction) }
        tap.handler = { [weak self] event, flags in self?.handle(event, flags: flags) ?? false }

        // Create the tap only once Accessibility is granted; before that the system refuses it.
        Task { @MainActor [tap] in
            await AccessibilityMonitor.shared.waitUntilTrusted()
            tap.start()
        }
    }

    /// Shows the pill at the current volume, for trying a look from Settings. Doesn't count towards Minimize.
    func showOnScreen() {
        guard let state = volume.readState() else { return }
        hud.present(kind: .volume, level: state.level, muted: state.muted, headphones: state.headphones, countsAsChange: false)
    }

    /// Returns true when the key was handled (and should be swallowed).
    private func handle(_ event: MediaKeyEvent, flags: CGEventFlags) -> Bool {
        if Prefs.paused { return false }
        let option = flags.contains(.maskAlternate)
        let fine = option && flags.contains(.maskShift)
        // Option alone is macOS's shortcut for opening Sound or Displays settings.
        if option && !fine { return false }

        switch event.key {
        case .soundUp, .soundDown, .mute:
            guard volume.canControl, let state = volume.readState() else { return false }
            if event.isDown { adjustVolume(event.key, from: state, fine: fine) }
            return true
        case .brightnessUp, .brightnessDown:
            guard Prefs.brightnessHUD, brightness.isAvailable, let level = brightness.level() else { return false }
            if event.isDown { adjustBrightness(event.key, from: level, fine: fine) }
            return true
        }
    }

    private func adjustVolume(_ key: MediaKey, from state: VolumeState, fine: Bool) {
        var level = state.level
        var muted = state.muted
        var hit: Direction?
        if key == .mute {
            muted.toggle()
            volume.setMuted(muted)
        } else if let direction = key.direction {
            // Volume up while muted unmutes, as macOS does; only a press that changes nothing rubber-bands.
            if !(muted && direction == .up), RubberBand.triggers(level: level, direction: direction) { hit = direction }
            level = Level.step(level, direction, fine: fine)
            volume.setLevel(level)
            if muted && direction == .up {
                muted = false
                volume.setMuted(false)
            }
        }
        hud.present(kind: .volume, level: level, muted: muted, headphones: state.headphones, hit: hit)
    }

    private func adjustBrightness(_ key: MediaKey, from current: Double, fine: Bool) {
        guard let direction = key.direction else { return }
        let hit = RubberBand.triggers(level: current, direction: direction) ? direction : nil
        let level = Level.step(current, direction, fine: fine)
        brightness.setLevel(level)
        hud.present(kind: .brightness, level: level, muted: false, headphones: false, hit: hit)
    }

    /// Click & drag on the pill sets the level of whatever it is showing.
    private func dragged(to fraction: Double) {
        switch hud.model.pill.kind {
        case .volume:
            guard let state = volume.readState() else { return }
            volume.setLevel(fraction)
            if state.muted && fraction > 0 { volume.setMuted(false) }
            hud.present(kind: .volume, level: fraction, muted: state.muted && fraction == 0, headphones: state.headphones, countsAsChange: false)
        case .brightness:
            brightness.setLevel(fraction)
            hud.present(kind: .brightness, level: fraction, muted: false, headphones: false, countsAsChange: false)
        }
    }
}
