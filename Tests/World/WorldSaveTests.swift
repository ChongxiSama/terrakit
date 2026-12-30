import Foundation
import CoreGraphics
import ImageIO

#if !LIBRARY_TESTS
@main
#endif
enum WorldSaveTests {
    static func fixture(_ version: Int) -> Data {
        var bytes = Data()
        func number(_ value: Int) {
            withUnsafeBytes(of: Int32(value).littleEndian) { bytes.append(contentsOf: $0) }
        }
        func zeros(_ count: Int) { bytes.append(Data(count: count)) }
        func section(_ index: Int) {
            let offset = 26 + index * 4
            withUnsafeBytes(of: Int32(bytes.count).littleEndian) {
                bytes.replaceSubrange(offset..<(offset + 4), with: $0)
            }
        }
        number(version)
        bytes.append(contentsOf: "relogic\u{2}".utf8)
        zeros(12)
        bytes.append(contentsOf: [11, 0])
        zeros(44)
        bytes.append(contentsOf: [2, 0, 2])
        section(0)
        bytes.append(contentsOf: [1, 65, 1, 66])
        zeros(24)
        number(1234)
        zeros(16)
        number(2)
        number(2)
        zeros(512)
        section(1)
        bytes.append(contentsOf: [66, 1, 0, 0, 0, 0, 1, 64, 1])
        section(2)
        bytes.append(contentsOf: [1, 0])
        if version < 294 { bytes.append(contentsOf: [40, 0]) }
        zeros(8)
        bytes.append(0)
        if version >= 294 { number(40) }
        zeros(80)
        section(3)
        bytes.append(contentsOf: [1, 0, 1, 65])
        zeros(8)
        section(4)
        number(0)
        bytes.append(1)
        number(22)
        bytes.append(contentsOf: [1, 66])
        zeros(17)
        bytes.append(1)
        number(2)
        if version >= 315 { bytes.append(0) }
        zeros(2)
        section(5)
        number(2)
        bytes.append(1)
        zeros(8 + 5)
        bytes.append(3)
        number(1)
        zeros(version >= 308 ? 8 : 6)
        section(6)
        number(0)
        section(7)
        number(0)
        section(8)
        number(1)
        bytes.append(6)
        bytes.append(contentsOf: "Zombie".utf8)
        number(2)
        number(0)
        number(0)
        section(9)
        bytes.append(0)
        section(10)
        bytes.append(1)
        bytes.append(contentsOf: [1, 65])
        number(1234)
        return bytes
    }

    static func check(_ bytes: Data) throws {
        var save = try WorldSave(data: bytes)
        let unchanged = try save.encoded()
        precondition(unchanged == bytes)
        precondition(save.map.width == save.width && save.map.height == save.height)
        let originalVersion = save.version
        let count = save.chests.count
        precondition(count > 0)
        save.name = "泰拉🌿世界"
        save.mode = 2
        save.time = 321
        save.daytime = false
        save.moonPhase = 6
        save.bloodMoon = true
        save.hardmode = true
        save.defeated[1] = true
        save.defeated[14] = true
        save.defeated[17] = true
        save.chests[0].name = "第一箱"
        save.chests[0].items[0] = GameItem(id: 1, stack: 1, prefix: 2)
        save.chests[count - 1].items[1] = GameItem(id: 8, stack: 999)
        save.chests[count - 1].items[3] = GameItem()
        let edited = try save.encoded()
        let reloaded = try WorldSave(data: edited)
        precondition(reloaded.name == save.name && reloaded.mode == 2 && reloaded.time == 321)
        precondition(!reloaded.daytime && reloaded.moonPhase == 6 && reloaded.bloodMoon)
        precondition(reloaded.hardmode && reloaded.version == originalVersion && reloaded.defeated == save.defeated)
        precondition(reloaded.chests == save.chests)
        let indexed = try WorldSave.searchChests(data: edited)
        precondition(indexed == save.chests)
        let savedAgain = try reloaded.encoded()
        precondition(savedAgain == edited)
        func offset(_ source: Data, _ index: Int) -> Int {
            source.withUnsafeBytes { Int($0.loadUnaligned(fromByteOffset: 26 + 4 * index, as: Int32.self)) }
        }
        for (start, end) in [(1, 2), (3, 10)] {
            let before = bytes[offset(bytes, start)..<offset(bytes, end)]
            let after = edited[offset(edited, start)..<offset(edited, end)]
            precondition(before.elementsEqual(after))
        }
        save.chests[0].items[0].stack = 65536
        precondition((try? save.encoded()) == nil)
        var damaged = bytes
        damaged[offset(bytes, 1)] = 192
        damaged[offset(bytes, 1) + 1] = 255
        damaged[offset(bytes, 1) + 2] = 255
        precondition((try? WorldSave(data: damaged)) == nil)
        precondition((try? WorldSave(data: bytes.dropLast())) == nil)
        print("OK v\(originalVersion) · \(save.width) × \(save.height) · \(count) chests")
    }

    static func checkDetails(_ bytes: Data) throws {
        var save = try WorldSave(data: bytes)
        let first = save
        save.name = "联合编辑🌿"
        save.spawnX = 1
        save.spawnY = 1
        save.weather.invade(3, x: 1)
        save.weather.wind = -0.6
        save.weather.slimeRain = 4700
        save.weather.raining = true
        save.weather.rainTime = 3000
        save.weather.rain = 0.8
        save.weather.sandstorm = true
        save.weather.sandTime = 4500
        save.weather.severity = 0.7
        save.weather.targetSeverity = 0.6
        save.unlocks = save.unlocks.map { !$0 }
        if save.kills.count > 2 { save.kills[2] = 567 }
        if save.banners.count > 2 { save.banners[2] = 15 }
        if !save.signs.isEmpty { save.signs[0].text = String(repeating: "记录🌍", count: 120) }
        if !save.npcs.isEmpty {
            save.npcs[0].name = "城镇居民"
            save.npcs[0].x = 1
            save.npcs[0].homeY = 1
            save.npcs[0].homeless = false
        }
        for i in save.entities.indices {
            if save.entities[i].pose != nil { save.entities[i].pose = 5 }
            if save.entities[i].logic != nil {
                save.entities[i].logic = 4
                save.entities[i].on.toggle()
            }
            for j in save.entities[i].items.indices {
                save.entities[i].items[j] = GameItem(id: 1 + j, stack: 1)
            }
        }
        for i in save.bestiary.indices { save.bestiary[i].unlock() }
        if let index = save.bestiary.firstIndex(where: { $0.id == "Zombie" }) {
            save.bestiary[index].kills = 88
        }
        let updated = try save.encoded()
        let copy = try WorldSave(data: updated)
        precondition(copy.spawnX == 1 && copy.spawnY == 1 && copy.weather == save.weather)
        precondition(copy.unlocks == save.unlocks && copy.kills == save.kills && copy.banners == save.banners)
        precondition(copy.npcs == save.npcs && copy.signs == save.signs)
        precondition(copy.entities.count == save.entities.count)
        for (a, b) in zip(copy.entities, save.entities) {
            precondition(a.items == b.items && a.pose == b.pose && a.logic == b.logic && a.on == b.on)
        }
        precondition(copy.bestiary.sorted { $0.id < $1.id } == save.bestiary.sorted { $0.id < $1.id })
        precondition(copy.chests == first.chests && copy.terrainBytes() == first.terrainBytes())
        let stable = try copy.encoded()
        precondition(stable == updated)
        save.spawnX = save.width
        precondition((try? save.encoded()) == nil)
        save = first
        save.weather.wind = .nan
        precondition((try? save.encoded()) == nil)
        if !first.signs.isEmpty {
            save = first
            save.signs[0].text = String(repeating: "x", count: 1001)
            precondition((try? save.encoded()) == nil)
        }
        if !first.entities.isEmpty {
            save = first
            save.entities.removeLast()
            precondition((try? save.encoded()) == nil)
        }
    }

    static func checkResidents(_ version: Int) throws {
        var save = try WorldSave(data: fixture(version))
        let original = save.npcs[0]
        precondition(!save.availableResidents.contains(original.type))
        save.addResident(original.type)
        save.addResident(-10)
        precondition(save.npcs.count == 1)
        save.addResident(17)
        save.addResident(18)
        precondition(save.npcs.count == 3)
        save.shimmered = [17, 18]
        save.npcs[1].homeless = false
        save.npcs[1].homeX = 1
        save.npcs[1].homeY = 1
        let new = try WorldSave(data: save.encoded())
        precondition(new.npcs.map(\.type) == [22, 17, 18] && new.npcs.first == original)
        precondition(new.shimmered == [17, 18] && new.npcs[1].homeY == 1)
        precondition(new.npcs[2].extra.count == (version >= 315 ? 2 : 1))
        var removed = new
        removed.npcs.remove(at: 1)
        removed.shimmered.removeAll { $0 == 18 }
        let after = try WorldSave(data: removed.encoded())
        precondition(after.shimmered == [17] && after.npcs.map(\.type) == [22, 18])
        precondition(after.npcs[0] == original && after.npcs[1].extra == new.npcs[2].extra)
        precondition(after.availableResidents.contains(17))
        removed.shimmered.append(-1)
        precondition((try? removed.encoded()) == nil)
    }

    static func checkAtlas() throws {
        var atlas = WorldAtlas()
        atlas.addDungeon(x: 0, y: 1, width: 8, height: 32)
        let bytes = Data([
            66, 8, 31,
            98, 54, 2, 31,
            66, 226, 31,
            66, 189, 31,
            73, 1, 128, 255, 31,
            2, 12, 0, 0, 0, 0, 2, 12, 0, 0, 18, 0, 64, 29,
            2, 236, 36, 0, 0, 0, 64, 30,
            64, 31
        ])
        var frames = [Bool](repeating: false, count: 567)
        frames[12] = true
        frames[236] = true
        _ = try WorldRaster.draw(data: bytes, range: bytes.indices, width: 8, height: 32,
                                 ground: 32, rock: 32, frames: frames, atlas: &atlas)
        precondition(atlas.points[.gold]?.count == 4)
        precondition(atlas.points[.gem]?.count == 4)
        precondition(atlas.points[.dungeon] == [CGPoint(x: 0, y: 1)])
        precondition(atlas.points[.temple] == [CGPoint(x: 2, y: 15)])
        precondition(atlas.points[.island] == [CGPoint(x: 3, y: 15)])
        precondition(atlas.points[.shimmer] == [CGPoint(x: 4, y: 15)])
        precondition(atlas.points[.heart] == [CGPoint(x: 5, y: 0)])
        precondition(atlas.points[.fruit] == [CGPoint(x: 6, y: 0)])
        let save = try WorldSave(data: fixture(329))
        let plain = try save.mapPNG(markers: false, layer: nil, target: nil, showChests: false)
        let marked = try save.mapPNG(markers: true, layer: .dungeon, target: .zero, showChests: true)
        precondition(plain != marked)
        for png in [plain, marked] {
            guard let source = CGImageSourceCreateWithData(png as CFData, nil),
                  let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { preconditionFailure() }
            precondition(image.width == save.width && image.height == save.height)
        }
    }

    static func main() throws {
        try checkAtlas()
        for version in [269, 279, 315, 319, 325, 326, 329] {
            try check(fixture(version))
            try checkDetails(fixture(version))
            try checkResidents(version)
        }
        precondition((try? WorldSave(data: fixture(330))) == nil)
        for path in CommandLine.arguments.dropFirst() {
            let data = try Data(contentsOf: URL(fileURLWithPath: path))
            try check(data)
            try checkDetails(data)
        }
    }
}
