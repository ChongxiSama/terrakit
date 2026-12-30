import Foundation

struct SaveChanges: Sendable {
    var lines: [String] = []
    var count = 0

    mutating func add(_ line: @autoclosure () -> String) {
        count += 1
        if lines.count < 300 { lines.append(line()) }
    }

    mutating func field<T: Equatable>(_ title: String, _ old: T, _ new: T) {
        guard old != new else { return }
        if let new = new as? Bool {
            add("\(title) · \(new ? "关闭 → 开启" : "开启 → 关闭")")
        } else {
            add("\(title) · \(old) → \(new)")
        }
    }

    mutating func items(_ title: String, _ old: [GameItem], _ new: [GameItem]) {
        guard old != new else { return }
        func label(_ item: GameItem) -> String {
            if item.id == 0 { return "空" }
            let prefix = item.prefix == 0 ? "" : GameCatalog.prefixName(item.prefix) + " "
            return "\(prefix)\(GameCatalog.itemName(item.id)) ×\(item.stack)\(item.favorite ? " ★" : "")"
        }
        field("\(title)槽位数", old.count, new.count)
        for i in 0..<min(old.count, new.count) where old[i] != new[i] {
            add("\(title) #\(i + 1) · \(label(old[i])) → \(label(new[i]))")
        }
    }
}

extension PlayerSave {
    func changes(from old: Self, checkingOnly: Bool = false) -> SaveChanges {
        var c = SaveChanges()
        c.field("版本", old.version, version)
        c.field("人物名", old.name, name)
        c.field("难度", old.difficulty, difficulty)
        c.field("发型", old.hair, hair)
        c.field("染发剂", old.hairDye, hairDye)
        c.field("外观", old.skin, skin)
        c.field("生命", old.life, life)
        c.field("生命上限", old.maxLife, maxLife)
        c.field("魔力", old.mana, mana)
        c.field("魔力上限", old.maxMana, maxMana)
        c.field("税款", old.tax, tax)
        c.field("PvE 死亡", old.pveDeaths, pveDeaths)
        c.field("PvP 死亡", old.pvpDeaths, pvpDeaths)
        c.field("钓鱼任务", old.fishing, fishing)
        c.field("游戏时长（秒）", old.playedSeconds, playedSeconds)
        c.field("高尔夫积分", old.golf, golf)
        c.field("隐藏宠物", old.petHidden(0), petHidden(0))
        c.field("隐藏光源宠物", old.petHidden(1), petHidden(1))
        c.field("旅途 · 无敌", old.godMode, godMode)
        c.field("旅途 · 扩大放置范围", old.farPlacement, farPlacement)
        c.field("旅途 · 刷怪倍率", old.spawnRate, spawnRate)
        for page in 0..<3 {
            for slot in 0..<10 {
                c.field("套装 \(page + 1) · 隐藏\(PlayerSlotTarget.slotName(slot))",
                        old.isHidden(slot, page: page), isHidden(slot, page: page))
            }
        }
        c.field("当前套装", old.active + 1, active + 1)
        for i in upgrades.indices { c.field("永久增益 #\(i + 1)", old.upgrades[i], upgrades[i]) }
        for i in colors.indices where colors[i] != old.colors[i] {
            c.field("颜色 #\(i + 1)", Array(old.colors[i]), Array(colors[i]))
        }
        c.items("背包", old.inventory, inventory)
        c.items("配饰", old.accessories, accessories)
        for i in outfits.indices { c.items(i == 0 ? "当前装备" : "套装 \(i)", old.outfits[i], outfits[i]) }
        let names = ["猪猪储蓄罐", "保险箱", "护卫熔炉", "虚空保险库"]
        for i in banks.indices { c.items(names[i], old.banks[i], banks[i]) }
        func buff(_ value: PlayerBuff) -> String {
            value.id == 0 ? "无" : "\(GameCatalog.buffName(value.id)) \(value.ticks) 帧"
        }
        for i in buffs.indices where buffs[i] != old.buffs[i] {
            c.add("状态 #\(i + 1) · \(buff(old.buffs[i])) → \(buff(buffs[i]))")
        }
        if old.research != research {
            if checkingOnly { c.add("研究"); return c }
            for key in Set(old.research.keys).union(research.keys).sorted() where old.research[key] != research[key] {
                c.add("研究 \(key) · \(old.research[key] ?? 0) → \(research[key] ?? 0)")
            }
        }
        return c
    }
}

extension WorldSave {
    func changes(from old: Self, checkingOnly: Bool = false) -> SaveChanges {
        var c = SaveChanges()
        c.field("版本", old.version, version)
        c.field("世界 ID", old.worldID, worldID)
        c.field("世界名", old.name, name)
        c.field("模式", old.mode, mode)
        c.field("时间", old.time, time)
        c.field("白天", old.daytime, daytime)
        c.field("月相", old.moonPhase, moonPhase)
        c.field("血月", old.bloodMoon, bloodMoon)
        c.field("日食", old.eclipse, eclipse)
        c.field("困难模式", old.hardmode, hardmode)
        for i in defeated.indices { c.field(Self.bosses[i], old.defeated[i], defeated[i]) }
        c.field("出生点 X", old.spawnX, spawnX)
        c.field("出生点 Y", old.spawnY, spawnY)
        if checkingOnly && terrainSourceID == old.terrainSourceID {
            if terrain != old.terrain { c.add("地形") }
        } else if width != old.width || height != old.height {
            c.add("地形尺寸 · \(old.width) × \(old.height) → \(width) × \(height)")
        } else if let changed = try? terrainDifference(from: old) {
            if changed > 0 { c.add("地形 · 差异 \(changed) 格") }
        } else {
            c.add("无法比较地形，请核对后再恢复")
        }
        if weather != old.weather {
            c.field("下雨", old.weather.raining, weather.raining)
            c.field("降雨时间", old.weather.rainTime, weather.rainTime)
            c.field("雨量", old.weather.rain, weather.rain)
            c.field("风速", old.weather.wind, weather.wind)
            c.field("沙尘暴", old.weather.sandstorm, weather.sandstorm)
            c.field("沙尘暴时间", old.weather.sandTime, weather.sandTime)
            c.field("沙尘暴强度", old.weather.severity, weather.severity)
            c.field("沙尘暴目标强度", old.weather.targetSeverity, weather.targetSeverity)
            c.field("史莱姆雨", old.weather.slimeRain, weather.slimeRain)
            c.field("入侵", old.weather.invasionType, weather.invasionType)
            c.field("入侵规模", old.weather.invasionSize, weather.invasionSize)
            c.field("初始规模", old.weather.initialSize, weather.initialSize)
            c.field("入侵位置", old.weather.invasionX, weather.invasionX)
            c.field("入侵延迟", old.weather.invasionDelay, weather.invasionDelay)
        }
        for i in unlocks.indices { c.field(WorldFlags.names[i], old.unlocks[i], unlocks[i]) }
        if checkingOnly {
            if old.signs != signs || old.npcs != npcs || old.shimmered != shimmered || old.entities != entities || old.bestiary != bestiary ||
                old.kills != kills || old.banners != banners || old.chests != chests { c.add("世界记录") }
            return c
        }
        c.field("告示牌数量", old.signs.count, signs.count)
        for (a, b) in zip(old.signs, signs) where a != b {
            c.field("告示牌 #\(b.id + 1)", a.text, b.text)
            c.field("告示牌位置", "\(a.x),\(a.y)", "\(b.x),\(b.y)")
        }
        for type in Set(old.shimmered).symmetricDifference(shimmered).sorted() {
            let name = WorldNPC.residents[type] ?? "#\(type)"
            c.field(name + " 微光", old.shimmered.contains(type), shimmered.contains(type))
        }
        var people = Dictionary(grouping: old.npcs, by: \.type)
        for b in npcs {
            guard let a = people[b.type]?.popLast() else {
                c.add("新增 NPC · \(b.label)")
                continue
            }
            if a == b { continue }
            c.field("NPC", a.label, b.label)
            c.field("\(b.label) 位置", "\(a.x),\(a.y)", "\(b.x),\(b.y)")
            c.field("\(b.label) 无家可归", a.homeless, b.homeless)
            c.field("\(b.label) 住房", "\(a.homeX),\(a.homeY)", "\(b.homeX),\(b.homeY)")
        }
        for npc in people.values.joined() { c.add("移除 NPC · \(npc.label)") }
        c.field("特殊实体数量", old.entities.count, entities.count)
        for (a, b) in zip(old.entities, entities) where a != b {
            let title = "\(b.label) #\(b.id + 1)"
            c.items(title, a.items, b.items)
            c.field(title + " 姿势", a.pose ?? -1, b.pose ?? -1)
            c.field(title + " 逻辑类型", a.logic ?? -1, b.logic ?? -1)
            c.field(title + " 状态", a.on, b.on)
        }
        for i in 0..<min(kills.count, old.kills.count) { c.field("击杀 #\(i)", old.kills[i], kills[i]) }
        for i in 0..<min(banners.count, old.banners.count) { c.field("旗帜 #\(i)", old.banners[i], banners[i]) }
        if old.bestiary != bestiary {
            let before = Dictionary(old.bestiary.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
            for row in bestiary where row != before[row.id] {
                c.add("图鉴 \(row.id) · 击杀 \(row.kills ?? 0) · 遇见 \(row.seen ? "是" : "否") · 交谈 \(row.chatted ? "是" : "否")")
            }
        }
        guard old.chests != chests else { return c }
        var byPosition = Dictionary(grouping: old.chests, by: \.coordinate)
        for box in chests {
            guard let previous = byPosition[box.coordinate]?.popLast() else {
                c.add("新增宝箱 · \(box.coordinate)")
                continue
            }
            if previous == box { continue }
            c.field("宝箱 \(box.coordinate)", previous.name, box.name)
            c.items("\(box.label) \(box.coordinate)", previous.items, box.items)
        }
        for box in byPosition.values.joined() { c.add("移除宝箱 · \(box.coordinate)") }
        return c
    }
}
