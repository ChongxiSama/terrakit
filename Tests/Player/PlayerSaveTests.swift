import Foundation

#if !LIBRARY_TESTS
@main
#endif
enum PlayerSaveTests {
    static func fixture(_ version: Int, pkcs: Bool) throws -> Data {
        var bytes = Data()
        func number(_ value: Int) {
            var n = Int32(value).littleEndian
            withUnsafeBytes(of: &n) { bytes.append(contentsOf: $0) }
        }
        func zeros(_ n: Int) { bytes.append(Data(count: n)) }
        number(version)
        bytes.append(contentsOf: "relogic\u{3}".utf8)
        number(11)
        zeros(8)
        bytes.append(contentsOf: [3, 65, 66, 67, 3])
        zeros(8)
        number(99)
        bytes.append(1)
        if version >= 315 { bytes.append(2) }
        bytes.append(contentsOf: [0, 0, 0, 1])
        for i in [100, 100, 20, 20] { number(i) }
        zeros(4)
        if version >= 325 { bytes.append(1) }
        zeros(7 + 12 + 21)
        zeros((version >= 325 ? 6 : 5) * 30)
        number(8)
        number(12)
        bytes.append(contentsOf: [0, 1])
        zeros(57 * 10 + 5 * 10 + 120 * 9 + 40 * 10 + 1)
        number(17)
        number(3600)
        zeros(43 * 8)
        for n in [33, 15, 130] { number(n) }
        bytes.append(contentsOf: [1, 88])
        number(-1)
        zeros(14)
        number(8)
        zeros(68)
        bytes.append(1)
        number(111)
        zeros(12)
        if version >= 315 { bytes.append(0) }
        number(1)
        bytes.append(contentsOf: [4, 87, 111, 111, 100])
        number(100)
        bytes.append(1)
        zeros(9)
        bytes.append(contentsOf: [1, 5, 0, 1, 1, 14, 0, 0, 0, 0, 0, 0, 3])
        number(1)
        zeros((version >= 325 ? 310 : 280) * 3)
        if version >= 315 {
            bytes.append(2)
            zeros(4)
            number(1)
            zeros(9)
            number(1)
            bytes.append(contentsOf: [1, 88])
        }
        let padding = 16 - bytes.count % 16
        bytes.append(Data(repeating: pkcs ? UInt8(padding) : 0, count: pkcs ? padding : padding % 16))
        return try PlayerCodec.transform(bytes, encrypt: true)
    }

    static func verify(_ data: Data) throws {
        var save = try PlayerSave(data: data)
        let result = try save.encoded()
        precondition(data == result)
        precondition(save.name == "ABC" && save.inventory[0] == GameItem(id: 8, stack: 12, favorite: true))
        precondition(save.active == 1 && save.buffs[0].ticks == 3600 && save.fishing == 8 && save.research["Wood"] == 100)
        save.name = "史莱姆🌙"
        save.upgrades[4] = true
        save.banks[3][39] = GameItem(id: 1, stack: 1, prefix: 12, favorite: true)
        save.outfits[1][19] = GameItem(id: 42, stack: 1)
        save.research["DirtBlock"] = 100
        save.buffs[1] = PlayerBuff(id: 10, ticks: 1200)
        let edited = try PlayerSave(data: save.encoded())
        precondition(edited.name == save.name && edited.version == save.version && edited.upgrades == save.upgrades)
        precondition(edited.outfits == save.outfits && edited.banks == save.banks && edited.research == save.research)
        precondition(edited.buffs == save.buffs)
        save.inventory[2].stack = -1
        do { _ = try save.encoded(); preconditionFailure() } catch PlayerFailure.range {}
    }

    static func verifyStorage(_ data: Data) throws {
        var save = try PlayerSave(data: data)
        let limit = GameCatalog.maxStack(8, version: save.version)
        precondition(limit > 2)
        let source = GameItem(id: 8, stack: 2)
        let protected = save.inventory[0]
        save.inventory[10] = GameItem(id: 8, stack: limit - 1)
        save.inventory[11] = source
        save.inventory[12] = GameItem(id: 8, stack: 2, prefix: 4)
        save.inventory[13] = protected
        save.inventory[50] = source
        save.outfits[0][0] = GameItem(id: 8, stack: 1)
        save.outfits[save.active + 1][0] = GameItem(id: 16, stack: 1)
        precondition(save.searchItems.contains { $0.location == "套装 2 · 装备 · 头盔" && $0.item.id == 8 })
        precondition(!save.searchItems.contains { $0.item.id == 16 })
        save.organize(.merge, page: 0)
        precondition(save.inventory[10].stack == limit && save.inventory[11].stack == 1)
        precondition(save.inventory[12].stack == 2 && save.inventory[13] == protected)
        try save.transfer(source, from: nil, to: .bank(0, 0))
        try save.transfer(source, from: .bank(0, 0), to: .inventory(12))
        precondition(save.inventory[12] == source && save.banks[0][0].prefix == 4)
        try save.transfer(source, from: .inventory(12), to: .bank(1, 2))
        precondition(save.inventory[12] == GameItem() && save.banks[1][2] == source)
        do { try save.transfer(protected, from: .inventory(13), to: .bank(0, 0)); preconditionFailure() } catch {}
        do { try save.transfer(source, from: nil, to: .inventory(13)); preconditionFailure() } catch {}
        do { try save.transfer(source, from: .bank(0, 0), to: .inventory(12)); preconditionFailure() } catch {}
        precondition(save.banks[0][0].prefix == 4 && save.inventory[13] == protected && save.inventory[12].id == 0)
        save.organize(.sort, page: 2)
        save.organize(.fill, page: 2)
        precondition(save.banks[1][0].stack == limit && save.banks[1][2] == GameItem())
        save.organize(.clear, page: 0)
        precondition(save.inventory[0] == protected && save.inventory[13] == protected && save.inventory[50] == source)
        precondition(save.inventory[10] == GameItem())
        let restored = try PlayerSave(data: save.encoded())
        precondition(restored.inventory == save.inventory && restored.banks == save.banks)
    }

    static func verifyEditing(_ data: Data) throws {
        var save = try PlayerSave(data: data)
        let version = save.version
        precondition(ItemRules.prefixes(for: 8, version: version) == [0])
        precondition(ItemRules.prefixes(for: 4, version: version).contains(81))
        precondition(!ItemRules.prefixes(for: 4, version: version).contains(82))
        precondition(ItemRules.prefixes(for: 53, version: version) == [0] + Array(62...80))
        precondition(ItemRules.prefixes(for: 6196, version: version) == [0])
        save.playTicks = 3600 * 10_000_000 + 7
        save.golf = 2501
        save.godMode = false
        save.farPlacement = false
        save.spawnSlider = 0.75
        save.setPetHidden(true, index: 1)
        for page in 0..<3 {
            save.setHidden(true, slot: 3 + page, page: page)
            save.setHidden(true, slot: 9, page: page)
        }
        save.outfits[0][4] = GameItem(id: 53, stack: 1, prefix: 65)
        precondition(save.visibleItem(slot: 4, page: save.active) == nil)
        save.outfits[0][14] = GameItem(id: 53, stack: 1)
        precondition(save.visibleItem(slot: 4, page: save.active) == GameItem(id: 53, stack: 1))
        let encoded = try save.encoded()
        var edited = try PlayerSave(data: encoded)
        let repeated = try edited.encoded()
        precondition(repeated == encoded)
        precondition(edited.playTicks == save.playTicks && edited.playedSeconds == 3600 && edited.golf == 2501)
        precondition(!edited.godMode && !edited.farPlacement && edited.spawnRate == 5.5)
        precondition(edited.petHidden(1) && !edited.petHidden(0))
        for page in 0..<3 {
            precondition(edited.isHidden(3 + page, page: page) && edited.isHidden(9, page: page))
            precondition(!edited.isHidden(8, page: page))
        }
        edited.spawnSlider = .nan
        precondition(edited.spawnSlider == 0.75)
        edited.playedSeconds = Int.max
        precondition(edited.playTicks == save.playTicks)
        let gear = try JSONEncoder().encode(PlayerPreset(save: edited, page: edited.active))
        let outfit = try PlayerPreset(data: gear, version: version, page: 0)
        let target = try PlayerSave(data: data)
        let result = try outfit.applying(to: target, page: 0)
        precondition(result.outfits[1] == save.outfits[0] && result.outfits[0] == target.outfits[0])
        precondition(result.isHidden(4, page: 0) && result.petHidden(1))
        edited.inventory[14] = GameItem(id: 4, stack: 1, prefix: 81)
        let pack = try JSONEncoder().encode(PlayerPreset(save: edited, page: nil))
        let inventory = try PlayerPreset(data: pack, version: version, page: nil).applying(to: target, page: nil)
        precondition(inventory.inventory == edited.inventory && inventory.outfits == target.outfits)
        let invalid = Data(String(decoding: pack, as: UTF8.self).replacingOccurrences(of: "\"prefix\":81", with: "\"prefix\":82").utf8)
        for bad in [invalid, gear, Data(), Data(count: PlayerPreset.maxBytes + 1)] {
            do { _ = try PlayerPreset(data: bad, version: version, page: nil); preconditionFailure() } catch is PlayerFailure {}
        }
    }

    static func main() throws {
        for version in [269, 279, 315, 319, 325, 326, 329] {
            try verifyStorage(fixture(version, pkcs: true))
            try verifyEditing(fixture(version, pkcs: false))
            for pkcs in [true, false] { try verify(fixture(version, pkcs: pkcs)) }
        }
        let source = try fixture(326, pkcs: true)
        var other = try PlayerCodec.transform(source, encrypt: false)
        other.replaceSubrange(4..<11, with: "xindong".utf8)
        do { _ = try PlayerSave(data: PlayerCodec.transform(other, encrypt: true)); preconditionFailure() } catch PlayerFailure.region {}
        for invalid in [Data(), Data(count: 16), source.dropLast(16), source.dropLast(1), try fixture(330, pkcs: true)] {
            do { _ = try PlayerSave(data: invalid); preconditionFailure() } catch is PlayerFailure {}
        }
        for path in CommandLine.arguments.dropFirst() {
            let bytes = try Data(contentsOf: URL(fileURLWithPath: path))
            let save = try PlayerSave(data: bytes)
            let output = try save.encoded()
            precondition(output == bytes)
            var edited = save
            edited.name = "测试角色🌙"
            edited.inventory[0] = GameItem(id: 1, stack: 1)
            edited.research["IronBar"] = 30
            let restored = try PlayerSave(data: edited.encoded())
            precondition(restored.name == edited.name && restored.inventory == edited.inventory && restored.research == edited.research)
            print("Verified version \(save.version)")
        }
        print("PlayerSave tests passed")
    }
}
