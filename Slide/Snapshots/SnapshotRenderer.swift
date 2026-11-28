import AppKit
import SwiftUI

/// `--snapshot <out.png>`: renders the pill in several states over a sample background, for checking proportions and
/// labels without running the HUD. Liquid Glass doesn't render offscreen, so the track here is a blurred image plus
/// the Contrast overlay: an approximation. Check the real look with `screencapture` of the live pill.
@MainActor
enum SnapshotRenderer {
    private static let canvas = CGSize(width: 360, height: 100)

    private static let cases: [(PillState, PillStyle)] = [
        (PillState(kind: .volume, level: 0.43), PillStyle()),
        (PillState(kind: .volume, level: 0.45, output: .airPods(.proGen3)), PillStyle(showValue: false)),
        (PillState(kind: .brightness, level: 0.70), PillStyle()),
        (PillState(kind: .volume, level: 0.43, muted: true), PillStyle()),
        (PillState(kind: .volume, level: 0.43, minimized: true), PillStyle()),
    ]

    static func render(to path: String) -> Bool {
        // A warm brown backdrop, rendered once and handed to each pill as the image it blurs.
        guard let background = ImageRenderer(content: SampleBackground().frame(width: canvas.width, height: canvas.height)).nsImage else {
            return false
        }
        let image = Image(nsImage: background)
        let stack = VStack(spacing: 0) {
            ForEach(Array(cases.enumerated()), id: \.offset) { _, item in
                ZStack {
                    image
                    PillView(state: item.0, style: item.1, backdrop: .image(image, canvas: canvas))
                }
                .frame(width: canvas.width, height: canvas.height)
            }
        }
        let renderer = ImageRenderer(content: stack)
        renderer.scale = 2
        guard let tiff = renderer.nsImage?.tiffRepresentation,
              let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else { return false }
        do {
            try png.write(to: URL(fileURLWithPath: path))
            return true
        } catch {
            return false
        }
    }
}

private struct SampleBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.36, green: 0.24, blue: 0.15), Color(red: 0.62, green: 0.42, blue: 0.27)],
                startPoint: .topLeading, endPoint: .bottomTrailing)
            Ellipse().fill(Color(red: 0.80, green: 0.60, blue: 0.40).opacity(0.6)).frame(width: 140, height: 50).offset(x: -90, y: -20)
            Ellipse().fill(Color(red: 0.25, green: 0.16, blue: 0.10).opacity(0.6)).frame(width: 120, height: 60).offset(x: 100, y: 25)
        }
    }
}
