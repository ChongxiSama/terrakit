import Foundation
import CoreGraphics

enum WorldIssue: String, LocalizedError {
    case details = "请检查世界事件、NPC、告示牌、图鉴或特殊实体的数据及坐标。"
    case export = "无法生成地图 PNG，请检查设备可用内存。"
    case unsupported = "仅支持已知的 Terraria 1.4.4 至 1.4.6.2 原版世界格式。"
    case malformed = "世界头、区段位置或文件尾无效，无法安全编辑。"
    case tiles = "地图瓦片数据损坏或尺寸不受支持。"
    case chest = "宝箱内容不完整或不适用于此世界版本。"
    case fields = "请检查世界名称、难度和时间。世界名最多 27 个字符。"
    case chestName = "宝箱名最多 20 个字符。"
    var errorDescription: String? { rawValue }
}

struct WorldReader {
    let data: Data
    var offset = 0

    mutating func advance(_ length: Int) throws {
        guard length >= 0, length <= data.count - offset else { throw WorldIssue.malformed }
        offset += length
    }

    mutating func int<T: FixedWidthInteger>(_ type: T.Type) throws -> T {
        let start = offset
        try advance(MemoryLayout<T>.size)
        return data.withUnsafeBytes { T(littleEndian: $0.loadUnaligned(fromByteOffset: start, as: T.self)) }
    }

    mutating func number() throws -> Int { try Int(int(Int32.self)) }
    mutating func small() throws -> Int { try Int(int(Int16.self)) }
    mutating func byte() throws -> UInt8 { try int(UInt8.self) }

    mutating func flag() throws -> Bool {
        let value = try byte()
        guard value < 2 else { throw WorldIssue.malformed }
        return value == 1
    }

    mutating func real() throws -> Double {
        let value = try Double(bitPattern: int(UInt64.self))
        guard value.isFinite else { throw WorldIssue.malformed }
        return value
    }

    mutating func string() throws -> String {
        var count = 0
        for shift in stride(from: 0, through: 14, by: 7) {
            let b = try byte()
            count |= Int(b & 127) << shift
            if b < 128 {
                let start = offset
                guard count <= 4096 else { throw WorldIssue.malformed }
                try advance(count)
                guard let text = String(data: data[start..<offset], encoding: .utf8) else { throw WorldIssue.malformed }
                return text
            }
        }
        throw WorldIssue.malformed
    }

    mutating func skipList(stride: Int, short: Bool = false) throws {
        let count = try short ? small() : number()
        try advance(count * stride)
    }
}

extension Data {
    mutating func worldWrite<T: FixedWidthInteger>(_ value: T, at index: Int? = nil) {
        Swift.withUnsafeBytes(of: value.littleEndian) { bytes in
            if let index {
                replaceSubrange(index..<(index + bytes.count), with: bytes)
            } else {
                append(contentsOf: bytes)
            }
        }
    }

    mutating func worldWrite(_ string: String) {
        var length = string.utf8.count
        while length >= 128 {
            append(UInt8(length & 127) | 128)
            length >>= 7
        }
        append(UInt8(length))
        append(contentsOf: string.utf8)
    }
}

struct WorldChest: Identifiable, Sendable, Equatable {
    let id: Int
    let x: Int
    let y: Int
    var name: String
    var items: [GameItem]

    var label: String { name.isEmpty ? "宝箱 #\(id + 1)" : name }
    var coordinate: String { "X \(x)  ·  Y \(y)" }

    fileprivate init(id: Int, reader: inout WorldReader, legacySlots: Int?, width: Int, height: Int) throws {
        self.id = id
        x = try reader.number()
        y = try reader.number()
        name = try reader.string()
        let slots = try legacySlots ?? reader.number()
        guard (0..<width).contains(x), (0..<height).contains(y), (1...256).contains(slots) else { throw WorldIssue.chest }
        items = try (0..<slots).map { _ in
            let count = try reader.small()
            guard count >= 0 else { throw WorldIssue.chest }
            if count == 0 { return GameItem() }
            let id = try reader.number()
            guard (1...65535).contains(id) else { throw WorldIssue.chest }
            return try GameItem(id: id, stack: count, prefix: Int(reader.byte()))
        }
    }

    fileprivate func write(to data: inout Data, version: Int, original: WorldChest, maxID: Int) throws {
        guard x == original.x, y == original.y, items.count == original.items.count else { throw WorldIssue.chest }
        guard name == original.name || (name.utf16.count <= 20 && !name.contains("\0")) else { throw WorldIssue.chestName }
        data.worldWrite(Int32(x))
        data.worldWrite(Int32(y))
        data.worldWrite(name)
        if version >= 294 { data.worldWrite(Int32(items.count)) }
        for (slot, item) in items.enumerated() {
            if item == GameItem() {
                data.worldWrite(Int16(0))
                continue
            }
            if item != original.items[slot] {
                guard (1...maxID).contains(item.id), item.validQuantity(version: version),
                      (0...(version < 315 ? 84 : 255)).contains(item.prefix), !item.favorite else { throw WorldIssue.chest }
            }
            data.worldWrite(Int16(item.stack))
            data.worldWrite(Int32(item.id))
            data.append(UInt8(item.prefix))
        }
    }
}

private struct WorldIndex {
    let bytes: Data
    let version: Int
    let maxID: Int
    let ends: [Int]
    let frames: [Bool]
    let name: String
    let titleEnd: Int
    let seed: String
    let worldID: Int
    let height: Int
    let width: Int
    let modeOffset: Int
    let chests: [WorldChest]

    init(data: Data) throws {
        guard data.count <= 128 * 1024 * 1024 else { throw WorldIssue.malformed }
        let bytes = data.startIndex == 0 ? data : Data(data)
        self.bytes = bytes
        var r = WorldReader(data: bytes)
        version = try r.number()
        switch version {
        case 269...273: maxID = 5452
        case 274...279: maxID = 5455
        case 315...318: maxID = 6144
        case 319: maxID = 6146
        case 325, 326, 329: maxID = 6195
        default: throw WorldIssue.unsupported
        }
        try r.advance(20)
        guard ["relogic", "xindong"].contains(String(decoding: bytes[4..<11], as: UTF8.self)),
              bytes[11] == 2, try r.small() == 11 else { throw WorldIssue.malformed }
        let ends = try (0..<11).map { _ in try r.number() }
        guard ends[0] > r.offset, ends[10] < bytes.count,
              zip(ends, ends.dropFirst()).allSatisfy({ $0 < $1 }) else { throw WorldIssue.malformed }
        self.ends = ends
        let types = try r.small()
        let frameStart = r.offset
        guard (1...4096).contains(types) else { throw WorldIssue.malformed }
        try r.advance((types + 7) / 8)
        guard r.offset == ends[0] else { throw WorldIssue.malformed }
        frames = (0..<types).map { bytes[frameStart + $0 / 8] & (1 << ($0 % 8)) != 0 }
        name = try r.string()
        titleEnd = r.offset
        seed = try r.string()
        try r.advance(24)
        worldID = try r.number()
        try r.advance(16)
        height = try r.number()
        width = try r.number()
        guard (1...16800).contains(width), (1...4800).contains(height), width * height <= 25_000_000 else { throw WorldIssue.tiles }
        modeOffset = r.offset
        guard modeOffset < ends[1] else { throw WorldIssue.malformed }
        r.offset = ends[10]
        guard try r.flag(), try r.string() == name, try r.number() == worldID, r.offset == bytes.count else {
            throw WorldIssue.malformed
        }
        r.offset = ends[2]
        let count = try r.small()
        let slots = version < 294 ? try r.small() : nil
        guard count >= 0 else { throw WorldIssue.chest }
        var boxes = [WorldChest]()
        var itemCount = 0
        for id in 0..<count {
            if id % 64 == 0 { try Task.checkCancellation() }
            let box = try WorldChest(id: id, reader: &r, legacySlots: slots, width: width, height: height)
            itemCount += box.items.count
            guard itemCount <= 1_500_000, r.offset <= ends[3] else { throw WorldIssue.chest }
            boxes.append(box)
        }
        guard r.offset == ends[3] else { throw WorldIssue.chest }
        chests = boxes
    }
}

struct WorldSave: Sendable {
    private let source: Data
    private let sections: [Int]
    private let titleEnd: Int
    private let modeOffset: Int
    private let timeOffset: Int
    private let hardmodeOffset: Int
    private let bossOffsets: [Int]
    private let originalChests: [WorldChest]
    private let maxID: Int
    let version: Int
    let seed: String
    let worldID: Int
    let width: Int
    let height: Int
    private let flags: WorldFlags
    private let records: WorldRecords
    let tileFrames: [Bool]
    let terrainGround: Double
    let terrainRock: Double
    let terrainSourceID = UUID()
    var terrain = TerrainEdits()
    var spawnX: Int
    var spawnY: Int
    var map: CGImage
    var atlas: WorldAtlas
    var weather: WorldWeather
    var kills: [Int]
    var banners: [Int]
    var unlocks: [Bool]
    var signs: [WorldSign]
    var npcs: [WorldNPC]
    var shimmered: [Int]
    var entities: [WorldEntity]
    var bestiary: [BestiaryEntry]
    let crimson: Bool
    var name: String
    var mode: Int
    var time: Double
    var daytime: Bool
    var moonPhase: Int
    var bloodMoon: Bool
    var eclipse: Bool
    var hardmode: Bool
    var defeated: [Bool]
    var chests: [WorldChest]

    static let bosses = ["克苏鲁之眼", "世界吞噬怪 / 克苏鲁之脑", "骷髅王", "蜂王", "毁灭者", "双子魔眼",
                         "机械骷髅王", "任一机械 Boss", "世纪之花", "石巨人", "史莱姆王", "猪龙鱼公爵",
                         "火星暴乱", "拜月教邪教徒", "月亮领主", "光之女皇", "史莱姆皇后", "独眼巨鹿"]

    init(data: Data) throws {
        try self.init(data: data, onProgress: nil)
    }

    init(data: Data, onProgress: (@Sendable (Double, CGImage?) -> Void)?) throws {
        let index = try WorldIndex(data: data)
        let bytes = index.bytes
        let ends = index.ends
        source = bytes
        sections = ends
        version = index.version
        maxID = index.maxID
        name = index.name
        titleEnd = index.titleEnd
        seed = index.seed
        worldID = index.worldID
        height = index.height
        width = index.width
        originalChests = index.chests
        chests = index.chests
        var r = WorldReader(data: bytes, offset: index.modeOffset)
        modeOffset = r.offset
        mode = try r.number()
        try r.advance(8 + (version >= 302 ? 1 : 0) + 8 + (version >= 284 ? 8 : 0))
        try r.advance(1 + 17 * 4)
        spawnX = try r.number()
        spawnY = try r.number()
        let ground = try r.real()
        let rock = try r.real()
        tileFrames = index.frames
        terrainGround = ground
        terrainRock = rock
        timeOffset = r.offset
        time = try r.real()
        daytime = try r.flag()
        moonPhase = try r.number()
        bloodMoon = try r.flag()
        eclipse = try r.flag()
        let dungeonX = try r.number()
        let dungeonY = try r.number()
        crimson = try r.flag()
        var offsets = Array(r.offset..<(r.offset + 11))
        try r.advance(11 + 10 + 4)
        hardmodeOffset = r.offset
        hardmode = try r.flag()
        try r.advance(1)
        let flags = try WorldFlags(reader: &r, version: version, offsets: &offsets)
        self.flags = flags
        weather = flags.weather
        kills = flags.kills
        banners = flags.banners
        guard flags.unlocks.allSatisfy({ bytes[$0] < 2 }) else { throw WorldIssue.malformed }
        unlocks = flags.unlocks.map { bytes[$0] == 1 }
        let records = try WorldRecords(data: bytes, ends: ends, version: version)
        self.records = records
        signs = records.signs
        npcs = records.npcs
        shimmered = records.shimmered
        entities = records.entities
        bestiary = records.bestiary
        try r.skipList(stride: 4)
        try r.advance(2 + 16 + 3)
        offsets.append(contentsOf: r.offset..<(r.offset + 3))
        try r.advance(3)
        guard r.offset <= ends[1], (0...3).contains(mode), (0...7).contains(moonPhase),
              offsets.allSatisfy({ bytes[$0] < 2 }) else { throw WorldIssue.malformed }
        bossOffsets = offsets
        defeated = offsets.map { bytes[$0] == 1 }
        var atlas = WorldAtlas()
        atlas.addDungeon(x: dungeonX, y: dungeonY, width: width, height: height)
        map = try WorldRaster.draw(data: bytes, range: ends[1]..<ends[2], width: width, height: height,
                                   ground: ground, rock: rock, frames: index.frames, atlas: &atlas, onProgress: onProgress)
        self.atlas = atlas
    }

    static func searchChests(data: Data) throws -> [WorldChest] {
        try WorldIndex(data: data).chests
    }

    var availableResidents: [Int] {
        guard npcs.count + records.mobCount < 200 else { return [] }
        let occupied = Set(npcs.map(\.type))
        return WorldNPC.residents.keys.filter { !occupied.contains($0) }.sorted()
    }

    func canRemoveResident(_ npc: WorldNPC) -> Bool {
        WorldNPC.residents[npc.type] != nil && (npc.id < 0 || !flags.partyActive)
    }

    mutating func addResident(_ type: Int) {
        guard availableResidents.contains(type) else { return }
        npcs.append(WorldNPC(resident: type, version: version, x: min(max(0, spawnX), width - 1),
                             y: min(max(3, spawnY) - 3, height - 1)))
    }

    func compassLocation(x: Int, y: Int) -> String {
        let horizontal = (min(max(x, 0), width - 1) - width / 2) * 2
        let eastWest = horizontal == 0 ? "中心" : "\(abs(horizontal)) \(horizontal > 0 ? "东" : "西")"
        let row = min(max(y, 0), height - 1)
        let surface = min(Double(height), max(0, terrainGround))
        let delta = Int(((surface - Double(row)) * 2).rounded())
        let depth = row >= height - 190 ? "地狱" : "\(abs(delta)) \(delta >= 0 ? "地表" : "地下")"
        return "\(eastWest) · \(depth)"
    }

    func terrainBytes() -> Data {
        source.subdata(in: sections[1]..<sections[2])
    }

    func encoded() throws -> Data {
        var reader = WorldReader(data: source, offset: sections[0])
        let oldName = try reader.string()
        reader.offset = timeOffset
        let oldTime = try reader.real()
        guard (0...3).contains(mode), (0...7).contains(moonPhase), time.isFinite,
              (time == oldTime && daytime == (source[timeOffset + 8] != 0)) || (0...(daytime ? 54000 : 32400)).contains(time),
              name == oldName || (!name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && name.utf16.count <= 27 && !name.contains("\0")),
              defeated.count == bossOffsets.count, chests.count == originalChests.count else { throw WorldIssue.fields }
        var header = source.subdata(in: 0..<sections[1])
        reader.offset = timeOffset - 24
        let oldX = try reader.number()
        let oldY = try reader.number()
        guard (spawnX == oldX && spawnY == oldY) || ((0..<width).contains(spawnX) && (0..<height).contains(spawnY)) else {
            throw WorldIssue.details
        }
        header.worldWrite(Int32(spawnX), at: timeOffset - 24)
        header.worldWrite(Int32(spawnY), at: timeOffset - 20)
        try flags.write(self, to: &header)
        header.worldWrite(Int32(mode), at: modeOffset)
        header.worldWrite(time.bitPattern, at: timeOffset)
        header[timeOffset + 8] = daytime ? 1 : 0
        header.worldWrite(Int32(moonPhase), at: timeOffset + 9)
        header[timeOffset + 13] = bloodMoon ? 1 : 0
        header[timeOffset + 14] = eclipse ? 1 : 0
        header[hardmodeOffset] = hardmode ? 1 : 0
        for (index, offset) in bossOffsets.enumerated() {
            header[offset] = defeated[index] ? 1 : 0
        }
        if name != oldName {
            var title = Data()
            title.worldWrite(name)
            header.replaceSubrange(sections[0]..<titleEnd, with: title)
        }
        var replacements = try records.replacements(save: self, source: source, ends: sections, maxID: maxID)
        if terrain.count > 0 {
            replacements[1] = try terrain.encoded(original: terrainBytes(), frames: tileFrames, width: width, height: height)
        }
        if chests != originalChests {
            var boxes = source.subdata(in: sections[2]..<(sections[2] + (version < 294 ? 4 : 2)))
            for (box, original) in zip(chests, originalChests) {
                try box.write(to: &boxes, version: version, original: original, maxID: maxID)
            }
            replacements[2] = boxes
        }
        if header.elementsEqual(source[..<sections[1]]) && replacements.isEmpty { return source }
        reader.offset = 12
        header.worldWrite(try reader.int(UInt32.self) &+ 1, at: 12)
        header.reserveCapacity(source.count)
        for i in 1...10 {
            guard header.count <= 128 * 1024 * 1024 else { throw WorldIssue.malformed }
            header.worldWrite(Int32(header.count), at: 26 + 4 * i)
            if i == 10 { break }
            if let bytes = replacements[i] { header.append(bytes) }
            else { header.append(source[sections[i]..<sections[i + 1]]) }
        }
        header.append(1)
        header.worldWrite(name)
        header.worldWrite(Int32(worldID))
        return header
    }
}
