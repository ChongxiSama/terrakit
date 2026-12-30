import Foundation

nonisolated enum GameCatalog {
    struct ResearchEntry: Identifiable, Sendable {
        let id: Int
        let key: String
        let amount: Int
        let name: String
    }

    private struct Item: Decodable, Sendable {
        let key: String
        let name: String
        let english: String
        let count: Int
        let stack: Int
        let legacyCount: Int?
        let legacyStack: Int?
    }

    private struct Catalog: Decodable, Sendable {
        let items: [Int: Item]
        let prefixes: [Int: String]
        let buffs: [Int: String]
    }

    private struct IndexedItem: Sendable {
        let id: Int
        let item: Item
    }

    private struct IndexedLabel: Sendable {
        let id: Int
        let name: String
    }

    private static let data: Catalog = {
        guard let url = Bundle.main.url(forResource: "TerraCatalog", withExtension: "json"),
              let content = try? Data(contentsOf: url),
              let catalog = try? JSONDecoder().decode(Catalog.self, from: content) else {
            return Catalog(items: [:], prefixes: [:], buffs: [:])
        }
        return catalog
    }()

    static let itemIDs: [Int] = data.items.keys.sorted()
    static let prefixIDs: [Int] = data.prefixes.keys.sorted()
    static let buffIDs: [Int] = data.buffs.keys.sorted()

    private static let indexedItems: [IndexedItem] = itemIDs.compactMap { id in
        guard id > 0, let item = data.items[id] else { return nil }
        return IndexedItem(id: id, item: item)
    }

    private static let positiveItemIDs: [Int] = indexedItems.map(\.id)

    private static let indexedPrefixes: [IndexedLabel] = [IndexedLabel(id: 0, name: "无词缀")] + prefixIDs.compactMap { id in
        guard id > 0, let name = data.prefixes[id] else { return nil }
        return IndexedLabel(id: id, name: name)
    }

    private static let indexedBuffs: [IndexedLabel] = buffIDs.compactMap { id in
        guard let name = data.buffs[id] else { return nil }
        return IndexedLabel(id: id, name: name)
    }

    private static func lastItem(_ version: Int) -> Int {
        switch version {
        case ..<269: 0
        case ..<274: 5452
        case ..<315: 5455
        case ..<319: 6144
        case ..<325: 6146
        default: 6195
        }
    }

    static func itemIDs(version: Int) -> [Int] {
        let last = lastItem(version)
        return last == 6195 ? itemIDs : itemIDs.filter { $0 <= last }
    }

    static func prefixIDs(version: Int) -> [Int] {
        version < 316 ? prefixIDs.filter { $0 <= 84 } : prefixIDs
    }

    static func buffIDs(version: Int) -> [Int] {
        let last = version < 315 ? 354 : version < 325 ? 388 : 400
        return buffIDs.filter { $0 <= last }
    }

    static func itemName(_ id: Int) -> String {
        id == 0 ? "空" : data.items[id]?.name ?? "物品 #\(id)"
    }

    static func englishName(_ id: Int) -> String {
        id == 0 ? "Empty" : data.items[id]?.english ?? "Item #\(id)"
    }

    static func maxStack(_ id: Int) -> Int {
        data.items[id]?.stack ?? 1
    }

    static func maxStack(_ id: Int, version: Int) -> Int {
        guard id <= lastItem(version), let item = data.items[id] else { return 1 }
        return version < 315 ? item.legacyStack ?? item.stack : item.stack
    }

    static func prefixName(_ id: Int) -> String {
        data.prefixes[id] ?? "词缀 #\(id)"
    }

    static func buffName(_ id: Int) -> String {
        id == 0 ? "无" : data.buffs[id] ?? "效果 #\(id)"
    }

    static func researchKey(_ id: Int) -> String {
        data.items[id]?.key ?? ""
    }

    static func researchKey(_ id: Int, version: Int) -> String {
        id <= lastItem(version) ? researchKey(id) : ""
    }

    static func researchCount(_ id: Int) -> Int {
        data.items[id]?.count ?? 0
    }

    static func researchCount(_ id: Int, version: Int) -> Int {
        guard id <= lastItem(version), let item = data.items[id] else { return 0 }
        return version < 315 ? item.legacyCount ?? item.count : item.count
    }

    static func researchEntries(version: Int) -> [ResearchEntry] {
        let last = lastItem(version)
        guard last > 0 else { return [] }
        let isLegacy = version < 315
        var result: [ResearchEntry] = []
        result.reserveCapacity(indexedItems.count)
        for entry in indexedItems {
            if entry.id > last { break }
            let amount = isLegacy ? (entry.item.legacyCount ?? entry.item.count) : entry.item.count
            guard amount > 0, !entry.item.key.isEmpty else { continue }
            result.append(ResearchEntry(id: entry.id, key: entry.item.key, amount: amount, name: entry.item.name))
        }
        return result
    }

    static func searchItems(query: String, version: Int) -> [Int] {
        let last = lastItem(version)
        guard last > 0 else { return [] }
        let key = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if key.isEmpty {
            if let maxID = positiveItemIDs.last, maxID <= last {
                return positiveItemIDs
            }
            var ids: [Int] = []
            for entry in indexedItems {
                if entry.id > last { break }
                ids.append(entry.id)
            }
            return ids
        }
        if let number = Int(key) {
            guard number > 0, number <= last, data.items[number] != nil else { return [] }
            return [number]
        }
        var result: [Int] = []
        for (index, entry) in indexedItems.enumerated() {
            if entry.id > last { break }
            if index & 127 == 0, Task.isCancelled { return [] }
            if entry.item.name.localizedCaseInsensitiveContains(key) ||
               entry.item.english.localizedCaseInsensitiveContains(key) {
                result.append(entry.id)
            }
        }
        return result
    }

    static func searchPrefixes(query: String, version: Int) -> [Int] {
        let last = version < 316 ? 84 : Int.max
        let key = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if key.isEmpty {
            var ids: [Int] = []
            for entry in indexedPrefixes {
                if entry.id > last { break }
                ids.append(entry.id)
            }
            return ids
        }
        if let number = Int(key) {
            guard number == 0 || (number > 0 && number <= last && data.prefixes[number] != nil) else { return [] }
            return [number]
        }
        var result: [Int] = []
        for (index, entry) in indexedPrefixes.enumerated() {
            if entry.id > last { break }
            if index & 127 == 0, Task.isCancelled { return [] }
            if entry.name.localizedCaseInsensitiveContains(key) {
                result.append(entry.id)
            }
        }
        return result
    }

    static func searchBuffs(query: String, version: Int) -> [Int] {
        let last = version < 315 ? 354 : version < 325 ? 388 : 400
        let key = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if key.isEmpty {
            var ids: [Int] = []
            for entry in indexedBuffs {
                if entry.id > last { break }
                ids.append(entry.id)
            }
            return ids
        }
        if let number = Int(key) {
            guard number >= 0, number <= last, data.buffs[number] != nil else { return [] }
            return [number]
        }
        var result: [Int] = []
        for (index, entry) in indexedBuffs.enumerated() {
            if entry.id > last { break }
            if index & 127 == 0, Task.isCancelled { return [] }
            if entry.name.localizedCaseInsensitiveContains(key) {
                result.append(entry.id)
            }
        }
        return result
    }

    static func itemMatches(id: Int, query: String) -> Bool {
        guard id > 0 else { return false }
        let key = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return true }
        if let number = Int(key) {
            return id == number
        }
        if let item = data.items[id] {
            return item.name.localizedCaseInsensitiveContains(key) ||
                item.english.localizedCaseInsensitiveContains(key)
        }
        return itemName(id).localizedCaseInsensitiveContains(key) ||
            englishName(id).localizedCaseInsensitiveContains(key)
    }
}
