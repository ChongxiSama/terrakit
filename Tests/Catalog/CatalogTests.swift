import Foundation
import ImageIO

@main
struct CatalogTests {
    static func main() throws {
        precondition(GameCatalog.itemIDs.count > 6100)
        precondition(GameCatalog.itemName(4956) == "天顶剑")
        precondition(GameCatalog.englishName(4956) == "Zenith")
        precondition(GameCatalog.maxStack(4956, version: 279) == 1)
        precondition(GameCatalog.maxStack(4956, version: 315) == 9999)
        precondition(GameCatalog.researchKey(4956, version: 279) == "Zenith")
        precondition(GameCatalog.researchCount(2, version: 329) == 100)
        precondition(GameCatalog.researchCount(5456, version: 279) == 0)
        precondition(GameCatalog.researchKey(5456, version: 279).isEmpty)
        precondition(GameCatalog.prefixIDs(version: 315).last == 84)
        precondition(GameCatalog.prefixIDs(version: 316).last == 97)
        precondition(GameCatalog.buffIDs(version: 279).last == 354)
        precondition(GameCatalog.buffIDs(version: 329).last == 400)
        precondition(GameCatalog.itemName(Int.max).contains(String(Int.max)))
        precondition(GameCatalog.maxStack(-1) == 1)
        precondition(GameCatalog.itemIDs(version: 0).isEmpty)

        for (version, last) in [(269, 5452), (274, 5455), (279, 5455), (315, 6144), (319, 6146), (325, 6195), (329, 6195)] {
            let ids = GameCatalog.itemIDs(version: version)
            precondition(ids.last == last)
            var seen = Set<String>()
            for id in ids {
                let key = GameCatalog.researchKey(id, version: version)
                precondition(!key.isEmpty && seen.insert(key).inserted)
                precondition(!GameCatalog.itemName(id).isEmpty && !GameCatalog.englishName(id).isEmpty)
                precondition((1...9999).contains(GameCatalog.maxStack(id, version: version)))
                precondition((0...9999).contains(GameCatalog.researchCount(id, version: version)))
            }
        }

        try verifySearchAndResearch()

        for (resource, ids) in [("Terra-items", GameCatalog.itemIDs), ("Terra-buffs", GameCatalog.buffIDs)] {
            guard let url = Bundle.main.url(forResource: resource, withExtension: "png"),
                  let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
                throw CocoaError(.fileReadCorruptFile)
            }
            precondition(image.width == 1280)
            for id in ids {
                let rect = CGRect(x: id % 32 * 40, y: id / 32 * 40, width: 40, height: 40)
                precondition(rect.maxY <= CGFloat(image.height))
                precondition(image.cropping(to: rect) != nil)
            }
        }
        print("目录通过验证，\(GameCatalog.itemIDs.count) 个物品、\(GameCatalog.buffIDs.count) 个状态和 \(GameCatalog.prefixIDs.count - 1) 个词缀")
    }

    private static func verifySearchAndResearch() throws {
        precondition(GameCatalog.searchItems(query: "", version: 0).isEmpty)
        let v279All = GameCatalog.searchItems(query: "", version: 279)
        let v329All = GameCatalog.searchItems(query: " \n ", version: 329)
        precondition(v279All == GameCatalog.itemIDs(version: 279).filter { $0 > 0 })
        precondition(v329All == GameCatalog.itemIDs(version: 329).filter { $0 > 0 })
        precondition(!v279All.contains(6145) && v329All.contains(6195))

        precondition(GameCatalog.searchItems(query: "天顶剑", version: 279) == [4956])
        precondition(GameCatalog.searchItems(query: "zenith", version: 279) == [4956])
        precondition(GameCatalog.searchItems(query: "ZENITH", version: 329) == [4956])
        precondition(GameCatalog.searchItems(query: " 4956 ", version: 279) == [4956])
        precondition(GameCatalog.searchItems(query: "0", version: 329).isEmpty)
        precondition(GameCatalog.searchItems(query: "-1", version: 329).isEmpty)
        precondition(GameCatalog.searchItems(query: "6145", version: 315).isEmpty)
        precondition(GameCatalog.searchItems(query: "6145", version: 319) == [6145])
        precondition(GameCatalog.searchItems(query: "彩虹巨石", version: 315).contains(6145) == false)
        precondition(GameCatalog.searchItems(query: "Rainbow Boulder", version: 319).contains(6145))
        precondition(GameCatalog.searchItems(query: "__no_such_item__", version: 329).isEmpty)

        precondition(GameCatalog.itemMatches(id: 0, query: "") == false)
        precondition(GameCatalog.itemMatches(id: 4956, query: ""))
        precondition(GameCatalog.itemMatches(id: 4956, query: "  \t "))
        precondition(GameCatalog.itemMatches(id: 4956, query: "天顶"))
        precondition(GameCatalog.itemMatches(id: 4956, query: "zenith"))
        precondition(GameCatalog.itemMatches(id: 4956, query: "4956"))
        precondition(GameCatalog.itemMatches(id: 4956, query: "4957") == false)
        precondition(GameCatalog.itemMatches(id: 4956, query: "不存在的物品") == false)

        let p315 = GameCatalog.searchPrefixes(query: "", version: 315)
        let p316 = GameCatalog.searchPrefixes(query: "", version: 316)
        precondition(p315 == GameCatalog.prefixIDs(version: 315))
        precondition(p316 == GameCatalog.prefixIDs(version: 316))
        precondition(p315.first == 0 && p315.last == 84 && p316.last == 97)
        precondition(GameCatalog.searchPrefixes(query: "无词缀", version: 315) == [0])
        precondition(GameCatalog.searchPrefixes(query: "0", version: 315) == [0])
        precondition(GameCatalog.searchPrefixes(query: "传说", version: 315).isEmpty)
        precondition(GameCatalog.searchPrefixes(query: "传说", version: 316) == [85])
        precondition(GameCatalog.searchPrefixes(query: "85", version: 315).isEmpty)
        precondition(GameCatalog.searchPrefixes(query: "85", version: 316) == [85])
        precondition(GameCatalog.searchPrefixes(query: "__no_such_prefix__", version: 329).isEmpty)

        let b279 = GameCatalog.searchBuffs(query: "", version: 279)
        let b315 = GameCatalog.searchBuffs(query: "", version: 315)
        let b329 = GameCatalog.searchBuffs(query: "", version: 329)
        precondition(b279 == GameCatalog.buffIDs(version: 279))
        precondition(b315 == GameCatalog.buffIDs(version: 315))
        precondition(b329 == GameCatalog.buffIDs(version: 329))
        precondition(b279.last == 354 && b315.last == 388 && b329.last == 400)
        precondition(GameCatalog.searchBuffs(query: "黑曜石皮", version: 279) == [1])
        precondition(GameCatalog.searchBuffs(query: "蘑菇小伙伴", version: 279).isEmpty)
        precondition(GameCatalog.searchBuffs(query: "蘑菇小伙伴", version: 315) == [355])
        precondition(GameCatalog.searchBuffs(query: "389", version: 319).isEmpty)
        precondition(GameCatalog.searchBuffs(query: "389", version: 325) == [389])
        precondition(GameCatalog.searchBuffs(query: "__no_such_buff__", version: 329).isEmpty)

        precondition(GameCatalog.researchEntries(version: 0).isEmpty)
        let r279 = GameCatalog.researchEntries(version: 279)
        let r329 = GameCatalog.researchEntries(version: 329)
        precondition(!r279.isEmpty && r329.count > r279.count)
        precondition(r279.allSatisfy { $0.id <= 5455 && $0.amount > 0 && !$0.key.isEmpty && $0.name == GameCatalog.itemName($0.id) })
        precondition(r279.first(where: { $0.id == 2 })?.amount == GameCatalog.researchCount(2, version: 279))
        precondition(r279.contains(where: { $0.id == 58 }) == false)
        precondition(r279.contains(where: { $0.id == 6145 }) == false)
        precondition(r329.contains(where: { $0.id == 6145 }))
    }
}
