import Foundation
import CoreGraphics
import zlib

enum ExplorationError: String, LocalizedError {
    case invalid = "探索地图损坏或格式不受支持。请选择原版角色目录中的 .map 文件。"
    case mismatch = "探索记录的世界 ID 或尺寸与当前世界不符。"
    case texture = "请选择宽 256 像素、每格 16 × 16、按方块 ID 从左到右排列的 PNG 图集。"
    case size = "文件过大或不可读。"
    var errorDescription: String? { rawValue }
}

private struct ExplorationReader {
    let data: Data
    var offset = 0

    mutating func take(_ count: Int) throws -> Data {
        guard count >= 0, count <= data.count - offset else { throw ExplorationError.invalid }
        defer { offset += count }
        return data.subdata(in: offset..<(offset + count))
    }

    mutating func byte() throws -> Int {
        guard offset < data.count else { throw ExplorationError.invalid }
        defer { offset += 1 }
        return Int(data[offset])
    }

    mutating func short() throws -> Int { try byte() | byte() << 8 }
    mutating func int() throws -> Int { try Int(Int32(truncatingIfNeeded: short() | short() << 16)) }

    mutating func skipName() throws {
        var size = 0
        for shift in [0, 7] {
            let b = try byte()
            size |= (b & 127) << shift
            if b < 128 {
                guard size <= 4096 else { throw ExplorationError.invalid }
                _ = try take(size)
                return
            }
        }
        throw ExplorationError.invalid
    }
}

struct AtlasExploration: Sendable {
    let image: CGImage
    let count: Int

    private static func decompress(_ bytes: Data, limit: Int, chunk: Bool) throws -> Data {
        guard !bytes.isEmpty else { throw ExplorationError.invalid }
        var stream = z_stream()
        let code = inflateInit2_(&stream, chunk ? 15 : -15, ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size))
        guard code == Z_OK else { throw ExplorationError.invalid }
        defer { inflateEnd(&stream) }
        return try bytes.withUnsafeBytes { (buffer: UnsafeRawBufferPointer) in
            stream.next_in = UnsafeMutablePointer(mutating: buffer.bindMemory(to: UInt8.self).baseAddress)
            stream.avail_in = uInt(buffer.count)
            var result = Data()
            var scratch = [UInt8](repeating: 0, count: 65536)
            while true {
                try Task.checkCancellation()
                let status = scratch.withUnsafeMutableBufferPointer { block in
                    stream.next_out = block.baseAddress
                    stream.avail_out = uInt(block.count)
                    return inflate(&stream, Z_NO_FLUSH)
                }
                let length = scratch.count - Int(stream.avail_out)
                guard result.count + length <= limit else { throw ExplorationError.invalid }
                result.append(contentsOf: scratch.prefix(length))
                if status == Z_STREAM_END { return result }
                guard status == Z_OK, length > 0 else { throw ExplorationError.invalid }
            }
        }
    }

    init(data: Data, worldID: Int, width: Int, height: Int) throws {
        guard (1...16800).contains(width), (1...4800).contains(height), width * height <= 25_000_000,
              data.count <= 128 * 1024 * 1024 else { throw ExplorationError.size }
        var reader = ExplorationReader(data: data.startIndex == 0 ? data : Data(data))
        let code = try reader.int()
        let chunked = code & 32768 != 0
        guard (135...329).contains(code & ~32768), try reader.take(8) == Data("relogic\u{1}".utf8) else {
            throw ExplorationError.invalid
        }
        _ = try reader.take(12)
        try reader.skipName()
        guard try reader.int() == worldID, try reader.int() == height, try reader.int() == width else {
            throw ExplorationError.mismatch
        }
        let tiles = try reader.short()
        let walls = try reader.short()
        guard tiles <= 4096, walls <= 4096 else { throw ExplorationError.invalid }
        _ = try reader.take(8)
        let options = try reader.take((tiles + 7) / 8 + (walls + 7) / 8)
        _ = try reader.take(options.reduce(0) { $0 + $1.nonzeroBitCount })
        var pixels = Data(repeating: 22, count: width * height)
        var known = 0
        if chunked {
            for y in stride(from: 0, to: height, by: 64) {
                for x in stride(from: 0, to: width, by: 64) {
                    let size = try reader.int()
                    guard (0...65536).contains(size) else { throw ExplorationError.invalid }
                    if size == 0 { continue }
                    let block = try Self.decompress(reader.take(size), limit: 16384, chunk: true)
                    guard block.count % 4 == 0 else { throw ExplorationError.invalid }
                    for i in 0..<(block.count / 4) where block[i * 4 + 2] > 0 {
                        let a = x + i % 64
                        let b = y + i / 64
                        if a < width && b < height {
                            pixels[b * width + a] = 255
                            known += 1
                        }
                    }
                }
            }
        } else {
            let packed = try reader.take(data.count - reader.offset)
            var body = ExplorationReader(data: try Self.decompress(packed, limit: width * height * 8, chunk: false))
            for row in 0..<height {
                if row % 64 == 0 { try Task.checkCancellation() }
                var x = 0
                while x < width {
                    let first = try body.byte()
                    if first & 1 != 0, try body.byte() & 1 != 0 { _ = try body.byte() }
                    let type = (first >> 1) & 7
                    if type == 1 || type == 2 || type == 7 {
                        _ = try body.byte()
                        if first & 16 != 0 { _ = try body.byte() }
                    }
                    var light = first & 32 != 0 ? try body.byte() : 255
                    let extra: Int
                    switch first >> 6 {
                    case 0: extra = 0
                    case 1: extra = try body.byte()
                    case 2: extra = try body.short()
                    default: throw ExplorationError.invalid
                    }
                    guard extra < width - x else { throw ExplorationError.invalid }
                    if type != 0 {
                        let varyingLight = light != 255
                        for i in 0...extra {
                            if i > 0 && varyingLight { light = try body.byte() }
                            if light > 0 {
                                pixels[row * width + x + i] = 255
                                known += 1
                            }
                        }
                    }
                    x += extra + 1
                }
            }
            guard body.offset == body.data.count else { throw ExplorationError.invalid }
        }
        guard reader.offset == reader.data.count, let provider = CGDataProvider(data: pixels as CFData),
              let mask = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 8,
                                 bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: [],
                                 provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent) else {
            throw ExplorationError.invalid
        }
        image = mask
        count = known
    }
}
