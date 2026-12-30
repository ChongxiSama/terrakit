import Foundation

extension WorldReader {
    mutating func single() throws -> Float {
        let value = try Float(bitPattern: int(UInt32.self))
        guard value.isFinite else { throw WorldIssue.malformed }
        return value
    }

    mutating func count(max: Int = 100_000) throws -> Int {
        let value = try number()
        guard (0...max).contains(value) else { throw WorldIssue.malformed }
        return value
    }
}

struct WorldWeather: Sendable, Equatable {
    var invasionDelay: Int
    var invasionSize: Int
    var invasionType: Int
    var invasionX: Double
    var slimeRain: Double
    var raining: Bool
    var rainTime: Int
    var rain: Float
    var wind: Float
    var initialSize: Int
    var sandstorm: Bool
    var sandTime: Int
    var severity: Float
    var targetSeverity: Float

    mutating func invade(_ type: Int, x: Int) {
        invasionType = type
        invasionDelay = 0
        invasionSize = type == 0 ? 0 : 120
        initialSize = invasionSize
        invasionX = Double(x)
    }
}

struct WorldFlags: Sendable {
    let weather: WorldWeather
    let start: Int
    let initial: Int
    let sand: Int
    let kills: [Int]
    let banners: [Int]
    let killsOffset: Int
    let bannersOffset: Int
    let unlocks: [Int]
    let partyActive: Bool
    static let names = ["哥布林工匠", "巫师", "机械师", "哥布林军队已击败", "小丑已击败", "雪人军团已击败", "海盗已击败",
                        "渔夫", "发型师", "税收官", "高尔夫球手", "酒馆老板", "撒旦军队 I", "撒旦军队 II", "撒旦军队 III"]

    init(reader r: inout WorldReader, version: Int, offsets: inout [Int]) throws {
        start = r.offset
        var flags = Array((r.offset - 16)..<(r.offset - 9))
        let delay = try r.number()
        let size = try r.number()
        let type = try r.number()
        let x = try r.real()
        let slime = try r.real()
        try r.advance(1)
        let raining = try r.flag()
        let rainTime = try r.number()
        let rain = try r.single()
        try r.advance(26)
        let wind = try r.single()
        let anglers = try r.count(max: 65535)
        for _ in 0..<anglers { _ = try r.string() }
        flags += [r.offset, r.offset + 5, r.offset + 6, r.offset + 7]
        try r.advance(8)
        initial = r.offset
        let initialSize = try r.number()
        try r.advance(4)
        let n = try r.small()
        guard n >= 0 else { throw WorldIssue.malformed }
        killsOffset = r.offset
        kills = try (0..<n).map { _ in try r.number() }
        let count = version >= 289 ? try r.small() : 0
        guard count >= 0 else { throw WorldIssue.malformed }
        bannersOffset = r.offset
        banners = try (0..<count).map { _ in try Int(r.int(UInt16.self)) }
        try r.advance(1)
        offsets.append(contentsOf: r.offset..<(r.offset + 4))
        try r.advance(18 + 6)
        let partyCount = try r.count()
        partyActive = partyCount > 0
        try r.advance(partyCount * 4)
        sand = r.offset
        weather = try WorldWeather(invasionDelay: delay, invasionSize: size, invasionType: type, invasionX: x,
                                   slimeRain: slime, raining: raining, rainTime: rainTime, rain: rain, wind: wind,
                                   initialSize: initialSize, sandstorm: r.flag(), sandTime: r.number(),
                                   severity: r.single(), targetSeverity: r.single())
        flags.append(contentsOf: r.offset..<(r.offset + 4))
        unlocks = flags
        try r.advance(4 + 5 + 1 + 7)
    }

    func write(_ save: WorldSave, to data: inout Data) throws {
        let w = save.weather
        guard save.kills.count == kills.count, save.banners.count == banners.count,
              save.unlocks.count == unlocks.count else { throw WorldIssue.fields }
        for i in kills.indices where kills[i] != save.kills[i] {
            guard (0...Int(Int32.max)).contains(save.kills[i]) else { throw WorldIssue.details }
            data.worldWrite(Int32(save.kills[i]), at: killsOffset + 4 * i)
        }
        for i in banners.indices where banners[i] != save.banners[i] {
            guard let value = UInt16(exactly: save.banners[i]) else { throw WorldIssue.details }
            data.worldWrite(value, at: bannersOffset + 2 * i)
        }
        for i in unlocks.indices { data[unlocks[i]] = save.unlocks[i] ? 1 : 0 }
        guard w != weather else { return }
        for (value, old, offset) in [(w.invasionDelay, weather.invasionDelay, start), (w.invasionSize, weather.invasionSize, start + 4),
                                     (w.initialSize, weather.initialSize, initial), (w.rainTime, weather.rainTime, start + 30),
                                     (w.sandTime, weather.sandTime, sand + 1)] where value != old {
            guard (0...Int(Int32.max)).contains(value) else { throw WorldIssue.details }
            data.worldWrite(Int32(value), at: offset)
        }
        guard w.invasionType == weather.invasionType || (0...4).contains(w.invasionType),
              w.invasionX == weather.invasionX || (0...Double(save.width)).contains(w.invasionX),
              w.slimeRain == weather.slimeRain || (0...Double(Int32.max)).contains(w.slimeRain),
              w.wind == weather.wind || (-1...1).contains(w.wind),
              w.rain == weather.rain || (0...1).contains(w.rain),
              w.severity == weather.severity || (0...1).contains(w.severity),
              w.targetSeverity == weather.targetSeverity || (0...1).contains(w.targetSeverity) else { throw WorldIssue.details }
        data.worldWrite(Int32(w.invasionType), at: start + 8)
        data.worldWrite(w.invasionX.bitPattern, at: start + 12)
        data.worldWrite(w.slimeRain.bitPattern, at: start + 20)
        data[start + 29] = w.raining ? 1 : 0
        data.worldWrite(w.rain.bitPattern, at: start + 34)
        data.worldWrite(w.wind.bitPattern, at: start + 64)
        data[sand] = w.sandstorm ? 1 : 0
        data.worldWrite(w.severity.bitPattern, at: sand + 5)
        data.worldWrite(w.targetSeverity.bitPattern, at: sand + 9)
    }
}

struct WorldSign: Sendable, Identifiable, Equatable {
    let id: Int
    var text: String
    let x: Int
    let y: Int
    var label: String { text.isEmpty ? "告示牌 #\(id + 1)" : String(text.prefix(32)) }
}

struct WorldNPC: Sendable, Identifiable, Equatable {
    let id: Int
    let type: Int
    var name: String
    private(set) var pixelX: Float
    private(set) var pixelY: Float
    var homeless: Bool
    var homeX: Int
    var homeY: Int
    var x: Int {
        get { Int(pixelX / 16) }
        set { pixelX = Float(Int32(clamping: newValue)) * 16 }
    }
    var y: Int {
        get { Int(pixelY / 16) }
        set { pixelY = Float(Int32(clamping: newValue)) * 16 }
    }
    static let residents = [17: "商人", 18: "护士", 19: "军火商", 20: "树妖", 22: "向导", 38: "爆破专家",
                            54: "服装商", 107: "哥布林工匠", 108: "巫师", 124: "机械师", 142: "圣诞老人",
                            160: "松露人", 178: "蒸汽朋克人", 207: "染料商", 208: "派对女孩", 209: "机器侠",
                            227: "油漆工", 228: "巫医", 229: "海盗", 353: "发型师", 369: "渔夫", 441: "税收官",
                            550: "酒馆老板", 588: "高尔夫球手", 633: "动物学家", 663: "公主"]
    var label: String {
        let title = Self.residents[type] ?? "NPC #\(type)"
        return name.isEmpty || name == title ? title : "\(name) · \(title)"
    }
    let extra: Data

    init(resident: Int, version: Int, x: Int, y: Int) {
        id = -resident
        type = resident
        name = Self.residents[resident] ?? ""
        pixelX = Float(x) * 16
        pixelY = Float(y) * 16
        homeX = x
        homeY = y
        homeless = true
        extra = Data(repeating: 0, count: version >= 315 ? 2 : 1)
    }

    init(id: Int, reader r: inout WorldReader, version: Int) throws {
        self.id = id
        type = try r.number()
        name = try r.string()
        pixelX = try r.single()
        pixelY = try r.single()
        guard abs(pixelX) < 1_000_000, abs(pixelY) < 1_000_000 else { throw WorldIssue.details }
        homeless = try r.flag()
        homeX = try r.number()
        homeY = try r.number()
        let start = r.offset
        if try r.byte() & 1 != 0 { try r.advance(4) }
        if version >= 315 { try r.advance(1) }
        extra = r.data.subdata(in: start..<r.offset)
    }

    func write(to data: inout Data, old: Self, width: Int, height: Int) throws {
        guard id == old.id, type == old.type, extra == old.extra,
              name == old.name || (name.utf16.count <= 20 && !name.contains("\0")),
              pixelX == old.pixelX || (0..<Float(width * 16)).contains(pixelX),
              pixelY == old.pixelY || (0..<Float(height * 16)).contains(pixelY),
              (homeX == old.homeX && homeY == old.homeY && homeless == old.homeless) || homeless ||
              ((0..<width).contains(homeX) && (0..<height).contains(homeY)),
              Int32(exactly: homeX) != nil, Int32(exactly: homeY) != nil else { throw WorldIssue.details }
        data.append(1)
        data.worldWrite(Int32(type))
        data.worldWrite(name)
        data.worldWrite(pixelX.bitPattern)
        data.worldWrite(pixelY.bitPattern)
        data.append(homeless ? 1 : 0)
        data.worldWrite(Int32(homeX))
        data.worldWrite(Int32(homeY))
        data.append(extra)
    }
}

struct WorldEntity: Sendable, Identifiable, Equatable {
    let id: Int
    let type: Int
    let key: Int
    let x: Int
    let y: Int
    var items: [GameItem] = []
    var pose: Int?
    var logic: Int?
    var on = false
    let payload: Data
    static let names = ["训练假人", "物品框", "逻辑感应器", "人体模型", "武器架", "帽架", "食物盘", "晶塔", "展示罐", "风筝锚", "小动物锚"]
    var label: String { Self.names[type] }

    init(id: Int, reader r: inout WorldReader, version: Int) throws {
        self.id = id
        type = Int(try r.byte())
        key = try r.number()
        x = try r.small()
        y = try r.small()
        let start = r.offset
        func item(_ r: inout WorldReader) throws -> GameItem {
            let id = try r.small()
            let prefix = Int(try r.byte())
            return try GameItem(id: id, stack: r.small(), prefix: prefix)
        }
        switch type {
        case 0, 9, 10: try r.advance(2)
        case 1, 4, 6, 8: items = [try item(&r)]
        case 2: logic = Int(try r.byte()); on = try r.flag()
        case 3, 5:
            var mask = Int(try r.byte())
            var count = 4
            if type == 3 {
                mask |= Int(try r.byte()) << 8
                count = 16
                if version >= 308 {
                    pose = Int(try r.byte())
                    let extra = Int(try r.byte())
                    guard extra < 8 else { throw WorldIssue.details }
                    mask = (mask & 255) | ((extra & 2) << 7) | ((mask & 0xff00) << 1) | ((extra & 4) << 15) | ((extra & 1) << 18)
                    count = 19
                }
            }
            for i in 0..<count { items.append(try mask & (1 << i) == 0 ? GameItem() : item(&r)) }
        case 7: break
        default: throw WorldIssue.details
        }
        payload = r.data.subdata(in: start..<r.offset)
    }

    func write(to data: inout Data, old: Self, version: Int, maxID: Int) throws {
        guard id == old.id, key == old.key, type == old.type, x == old.x, y == old.y, items.count == old.items.count,
              (pose == nil) == (old.pose == nil), (logic == nil) == (old.logic == nil) else { throw WorldIssue.details }
        data.append(UInt8(type))
        data.worldWrite(Int32(key))
        data.worldWrite(Int16(x))
        data.worldWrite(Int16(y))
        if self == old { data.append(old.payload); return }
        if let logic {
            guard (0...7).contains(logic) else { throw WorldIssue.details }
            data.append(UInt8(logic))
            data.append(on ? 1 : 0)
            return
        }
        guard !items.isEmpty else { throw WorldIssue.details }
        let mask = items.indices.reduce(0) { $0 | (items[$1] == GameItem() ? 0 : (1 << $1)) }
        if type == 3 || type == 5 {
            data.append(UInt8(truncatingIfNeeded: mask))
            if type == 3 {
                data.append(UInt8(truncatingIfNeeded: mask >> (pose == nil ? 8 : 9)))
                if let pose {
                    guard (0...8).contains(pose) else { throw WorldIssue.details }
                    data.append(UInt8(pose))
                    var extra = (mask >> 18) & 1
                    extra |= (mask >> 7) & 2
                    extra |= (mask >> 15) & 4
                    data.append(UInt8(extra))
                }
            }
        }
        for i in items.indices {
            let item = items[i]
            if item == GameItem() && items.count > 1 { continue }
            guard item == old.items[i] || item == GameItem() ||
                    ((1...maxID).contains(item.id) && item.validQuantity(version: version) && !item.favorite &&
                     (0...(version < 315 ? 84 : 255)).contains(item.prefix)) else { throw WorldIssue.details }
            data.worldWrite(Int16(item.id))
            data.append(UInt8(item.prefix))
            data.worldWrite(Int16(item.stack))
        }
    }
}

nonisolated struct WorldSpecies: Decodable, Sendable {
    let id: String
    let npc: Int
    let banner: Int
    let credit: String

    static let all: [WorldSpecies] = {
        guard let url = Bundle.main.url(forResource: "TerraSpecies", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([WorldSpecies].self, from: data)) ?? []
    }()

    static let byKey = Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    static let bannerNames = Dictionary(grouping: all.filter { $0.banner >= 0 }, by: \.banner)
        .mapValues { $0.map(\.id).joined(separator: " / ") }
}

struct BestiaryEntry: Identifiable, Equatable, Sendable {
    let id: String
    var kills: Int?
    var seen = false
    var chatted = false
    var discovered: Bool { (kills ?? 0) > 0 || seen || chatted }

    mutating func unlock() {
        guard let species = WorldSpecies.byKey[id] else { return }
        switch species.credit {
        case "talk": chatted = true
        case "see": seen = true
        default: kills = max(50, kills ?? 0)
        }
    }
}

struct WorldRoom: Sendable, Equatable {
    let type: Int
    let x: Int
    let y: Int
}

struct WorldRecords: Sendable {
    let signs: [WorldSign]
    let npcs: [WorldNPC]
    let entities: [WorldEntity]
    let bestiary: [BestiaryEntry]
    let npcRange: Range<Int>
    let shimmered: [Int]
    let rooms: [WorldRoom]
    let mobCount: Int

    init(data: Data, ends: [Int], version: Int) throws {
        var r = WorldReader(data: data, offset: ends[3])
        let count = try r.small()
        guard count >= 0 else { throw WorldIssue.details }
        signs = try (0..<count).map { id in
            try WorldSign(id: id, text: r.string(), x: r.number(), y: r.number())
        }
        guard r.offset == ends[4] else { throw WorldIssue.details }
        let shimmerCount = try r.count(max: 8192)
        shimmered = try (0..<shimmerCount).map { _ in try r.number() }
        let start = r.offset
        var people = [WorldNPC]()
        while try r.flag() {
            guard people.count < 4096, r.offset < ends[5] else { throw WorldIssue.details }
            people.append(try WorldNPC(id: people.count, reader: &r, version: version))
        }
        npcs = people
        guard r.offset <= ends[5] else { throw WorldIssue.details }
        npcRange = start..<(r.offset - 1)
        var mobs = 0
        while try r.flag() {
            mobs += 1
            guard mobs <= 4096 else { throw WorldIssue.details }
            try r.advance(12)
        }
        guard r.offset == ends[5] else { throw WorldIssue.details }
        mobCount = mobs
        let entityCount = try r.count()
        entities = try (0..<entityCount).map { id in try WorldEntity(id: id, reader: &r, version: version) }
        guard r.offset == ends[6] else { throw WorldIssue.details }
        r.offset = ends[7]
        let roomCount = try r.count(max: 8192)
        rooms = try (0..<roomCount).map { _ in try WorldRoom(type: r.number(), x: r.number(), y: r.number()) }
        guard r.offset == ends[8] else { throw WorldIssue.details }
        var entries = [BestiaryEntry]()
        var keys = [String: Int]()
        for kind in 0..<3 {
            let size = try r.count(max: 8192)
            for _ in 0..<size {
                let key = try r.string()
                guard !key.isEmpty else { throw WorldIssue.details }
                let i = keys[key] ?? entries.count
                if i == entries.count {
                    keys[key] = i
                    entries.append(BestiaryEntry(id: key))
                }
                switch kind {
                case 0: entries[i].kills = try r.number()
                case 1: entries[i].seen = true
                default: entries[i].chatted = true
                }
            }
        }
        guard r.offset == ends[9] else { throw WorldIssue.details }
        for species in WorldSpecies.all where keys[species.id] == nil && (version >= 315 || species.npc <= 687) {
            entries.append(BestiaryEntry(id: species.id))
        }
        bestiary = entries
    }

    func replacements(save: WorldSave, source: Data, ends: [Int], maxID: Int) throws -> [Int: Data] {
        guard signs.count == save.signs.count,
              entities.count == save.entities.count else { throw WorldIssue.details }
        var sections: [Int: Data] = [:]
        if signs != save.signs {
            var bytes = Data()
            bytes.worldWrite(Int16(signs.count))
            for (old, sign) in zip(signs, save.signs) {
                guard sign.x == old.x, sign.y == old.y, sign.id == old.id,
                      sign.text == old.text || (sign.text.utf16.count <= 1000 && !sign.text.contains("\0")) else {
                    throw WorldIssue.details
                }
                bytes.worldWrite(sign.text)
                bytes.worldWrite(Int32(sign.x))
                bytes.worldWrite(Int32(sign.y))
            }
            sections[3] = bytes
        }
        if npcs != save.npcs || shimmered != save.shimmered {
            var bytes = Data()
            guard save.shimmered.count <= 8192,
                  Set(save.npcs.map(\.id)).count == save.npcs.count,
                  save.npcs.count <= max(npcs.count, 200 - mobCount) else { throw WorldIssue.details }
            let shimmerChanges = Set(save.shimmered).symmetricDifference(shimmered)
            guard shimmerChanges.allSatisfy({ WorldNPC.residents[$0] != nil }) else { throw WorldIssue.details }
            bytes.worldWrite(Int32(save.shimmered.count))
            for value in save.shimmered {
                guard let id = Int32(exactly: value) else { throw WorldIssue.details }
                bytes.worldWrite(id)
            }
            var nextRooms = rooms
            for old in npcs where !save.npcs.contains(where: { $0.id == old.id }) {
                guard save.canRemoveResident(old) else { throw WorldIssue.details }
                nextRooms.removeAll { $0.type == old.type }
            }
            for npc in save.npcs {
                let old: WorldNPC
                if npcs.indices.contains(npc.id) {
                    old = npcs[npc.id]
                } else {
                    guard WorldNPC.residents[npc.type] != nil, npc.id == -npc.type,
                          save.npcs.filter({ $0.type == npc.type }).count == 1 else { throw WorldIssue.details }
                    old = WorldNPC(resident: npc.type, version: save.version, x: 0, y: 0)
                }
                try npc.write(to: &bytes, old: old, width: save.width, height: save.height)
                if npc.homeX != old.homeX || npc.homeY != old.homeY || npc.homeless != old.homeless {
                    nextRooms.removeAll { $0.type == npc.type }
                    if !npc.homeless { nextRooms.append(WorldRoom(type: npc.type, x: npc.homeX, y: npc.homeY)) }
                }
            }
            bytes.append(source[npcRange.upperBound..<ends[5]])
            sections[4] = bytes
            if rooms != nextRooms {
                var roomData = Data()
                roomData.worldWrite(Int32(nextRooms.count))
                for room in nextRooms {
                    roomData.worldWrite(Int32(room.type))
                    roomData.worldWrite(Int32(room.x))
                    roomData.worldWrite(Int32(room.y))
                }
                sections[7] = roomData
            }
        }
        if entities != save.entities {
            var bytes = Data()
            bytes.worldWrite(Int32(entities.count))
            for (old, entity) in zip(entities, save.entities) {
                try entity.write(to: &bytes, old: old, version: save.version, maxID: maxID)
            }
            sections[5] = bytes
        }
        if bestiary != save.bestiary {
            guard save.bestiary.count <= 8192, Set(save.bestiary.map(\.id)).count == save.bestiary.count else { throw WorldIssue.details }
            var bytes = Data()
            for kind in 0..<3 {
                let rows = save.bestiary.filter { kind == 0 ? $0.kills != nil : (kind == 1 ? $0.seen : $0.chatted) }
                bytes.worldWrite(Int32(rows.count))
                for row in rows {
                    guard !row.id.isEmpty, row.id.utf8.count <= 256, !row.id.contains("\0") else { throw WorldIssue.details }
                    bytes.worldWrite(row.id)
                    if kind == 0, let kills = row.kills {
                        guard (0...Int(Int32.max)).contains(kills) else { throw WorldIssue.details }
                        bytes.worldWrite(Int32(kills))
                    }
                }
            }
            sections[8] = bytes
        }
        return sections
    }
}
