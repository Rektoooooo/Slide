import AppKit
import Observation

/// The current output volume, for the menu bar icon. Updated by `SlideController` on every change, wherever it
/// came from (keys, Control Center, other apps, dragging the pill).
@MainActor @Observable
final class VolumeStatus {
    /// Quantized to the icon's volume steps.
    private(set) var level = 0.0
    /// Unquantized, for the Sound panel's slider (the icon doesn't read it, so it isn't redrawn for it).
    private(set) var exactLevel = 0.0
    private(set) var muted = false
    /// The built-in display's brightness, for the Sound panel's slider; the icon doesn't read it.
    private(set) var brightness = 0.0
    /// The default microphone, for the Indicators settings and the menu bar's muted-mic mark.
    private(set) var mic: MicState?

    func updateMic(_ state: MicState?) {
        if state != mic { mic = state }
    }

    func updateBrightness(_ level: Double) {
        let level = Level.clamp(level)
        if level != brightness { brightness = level }
    }

    func update(level: Double, muted: Bool) {
        let exact = Level.clamp(level)
        if exact != exactLevel { exactLevel = exact }
        // Only on a visible change, so the menu bar isn't redrawn for nothing.
        let level = MenuBarIcon.quantize(level)
        if level != self.level { self.level = level }
        if muted != self.muted { self.muted = muted }
    }
}

/// The menu bar icon: a speaker and a slim bar filled to the current volume; a slashed speaker and an empty bar when
/// muted. A template image, so the menu bar tints it for light and dark.
@MainActor
enum MenuBarIcon {
    private static var cache: [String: NSImage] = [:]

    /// The bar moves in volume steps (1/16): finer changes look the same and would only redraw it.
    static func quantize(_ level: Double) -> Double { (Level.clamp(level) * 16).rounded() / 16 }

    static func image(level: Double, muted: Bool, micMuted: Bool = false) -> NSImage {
        let level = quantize(level)
        let key = "\(level)-\(muted)-\(micMuted)"
        if let cached = cache[key] { return cached }
        let image = draw(level: level, muted: muted, micMuted: micMuted)
        cache[key] = image
        return image
    }

    private static func draw(level: Double, muted: Bool, micMuted: Bool) -> NSImage {
        // A muted microphone adds a crossed-out mic on the left, so it stays visible while muted (on calls).
        let micWidth: CGFloat = micMuted ? 13 : 0
        let size = NSSize(width: 26 + micWidth, height: 16)
        let image = NSImage(size: size, flipped: false) { _ in
            let config = NSImage.SymbolConfiguration(pointSize: 10, weight: .semibold)
            if micMuted, let mic = NSImage(systemSymbolName: "mic.slash.fill", accessibilityDescription: nil)?
                .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 9.5, weight: .semibold)) {
                let s = mic.size
                mic.draw(in: NSRect(x: 0, y: (size.height - s.height) / 2, width: s.width, height: s.height))
            }
            if let speaker = NSImage(systemSymbolName: muted ? "speaker.slash.fill" : "speaker.fill",
                                     accessibilityDescription: nil)?.withSymbolConfiguration(config) {
                let s = speaker.size
                speaker.draw(in: NSRect(x: micWidth, y: (size.height - s.height) / 2, width: s.width, height: s.height))
            }
            NSColor.black.set()
            let bar = NSRect(x: micWidth + 12.5, y: 5, width: 13, height: 6)
            let outline = NSBezierPath(roundedRect: bar.insetBy(dx: 0.6, dy: 0.6), xRadius: 2.4, yRadius: 2.4)
            outline.lineWidth = 1.2
            outline.stroke()
            let inner = bar.insetBy(dx: 1.6, dy: 1.6)
            if !muted, level > 0 {
                let width = max(inner.height, inner.width * level)
                let radius = inner.height / 2
                NSBezierPath(roundedRect: NSRect(x: inner.minX, y: inner.minY, width: width, height: inner.height),
                             xRadius: radius, yRadius: radius).fill()
            }
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = (muted ? "Slide, muted" : "Slide, volume \(Int(level * 100)) percent")
            + (micMuted ? ", microphone muted" : "")
        return image
    }
}
