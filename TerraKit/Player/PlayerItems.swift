import Foundation

enum PlayerSlotTarget: Equatable, Hashable {
    case inventory(Int)
    case bank(Int, Int)
    case outfit(Int, Int)
    case accessory(Int)

    static func slotName(_ index: Int) -> String {
        switch index {
        case 0: "头盔"
        case 1: "胸甲"
        case 2: "护腿"
        default: "饰品 \(index - 2)"
        }
    }

    var title: String {
        switch self {
        case .inventory(let index):
            if index < 10 { return "快捷栏 #\(index + 1)" }
            if index < 50 { return "背包 #\(index - 9)" }
            if index < 54 { return "钱币 #\(index - 49)" }
            return "弹药 #\(index - 53)"
        case .bank(let bank, let index):
            let names = ["猪猪储蓄罐", "保险箱", "护卫熔炉", "虚空保险库"]
            return "\(names[bank]) #\(index + 1)"
        case .outfit(_, let index):
            if index < 10 { return "装备 · \(Self.slotName(index))" }
            if index < 20 { return "时装 · \(Self.slotName(index - 10))" }
            return "染料 · \(Self.slotName(index - 20))"
        case .accessory(let index):
            let names = ["宠物", "光源宠物", "矿车", "坐骑", "钩爪"]
            let kind = index.isMultiple(of: 2) ? "装备" : "染料"
            return "\(names[index / 2]) · \(kind)"
        }
    }

    var stackable: Bool {
        switch self {
        case .inventory, .bank: true
        case .outfit, .accessory: false
        }
    }

    func allowsFavorite(version: Int) -> Bool {
        switch self {
        case .inventory: true
        case .bank(let bank, _): bank == 3
        case .outfit: version >= 322
        case .accessory: false
        }
    }
}

enum StorageAction: String, CaseIterable {
    case merge = "合并同类"
    case sort = "按物品编号排序"
    case fill = "全部补满"
    case clear = "清空"
}

struct PlayerItemHit: Identifiable {
    let id: PlayerSlotTarget
    let location: String
    let item: GameItem
}

extension PlayerSave {
    var heldItems: [PlayerItemHit] {
        var hits = [PlayerItemHit]()
        func append(_ items: [GameItem], label: String = "", target: (Int) -> PlayerSlotTarget) {
            for (index, item) in items.enumerated() where item.id > 0 && item.stack > 0 {
                let slot = target(index)
                hits.append(PlayerItemHit(id: slot, location: label + slot.title, item: item))
            }
        }
        append(inventory, target: PlayerSlotTarget.inventory)
        for (bank, items) in banks.enumerated() { append(items) { .bank(bank, $0) } }
        for page in 0..<3 {
            let index = page == active ? 0 : page + 1
            append(outfits[index], label: "套装 \(page + 1) · ") { .outfit(index, $0) }
        }
        append(accessories, target: PlayerSlotTarget.accessory)
        return hits
    }

    var searchItems: [(location: String, item: GameItem)] {
        heldItems.map { ($0.location, $0.item) }
    }

    private func storageItem(_ target: PlayerSlotTarget) -> GameItem? {
        switch target {
        case .inventory(let i) where (0..<50).contains(i) && inventory.indices.contains(i): inventory[i]
        case .bank(let b, let i) where banks.indices.contains(b) && banks[b].indices.contains(i): banks[b][i]
        default: nil
        }
    }

    private mutating func put(_ item: GameItem, at target: PlayerSlotTarget) {
        switch target {
        case .inventory(let i): inventory[i] = item
        case .bank(let b, let i): banks[b][i] = item
        default: break
        }
    }

    mutating func transfer(_ item: GameItem, from source: PlayerSlotTarget?, to target: PlayerSlotTarget) throws {
        guard let existing = storageItem(target), source != target, item.id > 0, item.stack > 0 else {
            throw PlayerFailure.transfer("请选择其他背包或仓库槽位。")
        }
        if let source {
            guard storageItem(source) == item else { throw PlayerFailure.transfer("原槽位已变化，请重新选择") }
            guard !existing.favorite || source.allowsFavorite(version: version),
                  !item.favorite || target.allowsFavorite(version: version) else {
                throw PlayerFailure.transfer("该仓库不支持收藏，请先取消收藏")
            }
            put(existing, at: source)
        } else if existing.id != 0 {
            throw PlayerFailure.transfer("请选择空槽位粘贴")
        }
        var value = item
        if !target.allowsFavorite(version: version) { value.favorite = false }
        put(value, at: target)
    }

    mutating func organize(_ action: StorageAction, page: Int) {
        guard page == 0 || (page > 0 && banks.indices.contains(page - 1)) else { return }
        var items = page == 0 ? inventory : banks[page - 1]
        let indices = items.indices.filter { !items[$0].favorite && (page != 0 || (10..<50).contains($0)) }
        switch action {
        case .merge:
            for (position, i) in indices.enumerated() where items[i].id > 0 && items[i].stack > 0 {
                let limit = GameCatalog.maxStack(items[i].id, version: version)
                for j in indices.dropFirst(position + 1) where items[j].id == items[i].id && items[j].prefix == items[i].prefix && items[j].stack > 0 {
                    guard items[i].stack < limit else { break }
                    let amount = min(items[j].stack, limit - items[i].stack)
                    items[i].stack += amount
                    items[j].stack -= amount
                    if items[j].stack == 0 { items[j] = GameItem() }
                }
            }
        case .sort:
            let sorted = indices.map { items[$0] }.sorted {
                ($0.id == 0 ? Int.max : $0.id, $0.prefix) < ($1.id == 0 ? Int.max : $1.id, $1.prefix)
            }
            for (i, value) in zip(indices, sorted) { items[i] = value }
        case .fill:
            for i in indices where items[i].id > 0 && items[i].stack > 0 {
                items[i].stack = max(items[i].stack, GameCatalog.maxStack(items[i].id, version: version))
            }
        case .clear:
            for i in indices { items[i] = GameItem() }
        }
        if page == 0 { inventory = items } else { banks[page - 1] = items }
    }
}
