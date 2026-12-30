import Foundation
import CoreGraphics

enum WorldRaster {
    private static let colors: [UInt32] = [
        0x22395D, 0x75BCE9, 0x42342E, 0x252332, 0x441F2C, 0x316ADA, 0xFF5221, 0xEEA126, 0xDE91FF, 0x966E66,
        0x6A4C35, 0x944884, 0x6E746C, 0x9E6489, 0x58667C, 0x927B47, 0x7F7A66, 0xA06050, 0x74707E, 0x4E3A2C,
        0x4A98AB, 0xF06262, 0x0C90B4, 0x494C4C, 0xB48654, 0x768D9E, 0x2E2E66, 0x6D867F, 0x57BDEC, 0x4E800B,
        0x69FB02, 0x4C288F, 0xF57A08, 0x777A94, 0x1CD268, 0x303040, 0x8C3AA6, 0xC8604B, 0xF1584D, 0x646354,
        0xB1D5E2, 0x7F6D61, 0x834F3E, 0x7436A6, 0x6F61BE, 0xF7A518, 0xF5B937, 0x484C3B, 0x778E82, 0x8A413D,
        0xF65824, 0x6C6469, 0x331E13, 0x382122, 0x7C9AA5, 0x7EA8CB, 0x4A717C, 0x0000C8, 0xF42F11, 0x163B18,
        0x2F342B, 0x4B3743, 0x3B3C42, 0xFF00FF, 0xEB42F9, 0x6BB600, 0x9A5424, 0x98613F, 0x858278, 0x7E838F,
        0xCCAF20, 0xC6A74C, 0x3E5365, 0x17B14C, 0x722534, 0x693B3A, 0x703523, 0x542B76, 0x5A4D77, 0x8855A1,
        0x449DB6, 0xA37E1C, 0x938534, 0x7591A6, 0x7E89C4, 0xC1A371, 0xF0A173, 0x100B0A, 0x191A24, 0x093DBF,
        0x381FAF, 0x226828, 0x29EE82, 0x5FEB5C, 0x396692, 0x58619A, 0xFB89BF, 0xAE10B0, 0xBF3FFF, 0x4F8011,
        0x1C7F52, 0x98929E, 0xA4AD9C, 0x55FFA0, 0x58C4E2, 0x16ADFE, 0x20DCFE, 0xD0007E, 0xFF3090, 0x3260C4,
        0x4470FF, 0x6D7B26, 0x6E7D43, 0x3B8483, 0x5B8091, 0x202443, 0x536032, 0x4A614B, 0x2BC01E, 0xBFE973,
        0xD1CCAA, 0x509DB7, 0x5D7FFF, 0x345511, 0x514D37, 0x8E3013, 0x81392E, 0x263275, 0x3D5475, 0x7B4585,
        0x6B5E7F, 0xC1ACBD, 0xBCC4CD, 0xE0978D, 0xCFB297, 0xE5DBEE, 0xF2FAFC, 0x875450, 0x8B694F, 0x8FD71D,
        0x95DE58, 0x3C14A0, 0x1E4094, 0x68779E, 0x7C74CE, 0x4E1E18, 0x4D2328, 0x534D48, 0x664F45, 0x27A860,
        0x44A890, 0x7DBFC5, 0x8CB1FE, 0xE3D4CA, 0xE3E1E4, 0x8D78A8, 0xA057EA, 0xD43839, 0xF33A3C, 0xC67C4E,
        0x4B4238, 0x4F4449, 0x6B692E, 0x6F614D, 0x6A260E, 0x703E18, 0x969068, 0xB7995F, 0x275EA8, 0x4E6CB4,
        0x005D51, 0x367048, 0xD8C368, 0xF3D962, 0xBA2F2F, 0xB83243, 0x9D9076, 0xB7A983, 0x389661, 0x5D9294,
        0x60C51B, 0x4FFF59, 0x9A97B8, 0xA5ACC4, 0xCED7D8, 0xCCF2F9, 0x00CEB4, 0x18CADD, 0xE180CE, 0xEAB0DC,
        0x3A3125, 0x393432, 0xEB9617, 0xF07546, 0xB7540E, 0xCC4E34, 0xFC6DCE, 0xDE5EE8, 0x82D0EE, 0x7EEAEE,
        0x639608, 0x319A44, 0x83CE0C, 0x89AF2D, 0x7C2A68, 0x804F61, 0x1AC454, 0x3FFF47, 0x86591A, 0x875C35,
        0xFDE782, 0xE4D8A7, 0x2D3C38, 0x2A3A48, 0xCD7987, 0xF86C92, 0x9288CD, 0xAF88E6, 0xAE91D6, 0x9FC3E0,
        0xC68658, 0xFF914F, 0x531D47, 0x482F42, 0x81A05F, 0x789B88, 0x8B0040, 0x8D2640, 0x0D5882, 0x3B6278,
        0x05415E, 0x244E62, 0x4D576A, 0x5D5764, 0x626267, 0x5F7663, 0x2C1AE9, 0x3F51FF, 0xAA3072, 0xB9566C,
        0x21ABCF, 0x2194E8, 0xFDDD03, 0xF4DE26, 0x6C446E, 0x6C5873, 0x361B47, 0x352946, 0x51666B, 0x4D7163,
        0xF2D740, 0xF4FF47, 0x79B018, 0x68904E, 0x87927F, 0x8A9194
    ]

    private static let tiles: [UInt8] = [
        138, 68, 34, 34, 242, 138, 138, 125, 70, 132, 163, 163, 175, 198, 167, 167, 68, 255, 167, 167, 17, 173, 95, 216,
        144, 130, 18, 46, 137, 13, 24, 155, 182, 242, 133, 184, 21, 39, 255, 175, 42, 72, 210, 116, 244, 70, 132, 125,
        68, 241, 238, 132, 73, 250, 185, 167, 247, 23, 49, 147, 139, 202, 252, 83, 239, 178, 15, 36, 151, 167, 122, 177,
        177, 34, 180, 88, 49, 38, 41, 167, 99, 96, 32, 32, 32, 132, 167, 167, 167, 167, 255, 228, 154, 242, 167, 45,
        255, 255, 242, 255, 242, 167, 250, 138, 167, 255, 167, 228, 121, 104, 150, 74, 130, 187, 167, 240, 154, 131, 154, 245,
        147, 228, 121, 18, 19, 152, 219, 198, 167, 196, 102, 191, 255, 158, 102, 21, 153, 255, 234, 167, 95, 175, 255, 255,
        255, 174, 118, 185, 40, 157, 74, 167, 84, 86, 167, 54, 102, 130, 137, 166, 57, 219, 40, 218, 189, 234, 16, 128,
        254, 183, 211, 100, 132, 242, 242, 16, 254, 183, 63, 113, 82, 126, 94, 129, 234, 176, 63, 63, 99, 136, 177, 138,
        206, 110, 166, 74, 182, 104, 191, 37, 133, 157, 70, 126, 49, 174, 55, 255, 14, 255, 175, 119, 255, 15, 51, 32,
        167, 255, 255, 255, 255, 50, 197, 72, 27, 32, 125, 136, 255, 45, 208, 172, 137, 63, 190, 70, 140, 243, 188, 172,
        76, 23, 76, 152, 185, 76, 76, 255, 195, 64, 23, 192, 82, 26, 221, 43, 82, 142, 201, 227, 78, 66, 64, 251,
        110, 181, 38, 136, 221, 167, 198, 198, 16, 68, 167, 198, 198, 198, 198, 198, 198, 198, 198, 68, 125, 198, 198, 99,
        198, 198, 198, 198, 198, 198, 198, 198, 198, 198, 198, 198, 255, 255, 255, 255, 255, 255, 255, 255, 255, 198, 198, 165,
        37, 179, 177, 193, 198, 198, 198, 10, 134, 148, 85, 24, 211, 16, 89, 58, 185, 87, 193, 102, 71, 131, 167, 134,
        58, 255, 103, 198, 30, 44, 106, 250, 199, 45, 140, 38, 236, 255, 94, 88, 21, 34, 138, 138, 243, 183, 198, 198,
        198, 198, 198, 198, 198, 216, 154, 183, 26, 26, 144, 196, 96, 89, 58, 45, 9, 167, 9, 135, 167, 32, 34, 133,
        202, 31, 42, 42, 42, 42, 58, 198, 198, 198, 198, 167, 159, 172, 78, 147, 78, 160, 183, 131, 42, 255, 18, 210,
        147, 147, 20, 157, 20, 198, 198, 58, 22, 156, 105, 33, 136, 161, 161, 136, 182, 132, 145, 74, 136, 62, 100, 127,
        165, 77, 232, 149, 168, 81, 43, 182, 136, 136, 22, 68, 177, 62, 108, 217, 186, 28, 93, 215, 96, 136, 97, 92,
        217, 136, 172, 40, 182, 173, 45, 219, 86, 109, 71, 173, 136, 167, 42, 10, 68, 72, 51, 10, 255, 112, 17, 159,
        68, 62, 23, 205, 112, 15, 16, 137, 163, 14, 69, 79, 51, 79, 183, 167, 39, 171, 138, 254, 42, 51, 83, 24,
        78, 48, 52, 148, 26, 191, 10, 205, 249, 39, 41, 248, 245, 17, 130, 33, 255, 248, 56, 56, 235, 248, 249, 235,
        16, 245, 233, 51, 235, 12, 224, 253, 179, 113, 233, 13, 11, 109, 12, 121, 235, 239, 41, 116, 209, 123, 249, 249,
        15, 234, 27, 114, 27, 148, 114, 48, 82, 18, 111, 111, 232, 114, 166, 68, 25, 54, 83, 111, 33, 10, 19, 75,
        26, 209, 147, 235, 51, 18, 51, 12, 12, 12, 12, 12, 12, 12, 138, 209, 15, 148, 148, 9, 163, 112, 9, 25,
        48, 179, 179, 69, 25, 48, 83, 254, 83, 225, 69, 25, 254, 209, 10, 138, 137, 162, 68, 56, 232, 9, 166, 101,
        37, 13, 79, 101, 69, 249, 116, 80, 12, 148, 137, 233, 143, 49, 42, 95, 27, 214, 27, 12, 16, 12, 147, 16,
        112, 233, 234, 29, 29, 19, 9, 13, 80, 62, 218, 132, 126, 72, 116, 244, 99, 220, 167, 167, 167, 42, 108, 184,
        141, 104, 136, 21, 93, 28, 173, 197, 135, 154, 102, 167, 134, 102, 45, 92, 189, 106, 198, 62, 87, 87, 35, 167,
        175, 113, 82, 126, 94, 129, 32, 206, 187, 202, 34, 65, 28, 37, 216, 177, 135, 198, 198, 198, 198, 198, 198, 198,
        177, 200, 82, 22, 17, 144, 65, 240, 21, 144, 255, 198, 198, 30, 30, 187, 187, 198, 107, 107, 198, 198, 198, 215,
        62, 41, 41, 50, 123, 198, 198, 71, 198, 137
    ]

    private static let walls: [UInt8] = [
        87, 191, 19, 35, 190, 62, 146, 35, 212, 223, 162, 23, 165, 19, 87, 60, 160, 35, 212, 223, 87, 72, 233, 35,
        60, 230, 212, 190, 161, 75, 171, 234, 74, 35, 124, 213, 42, 124, 117, 39, 18, 62, 53, 191, 191, 160, 23, 23,
        161, 124, 62, 212, 61, 23, 212, 191, 191, 212, 35, 160, 59, 53, 88, 59, 123, 59, 59, 123, 59, 115, 213, 14,
        123, 184, 127, 191, 127, 145, 52, 115, 127, 75, 52, 190, 56, 88, 208, 87, 129, 138, 128, 235, 49, 234, 35, 35,
        223, 223, 212, 212, 35, 35, 223, 223, 212, 212, 10, 191, 208, 164, 129, 88, 87, 194, 52, 115, 53, 148, 191, 52,
        232, 177, 33, 68, 59, 117, 18, 55, 31, 31, 245, 143, 23, 169, 208, 113, 168, 194, 62, 146, 163, 47, 120, 248,
        161, 18, 165, 23, 211, 161, 160, 10, 10, 193, 98, 154, 207, 76, 77, 23, 91, 74, 127, 111, 158, 237, 251, 124,
        117, 39, 10, 19, 81, 91, 223, 89, 114, 19, 33, 69, 88, 115, 26, 33, 88, 62, 26, 126, 223, 223, 47, 247,
        126, 145, 75, 74, 10, 10, 19, 10, 222, 233, 204, 244, 160, 124, 212, 124, 145, 76, 76, 76, 47, 62, 61, 61,
        67, 247, 52, 78, 247, 145, 247, 165, 12, 160, 15, 248, 226, 141, 170, 160, 35, 61, 74, 126, 53, 53, 35, 212,
        190, 209, 160, 230, 52, 23, 35, 60, 161, 18, 161, 124, 62, 212, 61, 23, 212, 191, 191, 212, 35, 160, 53, 88,
        115, 213, 14, 115, 75, 190, 10, 19, 33, 88, 62, 126, 223, 223, 47, 247, 126, 145, 75, 74, 10, 10, 19, 10,
        222, 233, 204, 244, 160, 124, 212, 124, 145, 76, 76, 76, 47, 62, 61, 61, 67, 247, 52, 78, 247, 145, 247, 165,
        59, 59, 19, 111, 62, 161, 87, 61, 53, 72, 128, 234, 232, 229, 39, 229, 234, 14, 232, 247, 59, 146, 19, 62,
        146, 115, 53, 115, 212, 164, 222, 91, 230, 246, 63, 63, 63, 63, 63, 63, 63, 63, 63, 63, 63, 63, 63, 63,
        63, 63, 63, 63, 63, 63, 63
    ]

    static func draw(data: Data, range: Range<Int>, width: Int, height: Int,
                     ground: Double, rock: Double, frames: [Bool], atlas: inout WorldAtlas,
                     onProgress: (@Sendable (Double, CGImage?) -> Void)? = nil) throws -> CGImage {
        var raster = Data(count: width * height)
        var background = [UInt8](repeating: 0, count: height)
        for y in 0..<height {
            let depth = Double(y)
            if depth < ground {
                background[y] = depth < ground * 0.34 ? 0 : 1
            } else {
                background[y] = y >= height - 190 ? 4 : (depth < rock ? 2 : 3)
            }
        }
        let table: [UInt8] = colors.flatMap { color in
            [UInt8(color >> 16), UInt8(truncatingIfNeeded: color >> 8), UInt8(truncatingIfNeeded: color)]
        }
        guard let space = CGColorSpace(indexedBaseSpace: CGColorSpaceCreateDeviceRGB(),
                                       last: colors.count - 1, colorTable: table) else {
            throw WorldIssue.tiles
        }
        let trackPreview = onProgress != nil && width > 0 && height > 0
        let pw = trackPreview ? min(width, 640) : 0
        let ph = trackPreview ? max(1, min(height, Int((Double(pw) * Double(height) / Double(width)).rounded()))) : 0
        var preview = trackPreview ? Data(count: pw * ph) : Data()
        let emitStep = max(1, width / 40)
        var lastPreviewX = -1
        var nextEmitX = emitStep
        try data.withUnsafeBytes { (buffer: UnsafeRawBufferPointer) in
            try raster.withUnsafeMutableBytes { (pixels: UnsafeMutableRawBufferPointer) in
                var cursor = range.lowerBound
                @inline(__always) func byte() throws -> Int {
                    guard cursor < range.upperBound else { throw WorldIssue.tiles }
                    defer { cursor += 1 }
                    return Int(buffer[cursor])
                }
                for x in 0..<width {
                    if x % 64 == 0 {
                        try Task.checkCancellation()
                    }
                    var y = 0
                    while y < height {
                        let first = try byte()
                        let second = first & 1 == 0 ? 0 : try byte()
                        let third = second & 1 == 0 ? 0 : try byte()
                        if third & 1 != 0 { cursor += 1 }
                        var tile = -1
                        var anchor = true
                        var color: UInt8?
                        if first & 2 != 0 {
                            tile = try byte()
                            if first & 32 != 0 { tile |= try byte() << 8 }
                            guard tile < frames.count else { throw WorldIssue.tiles }
                            if frames[tile] {
                                if tile == 12 || tile == 236 {
                                    let u = try byte() | (byte() << 8)
                                    let v = try byte() | (byte() << 8)
                                    anchor = u % 36 == 0 && v % 36 == 0
                                } else { cursor += 4 }
                            }
                            if third & 8 != 0 { cursor += 1 }
                            color = tile < tiles.count ? tiles[tile] : tiles[1]
                        }
                        var wall = 0
                        if first & 4 != 0 {
                            wall = try byte()
                            if third & 16 != 0 { cursor += 1 }
                        }
                        let liquid = (first >> 3) & 3
                        if liquid != 0 {
                            cursor += 1
                            if first & 2 == 0 { color = third & 128 != 0 ? 8 : UInt8(4 + liquid) }
                        }
                        if third & 64 != 0 { wall |= try byte() << 8 }
                        if color == nil && wall > 0 { color = wall < walls.count ? walls[wall] : walls[1] }
                        var count = 1
                        if first >> 6 != 0 { count += try byte() }
                        if first >> 6 > 1 { count += try byte() << 8 }
                        guard count <= height - y, cursor <= range.upperBound else { throw WorldIssue.tiles }
                        if tile >= 0 || third & 128 != 0 {
                            atlas.record(tile: tile, anchor: anchor, shimmer: liquid != 0 && third & 128 != 0,
                                         x: x, y: y, count: count, ground: ground)
                        }
                        for row in y..<(y + count) {
                            pixels[row * width + x] = color ?? background[row]
                        }
                        y += count
                    }
                    if trackPreview {
                        let px = x * pw / width
                        if px != lastPreviewX && px < pw {
                            lastPreviewX = px
                            preview.withUnsafeMutableBytes { (dst: UnsafeMutableRawBufferPointer) in
                                for py in 0..<ph {
                                    let sy = py * height / ph
                                    dst[py * pw + px] = pixels[sy * width + x]
                                }
                            }
                        }
                        if x >= nextEmitX {
                            nextEmitX = x + emitStep
                            let snapshot = Data(preview)
                            let previewImage = makeImage(data: snapshot, width: pw, height: ph, space: space)
                            onProgress?(Double(x + 1) / Double(width), previewImage)
                        }
                    }
                }
                guard cursor == range.upperBound else { throw WorldIssue.tiles }
            }
        }
        atlas.finish()
        guard let image = makeImage(data: raster, width: width, height: height, space: space) else {
            throw WorldIssue.tiles
        }
        onProgress?(1, image)
        return image
    }

    private static func makeImage(data: Data, width: Int, height: Int, space: CGColorSpace) -> CGImage? {
        guard let provider = CGDataProvider(data: data as CFData) else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 8,
                       bytesPerRow: width, space: space, bitmapInfo: [], provider: provider,
                       decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }
}

extension WorldRaster {
    static func previewRGB(_ cell: TerrainCell) -> UInt32 {
        if cell.paint > 0 {
            let paints: [Int: UInt32] = [1: 0xff0000, 2: 0xff8000, 3: 0xffff00, 5: 0x00ff00, 7: 0x00ffff, 9: 0x0000ff, 10: 0x8000ff, 12: 0xff0099, 25: 0x111111, 26: 0xffffff]
            if let rgb = paints[cell.paint] { return rgb }
        }
        if cell.tile >= 0 { return colors[Int(tiles.indices.contains(cell.tile) ? tiles[cell.tile] : tiles[1])] }
        if cell.liquid > 0 { return colors[4+cell.liquid] }
        if cell.wall > 0 { return colors[Int(walls.indices.contains(cell.wall) ? walls[cell.wall] : walls[1])] }
        return 0x182333
    }
}
