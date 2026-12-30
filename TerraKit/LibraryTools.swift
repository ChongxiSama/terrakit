import SwiftUI

extension EnvironmentValues {
    @Entry var otherPlayers: [SaveFile] = []
}

struct CreatePlayerView: View {
    let folder: LibraryFolder
    let files: [SaveFile]
    let created: (URL) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var version = 329
    @State private var source: URL?
    @State private var difficulty = 0
    @State private var busy = false
    @State private var message: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("人物名", text: $name)
                    Picker("模板", selection: $source) {
                        Text("新人物").tag(nil as URL?)
                        ForEach(files) { file in Text(file.name).tag(file.url as URL?) }
                    }
                } footer: {
                    Text("新文件将保存在 Players 文件夹。同名文件不会被覆盖。克隆仅复制 .plr，不包含地图探索或模组数据。")
                }
                if source == nil {
                    Section {
                        Picker("存档格式", selection: $version) {
                            Text("v329").tag(329)
                            Text("v279").tag(279)
                        }
                        Picker("难度", selection: $difficulty) {
                            ForEach(["经典","中核","硬核","旅途"].enumerated(), id: \.offset) { i, label in Text(label).tag(i) }
                        }
                    } footer: {
                        Text("新人物拥有 100 生命、20 魔力和三件铜制工具。所有难度使用相同的初始装备。")
                    }
                }
                if busy { ProgressView() }
                if let message { Text(message).foregroundStyle(.red) }
            }
            .navigationTitle("创建或克隆人物")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("创建") { Task { await create() } }
                        .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .disabled(busy)
        }
        .interactiveDismissDisabled(busy)
    }

    private func create() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        let file = files.first { $0.url == source }
        let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            let result = try await Task.detached(priority: .userInitiated) { [version, difficulty, folder] in
                let dir = folder.url.lastPathComponent == "Players" ? folder.url : folder.url.appendingPathComponent("Players", isDirectory: true)
                guard let values = try? dir.resourceValues(forKeys: [.isDirectoryKey,.isSymbolicLinkKey]),
                      values.isDirectory == true, values.isSymbolicLink != true else {
                    throw PlayerFailure.transfer("请先连接 Terraria 或 Players 文件夹，并确认 Players 目录已存在。")
                }
                var player: PlayerSave
                if let file {
                    player = try PlayerSave(data: SaveStore(file).read())
                    player.name = title
                } else {
                    player = try PlayerSave(newName: title, difficulty: difficulty, version: version)
                }
                return try SaveStore.create(player.verifiedData(), kind: .player, named: title, to: dir)
            }.value
            created(result)
        } catch { message = error.localizedDescription }
    }
}

struct CopyFromPlayerButton: View {
    @Binding var save: PlayerSave
    @Environment(\.otherPlayers) private var files
    @State private var presented = false

    var body: some View {
        Button("从其他人物复制", systemImage: "person.2.fill") { presented = true }
            .disabled(files.isEmpty)
            .sheet(isPresented: $presented) {
                NavigationStack {
                    List(files) { file in
                        NavigationLink(file.name) {
                            CopyPlayerItems(file: file, save: $save) { presented = false }
                        }
                    }
                    .navigationTitle("选择来源人物")
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) { Button("取消") { presented = false } }
                    }
                }
            }
    }
}

private struct CopyPlayerItems: View {
    let file: SaveFile
    @Binding var save: PlayerSave
    let done: () -> Void
    @State private var hits: [PlayerItemHit] = []
    @State private var selected = Set<PlayerSlotTarget>()
    @State private var query = ""
    @State private var message: String?
    @State private var loading = true

    var body: some View {
        let filtered = hits.filter { query.isEmpty || GameCatalog.matchesItem($0.item.id, query) || $0.location.localizedCaseInsensitiveContains(query) }
        List {
            Section {
                Text("将所选物品复制到「\(save.name)」的空背包槽位。保存人物后生效，来源存档保持不变。")
                    .font(.footnote).foregroundStyle(.secondary)
                if loading { ProgressView() }
            }
            ForEach(filtered) { hit in
                Button {
                    if !selected.insert(hit.id).inserted { selected.remove(hit.id) }
                } label: {
                    HStack {
                        ItemIcon(id: hit.item.id).frame(width: 32, height: 32)
                        VStack(alignment: .leading) {
                            Text(GameCatalog.itemName(hit.item.id)).foregroundStyle(.primary)
                            Text(hit.location).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text("×\(hit.item.stack)")
                        Image(systemName: selected.contains(hit.id) ? "checkmark.circle.fill" : "circle")
                    }
                }
            }
        }
        .navigationTitle(file.name)
        .searchable(text: $query, prompt: "物品名称、编号或位置")
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("复制 (\(selected.count))") {
                    do {
                        var copy = save
                        try copy.copyFromPlayer(hits.filter { selected.contains($0.id) }.map(\.item))
                        save = copy
                        done()
                    } catch { message = error.localizedDescription }
                }.disabled(selected.isEmpty)
            }
        }
        .task {
            defer { loading = false }
            do {
                let player = try await Task.detached { [file] in try PlayerSave(data: SaveStore(file).read()) }.value
                hits = player.heldItems
            } catch { message = error.localizedDescription }
        }
        .alert("复制失败", isPresented: Binding(get: { message != nil }, set: { _ in message = nil })) {
            Button("好") {}
        } message: { Text(message ?? "") }
    }
}

extension GameCatalog {
    static func matchesItem(_ id: Int, _ query: String) -> Bool {
        if let value = Int(query) { return value == id }
        return itemName(id).localizedCaseInsensitiveContains(query) || englishName(id).localizedCaseInsensitiveContains(query)
    }
}

struct ItemEncyclopedia: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("favoriteItemIDs") private var favorites = ""
    @State private var query = ""
    @State private var starred = false
    @State private var matches: [Int] = []

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        let ids = Set(favorites.split(separator: ",").compactMap { Int($0) })
        let base = trimmedQuery.isEmpty ? GameCatalog.searchItems(query: "", version: 329) : matches
        let rows = starred ? base.filter { ids.contains($0) } : base
        NavigationStack {
            List {
                Toggle("只看收藏", isOn: $starred)
                Section("\(rows.count) 种物品") {
                    ForEach(rows, id: \.self) { id in
                        NavigationLink(value: id) {
                            HStack {
                                ItemIcon(id: id).frame(width: 40, height: 40)
                                VStack(alignment: .leading) {
                                    Text(GameCatalog.itemName(id))
                                    Text("#\(id) · \(GameCatalog.englishName(id))").foregroundStyle(.secondary).font(.caption)
                                }
                                if ids.contains(id) { Image(systemName: "star.fill").foregroundStyle(.orange) }
                            }
                        }
                    }
                }
            }
            .navigationTitle("物品图鉴")
            .searchable(text: $query, prompt: "中文、英文或物品 ID")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } }
            .navigationDestination(for: Int.self) { id in
                ItemReference(id: id)
            }
            .task(id: trimmedQuery) {
                let current = trimmedQuery
                if current.isEmpty {
                    matches = GameCatalog.searchItems(query: "", version: 329)
                    return
                }
                try? await Task.sleep(for: .milliseconds(120))
                guard !Task.isCancelled else { return }
                let result = await Task.detached(priority: .userInitiated) {
                    GameCatalog.searchItems(query: current, version: 329)
                }.value
                guard !Task.isCancelled else { return }
                matches = result
            }
        }
    }
}

private struct ItemReference: View {
    let id: Int
    @AppStorage("favoriteItemIDs") private var favorites = ""

    var body: some View {
        let ids = Set(favorites.split(separator: ",").compactMap { Int($0) })
        let english = GameCatalog.englishName(id)
        let url = URL(string: "https://terraria.wiki.gg/wiki/")?.appendingPathComponent(english.replacingOccurrences(of: " ", with: "_"))
        let prefixes = ItemRules.prefixes(for: id, version: 329).filter { $0 > 0 }
        List {
            Section {
                HStack {
                    ItemIcon(id: id).frame(width: 64, height: 64)
                    VStack(alignment: .leading) {
                        Text(english).font(.headline)
                        Text("ID \(id)").foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button(ids.contains(id) ? "取消收藏" : "收藏", systemImage: ids.contains(id) ? "star.fill" : "star") {
                        var next = ids
                        if !next.insert(id).inserted { next.remove(id) }
                        favorites = next.sorted().map(String.init).joined(separator: ",")
                    }.labelStyle(.iconOnly).tint(.orange)
                }
                LabeledContent("堆叠上限", value: String(GameCatalog.maxStack(id)))
                LabeledContent("旅途研究数量", value: String(GameCatalog.researchCount(id, version: 329)))
                if let url { Link("打开 Terraria Wiki", destination: url) }
            }
            Section("可用词缀 · v329") {
                if prefixes.isEmpty { Text("无").foregroundStyle(.secondary) }
                ForEach(prefixes, id: \.self) { id in Text(GameCatalog.prefixName(id)) }
            }
        }
        .navigationTitle(GameCatalog.itemName(id))
    }
}
