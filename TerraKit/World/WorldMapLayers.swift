import SwiftUI
import ImageIO
import UniformTypeIdentifiers

struct WorldPin: Codable, Identifiable, Sendable {
    var id = UUID().uuidString
    let name: String
    let x: Int
    let y: Int
    var point: CGPoint { CGPoint(x: x, y: y) }
}

enum MapRecords: String, CaseIterable {
    case off = "关闭", npc = "NPC", sign = "告示牌", entity = "物件实体"

    func pins(_ save: WorldSave) -> [WorldPin] {
        let pins: [WorldPin]
        switch self {
        case .off: return []
        case .npc: pins = save.npcs.map { WorldPin(id: String($0.id), name: $0.label, x: $0.x, y: $0.y) }
        case .sign: pins = save.signs.map { WorldPin(id: String($0.id), name: $0.label, x: $0.x, y: $0.y) }
        case .entity: pins = save.entities.map { WorldPin(id: String($0.id), name: $0.label, x: $0.x, y: $0.y) }
        }
        return pins.filter { (0..<save.width).contains($0.x) && (0..<save.height).contains($0.y) }
    }
}

struct MapLayers {
    var survey: AtlasSurvey?
    var mask: AtlasExploration?
    var textures: MapTextures?
    var recordType = MapRecords.off
    var pins: [WorldPin] = []
    var index = -1

    static func key(_ save: WorldSave) -> String { "mapPins.\(save.worldID).\(save.width).\(save.height)" }

    mutating func loadPins(_ save: WorldSave) {
        guard let data = UserDefaults.standard.data(forKey: Self.key(save)), data.count < 1024 * 1024,
              let decoded = try? JSONDecoder().decode([WorldPin].self, from: data) else { return }
        pins = decoded.filter { (0..<save.width).contains($0.x) && (0..<save.height).contains($0.y) }
    }

    func storePins(_ save: WorldSave) {
        if let data = try? JSONEncoder().encode(pins) { UserDefaults.standard.set(data, forKey: Self.key(save)) }
    }
}

struct MapTextures: Sendable {
    private let ids: [UInt16]
    private let images: [Int: CGImage]
    private let width: Int
    private let height: Int

    init(save: WorldSave, png: Data?) throws {
        let tileset: CGImage?
        if let png {
            guard let source = CGImageSourceCreateWithData(png as CFData, nil),
                  CGImageSourceGetType(source) as String? == UTType.png.identifier,
                  let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
                  let w = props[kCGImagePropertyPixelWidth] as? Int, w == 256,
                  let h = props[kCGImagePropertyPixelHeight] as? Int, h > 0, h <= 4096, h % 16 == 0,
                  let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { throw ExplorationError.texture }
            tileset = image
        } else { tileset = nil }
        width = save.width
        height = save.height
        var ids = [UInt16](repeating: .max, count: width * height)
        var images = [Int: CGImage]()
        var cursor = TerrainCursor(data: try save.editedTerrainBytes(), frames: save.tileFrames)
        for x in 0..<width {
            if x % 32 == 0 { try Task.checkCancellation() }
            var y = 0
            while y < height {
                let (cell, n) = try cursor.next()
                guard n <= height - y else { throw TerrainError.invalid }
                let tile = cell.tile
                if tile >= 0 {
                    if images[tile] == nil {
                        let rect = CGRect(x: tile % 16 * 16, y: tile / 16 * 16, width: 16, height: 16)
                        images[tile] = tileset?.cropping(to: rect) ?? Self.texture(tile)
                    }
                    for row in y..<(y+n) { ids[row * width + x] = UInt16(tile) }
                }
                y += n
            }
        }
        self.ids = ids
        self.images = images
    }

    private static func texture(_ tile: Int) -> CGImage? {
        guard let ctx = CGContext(data: nil, width: 16, height: 16, bitsPerComponent: 8, bytesPerRow: 64,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        func paint(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ value: CGFloat, _ opacity: CGFloat) {
            ctx.setFillColor(gray: value, alpha: opacity)
            ctx.fill(CGRect(x: x, y: y, width: w, height: h))
        }
        for i in 0..<24 {
            let seed = (tile + 3) * 31 + i * 257
            paint((seed * 23) % 16, (seed * 19 / 13) % 16, 1 + i % 3, 1 + i % 2, i.isMultiple(of: 2) ? 0 : 1, 0.2)
        }
        if MapLayer.resource(tile) != nil {
            for (x,y) in [(2,3),(9,7),(5,11)] {
                paint(x-1,y-1,5,4,0,0.4)
                paint(x,y,3,3,1,0.45)
                paint(x,y+2,2,1,1,0.8)
            }
        } else if [2,23,109,199,60,70].contains(tile) {
            paint(0,13,16,3,1,0.28)
            for x in stride(from: 0, to: 16, by: 3) { paint(x,9+x%4,2,4,0,0.22) }
        } else if [1,25,117,203,38,39,41,43,44,226].contains(tile) {
            paint(0,7,16,1,0,0.36)
            paint(0,0,16,1,0,0.36)
            paint(4,0,1,7,0,0.32)
            paint(12,8,1,8,0,0.32)
        } else if tile == 30 || tile == 5 {
            for x in [1,7,10] { paint(x,0,1,16,0,0.3) }
        }
        return ctx.makeImage()
    }

    func draw(_ context: inout GraphicsContext, offset: CGPoint, scale: CGFloat, viewport: CGSize) {
        guard scale >= 6, viewport.width * viewport.height / (scale * scale) < 45000 else { return }
        let x0 = max(0, Int(floor(-offset.x / scale)))
        let y0 = max(0, Int(floor(-offset.y / scale)))
        let x1 = min(width, Int(ceil((viewport.width - offset.x) / scale)))
        let y1 = min(height, Int(ceil((viewport.height - offset.y) / scale)))
        guard x0 < x1, y0 < y1 else { return }
        context.withCGContext { cg in
            cg.interpolationQuality = .none
            cg.translateBy(x: offset.x, y: offset.y)
            cg.scaleBy(x: scale, y: -scale)
            for y in y0..<y1 {
                for x in x0..<x1 {
                    if let image = images[Int(ids[y * width + x])] {
                        cg.draw(image, in: CGRect(x: x, y: -y - 1, width: 1, height: 1))
                    }
                }
            }
        }
    }
}
