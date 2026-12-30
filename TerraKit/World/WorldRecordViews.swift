import SwiftUI

struct WorldCoordinateField: View {
    let title: String
    @Binding var value: Int
    let limit: Int
    @State private var text = ""
    @FocusState private var focused: Bool

    private var upper: Int { max(0, limit - 1) }
    private var parsed: Int? { Int(text) }
    private var isValid: Bool {
        if let parsed { return (0..<limit).contains(parsed) }
        return false
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            LabeledContent(title) {
                TextField("0–\(upper)", text: $text)
                    .multilineTextAlignment(.trailing)
                    .keyboardType(.numberPad)
                    .monospacedDigit()
                    .focused($focused)
                    .foregroundStyle(isValid ? Color.primary : .red)
            }
            if !isValid {
                Text(text.isEmpty ? "请输入 0–\(upper)" : "超出范围（0–\(upper)）")
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
        .onAppear { text = String(value) }
        .onChange(of: text) { _, newValue in
            if let number = Int(newValue), (0..<limit).contains(number) {
                value = number
            }
        }
        .onChange(of: value) { _, newValue in
            if !focused, Int(text) != newValue {
                text = String(newValue)
            }
        }
    }
}

private enum WorldRecordPage: String, Identifiable {
    case weather = "天气与入侵"
    case people = "城镇 NPC"
    case signs = "告示牌"
    case entities = "特殊实体"
    case unlocks = "NPC 解救与事件"
    case kills = "击杀与旗帜"
    case bestiary = "怪物图鉴"

    var id: String { rawValue }
}

struct WorldRecordLinks: View {
    @Binding var save: WorldSave
    let progress: Bool
    @State private var selected: WorldRecordPage?

    var body: some View {
        Section(progress ? "图鉴与进度" : "世界管理") {
            if progress {
                link(.unlocks, "lock.open")
                link(.kills, "flag", max(save.kills.count, save.banners.count))
                link(.bestiary, "book", save.bestiary.count)
            } else {
                link(.weather, "cloud.rain")
                link(.people, "person.2", save.npcs.count)
                link(.signs, "signpost.right", save.signs.count)
                link(.entities, "square.stack.3d.up", save.entities.count)
            }
        }
        .sheet(item: $selected) { page in
            NavigationStack {
                Group {
                    if page == .weather {
                        WeatherForm(save: $save)
                    } else if page == .unlocks {
                        Form {
                            ForEach(WorldFlags.names.indices, id: \.self) { i in
                                Toggle(WorldFlags.names[i], isOn: $save.unlocks[i])
                            }
                        }
                    } else {
                        RecordList(save: $save, page: page)
                    }
                }
                .navigationTitle(page.rawValue)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { Button("完成") { selected = nil } }
            }
        }
    }

    private func link(_ page: WorldRecordPage, _ symbol: String, _ count: Int? = nil) -> some View {
        Button {
            selected = page
        } label: {
            HStack {
                Label(page.rawValue, systemImage: symbol)
                Spacer()
                if let count { Text("\(count)").foregroundStyle(.secondary) }
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
            }
        }
    }
}

private struct WeatherForm: View {
    @Binding var save: WorldSave

    var body: some View {
        Form {
            Section("风雨") {
                Text("风速 · \(save.weather.wind, format: .percent)")
                Slider(value: $save.weather.wind, in: -1...1, step: 0.05)
                Toggle("下雨", isOn: Binding(get: { save.weather.raining }, set: { enabled in
                    var weather = save.weather
                    weather.raining = enabled
                    weather.rainTime = enabled ? 36000 : 0
                    weather.rain = enabled ? 0.6 : 0
                    save.weather = weather
                }))
                if save.weather.raining {
                    WorldCoordinateField(title: "降雨剩余帧", value: $save.weather.rainTime, limit: Int(Int32.max) + 1)
                    Slider(value: $save.weather.rain, in: 0...1, step: 0.05)
                }
                Toggle("史莱姆雨", isOn: Binding(get: { save.weather.slimeRain > 0 }, set: {
                    save.weather.slimeRain = $0 ? 36000 : 0
                }))
            }
            Section("沙尘暴") {
                Toggle("沙尘暴", isOn: Binding(get: { save.weather.sandstorm }, set: { enabled in
                    var weather = save.weather
                    weather.sandstorm = enabled
                    weather.sandTime = enabled ? 36000 : 0
                    weather.severity = enabled ? 0.8 : 0
                    weather.targetSeverity = weather.severity
                    if enabled && abs(weather.wind) < 0.6 { weather.wind = 0.6 }
                    save.weather = weather
                }))
                if save.weather.sandstorm {
                    WorldCoordinateField(title: "剩余帧", value: $save.weather.sandTime, limit: Int(Int32.max) + 1)
                    Text("强度 · \(save.weather.severity, format: .percent)")
                    Slider(value: Binding(get: { save.weather.severity }, set: { value in
                        var weather = save.weather
                        weather.severity = value
                        weather.targetSeverity = value
                        save.weather = weather
                    }), in: 0...1, step: 0.05)
                }
            }
            Section("入侵") {
                Picker("事件", selection: Binding(get: { save.weather.invasionType }, set: { type in
                    let spawn = save.spawnX
                    save.weather.invade(type, x: spawn)
                })) {
                    Text("无").tag(0)
                    Text("哥布林军队").tag(1)
                    Text("雪人军团").tag(2)
                    Text("海盗入侵").tag(3)
                    Text("火星暴乱").tag(4)
                }
                if save.weather.invasionType != 0 {
                    Stepper("剩余规模 · \(save.weather.invasionSize)", value: Binding(get: {
                        save.weather.invasionSize
                    }, set: { size in
                        var weather = save.weather
                        weather.invasionSize = size
                        weather.initialSize = max(size, weather.initialSize)
                        save.weather = weather
                    }), in: 1...10000)
                }
            }
        }
    }
}

private enum RecordID: Hashable, Identifiable, Sendable {
    case npc(Int)
    case sign(Int)
    case entity(Int)
    case kill(Int)
    case bestiary(String)

    var id: Self { self }
}

private struct RecordList: View {
    @Binding var save: WorldSave
    let page: WorldRecordPage
    @State private var search = ""
    @State private var matches: [RecordID] = []
    @State private var confirmUnlock = false
    @State private var pendingRemoval: WorldNPC?

    private var count: Int {
        switch page {
        case .people: save.npcs.count
        case .signs: save.signs.count
        case .entities: save.entities.count
        case .kills: max(save.kills.count, save.banners.count)
        case .bestiary: save.bestiary.count
        default: 0
        }
    }

    private func index(of id: RecordID) -> Int? {
        switch (page, id) {
        case (.people, .npc(let key)): save.npcs.firstIndex { $0.id == key }
        case (.signs, .sign(let key)): save.signs.firstIndex { $0.id == key }
        case (.entities, .entity(let key)): save.entities.firstIndex { $0.id == key }
        case (.kills, .kill(let i)): (0..<count).contains(i) ? i : nil
        case (.bestiary, .bestiary(let key)): save.bestiary.firstIndex { $0.id == key }
        default: nil
        }
    }

    private func title(_ i: Int) -> String {
        switch page {
        case .people: save.npcs.indices.contains(i) ? save.npcs[i].label : ""
        case .signs: save.signs.indices.contains(i) ? save.signs[i].label : ""
        case .entities: save.entities.indices.contains(i) ? save.entities[i].label : ""
        case .kills: (0..<count).contains(i) ? "旗帜 #\(i)  \(WorldSpecies.bannerNames[i] ?? "")" : ""
        case .bestiary: save.bestiary.indices.contains(i) ? save.bestiary[i].id : ""
        default: ""
        }
    }

    private func subtitle(_ i: Int) -> String {
        switch page {
        case .people:
            guard save.npcs.indices.contains(i) else { return "" }
            return "X \(save.npcs[i].x) · Y \(save.npcs[i].y)"
        case .signs:
            guard save.signs.indices.contains(i) else { return "" }
            return "X \(save.signs[i].x) · Y \(save.signs[i].y)"
        case .entities:
            guard save.entities.indices.contains(i) else { return "" }
            return "X \(save.entities[i].x) · Y \(save.entities[i].y)"
        case .kills:
            return "击杀 \(save.kills.indices.contains(i) ? save.kills[i] : 0)"
        case .bestiary:
            guard save.bestiary.indices.contains(i) else { return "" }
            return save.bestiary[i].discovered ? "已发现 · 击杀 \(save.bestiary[i].kills ?? 0)" : "未发现"
        default: return ""
        }
    }

    private func snapshot() -> [(RecordID, String)] {
        switch page {
        case .people: save.npcs.map { (.npc($0.id), $0.label) }
        case .signs: save.signs.map { (.sign($0.id), $0.label) }
        case .entities: save.entities.map { (.entity($0.id), $0.label) }
        case .kills: (0..<count).map { (.kill($0), "旗帜 #\($0)  \(WorldSpecies.bannerNames[$0] ?? "")") }
        case .bestiary: save.bestiary.map { (.bestiary($0.id), $0.id) }
        default: []
        }
    }

    private func filter(_ query: String, items: [(RecordID, String)]) async -> [RecordID] {
        if query.isEmpty { return items.map(\.0) }
        return await Task.detached(priority: .userInitiated) {
            items.compactMap { id, label in
                label.localizedCaseInsensitiveContains(query) ? id : nil
            }
        }.value
    }

    private func refreshNow() {
        let items = snapshot()
        let query = search
        matches = query.isEmpty ? items.map(\.0) : items.compactMap { id, label in
            label.localizedCaseInsensitiveContains(query) ? id : nil
        }
    }

    var body: some View {
        List(matches) { recordID in
            if let i = index(of: recordID) {
                NavigationLink {
                    Form {
                        if let current = index(of: recordID) { detail(current) }
                    }
                    .navigationTitle(index(of: recordID).map(title) ?? "")
                    .navigationBarTitleDisplayMode(.inline)
                } label: {
                    VStack(alignment: .leading) {
                        Text(title(i)).lineLimit(1)
                        Text(subtitle(i)).font(.caption).foregroundStyle(.secondary)
                    }
                }
                .swipeActions {
                    if page == .people, save.npcs.indices.contains(i), save.canRemoveResident(save.npcs[i]) {
                        let npc = save.npcs[i]
                        Button("移除", role: .destructive) { pendingRemoval = npc }
                    }
                }
                .contextMenu {
                    if page == .people, save.npcs.indices.contains(i), save.canRemoveResident(save.npcs[i]) {
                        let npc = save.npcs[i]
                        Button("移除 NPC", role: .destructive) { pendingRemoval = npc }
                    }
                }
            }
        }
        .task(id: search) {
            let query = search
            if !query.isEmpty {
                try? await Task.sleep(for: .milliseconds(150))
            }
            guard !Task.isCancelled else { return }
            let filtered = await filter(query, items: snapshot())
            guard !Task.isCancelled else { return }
            matches = filtered
        }
        .onChange(of: count) { _, _ in refreshNow() }
        .alert("移除该居民和住房分配？", isPresented: Binding(get: { pendingRemoval != nil }, set: { if !$0 { pendingRemoval = nil } }), presenting: pendingRemoval) { npc in
            Button("移除", role: .destructive) { save.npcs.removeAll { $0.id == npc.id } }
            Button("取消", role: .cancel) {}
        } message: { npc in
            Text("\(npc.label) 的解锁和微光状态将保留，游戏可能再次生成该居民。")
        }
        .overlay {
            if matches.isEmpty { ContentUnavailableView("暂无记录", systemImage: "tray") }
        }
        .searchable(text: $search, prompt: "搜索名称或编号")
        .toolbar {
            if page == .people {
                ToolbarItem(placement: .topBarLeading) {
                    Menu("添加居民", systemImage: "person.badge.plus") {
                        ForEach(save.availableResidents, id: \.self) { type in
                            Button(WorldNPC.residents[type] ?? "#\(type)") {
                                save.addResident(type)
                                search = ""
                            }
                        }
                    }
                    .disabled(save.availableResidents.isEmpty)
                }
            }
            if page == .bestiary && !WorldSpecies.all.isEmpty {
                ToolbarItem(placement: .topBarLeading) {
                    Button("全部解锁") { confirmUnlock = true }
                }
            }
        }
        .alert("解锁全部已知图鉴？", isPresented: $confirmUnlock) {
            Button("解锁") {
                var entries = save.bestiary
                for i in entries.indices { entries[i].unlock() }
                save.bestiary = entries
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("将按图鉴类型标记交谈、遇见或至少击杀 50 次，不改变旗帜计数。")
        }
    }

    @ViewBuilder private func detail(_ i: Int) -> some View {
        switch page {
        case .people:
            if save.npcs.indices.contains(i) {
                TextField("名称", text: $save.npcs[i].name)
                if WorldNPC.residents[save.npcs[i].type] != nil {
                    let type = save.npcs[i].type
                    Toggle("微光外观", isOn: Binding(get: { save.shimmered.contains(type) }, set: { enabled in
                        if enabled {
                            if !save.shimmered.contains(type) { save.shimmered.append(type) }
                        } else {
                            save.shimmered.removeAll { $0 == type }
                        }
                    }))
                    Text(save.canRemoveResident(save.npcs[i]) ? "可在居民列表中长按或左滑移除。" : "派对名单生效时暂不支持移除已有居民。")
                        .font(.caption).foregroundStyle(.secondary)
                }
                WorldCoordinateField(title: "所在 X", value: $save.npcs[i].x, limit: save.width)
                WorldCoordinateField(title: "所在 Y", value: $save.npcs[i].y, limit: save.height)
                Toggle("无家可归", isOn: $save.npcs[i].homeless)
                if !save.npcs[i].homeless {
                    WorldCoordinateField(title: "住房 X", value: $save.npcs[i].homeX, limit: save.width)
                    WorldCoordinateField(title: "住房 Y", value: $save.npcs[i].homeY, limit: save.height)
                }
            }
        case .signs:
            if save.signs.indices.contains(i) {
                TextField("告示牌内容", text: $save.signs[i].text, axis: .vertical).lineLimit(4...16)
                Text("\(save.signs[i].text.utf16.count) / 1000").foregroundStyle(.secondary)
            }
        case .entities:
            if save.entities.indices.contains(i) {
                EntityForm(entity: $save.entities[i])
            }
        case .kills:
            if save.kills.indices.contains(i) {
                WorldCoordinateField(title: "击杀数量", value: $save.kills[i], limit: Int(Int32.max) + 1)
            }
            if save.banners.indices.contains(i) {
                WorldCoordinateField(title: "待领取旗帜", value: $save.banners[i], limit: 65536)
            }
        case .bestiary:
            if save.bestiary.indices.contains(i) {
                if WorldSpecies.byKey[save.bestiary[i].id] != nil {
                    Button("解锁此条目") { save.bestiary[i].unlock() }
                }
                WorldCoordinateField(title: "图鉴击杀数", value: Binding(get: {
                    save.bestiary.indices.contains(i) ? (save.bestiary[i].kills ?? 0) : 0
                }, set: {
                    if save.bestiary.indices.contains(i) { save.bestiary[i].kills = $0 }
                }), limit: Int(Int32.max) + 1)
                Toggle("已遇见", isOn: $save.bestiary[i].seen)
                Toggle("已交谈", isOn: $save.bestiary[i].chatted)
            }
        default: EmptyView()
        }
    }
}

private struct EntityForm: View {
    @Binding var entity: WorldEntity
    @State private var slot: Int?

    private var stackable: Bool { ![1, 3, 4, 5, 6, 8].contains(entity.type) }

    var body: some View {
        Group {
            LabeledContent("位置", value: "X \(entity.x) · Y \(entity.y)")
            if let value = Binding($entity.logic) {
                Stepper("逻辑类型 · \(value.wrappedValue)", value: value, in: 1...7)
                Toggle("开启", isOn: $entity.on)
            }
            if let value = Binding($entity.pose) {
                Stepper("姿势 · \(value.wrappedValue)", value: value, in: 0...8)
            }
            if entity.items.isEmpty && entity.logic == nil {
                Text("此实体仅支持查看。").foregroundStyle(.secondary)
            }
            ForEach(entity.items.indices, id: \.self) { i in
                let item = entity.items[i]
                Button {
                    slot = i
                } label: {
                    HStack {
                        Text("#\(i + 1)").foregroundStyle(.secondary)
                        ItemIcon(id: item.id).frame(width: 32, height: 32)
                        Text(GameCatalog.itemName(item.id))
                        Spacer()
                        if item.stack > 1 { Text("×\(item.stack)") }
                    }
                }
            }
        }
        .sheet(isPresented: Binding(get: { slot != nil }, set: { if !$0 { slot = nil } })) {
            if let slot, entity.items.indices.contains(slot) {
                SlotEditorSheet(item: entity.items[slot], stackable: stackable, allowsFavorite: false) { item in
                    var saved = item
                    if !stackable { saved.stack = 1 }
                    if entity.items.indices.contains(slot) { entity.items[slot] = saved }
                }
            }
        }
    }
}
