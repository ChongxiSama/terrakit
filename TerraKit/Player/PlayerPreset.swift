import Foundation

struct PlayerPreset: Codable, Sendable {
    enum Kind: String, Codable {
        case inventory, outfit
    }

    private struct Entry: Codable {
        let id: Int
        let stack: Int
        let prefix: Int
        let favorite: Bool

        init(_ item: GameItem) {
            id = item.id
            stack = item.stack
            prefix = item.prefix
            favorite = item.favorite
        }

        var item: GameItem {
            GameItem(id: id, stack: stack, prefix: prefix, favorite: favorite)
        }
    }

    private let format: Int
    private let kind: Kind
    private let items: [Entry]
    private let hidden: [Bool]

    static let maxBytes = 65_536

    init(save: PlayerSave, page: Int?) throws {
        format = 1
        if let page {
            guard (0..<3).contains(page) else { throw PlayerFailure.invalid }
            kind = .outfit
            items = (save.outfits[page == save.active ? 0 : page + 1] + save.accessories).map(Entry.init)
            hidden = (0..<10).map { save.isHidden($0, page: page) } + [save.petHidden(0), save.petHidden(1)]
        } else {
            kind = .inventory
            items = save.inventory.map(Entry.init)
            hidden = []
        }
        try validate(version: save.version, page: page)
    }

    init(data: Data, version: Int, page: Int?) throws {
        guard (1...Self.maxBytes).contains(data.count),
              let value = try? JSONDecoder().decode(Self.self, from: data) else {
            throw PlayerFailure.transfer("方案文件过大或 JSON 格式不正确。")
        }
        self = value
        try validate(version: version, page: page)
    }

    private func validate(version: Int, page: Int?) throws {
        guard format == 1, kind == (page == nil ? .inventory : .outfit),
              items.count == (kind == .inventory ? 58 : 40), hidden.count == (kind == .inventory ? 0 : 12),
              page.map({ (0..<3).contains($0) }) ?? true else {
            throw PlayerFailure.transfer("方案类型、版本或槽位数不匹配。")
        }
        for (index, entry) in items.enumerated() {
            let favorite = kind == .inventory || (index < 30 && version >= 322)
            guard ItemRules.accepts(entry.item, version: version, stackable: kind == .inventory, allowsFavorite: favorite) else {
                throw PlayerFailure.transfer("第 \(index + 1) 格的物品、数量、词缀或收藏状态不适用于该存档。")
            }
        }
    }

    func applying(to save: PlayerSave, page: Int?) throws -> PlayerSave {
        try validate(version: save.version, page: page)
        var result = save
        if let page {
            result.outfits[page == save.active ? 0 : page + 1] = items.prefix(30).map(\.item)
            result.accessories = items.suffix(10).map(\.item)
            for slot in 0..<10 { result.setHidden(hidden[slot], slot: slot, page: page) }
            for i in 0...1 { result.setPetHidden(hidden[i + 10], index: i) }
        } else {
            result.inventory = items.map(\.item)
        }
        return result
    }
}
