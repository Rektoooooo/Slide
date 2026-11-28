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

/// Where the HUD sits on the screen, so the previews can put the pill at the same spot over the same wallpaper.
enum ScreenGeometry {
    /// The pill's distance from the bottom of the main screen: the Dock, if shown, plus the HUD's margin.
    @MainActor
    static var pillBottom: CGFloat {
        guard let screen = NSScreen.main else { return HUDController.bottomMargin }
        return screen.visibleFrame.minY - screen.frame.minY + HUDController.bottomMargin
    }
}

/// The background of a preview: the wallpaper as it lies behind the bottom of the screen, or a light or dark sample
/// with some shapes for the glass to bend. Falls back to light whenever there's no wallpaper image. Place it in a
/// bottom-aligned overlay: the wallpaper is drawn at `scale` (1 = real size) and anchored to the bottom edge, so the
/// pill, placed `ScreenGeometry.pillBottom × scale` above that edge, sits over exactly what it covers on screen.
struct StageBackground: View {
    var backdrop: StageBackdrop
    var wallpaper: WallpaperCrop?
    var scale: CGFloat = 1

    var body: some View {
        if backdrop == .wallpaper, let wallpaper {
            Image(decorative: wallpaper.image, scale: 1)
                .resizable()
                .frame(width: wallpaper.size.width * scale, height: wallpaper.size.height * scale)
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

/// The main preview: the bottom of the screen at real size, with the pill where the HUD puts it, draggable to try
/// levels.
struct PreviewStage: View {
    var backdrop: StageBackdrop
    var wallpaper: WallpaperCrop?
    var pillBottom: CGFloat
    var state: PillState
    var style: PillStyle
    var onDrag: (Double) -> Void

    static let height: CGFloat = 124

    var body: some View {
        let width = PillMetrics.width * style.size
        // Overlays, so the background image can't widen the stage past the window.
        Color.clear
            .frame(height: Self.height)
            .frame(maxWidth: .infinity)
            .overlay(alignment: .bottom) { StageBackground(backdrop: backdrop, wallpaper: wallpaper) }
            .overlay(alignment: .bottom) {
                PillView(state: state, style: style)
                    .gesture(DragGesture(minimumDistance: 0).onChanged { onDrag(Level.clamp($0.location.x / width)) })
                    .padding(.bottom, pillBottom)
            }
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .animation(.smooth(duration: 0.3), value: backdrop)
    }
}

/// A piece of the wallpaper and the size, in points, it covers on screen.
struct WallpaperCrop: Equatable {
    var image: CGImage
    var size: CGSize
}

/// Reads the desktop wallpaper behind where the pill appears.
enum Wallpaper {
    /// The bottom-centre `crop` (in points) of the main screen's wallpaper, as the screen shows it (aspect fill).
    /// Nil when there's no readable image (a video wallpaper, a declined Downloads prompt, a missing file). The file is
    /// read off the main thread, so a pending permission prompt can't freeze the window.
    @MainActor
    static func bottomCentre(crop: CGSize) async -> WallpaperCrop? {
        await centre(crop: crop, fromTop: false)
    }

    /// The same from the top of the screen, behind the menu bar and the island.
    @MainActor
    static func topCentre(crop: CGSize) async -> WallpaperCrop? {
        await centre(crop: crop, fromTop: true)
    }

    /// Whether the wallpaper can be read without a privacy prompt (see `WallpaperPolicy`), for the welcome window.
    @MainActor
    static var canReadWithoutPrompt: Bool {
        guard let screen = NSScreen.main, let url = NSWorkspace.shared.desktopImageURL(for: screen) else { return false }
        return WallpaperPolicy.canRead(path: url.path, home: FileManager.default.homeDirectoryForCurrentUser.path)
    }

    @MainActor
    private static func centre(crop: CGSize, fromTop: Bool) async -> WallpaperCrop? {
        guard let screen = NSScreen.main, let url = NSWorkspace.shared.desktopImageURL(for: screen) else { return nil }
        let screenSize = screen.frame.size
        let scale = screen.backingScaleFactor
        return await Task.detached(priority: .userInitiated) {
            render(url: url, screen: screenSize, crop: crop, scale: scale, fromTop: fromTop)
        }.value
    }

    nonisolated private static func render(url: URL, screen: CGSize, crop: CGSize, scale: CGFloat, fromTop: Bool) -> WallpaperCrop? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let full = pixelSize(source) else { return nil }
        // Downsample only to the size the screen shows it at (aspect fill), never below: wallpapers are often far
        // larger than the screen, but a smaller copy scaled back up looks soft.
        let shown = max(screen.width * scale / full.width, screen.height * scale / full.height)
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: ceil(max(full.width, full.height) * min(1, shown)),
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        let imageWidth = CGFloat(image.width)
        let imageHeight = CGFloat(image.height)
        // Aspect fill: screen pixels per image pixel, then the visible part of the image and the crop within it.
        let fill = max(screen.width * scale / imageWidth, screen.height * scale / imageHeight)
        let visibleHeight = screen.height * scale / fill
        let cropWidth = min(imageWidth, crop.width * scale / fill)
        let cropHeight = min(visibleHeight, crop.height * scale / fill)
        // CGImage rows run top to bottom: the visible part starts at `top`.
        let top = (imageHeight - visibleHeight) / 2
        let y = fromTop ? top : top + visibleHeight - cropHeight
        let rect = CGRect(x: (imageWidth - cropWidth) / 2, y: y, width: cropWidth, height: cropHeight).integral
        guard let cropped = image.cropping(to: rect) else { return nil }
        return WallpaperCrop(image: cropped, size: CGSize(width: rect.width * fill / scale, height: rect.height * fill / scale))
    }

    /// The image's size in pixels, upright (EXIF orientations 5–8 are rotated a quarter turn).
    nonisolated private static func pixelSize(_ source: CGImageSource) -> CGSize? {
        guard let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? CGFloat,
              let height = properties[kCGImagePropertyPixelHeight] as? CGFloat else { return nil }
        let orientation = properties[kCGImagePropertyOrientation] as? Int ?? 1
        return orientation >= 5 ? CGSize(width: height, height: width) : CGSize(width: width, height: height)
    }
}

/// A style choice as a card: a live miniature of the preview stage (the same spot of the wallpaper, the HUD at the
/// same height, all at `scale`), with an accent ring and a check when selected. The content gets the scale to draw at.
struct StyleCard<Preview: View>: View {
    var title: String
    var isSelected: Bool
    var backdrop: StageBackdrop
    var wallpaper: WallpaperCrop?
    var pillBottom: CGFloat
    var scale: CGFloat = 0.55
    var height: CGFloat = 52
    /// Island cards show the top of the screen; `pillBottom` is then the gap from the top.
    var anchorTop = false
    @ViewBuilder var preview: (CGFloat) -> Preview

    @State private var isHovered = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        VStack(spacing: 6) {
            // Overlays, so the background image can't widen the card past its grid column.
            Color.clear
                .frame(height: height)
                .frame(maxWidth: .infinity)
                .overlay(alignment: anchorTop ? .top : .bottom) {
                    StageBackground(backdrop: backdrop, wallpaper: wallpaper, scale: scale)
                }
                .overlay(alignment: anchorTop ? .top : .bottom) {
                    preview(scale).padding(anchorTop ? .top : .bottom, pillBottom * scale)
                }
                .clipShape(shape)
                .overlay {
                    shape.strokeBorder(isSelected ? Color.accentColor : Color.primary.opacity(isHovered ? 0.25 : 0.1),
                                       lineWidth: isSelected ? 2.5 : 1)
                }
                .scaleEffect(isHovered && !isSelected ? 1.03 : 1)
            HStack(spacing: 4) {
                if isSelected { Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.accentColor) }
                Text(title).fontWeight(isSelected ? .semibold : .regular)
            }
            .font(.callout)
        }
        .contentShape(Rectangle())
        .onHover { hovering in withAnimation(.smooth(duration: 0.2)) { isHovered = hovering } }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// The island preview: the top of the screen at real size (wallpaper and menu bar strip) with the island open, as it
/// sits around the camera.
struct IslandStage: View {
    var backdrop: StageBackdrop
    var wallpaper: WallpaperCrop?
    var geometry: IslandGeometry
    var content: IslandContent
    var showValue: Bool
    var bannerLayout: BannerStyle

    var body: some View {
        Color.clear
            .frame(height: PreviewStage.height)
            .frame(maxWidth: .infinity)
            .overlay(alignment: .top) { StageBackground(backdrop: backdrop, wallpaper: wallpaper) }
            .overlay(alignment: .top) {
                // The menu bar strip, slightly darkened like the real one over a wallpaper.
                Rectangle().fill(.black.opacity(0.18)).frame(height: geometry.stripHeight)
            }
            .overlay(alignment: .top) {
                IslandView(content: content, isOpen: true, cutout: geometry.cutout.size, showValue: showValue,
                           bannerLayout: bannerLayout)
                    .padding(.top, geometry.topInset)
            }
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .animation(.spring(duration: 0.42, bounce: 0.22), value: content)
            .animation(.smooth(duration: 0.3), value: backdrop)
    }
}
