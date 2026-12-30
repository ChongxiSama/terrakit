import Foundation

struct LibraryHit: Identifiable, Sendable {
    let file: SaveFile
    let location: String
    let chest: Int?
    let count: Int
    let id: Int
}

struct LibraryItem: Identifiable, Sendable {
    let id: Int
    var total = 0
    var hits: [LibraryHit] = []
}

struct LibrarySearch: Sendable {
    private(set) var items: [Int: LibraryItem] = [:]
    private(set) var failures: [URL: String] = [:]

    mutating func add(_ item: GameItem, in file: SaveFile, location: String, chest: Int? = nil) {
        guard item.id > 0, item.stack > 0 else { return }
        let index = items[item.id]?.hits.count ?? 0
        let hit = LibraryHit(file: file, location: location, chest: chest, count: item.stack, id: index)
        items[item.id, default: LibraryItem(id: item.id)].hits.append(hit)
        items[item.id]?.total += item.stack
    }

    func matches(_ query: String) -> [LibraryItem] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if let id = Int(term) { return items[id].map { [$0] } ?? [] }
        return items.values.filter {
            term.isEmpty || GameCatalog.itemName($0.id).localizedCaseInsensitiveContains(term)
                || GameCatalog.englishName($0.id).localizedCaseInsensitiveContains(term)
        }.sorted { $0.id < $1.id }
    }

    nonisolated static func scan(_ files: [SaveFile]) throws -> Self {
        var result = Self()
        for file in files {
            try Task.checkCancellation()
            do {
                let bytes = try SaveStore(file).read()
                switch file.kind {
                case .player:
                    let player = try PlayerSave(data: bytes)
                    for entry in player.searchItems {
                        result.add(entry.item, in: file, location: entry.location)
                    }
                case .world:
                    for box in try WorldSave.searchChests(data: bytes) {
                        try Task.checkCancellation()
                        var counts: [Int: Int] = [:]
                        for item in box.items where item.id > 0 && item.stack > 0 {
                            counts[item.id, default: 0] += item.stack
                        }
                        let label = "\(box.label.prefix(64)) · \(box.coordinate)"
                        for (id, count) in counts {
                            result.add(GameItem(id: id, stack: count), in: file, location: label, chest: box.id)
                        }
                    }
                }
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                result.failures[file.url] = error.localizedDescription
            }
        }
        return result
    }
}
