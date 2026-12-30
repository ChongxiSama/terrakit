import Foundation
import CoreGraphics

enum SurveyQuery: String, CaseIterable, Sendable {
    case tile = "方块 ID", wall = "墙 ID"
    case sword = "附魔剑", statue = "雕像", spider = "蜘蛛洞", trap = "陷阱", explosive = "炸药", locked = "锁箱"
    case pollution = "全部污染", corrupt = "腐化", crimson = "猩红", hallow = "神圣"
    case wire = "全部电线", red = "红线", blue = "蓝线", green = "绿线", yellow = "黄线"
    case actuator = "制动器", switchTile = "开关与压力板"

    var needsID: Bool { self == .tile || self == .wall }

    static func biome(_ tile: Int) -> Int {
        TerrainCell.variants[tile]?.biome ?? 0
    }

    func color(_ cell: TerrainCell, id: Int, biome: Int) -> UInt8 {
        let tile = cell.tile
        let wires = (cell.second >> 1 & 7) | (cell.third >> 2 & 8)
        switch self {
        case .tile: return tile == id ? 1 : 0
        case .wall: return cell.wall == id ? 1 : 0
        case .sword: return tile == 187 && cell.u == 918 && cell.v == 0 ? 1 : 0
        case .statue:
            return (tile == 105 || tile == 337 || tile == 349 || tile == 531) && cell.u % 36 == 0 && cell.v % 54 == 0 ? 1 : 0
        case .spider: return cell.wall == 62 ? 1 : 0
        case .trap:
            switch tile {
            case 137, 138, 141, 210, 442, 443, 664, 665: return 1
            default: return 0
            }
        case .explosive: return tile == 141 || tile == 210 ? 1 : 0
        case .locked:
            guard cell.u % 36 == 0, cell.v == 0 else { return 0 }
            if tile == 467 { return cell.u == 468 ? 1 : 0 }
            guard tile == 21 else { return 0 }
            switch cell.u / 36 {
            case 2, 4, 23...27, 36, 38, 40: return 1
            default: return 0
            }
        case .pollution: return biome == 0 ? 0 : UInt8(biome + 1)
        case .corrupt: return biome == 1 ? 2 : 0
        case .crimson: return biome == 2 ? 3 : 0
        case .hallow: return biome == 3 ? 4 : 0
        case .wire: return wires == 0 ? 0 : (wires.nonzeroBitCount > 1 ? 9 : UInt8(5 + wires.trailingZeroBitCount))
        case .red: return wires & 1 == 0 ? 0 : 5
        case .blue: return wires & 2 == 0 ? 0 : 6
        case .green: return wires & 4 == 0 ? 0 : 7
        case .yellow: return wires & 8 == 0 ? 0 : 8
        case .actuator: return cell.third & 2 == 0 ? 0 : 1
        case .switchTile:
            switch tile {
            case 135, 136, 144, 411, 428, 442, 132: return 1
            default: return 0
            }
        }
    }
}

struct AtlasSurvey: Sendable {
    let title: String
    let image: CGImage
    let counts: [Int]
    let width: Int
    private let pixels: Data
    private let rowTotals: [Int]
    let representatives: [CGPoint]

    var count: Int { rowTotals.last ?? 0 }

    init(data: Data, width: Int, height: Int, frames: [Bool], query: SurveyQuery, id: Int) throws {
        guard (1...16800).contains(width), (1...4800).contains(height), width * height <= 25_000_000,
              query != .tile || frames.indices.contains(id),
              query != .wall || (1...65535).contains(id) else { throw TerrainError.bounds }
        title = query.needsID ? "\(query.rawValue) \(id)" : query.rawValue
        self.width = width
        var cursor = TerrainCursor(data: data, frames: frames)
        var pixels = Data(count: width * height)
        var rows = [Int](repeating: 0, count: height)
        var counts = [0, 0, 0, 0]
        var examples = [CGPoint]()
        try pixels.withUnsafeMutableBytes { (buffer: UnsafeMutableRawBufferPointer) in
            for x in 0..<width {
                if x % 64 == 0 { try Task.checkCancellation() }
                var y = 0
                while y < height {
                    let (cell, n) = try cursor.next()
                    guard n > 0, n <= height - y else { throw TerrainError.invalid }
                    let biome = SurveyQuery.biome(cell.tile)
                    if cell.tile >= 0 { counts[biome] += n }
                    let color = query.color(cell, id: id, biome: biome)
                    if color != 0 {
                        for row in y..<(y + n) {
                            buffer[row * width + x] = color
                            rows[row] += 1
                            if examples.count < 2049 { examples.append(CGPoint(x: x, y: row)) }
                        }
                    }
                    y += n
                }
            }
        }
        guard cursor.offset == data.count else { throw TerrainError.invalid }
        representatives = examples.count <= 2048 ? examples : []
        for row in 1..<height { rows[row] += rows[row - 1] }
        rowTotals = rows
        self.counts = counts
        self.pixels = pixels
        let palette: [UInt8] = [0,0,0, 0,250,255, 180,52,255, 255,26,55, 255,133,233,
                                255,35,35, 35,95,255, 25,255,80, 255,218,30, 255,255,255]
        guard let space = CGColorSpace(indexedBaseSpace: CGColorSpaceCreateDeviceRGB(), last: 9, colorTable: palette),
              let provider = CGDataProvider(data: pixels as CFData),
              let image = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 8,
                                  bytesPerRow: width, space: space, bitmapInfo: [], provider: provider,
                                  decode: nil, shouldInterpolate: false, intent: .defaultIntent) else { throw TerrainError.invalid }
        self.image = image
    }

    func point(at index: Int) -> CGPoint? {
        guard index >= 0, index < count else { return nil }
        var low = 0
        var high = rowTotals.count
        while low < high {
            let mid = (low + high) / 2
            if rowTotals[mid] <= index { low = mid + 1 } else { high = mid }
        }
        var remaining = index - (low == 0 ? 0 : rowTotals[low - 1])
        for x in 0..<width where pixels[low * width + x] != 0 {
            if remaining == 0 { return CGPoint(x: x, y: low) }
            remaining -= 1
        }
        return nil
    }
}
