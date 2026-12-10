import Foundation

/// AirPods listening modes, numbered as BTAudioHALPlugin's `'lstm'` property numbers them (the AirPods protocol's own
/// values). See HANDOFF.md, "AirPods controls and High Stereo".
enum ListeningMode: UInt32, CaseIterable, Sendable {
    case off = 1
    case noiseCancellation = 2
    case transparency = 3
    case adaptive = 4

    var title: String {
        switch self {
        case .off: "Off"
        case .noiseCancellation: "Noise Cancellation"
        case .transparency: "Transparency"
        case .adaptive: "Adaptive"
        }
    }

    /// The order macOS's own AirPods menu lists them in.
    static let menuOrder: [ListeningMode] = [.off, .transparency, .adaptive, .noiseCancellation]

    /// The modes to offer, in menu order.
    ///
    /// `supportedMask` is the `'lsms'` property. Read as one bit per mode from Noise Cancellation up (bit 0 Noise
    /// Cancellation, bit 1 Transparency, bit 2 Adaptive): 7 on AirPods Pro 3, whose menu offers exactly those three.
    /// Off is offered only while the AirPods are in it, as macOS's menu hides it unless it's allowed in AirPods
    /// settings. The current mode is always offered, so the panel can show it; a missing or empty mask offers the
    /// three modes every AirPods with listening modes has had since Adaptive.
    static func offered(supportedMask: UInt32?, current: ListeningMode?) -> [ListeningMode] {
        let mask = supportedMask ?? 0
        return menuOrder.filter { mode in
            if mode == current { return true }
            switch mode {
            case .off: return false
            case .noiseCancellation, .transparency, .adaptive:
                return mask == 0 || mask & (1 << (mode.rawValue - 2)) != 0
            }
        }
    }
}
