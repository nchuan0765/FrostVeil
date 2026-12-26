import AppKit
import CoreGraphics
import ImageIO

/// Loads and caches the bundled Retina VisionOS frost rim transparent PNG textures (dark & light palettes).
final class SnowTextureLibrary {
    static let shared = SnowTextureLibrary()

    private var rimDark: CGImage?
    private var rimLight: CGImage?

    private init() {
        rimDark = loadPNG(named: "frost_rim_v2_dark")
        rimLight = loadPNG(named: "frost_rim_v2_light")
    }

    func frostRimImage(isDark: Bool) -> CGImage? {
        isDark ? rimDark : rimLight
    }

    private func loadPNG(named name: String) -> CGImage? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "png", subdirectory: "Textures"),
              let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else {
            return nil
        }
        return img
    }
}
