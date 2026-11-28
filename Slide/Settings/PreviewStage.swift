import AppKit
import SwiftUI

/// What the pill is shown over in the settings previews.
enum StageBackdrop: String, CaseIterable, Identifiable {
    case wallpaper
    case light
    case dark

    var id: String { rawValue }

    var title: String {
        switch self {
        case .wallpaper: "Wallpaper"
        case .light: "Light"
        case .dark: "Dark"
        }
    }

    var symbol: String {
        switch self {
        case .wallpaper: "photo"
        case .light: "sun.max"
        case .dark: "moon"
        }
    }
}

/// The background of a preview: a crop of the real wallpaper, or a light or dark sample with some shapes for the
/// glass to bend. Falls back to light whenever there's no wallpaper image.
struct StageBackground: View {
    var backdrop: StageBackdrop
    var wallpaper: CGImage?

    var body: some View {
        if backdrop == .wallpaper, let wallpaper {
            Image(decorative: wallpaper, scale: 2)
                .resizable()
                .aspectRatio(contentMode: .fill)
        } else if backdrop == .dark {
            ZStack {
                LinearGradient(colors: [Color(white: 0.16), Color(white: 0.05)], startPoint: .topLeading, endPoint: .bottomTrailing)
                Circle().fill(Color(red: 0.25, green: 0.3, blue: 0.55).opacity(0.7)).frame(width: 120).offset(x: -90, y: 20).blur(radius: 18)
                Circle().fill(Color(red: 0.45, green: 0.25, blue: 0.4).opacity(0.6)).frame(width: 100).offset(x: 110, y: -25).blur(radius: 18)
            }
        } else {
            ZStack {
                LinearGradient(colors: [Color(white: 0.98), Color(white: 0.88)], startPoint: .topLeading, endPoint: .bottomTrailing)
                Circle().fill(Color(red: 1, green: 0.78, blue: 0.55).opacity(0.7)).frame(width: 120).offset(x: -90, y: 20).blur(radius: 18)
                Circle().fill(Color(red: 0.6, green: 0.78, blue: 1).opacity(0.7)).frame(width: 100).offset(x: 110, y: -25).blur(radius: 18)
            }
        }
    }
}

/// The main preview: the pill at its real size over the background, draggable to try levels.
struct PreviewStage: View {
    var backdrop: StageBackdrop
    var wallpaper: CGImage?
    var state: PillState
    var style: PillStyle
    var onDrag: (Double) -> Void

    var body: some View {
        let width = PillMetrics.width * style.size
        // Overlays, so the background image can't widen the stage past the window.
        Color.clear
            .frame(height: 124)
            .frame(maxWidth: .infinity)
            .overlay { StageBackground(backdrop: backdrop, wallpaper: wallpaper) }
            .overlay {
                PillView(state: state, style: style)
                    .gesture(DragGesture(minimumDistance: 0).onChanged { onDrag(Level.clamp($0.location.x / width)) })
            }
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .animation(.smooth(duration: 0.3), value: backdrop)
    }
}

/// Reads the desktop wallpaper behind where the pill appears.
enum Wallpaper {
    /// The bottom-centre `crop` (in points) of the main screen's wallpaper, as the screen shows it (aspect fill),
    /// at the screen's pixel scale. Nil when there's no readable image (a video wallpaper, a declined Downloads
    /// prompt, a missing file). The file is read off the main thread, so a pending permission prompt can't freeze
    /// the window.
    @MainActor
    static func bottomCentre(crop: CGSize) async -> CGImage? {
        guard let screen = NSScreen.main, let url = NSWorkspace.shared.desktopImageURL(for: screen) else { return nil }
        let screenSize = screen.frame.size
        let scale = screen.backingScaleFactor
        return await Task.detached(priority: .userInitiated) {
            render(url: url, screen: screenSize, crop: crop, scale: scale)
        }.value
    }

    nonisolated private static func render(url: URL, screen: CGSize, crop: CGSize, scale: CGFloat) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        // Downsample to about the screen's pixel size first: wallpapers are often far larger.
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: max(screen.width, screen.height) * scale,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        let imageWidth = CGFloat(image.width)
        let imageHeight = CGFloat(image.height)
        // Aspect fill: image pixels per screen pixel, then the visible part of the image and the crop within it.
        let fill = max(screen.width * scale / imageWidth, screen.height * scale / imageHeight)
        let visibleHeight = screen.height * scale / fill
        let cropWidth = min(imageWidth, crop.width * scale / fill)
        let cropHeight = min(visibleHeight, crop.height * scale / fill)
        let bottom = (imageHeight + visibleHeight) / 2
        let rect = CGRect(x: (imageWidth - cropWidth) / 2, y: bottom - cropHeight, width: cropWidth, height: cropHeight)
        return image.cropping(to: rect.integral)
    }
}
