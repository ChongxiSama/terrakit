import Foundation
import CommonCrypto

enum PlayerFailure: LocalizedError {
    case invalid
    case unsupported(Int)
    case region
    case range(String)
    case transfer(String)

    var errorDescription: String? {
        switch self {
        case .region: "暂不支持国服人物存档，请选择国际版 .plr 文件。"
        case .invalid: "人物存档不完整或格式不正确。"
        case .unsupported(let version): "暂不支持人物存档版本 \(version)。"
        case .transfer(let message): message
        case .range(let field): "请检查\(field)的取值。"
        }
    }
}

enum PlayerCodec {
    static func transform(_ data: Data, encrypt: Bool) throws -> Data {
        guard data.count.isMultiple(of: 16), (16...8_388_608).contains(data.count) else {
            throw PlayerFailure.invalid
        }
        let key = Array("h3y_gUyZ".utf16).map(\.littleEndian)
        var result = Data(count: data.count)
        var count = 0
        let status = result.withUnsafeMutableBytes { output in
            data.withUnsafeBytes { input in
                key.withUnsafeBytes { bytes in
                    CCCrypt(CCOperation(encrypt ? kCCEncrypt : kCCDecrypt), CCAlgorithm(kCCAlgorithmAES), 0,
                            bytes.baseAddress, bytes.count, bytes.baseAddress,
                            input.baseAddress, input.count, output.baseAddress, output.count, &count)
                }
            }
        }
        guard status == kCCSuccess, count == data.count else { throw PlayerFailure.invalid }
        return result
    }
}

struct PlayerReader {
    let bytes: Data
    private(set) var offset = 0

    mutating func take(_ length: Int) throws -> Data {
        guard length >= 0, length <= bytes.count - offset else { throw PlayerFailure.invalid }
        defer { offset += length }
        return bytes.subdata(in: offset..<(offset + length))
    }

    mutating func byte() throws -> Int {
        guard offset < bytes.count else { throw PlayerFailure.invalid }
        defer { offset += 1 }
        return Int(bytes[offset])
    }

    mutating func bool() throws -> Bool {
        let value = try byte()
        guard value < 2 else { throw PlayerFailure.invalid }
        return value == 1
    }

    mutating func int() throws -> Int {
        guard offset <= bytes.count - 4 else { throw PlayerFailure.invalid }
        defer { offset += 4 }
        return bytes.withUnsafeBytes { Int(Int32(littleEndian: $0.loadUnaligned(fromByteOffset: offset, as: Int32.self))) }
    }

    mutating func count() throws -> Int {
        let value = try int()
        guard (0...32768).contains(value) else { throw PlayerFailure.invalid }
        return value
    }

    mutating func string() throws -> String {
        var length = 0
        for shift in [0, 7, 14] {
            let value = try byte()
            length |= (value & 127) << shift
            if value < 128 {
                guard length <= 32768, let string = try String(data: take(length), encoding: .utf8) else {
                    throw PlayerFailure.invalid
                }
                return string
            }
        }
        throw PlayerFailure.invalid
    }

    mutating func items(_ count: Int, stacks: Bool, favorites: Bool) throws -> [GameItem] {
        try (0..<count).map { _ in
            let id = try int()
            let stack = stacks ? try int() : (id == 0 ? 0 : 1)
            guard (0...65535).contains(id), stack >= 0 else { throw PlayerFailure.invalid }
            return try GameItem(id: id, stack: stack, prefix: byte(), favorite: favorites && bool())
        }
    }
}

struct PlayerWriter {
    var data: Data

    mutating func byte(_ n: Int) throws {
        guard let value = UInt8(exactly: n) else { throw PlayerFailure.range("数字") }
        data.append(value)
    }

    mutating func int(_ n: Int) throws {
        guard var value = Int32(exactly: n)?.littleEndian else { throw PlayerFailure.range("数字") }
        withUnsafeBytes(of: &value) { data.append(contentsOf: $0) }
    }

    mutating func string(_ s: String) throws {
        var length = s.utf8.count
        guard length <= 32768 else { throw PlayerFailure.range("文字长度") }
        while length >= 128 {
            data.append(UInt8(length & 127) | 128)
            length >>= 7
        }
        data.append(UInt8(length))
        data.append(contentsOf: s.utf8)
    }

    mutating func items(_ items: [GameItem], count: Int, stacks: Bool, favorites: Bool) throws {
        guard count == items.count else { throw PlayerFailure.range("物品栏") }
        for item in items {
            guard (0...65535).contains(item.id), item.stack >= 0 else { throw PlayerFailure.range("物品") }
            try int(item.id)
            if stacks { try int(item.stack) }
            try byte(item.prefix)
            if favorites { data.append(item.favorite ? 1 : 0) }
        }
    }
}
