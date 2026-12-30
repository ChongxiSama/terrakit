import Foundation

nonisolated enum ItemRules {
    private struct PrefixTable: Decodable {
        let groups: [[Int]]
        let current: [Int: Int]
        let legacy: [Int: Int]
    }

    private static let table: PrefixTable? = {
        guard let url = Bundle.main.url(forResource: "TerraPrefixes", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(PrefixTable.self, from: data)
    }()

    static func prefixes(for id: Int, version: Int) -> [Int] {
        guard let table, !GameCatalog.researchKey(id, version: version).isEmpty,
              let index = (version < 315 ? table.legacy : table.current)[id],
              table.groups.indices.contains(index) else { return [0] }
        let ids = table.groups[index]
        return [0] + (version < 316 ? ids.filter { $0 <= 84 } : ids)
    }

    static func accepts(_ item: GameItem, version: Int, stackable: Bool, allowsFavorite: Bool) -> Bool {
        if item.id == 0 { return item == GameItem() }
        guard item.id > 0, !GameCatalog.researchKey(item.id, version: version).isEmpty,
              !item.favorite || allowsFavorite, item.stack > 0,
              item.stack <= (stackable ? GameCatalog.maxStack(item.id, version: version) : 1) else { return false }
        return prefixes(for: item.id, version: version).contains(item.prefix)
    }
}
