import Foundation
import SwiftUI
import ImageIO

extension EnvironmentValues {
    @Entry var saveVersion: Int = 329
}

private final class SpriteSheet: @unchecked Sendable {
    let image: CGImage?
    private let cache = NSCache<NSNumber, CGImage>()

    init(_ file: String, cacheLimit: Int) {
        cache.countLimit = cacheLimit
        if let url = Bundle.main.url(forResource: file, withExtension: "png"),
           let source = CGImageSourceCreateWithURL(url as CFURL, nil) {
            image = CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
        } else {
            image = nil
        }
    }

    func icon(_ id: Int) -> CGImage? {
        guard let image, id > 0, id < image.height / 40 * 32 else { return nil }
        let key = NSNumber(value: id)
        if let cached = cache.object(forKey: key) {
            return cached
        }
        guard let cropped = image.cropping(to: CGRect(x: id % 32 * 40, y: id / 32 * 40, width: 40, height: 40)) else {
            return nil
        }
        cache.setObject(cropped, forKey: key)
        return cropped
    }
}

struct ItemIcon: View {
    let id: Int
    private static let sheet = SpriteSheet("Terra-items", cacheLimit: 1024)

    var body: some View {
        if id == 0 {
            Color.clear
        } else if let icon = Self.sheet.icon(id) {
            Image(decorative: icon, scale: 1)
                .resizable()
                .interpolation(.none)
                .scaledToFit()
                .accessibilityLabel(GameCatalog.itemName(id))
        } else {
            Image(systemName: "questionmark.square.dashed")
        }
    }
}

struct BuffIcon: View {
    let id: Int
    private static let sheet = SpriteSheet("Terra-buffs", cacheLimit: 256)

    var body: some View {
        if let icon = Self.sheet.icon(id) {
            Image(decorative: icon, scale: 1)
                .resizable()
                .interpolation(.none)
                .scaledToFit()
                .accessibilityLabel(GameCatalog.buffName(id))
        } else {
            Image(systemName: "sparkles")
        }
    }
}
