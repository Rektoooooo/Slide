import CoreGraphics

/// Where the camera cutout is, worked out from the menu bar areas macOS reports on either side of it. macOS gives the
/// cutout's left and right edges, not its height, so the island is `height` tall, centred in the menu bar strip, which
/// covers any cutout up to that height.
struct IslandGeometry: Equatable, Sendable {
    /// The cutout in screen coordinates (AppKit: origin bottom-left).
    var cutout: CGRect
    /// The menu bar strip's height on that screen.
    var stripHeight: CGFloat

    static let height: CGFloat = 34

    /// The gap between the strip's top edge and the island's.
    var topInset: CGFloat { (stripHeight - cutout.height) / 2 }

    /// From the screen's frame and its `auxiliaryTopLeftArea` / `auxiliaryTopRightArea`; nil on a screen without a
    /// cutout.
    static func from(screenFrame: CGRect, topLeft: CGRect?, topRight: CGRect?) -> IslandGeometry? {
        guard let topLeft, let topRight, topRight.minX > topLeft.maxX, topLeft.height > 0 else { return nil }
        let strip = topLeft.height
        let height = min(Self.height, strip)
        let cutout = CGRect(x: topLeft.maxX, y: screenFrame.maxY - strip + (strip - height) / 2,
                            width: topRight.minX - topLeft.maxX, height: height)
        return IslandGeometry(cutout: cutout, stripHeight: strip)
    }
}
