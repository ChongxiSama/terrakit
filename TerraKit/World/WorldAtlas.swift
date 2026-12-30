import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

enum MapLayer: String, CaseIterable, Sendable {
    case shimmer = "微光湖", temple = "丛林神庙", dungeon = "地牢", island = "空岛"
    case heart = "生命水晶", fruit = "生命果", gem = "宝石"
    case copper = "铜矿", tin = "锡矿", iron = "铁矿", lead = "铅矿", silver = "银矿", tungsten = "钨矿"
    case gold = "金矿", platinum = "铂金矿", demonite = "魔矿", crimtane = "猩红矿"
    case meteorite = "陨石", hellstone = "狱石", cobalt = "钴矿", palladium = "钯金矿"
    case mythril = "秘银矿", orichalcum = "山铜矿", adamantite = "精金矿", titanium = "钛金矿"
    case chlorophyte = "叶绿矿"

    static func resource(_ tile: Int) -> Self? {
        switch tile {
        case 12: .heart
        case 236: .fruit
        case 63...68, 178, 566: .gem
        case 7: .copper
        case 166: .tin
        case 6: .iron
        case 167: .lead
        case 9: .silver
        case 168: .tungsten
        case 8: .gold
        case 169: .platinum
        case 22: .demonite
        case 204: .crimtane
        case 37: .meteorite
        case 58: .hellstone
        case 107: .cobalt
        case 221: .palladium
        case 108: .mythril
        case 222: .orichalcum
        case 111: .adamantite
        case 223: .titanium
        case 211: .chlorophyte
        default: nil
        }
    }
}

struct WorldAtlas: Sendable {
    private struct Cluster: Sendable {
        var lastX: Int
        var weight: Int
        var sumX: Int
        var sumY: Int
    }

    private var clusters: [MapLayer: Cluster] = [:]
    private var stripe = -1
    private var seen = Set<Int>()
    private(set) var points: [MapLayer: [CGPoint]] = [:]

    mutating func addDungeon(x: Int, y: Int, width: Int, height: Int) {
        if (0..<width).contains(x), (0..<height).contains(y) {
            points[.dungeon] = [CGPoint(x: x, y: y)]
        }
    }

    private mutating func finish(_ layer: MapLayer) {
        guard let group = clusters.removeValue(forKey: layer), group.weight >= 32 else { return }
        points[layer, default: []].append(CGPoint(x: group.sumX / group.weight, y: group.sumY / group.weight))
    }

    mutating func finish() {
        for layer in [MapLayer.shimmer, .temple, .island] { finish(layer) }
        seen.removeAll()
    }

    private mutating func locate(_ layer: MapLayer, x: Int, y: Int, count: Int) {
        if let previous = clusters[layer], x - previous.lastX > 12 { finish(layer) }
        var group = clusters[layer] ?? Cluster(lastX: x, weight: 0, sumX: 0, sumY: 0)
        group.lastX = x
        group.weight += count
        group.sumX += x * count
        group.sumY += y * count + count * (count - 1) / 2
        clusters[layer] = group
    }

    mutating func record(tile: Int, anchor: Bool, shimmer: Bool, x: Int, y: Int, count: Int, ground: Double) {
        if shimmer { locate(.shimmer, x: x, y: y, count: count) }
        if tile == 226 { locate(.temple, x: x, y: y, count: count) }
        if (tile == 189 || tile == 196 || tile == 460), Double(y) < ground {
            locate(.island, x: x, y: y, count: count)
        }
        guard let layer = MapLayer.resource(tile) else { return }
        if layer == .heart || layer == .fruit {
            if anchor { points[layer, default: []].append(CGPoint(x: x, y: y)) }
            return
        }
        if stripe != x / 8 {
            stripe = x / 8
            seen.removeAll(keepingCapacity: true)
        }
        for row in (y / 8)...((y + count - 1) / 8) {
            if seen.insert(tile * 1024 + row).inserted {
                points[layer, default: []].append(CGPoint(x: x, y: max(y, row * 8)))
            }
        }
    }
}

extension WorldSave {
    func mapPNG(markers: Bool, layer: MapLayer?, target: CGPoint?, showChests: Bool,
                custom: [CGPoint] = [], overlay: CGImage? = nil) throws -> Data {
        var image = map
        if markers {
            guard let canvas = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                         bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                         bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { throw WorldIssue.export }
            canvas.draw(map, in: CGRect(x: 0, y: 0, width: width, height: height))
            if let overlay {
                canvas.saveGState()
                canvas.setBlendMode(.screen)
                canvas.draw(overlay, in: CGRect(x: 0, y: 0, width: width, height: height))
                canvas.restoreGState()
            }
            canvas.translateBy(x: 0, y: CGFloat(height))
            canvas.scaleBy(x: 1, y: -1)
            canvas.setStrokeColor(gray: 0, alpha: 1)
            func pin(_ point: CGPoint, _ radius: CGFloat, _ color: CGColor) {
                let rect = CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2)
                canvas.setFillColor(color)
                canvas.fillEllipse(in: rect)
                canvas.strokeEllipse(in: rect)
            }
            if showChests {
                let yellow = CGColor(red: 1, green: 0.8, blue: 0, alpha: 1)
                for chest in chests { pin(CGPoint(x: chest.x + 1, y: chest.y + 1), 3, yellow) }
            }
            pin(CGPoint(x: spawnX, y: spawnY), 6, CGColor(red: 0, green: 1, blue: 0, alpha: 1))
            if let layer, let points = atlas.points[layer] {
                let cyan = CGColor(red: 0, green: 1, blue: 1, alpha: 1)
                for point in points { pin(point, 3, cyan) }
            }
            let orange = CGColor(red: 1, green: 0.5, blue: 0, alpha: 1)
            for point in custom { pin(point, 4, orange) }
            if let target { pin(target, 5, CGColor(red: 1, green: 0.2, blue: 0.3, alpha: 1)) }
            guard let result = canvas.makeImage() else { throw WorldIssue.export }
            image = result
        }
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else {
            throw WorldIssue.export
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw WorldIssue.export }
        return data as Data
    }
}
