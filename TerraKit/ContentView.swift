import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @AppStorage("terrariaFolder") private var bookmark = Data()
    @Environment(\.scenePhase) private var scene
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var folder: LibraryFolder?
    @State private var files: [SaveFile] = []
    @State private var previews: [URL: PlayerSave] = [:]
    @State private var selected: SaveFile?
    @State private var choosing = false
    @State private var loading = false
    @State private var message: String?
    @State private var scanTask: Task<[SaveFile], Error>?
    @State private var previewTask: Task<Void, Never>?
    @State private var libraryGeneration = 0
    @State private var search = ""
    @State private var kind: SaveKind = .player
    @State private var showingCatalog = false
    @State private var creatingPlayer = false
    @State private var searchingItems = false
    @State private var destination: LibraryHit?

    private var isWide: Bool { sizeClass == .regular }

    private var matches: [SaveFile] {
        files.filter { file in
            guard file.kind == kind else { return false }
            guard !search.isEmpty else { return true }
            if file.name.localizedCaseInsensitiveContains(search) { return true }
            if let player = previews[file.url], player.name.localizedCaseInsensitiveContains(search) { return true }
            return false
        }
    }

    var body: some View {
        ZStack {
            if let file = selected {
                activeEditor(for: file)
                    .id(file.url)
                    .transition(.opacity)
            } else if let folder {
                Group {
                    if isWide {
                        wideLibrary(folder)
                    } else {
                        compactLibrary(folder)
                    }
                }
                .transition(.opacity)
            } else {
                welcome
                    .transition(.opacity)
            }
        }
        .animation(.smooth(duration: 0.26), value: selected?.url)
        .animation(.smooth(duration: 0.26), value: folder != nil)
        .disabled(loading && selected == nil)
        .overlay {
            if loading && selected == nil {
                ProgressView()
                    .padding(20)
                    .background(.regularMaterial, in: Circle())
            }
        }
        .fileImporter(isPresented: $choosing, allowedContentTypes: [.folder]) { result in
            switch result {
            case .success(let url): Task { await connect(LibraryFolder(url)) }
            case .failure(let error): message = error.localizedDescription
            }
        }
        .sheet(isPresented: $showingCatalog) { ItemEncyclopedia() }
        .sheet(isPresented: $creatingPlayer) {
            if let folder {
                CreatePlayerView(folder: folder, files: files.filter { $0.kind == .player }) { url in
                    creatingPlayer = false
                    search = ""
                    kind = .player
                    Task {
                        await refresh()
                        selected = files.first { $0.url.standardizedFileURL == url.standardizedFileURL }
                    }
                }
            }
        }
        .sheet(isPresented: $searchingItems) {
            LibrarySearchView(files: files) { hit in
                searchingItems = false
                destination = hit
                selected = hit.file
            }
        }
        .alert("无法读取文件夹", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("重新选择") { choosing = true }
            Button("取消", role: .cancel) {}
        } message: { Text(message ?? "") }
        .task {
            guard folder == nil, !bookmark.isEmpty else { return }
            do { await connect(try LibraryFolder.reopen(bookmark)) }
            catch { message = FileIssue.unavailable.localizedDescription }
        }
        .onChange(of: scene) { _, phase in
            if phase == .active && selected == nil && !choosing { Task { await refresh() } }
        }
    }

    @ViewBuilder
    private func activeEditor(for file: SaveFile) -> some View {
        let close = {
            selected = nil
            destination = nil
            Task { await refresh() }
        }
        switch file.kind {
        case .player:
            SaveEditor<PlayerSave, PlayerEditor>(store: SaveStore(file), onClose: close) { save, session in
                PlayerEditor(save: save, session: session, initialLocation: destination?.location)
            }
            .environment(\.otherPlayers, files.filter { $0.kind == .player && $0.url != file.url })
        case .world:
            SaveEditor<WorldSave, WorldEditor>(store: SaveStore(file), onClose: close) { save, session in
                WorldEditor(save: save, session: session, initialChest: destination?.chest)
            }
        }
    }

    private var welcome: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 28) {
                    Landscape()
                        .aspectRatio(2.15, contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 28, style: .continuous)
                                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                        )
                        .shadow(color: .black.opacity(0.12), radius: 24, y: 12)
                        .accessibilityHidden(true)

                    VStack(spacing: 8) {
                        Text("TerraKit")
                            .font(.system(size: isWide ? 44 : 38, weight: .bold, design: .rounded))
                        Text("编辑人物、探索世界、管理宝箱")
                            .font(.body)
                            .foregroundStyle(.secondary)
                    }

                    VStack(spacing: 14) {
                        Button {
                            choosing = true
                        } label: {
                            Label("选择 Terraria 文件夹", systemImage: "folder.fill")
                                .font(.headline)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                        }
                        .buttonStyle(.glassProminent)
                        .controlSize(.large)
                        .keyboardShortcut("o")

                        Button("浏览物品图鉴", systemImage: "books.vertical") { showingCatalog = true }
                            .font(.headline)

                        #if targetEnvironment(macCatalyst)
                        Text("在文件选择器中按 ⇧⌘G 前往\n~/Library/Application Support/Terraria")
                            .textSelection(.enabled)
                        #else
                        Text("在「我的 iPhone」或「我的 iPad」中\n选择含 Players 和 Worlds 的 Terraria 文件夹。")
                        #endif
                    }
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 360)
                }
                .frame(maxWidth: 560)
                .padding(24)
                .frame(maxWidth: .infinity, minHeight: geometry.size.height)
            }
        }
    }

    private func wideLibrary(_ folder: LibraryFolder) -> some View {
        NavigationSplitView {
            List(selection: Binding<SaveKind?>(get: { kind }, set: { if let value = $0 { kind = value } })) {
                Section("存档库") {
                    ForEach(SaveKind.allCases, id: \.self) { type in
                        HStack {
                            Label(type.title, systemImage: type.symbol)
                            Spacer()
                            Text("\(files.filter { $0.kind == type }.count)")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(kind == type ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
                        }
                        .tag(type)
                    }
                }
                Section("目录") {
                    Label(folder.url.lastPathComponent, systemImage: "folder")
                        .foregroundStyle(.secondary)
                    Button("更换文件夹", systemImage: "folder.badge.gearshape") { choosing = true }
                    Button("断开文件夹", systemImage: "eject", role: .destructive) { disconnect() }
                }
            }
            .listStyle(.sidebar)
            #if !targetEnvironment(macCatalyst)
            .navigationTitle("TerraKit")
            #endif
            .navigationSplitViewColumnWidth(min: 200, ideal: 230, max: 270)
        } detail: {
            Group {
                if matches.isEmpty {
                    emptyState
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 14) {
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 320), spacing: 14)], spacing: 14) {
                                ForEach(matches) { file in
                                    SaveGridCard(file: file, preview: previews[file.url]) {
                                        selected = file
                                    }
                                }
                            }
                            Text("按修改时间排序 · 保存时自动备份原文件")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .padding(.top, 4)
                        }
                        .padding(20)
                    }
                    .background(Color(uiColor: .systemGroupedBackground))
                }
            }
            .navigationTitle("\(kind.title) (\(matches.count))")
            .searchable(text: $search, prompt: "搜索存档名")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Menu("存档工具", systemImage: "plus.circle") {
                        Button("创建或克隆人物", systemImage: "person.badge.plus") { creatingPlayer = true }
                        Button("物品图鉴", systemImage: "books.vertical") { showingCatalog = true }
                    }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button("全局物品搜索", systemImage: "magnifyingglass.circle") { searchingItems = true }
                        .keyboardShortcut("f", modifiers: [.command, .shift])
                        .disabled(files.isEmpty)
                }
                ToolbarItem(placement: .primaryAction) {
                    Button("刷新", systemImage: "arrow.clockwise") { Task { await refresh() } }
                        .keyboardShortcut("r")
                }
            }
        }
    }

    private func compactLibrary(_ folder: LibraryFolder) -> some View {
        NavigationStack {
            List {
                Section {
                    Picker("类型", selection: $kind) {
                        ForEach(SaveKind.allCases, id: \.self) { type in
                            Text("\(type.title)  \(files.filter { $0.kind == type }.count)").tag(type)
                        }
                    }
                    .pickerStyle(.segmented)
                }
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)

                Section {
                    if matches.isEmpty {
                        emptyState
                            .listRowBackground(Color.clear)
                    } else {
                        ForEach(matches) { file in
                            Button { selected = file } label: {
                                SaveListRow(file: file, preview: previews[file.url])
                            }
                            .buttonStyle(.plain)
                        }
                    }
                } header: {
                    Label(folder.url.lastPathComponent, systemImage: "folder")
                } footer: {
                    Text("按修改时间排序 · 保存时自动备份原文件")
                }
            }
            .navigationTitle("TerraKit")
            .searchable(text: $search, prompt: "搜索存档名")
            .refreshable { await refresh() }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu("存档工具", systemImage: "plus.circle") {
                        Button("创建或克隆人物", systemImage: "person.badge.plus") { creatingPlayer = true }
                        Button("物品图鉴", systemImage: "books.vertical") { showingCatalog = true }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("全局物品搜索", systemImage: "magnifyingglass.circle") { searchingItems = true }
                        .keyboardShortcut("f", modifiers: [.command, .shift])
                        .disabled(files.isEmpty)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("刷新", systemImage: "arrow.clockwise") { Task { await refresh() } }
                        .keyboardShortcut("r")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu("管理文件夹", systemImage: "folder.badge.gearshape") {
                        Button("更换文件夹", systemImage: "folder") { choosing = true }
                        Button("断开文件夹", systemImage: "eject", role: .destructive) { disconnect() }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var emptyState: some View {
        if search.isEmpty {
            ContentUnavailableView(
                "暂无\(kind.title)存档",
                systemImage: kind.symbol,
                description: Text("在游戏中保存后，刷新存档库。")
            )
        } else {
            ContentUnavailableView.search(text: search)
        }
    }

    private func disconnect() {
        libraryGeneration += 1
        scanTask?.cancel()
        scanTask = nil
        previewTask?.cancel()
        previewTask = nil
        loading = false
        bookmark = Data()
        folder = nil
        files = []
        previews = [:]
        search = ""
    }

    private func refresh() async {
        if let folder { await connect(folder) }
    }

    private func connect(_ source: LibraryFolder) async {
        libraryGeneration += 1
        let generation = libraryGeneration
        scanTask?.cancel()
        previewTask?.cancel()
        previewTask = nil
        loading = true
        defer {
            if libraryGeneration == generation {
                loading = false
                scanTask = nil
            }
        }
        let task = Task.detached(priority: .userInitiated) { try source.scan() }
        scanTask = task
        do {
            let result = try await withTaskCancellationHandler {
                try await task.value
            } onCancel: {
                task.cancel()
            }
            guard !Task.isCancelled, libraryGeneration == generation else { return }
            if folder !== source {
                search = ""
                kind = result.contains { $0.kind == .player } ? .player : .world
                previews = [:]
            } else {
                let validURLs = Set(result.map(\.url))
                previews = previews.filter { validURLs.contains($0.key) }
            }
            folder = source
            files = result
            bookmark = try source.bookmark()
            previewTask = Task {
                await loadPlayerPreviews(for: result, generation: generation)
            }
        } catch {
            guard !(error is CancellationError), libraryGeneration == generation else { return }
            message = error.localizedDescription
        }
    }

    private func loadPlayerPreviews(for files: [SaveFile], generation: Int) async {
        let playerFiles = files.filter { $0.kind == .player }
        let worker = Task.detached(priority: .utility) {
            var map: [URL: PlayerSave] = [:]
            for file in playerFiles {
                if Task.isCancelled { return map }
                if let data = try? SaveStore(file).read(), let save = try? PlayerSave(data: data) {
                    map[file.url] = save
                }
            }
            return map
        }
        let loaded = await withTaskCancellationHandler {
            await worker.value
        } onCancel: {
            worker.cancel()
        }
        guard !Task.isCancelled, libraryGeneration == generation else { return }
        previews = loaded
        previewTask = nil
    }
}

private struct SaveGridCard: View {
    let file: SaveFile
    let preview: PlayerSave?
    let open: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: open) {
            HStack(spacing: 14) {
                SaveEmblem(file: file, preview: preview, compact: false)
                VStack(alignment: .leading, spacing: 6) {
                    Text(preview?.name.isEmpty == false ? preview!.name : file.name)
                        .font(.headline)
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    if let preview {
                        HStack(spacing: 8) {
                            difficultyBadge(preview.difficulty)
                            Label("\(preview.maxLife)", systemImage: "heart.fill")
                                .foregroundStyle(.pink)
                            Label("\(preview.maxMana)", systemImage: "star.fill")
                                .foregroundStyle(.blue)
                        }
                        .font(.caption.monospacedDigit())
                    } else {
                        Text(file.kind == .world ? "世界存档 · .wld" : "人物存档 · .plr")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Text("\(compactDate(file.modified)) · \(file.size.formatted(.byteCount(style: .file)))")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .font(.caption.bold())
                    .foregroundStyle(.tertiary)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                Color(uiColor: .secondarySystemGroupedBackground),
                in: RoundedRectangle(cornerRadius: 16, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(hovering ? Color.accentColor.opacity(0.45) : Color.primary.opacity(0.06), lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(CardPressStyle())
        .onHover { hovering = $0 }
    }

    private func difficultyBadge(_ value: Int) -> some View {
        let info: (String, Color) = switch value {
        case 1: ("中核", .orange)
        case 2: ("硬核", .red)
        case 3: ("旅途", .purple)
        default: ("经典", .teal)
        }
        return Text(info.0)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(info.1.opacity(0.15), in: Capsule())
            .foregroundStyle(info.1)
    }
}

private struct CardPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.spring(duration: 0.22, bounce: 0.25), value: configuration.isPressed)
    }
}

private struct SaveListRow: View {
    let file: SaveFile
    let preview: PlayerSave?

    var body: some View {
        HStack(spacing: 14) {
            SaveEmblem(file: file, preview: preview, compact: true)
            VStack(alignment: .leading, spacing: 4) {
                Text(preview?.name.isEmpty == false ? preview!.name : file.name)
                    .font(.headline)
                    .lineLimit(1)
                if let preview {
                    HStack(spacing: 8) {
                        Text(["经典", "中核", "硬核", "旅途"][min(max(preview.difficulty, 0), 3)])
                            .foregroundStyle(.secondary)
                        Label("\(preview.maxLife)", systemImage: "heart.fill")
                            .foregroundStyle(.pink)
                        Label("\(preview.maxMana)", systemImage: "star.fill")
                            .foregroundStyle(.blue)
                    }
                    .font(.caption.monospacedDigit())
                }
                Text("\(compactDate(file.modified)) · \(file.size.formatted(.byteCount(style: .file)))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.caption.bold())
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }
}

private struct SaveEmblem: View {
    let file: SaveFile
    let preview: PlayerSave?
    let compact: Bool

    var body: some View {
        if let preview {
            PlayerPortrait(save: preview, scale: compact ? 0.9 : 1.05, showBackground: true)
        } else {
            let side: CGFloat = compact ? 46 : 54
            let tint: Color = file.kind == .player ? .teal : .indigo
            Image(systemName: file.kind.symbol)
                .font(compact ? .title3 : .title2)
                .foregroundStyle(tint)
                .frame(width: side, height: side)
                .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }
}

private func compactDate(_ date: Date) -> String {
    date.formatted(
        .dateTime
            .year()
            .month(.defaultDigits)
            .day(.defaultDigits)
            .hour()
            .minute()
            .locale(Locale(identifier: "zh_CN"))
    )
}
