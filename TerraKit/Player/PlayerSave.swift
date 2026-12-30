import Foundation

struct PlayerBuff: Sendable, Equatable {
    var id: Int
    var ticks: Int
}

struct PlayerSave: Sendable {
    let version: Int
    var name: String
    var difficulty: Int
    var hair: Int
    var hairDye: Int
    var skin: Int
    var life: Int
    var maxLife: Int
    var mana: Int
    var maxMana: Int
    var upgrades: [Bool]
    var tax: Int
    var pveDeaths: Int
    var pvpDeaths: Int
    var colors: [Data]
    var inventory: [GameItem]
    var outfits: [[GameItem]]
    var accessories: [GameItem]
    var banks: [[GameItem]]
    var buffs: [PlayerBuff]
    var fishing: Int
    var research: [String: Int]
    let active: Int
    private let header: Data
    var playTicks: Int64
    var golf: Int
    private var hidden: Data
    private let reserved: Data
    private let vault: Data
    private let spawns: Data
    private let status: Data
    private var originalSlots: [[GameItem]] = []
    private let originalKeys: [String]
    private let researchTag: Data
    private let temporaryItems: Data
    private let superCart: Data
    private var powers: [(id: Int, bytes: Data)]
    private var visibility: [Data]
    private let tail: Data
    private let pkcsPadding: Bool

    init(data: Data) throws {
        let raw = try PlayerCodec.transform(data, encrypt: false)
        var reader = PlayerReader(bytes: raw)
        let v = try reader.int()
        let signature = try reader.take(8)
        if signature == Data("xindong\u{3}".utf8) { throw PlayerFailure.region }
        guard signature == Data("relogic\u{3}".utf8) else { throw PlayerFailure.invalid }
        guard (269...279).contains(v) || (315...319).contains(v) || [325, 326, 329].contains(v) else {
            throw PlayerFailure.unsupported(v)
        }
        version = v
        _ = try reader.take(12)
        header = raw.prefix(24)
        name = try reader.string()
        difficulty = try reader.byte()
        playTicks = try reader.take(8).withUnsafeBytes { Int64(littleEndian: $0.loadUnaligned(as: Int64.self)) }
        hair = try reader.int()
        hairDye = try reader.byte()
        hidden = try reader.take(v >= 283 ? 4 : 3)
        skin = try reader.byte()
        life = try reader.int()
        maxLife = try reader.int()
        mana = try reader.int()
        maxMana = try reader.int()
        let first = try (0..<4).map { _ in try reader.bool() }
        reserved = try reader.take(v >= 324 ? 1 : 0)
        upgrades = try first + (0..<7).map { _ in try reader.bool() }
        tax = try reader.int()
        pveDeaths = try reader.int()
        pvpDeaths = try reader.int()
        colors = try (0..<7).map { _ in try reader.take(3) }

        let current = try reader.items(30, stacks: false, favorites: v >= 322)
        inventory = try reader.items(58, stacks: true, favorites: true)
        accessories = try reader.items(10, stacks: false, favorites: false)
        banks = try (0..<4).map { try reader.items(40, stacks: true, favorites: $0 == 3) }
        vault = try reader.take(1)
        buffs = try (0..<44).map { _ in
            let id = try reader.int()
            let ticks = try reader.int()
            guard (0...65535).contains(id), ticks >= 0 else { throw PlayerFailure.invalid }
            return PlayerBuff(id: id, ticks: ticks)
        }

        let spawnStart = reader.offset
        for _ in 0..<200 {
            if try reader.int() == -1 { break }
            _ = try reader.take(8)
            _ = try reader.string()
        }
        _ = try reader.take(14)
        spawns = raw.subdata(in: spawnStart..<reader.offset)
        fishing = try reader.int()
        let statusStart = reader.offset
        _ = try reader.take(68)
        if try reader.bool() { _ = try reader.take(4) }
        _ = try reader.take(8)
        status = raw.subdata(in: statusStart..<reader.offset)
        golf = try reader.int()
        researchTag = try reader.take(v >= 282 ? 1 : 0)
        var keys = [String]()
        research = [:]
        for _ in 0..<(try reader.count()) {
            let key = try reader.string()
            let amount = try reader.int()
            guard !key.isEmpty, amount >= 0, research[key] == nil else { throw PlayerFailure.invalid }
            keys.append(key)
            research[key] = amount
        }
        originalKeys = keys
        let powerStart = reader.offset
        let mask = try reader.byte()
        guard mask < 16 else { throw PlayerFailure.invalid }
        _ = try reader.take(mask.nonzeroBitCount * 9)
        temporaryItems = raw.subdata(in: powerStart..<reader.offset)
        powers = []
        var seen = Set<Int>()
        while try reader.bool() {
            let id = try reader.byte() + reader.byte() * 256
            guard seen.insert(id).inserted else { throw PlayerFailure.invalid }
            let start = reader.offset
            switch id {
            case 0, 5, 9, 10, 11, 13: _ = try reader.bool()
            case 8, 12, 14: _ = try reader.take(4)
            default: throw PlayerFailure.invalid
            }
            powers.append((id, raw.subdata(in: start..<reader.offset)))
        }
        superCart = try reader.take(1)
        active = try reader.int()
        guard (0...2).contains(active) else { throw PlayerFailure.invalid }
        outfits = [current]
        var flags = [Data]()
        for _ in 0..<3 {
            outfits.append(try reader.items(30, stacks: true, favorites: v >= 322))
            flags.append(try reader.take(10))
        }
        visibility = flags
        originalSlots = [inventory, accessories] + banks + outfits
        let tailStart = reader.offset
        if v >= 315 {
            _ = try reader.take(5)
            let refunds = try reader.count()
            _ = try reader.take(refunds * 9)
            for _ in 0..<(try reader.count()) { _ = try reader.string() }
        }
        tail = raw.subdata(in: tailStart..<reader.offset)
        let pad = raw.suffix(from: reader.offset)
        pkcsPadding = !pad.isEmpty && pad.count <= 16 && pad.allSatisfy { $0 == pad.count }
        guard pkcsPadding || (pad.count < 16 && pad.allSatisfy { $0 == 0 }) else { throw PlayerFailure.invalid }
    }

    func encoded() throws -> Data {
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, name.utf16.count <= 20,
              !name.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains) else {
            throw PlayerFailure.range("人物名称（1 至 20 字符）")
        }
        guard (0...3).contains(difficulty), life >= 0, maxLife > 0, mana >= 0, maxMana >= 0,
              tax >= 0, pveDeaths >= 0, pvpDeaths >= 0, fishing >= 0, hair >= 0 else {
            throw PlayerFailure.range("人物属性")
        }
        guard upgrades.count == 11, colors.count == 7, colors.allSatisfy({ $0.count == 3 }),
              outfits.count == 4, banks.count == 4, buffs.count == 44 else { throw PlayerFailure.invalid }
        let slots = [inventory, accessories] + banks + outfits
        for (group, items) in slots.enumerated() {
            let stackable = group == 0 || (2..<6).contains(group)
            for (index, item) in items.enumerated() {
                if originalSlots.indices.contains(group), originalSlots[group].indices.contains(index),
                   originalSlots[group][index] == item { continue }
                guard item.validQuantity(version: version, stackable: stackable) else {
                    throw PlayerFailure.range("物品 #\(item.id) 的数量")
                }
            }
        }
        var writer = PlayerWriter(data: header)
        try writer.string(name)
        try writer.byte(difficulty)
        guard playTicks >= 0, golf >= 0 else { throw PlayerFailure.range("游戏时长或高尔夫积分") }
        withUnsafeBytes(of: playTicks.littleEndian) { writer.data.append(contentsOf: $0) }
        try writer.int(hair)
        try writer.byte(hairDye)
        writer.data.append(hidden)
        try writer.byte(skin)
        for value in [life, maxLife, mana, maxMana] { try writer.int(value) }
        for (index, enabled) in upgrades.enumerated() {
            if index == 4 { writer.data.append(reserved) }
            writer.data.append(enabled ? 1 : 0)
        }
        for value in [tax, pveDeaths, pvpDeaths] { try writer.int(value) }
        for rgb in colors { writer.data.append(rgb) }
        try writer.items(outfits[0], count: 30, stacks: false, favorites: version >= 322)
        try writer.items(inventory, count: 58, stacks: true, favorites: true)
        try writer.items(accessories, count: 10, stacks: false, favorites: false)
        for (index, bank) in banks.enumerated() {
            try writer.items(bank, count: 40, stacks: true, favorites: index == 3)
        }
        writer.data.append(vault)
        for buff in buffs {
            guard (0...65535).contains(buff.id), buff.ticks >= 0 else { throw PlayerFailure.range("状态效果") }
            try writer.int(buff.id)
            try writer.int(buff.ticks)
        }
        writer.data.append(spawns)
        try writer.int(fishing)
        writer.data.append(status)
        try writer.int(golf)
        writer.data.append(researchTag)
        let keys = originalKeys.filter { research[$0] != nil } + Set(research.keys).subtracting(originalKeys).sorted()
        guard keys.count <= 32768 else { throw PlayerFailure.range("研究数量") }
        try writer.int(keys.count)
        for key in keys {
            guard !key.isEmpty, let count = research[key], count >= 0 else { throw PlayerFailure.range("研究进度") }
            try writer.string(key)
            try writer.int(count)
        }
        writer.data.append(temporaryItems)
        for power in powers {
            writer.data.append(contentsOf: [1, UInt8(power.id), 0])
            writer.data.append(power.bytes)
        }
        writer.data.append(0)
        writer.data.append(superCart)
        try writer.int(active)
        for index in 0..<3 {
            try writer.items(outfits[index + 1], count: 30, stacks: true, favorites: version >= 322)
            writer.data.append(visibility[index])
        }
        writer.data.append(tail)
        let count = 16 - writer.data.count % 16
        writer.data.append(Data(repeating: pkcsPadding ? UInt8(count) : 0, count: pkcsPadding ? count : count % 16))
        return try PlayerCodec.transform(writer.data, encrypt: true)
    }
}

extension PlayerSave {
    var playedSeconds: Int {
        get { Int(playTicks / 10_000_000) }
        set {
            guard (0...Int(Int64.max / 10_000_000)).contains(newValue) else { return }
            playTicks = Int64(newValue) * 10_000_000
        }
    }

    var godMode: Bool {
        get { powers.first { $0.id == 5 }?.bytes.first == 1 }
        set { setPower(5, Data([newValue ? 1 : 0])) }
    }

    var farPlacement: Bool {
        get { powers.first { $0.id == 11 }?.bytes.first != 0 }
        set { setPower(11, Data([newValue ? 1 : 0])) }
    }

    var spawnSlider: Float {
        get {
            guard let bytes = powers.first(where: { $0.id == 14 })?.bytes else { return 0.5 }
            let value = Float(bitPattern: bytes.withUnsafeBytes { UInt32(littleEndian: $0.loadUnaligned(as: UInt32.self)) })
            return (0...1).contains(value) ? value : 0.5
        }
        set {
            guard (0...1).contains(newValue) else { return }
            setPower(14, withUnsafeBytes(of: newValue.bitPattern.littleEndian) { Data($0) })
        }
    }

    func visibleItem(slot: Int, page: Int) -> GameItem? {
        guard (0..<3).contains(page), (0..<10).contains(slot) else { return nil }
        let gear = outfits[page == active ? 0 : page + 1]
        if gear[slot + 10].id > 0 { return gear[slot + 10] }
        guard gear[slot].id > 0, slot < 3 || !isHidden(slot, page: page) else { return nil }
        return gear[slot]
    }

    var spawnRate: Float { Self.multiplier(spawnSlider) }

    static func multiplier(_ value: Float) -> Float {
        if value == 0 { return 0 }
        return value < 0.5 ? 0.1 + 1.8 * value : 1 + 18 * (value - 0.5)
    }

    private mutating func setPower(_ id: Int, _ data: Data) {
        if let index = powers.firstIndex(where: { $0.id == id }) {
            powers[index].bytes = data
        } else {
            powers.append((id, data))
        }
    }

    func petHidden(_ index: Int) -> Bool {
        guard (0...1).contains(index) else { return false }
        return hidden[hidden.count - 1] & (1 << index) != 0
    }

    mutating func setPetHidden(_ value: Bool, index: Int) {
        guard (0...1).contains(index) else { return }
        let mask: UInt8 = 1 << index
        let i = hidden.count - 1
        hidden[i] = value ? hidden[i] | mask : hidden[i] & ~mask
    }

    func isHidden(_ slot: Int, page: Int) -> Bool {
        guard (0..<10).contains(slot), visibility.indices.contains(page) else { return false }
        if page != active { return visibility[page][slot] != 0 }
        let offset = hidden.count - 3 + slot / 8
        return hidden[offset] & (1 << (slot % 8)) != 0
    }

    mutating func setHidden(_ value: Bool, slot: Int, page: Int) {
        guard (0..<10).contains(slot), visibility.indices.contains(page) else { return }
        if page != active {
            visibility[page][slot] = value ? 1 : 0
        } else {
            let offset = hidden.count - 3 + slot / 8
            let mask: UInt8 = 1 << (slot % 8)
            hidden[offset] = value ? hidden[offset] | mask : hidden[offset] & ~mask
        }
    }
}

extension PlayerSave {
    init(newName: String, difficulty: Int, version: Int) throws {
        guard [279,329].contains(version) else { throw PlayerFailure.unsupported(version) }
        var metadata = PlayerWriter(data: Data())
        try metadata.int(version)
        metadata.data.append(Data("relogic\u{3}".utf8))
        try metadata.int(1)
        metadata.data.append(Data(count: 8))
        header = metadata.data
        self.version = version
        name = newName
        self.difficulty = difficulty
        playTicks = 0
        hair = 0
        hairDye = 0
        skin = 0
        life = 100
        maxLife = 100
        mana = 20
        maxMana = 20
        upgrades = Array(repeating: false, count: 11)
        tax = 0
        pveDeaths = 0
        pvpDeaths = 0
        colors = [Data([150,75,45]), Data([255,180,130]), Data([49,75,113]), Data([42,116,142]),
                  Data([232,213,168]), Data([65,68,110]), Data([85,56,44])]
        inventory = Array(repeating: GameItem(), count: 58)
        for (i,id) in [3507,3509,3506].enumerated() { inventory[i] = GameItem(id: id, stack: 1) }
        outfits = Array(repeating: Array(repeating: GameItem(), count: 30), count: 4)
        accessories = Array(repeating: GameItem(), count: 10)
        banks = Array(repeating: Array(repeating: GameItem(), count: 40), count: 4)
        buffs = Array(repeating: PlayerBuff(id: 0, ticks: 0), count: 44)
        fishing = 0
        research = [:]
        active = 0
        golf = 0
        hidden = Data(count: version >= 283 ? 4 : 3)
        reserved = Data(count: version >= 324 ? 1 : 0)
        vault = Data([0])
        spawns = Data(repeating: 255, count: 4) + Data(count: 14)
        status = Data(count: 68+1+8)
        originalKeys = []
        researchTag = Data(count: version >= 282 ? 1 : 0)
        temporaryItems = Data([0])
        powers = [(5,Data([0])),(11,Data([1])),(14,Data([0,0,0,63]))]
        superCart = Data([0])
        visibility = Array(repeating: Data(count: 10), count: 3)
        tail = Data(count: version >= 315 ? 13 : 0)
        pkcsPadding = true
        _ = try encoded()
    }

    mutating func copyFromPlayer(_ items: [GameItem]) throws {
        let slots = (Array(10..<50) + Array(0..<10)).filter { inventory[$0].id == 0 }
        guard !items.isEmpty, items.count <= slots.count else { throw PlayerFailure.transfer("背包空位不足，请减少选择或先整理背包。") }
        for item in items {
            guard item.id > 0, ItemRules.accepts(item, version: version, stackable: true, allowsFavorite: true) else {
                throw PlayerFailure.transfer("目标版本不支持「\(GameCatalog.itemName(item.id))」的编号、数量或词缀。")
            }
        }
        for (slot,item) in zip(slots,items) { inventory[slot] = item }
    }
}
