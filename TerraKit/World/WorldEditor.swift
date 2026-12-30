import SwiftUI

struct WorldEditor: View {
    enum Page: Int, CaseIterable, Identifiable {
        case map
        case properties
        case progress

        var id: Int { rawValue }
        var title: String {
            switch self {
            case .map: "地图"
            case .properties: "属性"
            case .progress: "进度"
            }
        }
    }

    @Environment(\.horizontalSizeClass) private var sizeClass
    @Binding var save: WorldSave
    let session: EditorSession
    var initialChest: Int? = nil
    @State private var didOpenInitialChest = false
    @State private var page: Page = .map
    @State private var query = ""
    @State private var selected: Int?
    @State private var focusTrigger = 0
    @State private var inspectorPresented = false
    @State private var showingChestSearch = false
    @State private var openedChest: Int?
    @State private var terrainPresented = false
    @State private var terrainOrigin: CGPoint?
    @Namespace private var hudNamespace

    private var isWide: Bool { sizeClass == .regular }

    var body: some View {
        Group {
            if isWide {
                wideLayout
            } else {
                compactLayout
            }
        }
        .onAppear {
            guard !didOpenInitialChest, let initialChest, save.chests.indices.contains(initialChest) else { return }
            didOpenInitialChest = true
            selected = initialChest
            focusTrigger += 1
            if isWide { inspectorPresented = true } else { openedChest = initialChest }
        }
        .fullScreenCover(isPresented: $terrainPresented) {
            TerrainEditor(save: $save, origin: terrainOrigin)
        }
        .onChange(of: ObjectIdentifier(save.map)) {
            selected = nil
            openedChest = nil
            inspectorPresented = false
            query = ""
        }
    }

    private var wideLayout: some View {
        NavigationSplitView {
            chestSearchList { id, _ in
                selected = id
                focusTrigger += 1
                if page != .map {
                    withAnimation(.snappy(duration: 0.22)) { page = .map }
                }
                withAnimation(.snappy(duration: 0.22)) { inspectorPresented = true }
            }
            #if !targetEnvironment(macCatalyst)
            .navigationTitle("宝箱")
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("存档库", systemImage: "chevron.backward", action: session.close)
                        .keyboardShortcut("w", modifiers: .command)
                }
            }
            .navigationSplitViewColumnWidth(min: 260, ideal: 295, max: 350)
        } detail: {
            ZStack {
                WorldMap(
                    save: save,
                    selected: $selected,
                    focusTrigger: focusTrigger,
                    compactControls: false,
                    editTerrain: { point in terrainOrigin = point; terrainPresented = true }
                ) { _ in
                    withAnimation(.snappy(duration: 0.22)) {
                        inspectorPresented = true
                    }
                }
                .ignoresSafeArea(edges: .bottom)
                .opacity(page == .map ? 1 : 0)
                .allowsHitTesting(page == .map)

                if page == .properties {
                    WorldPropertiesView(save: $save)
                        .frame(maxWidth: 740)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color(uiColor: .systemGroupedBackground))
                        .transition(.opacity)
                } else if page == .progress {
                    WorldProgressView(save: $save)
                        .frame(maxWidth: 740)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color(uiColor: .systemGroupedBackground))
                        .transition(.opacity)
                }
            }
            .animation(.snappy(duration: 0.22), value: page)
            .navigationTitle(save.name.isEmpty ? session.fileName : save.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Picker("页面", selection: $page) {
                        ForEach(Page.allCases) { item in
                            Text(item.title).tag(item)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 220)
                }
                EditorToolbarContent(
                    session: session,
                    showCloseButton: false,
                    inspectorPresented: page == .map ? $inspectorPresented : nil
                )
            }
        }
        .inspector(isPresented: Binding(
            get: { page == .map && inspectorPresented },
            set: { inspectorPresented = $0 }
        )) {
            chestInspector
                .inspectorColumnWidth(min: 310, ideal: 344, max: 390)
        }
    }

    private var compactLayout: some View {
        NavigationStack {
            ZStack {
                ZStack(alignment: .bottom) {
                    WorldMap(
                        save: save,
                        selected: $selected,
                        focusTrigger: focusTrigger,
                        compactControls: true,
                        bottomInset: 88,
                        editTerrain: { point in terrainOrigin = point; terrainPresented = true }
                    )
                    .ignoresSafeArea(edges: .bottom)

                    GlassEffectContainer(spacing: 12) {
                        compactBottomBar
                    }
                    .padding(.horizontal, 14)
                    .padding(.bottom, 12)
                    .animation(.spring(duration: 0.34, bounce: 0.14), value: selected)
                }
                .opacity(page == .map ? 1 : 0)
                .allowsHitTesting(page == .map)

                if page == .properties {
                    WorldPropertiesView(save: $save)
                        .transition(.opacity)
                } else if page == .progress {
                    WorldProgressView(save: $save)
                        .transition(.opacity)
                }
            }
            .animation(.snappy(duration: 0.22), value: page)
            .navigationTitle(save.name.isEmpty ? session.fileName : save.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Picker("页面", selection: $page) {
                        ForEach(Page.allCases) { item in
                            Text(item.title).tag(item)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 176)
                }
                EditorToolbarContent(session: session, showCloseButton: true)
            }
        }
        .sheet(isPresented: $showingChestSearch) {
            NavigationStack {
                chestSearchList { id, edit in
                    selected = id
                    focusTrigger += 1
                    showingChestSearch = false
                    if edit { openedChest = id }
                }
                .navigationTitle("宝箱索引")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("完成") { showingChestSearch = false }
                    }
                }
            }
            .presentationDetents([.medium, .large])
        }
        .sheet(item: Binding(
            get: { openedChest.flatMap { save.chests.indices.contains($0) ? save.chests[$0] : nil } },
            set: { openedChest = $0?.id }
        )) { box in
            if save.chests.indices.contains(box.id) {
                ChestEditorSheet(box: $save.chests[box.id], compass: save.compassLocation(x: box.x, y: box.y)) {
                    openedChest = nil
                    selected = box.id
                    focusTrigger += 1
                }
            }
        }
    }

    @ViewBuilder
    private var compactBottomBar: some View {
        if let selected, save.chests.indices.contains(selected) {
            let box = save.chests[selected]
            let previewItems = box.items.filter { $0.id > 0 }.prefix(5)
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(box.label)
                            .font(.headline)
                            .lineLimit(1)
                        Text("\(save.compassLocation(x: box.x, y: box.y)) · \(box.items.filter { $0.id > 0 }.count) 件物品")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("编辑") {
                        openedChest = box.id
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    Button("关闭", systemImage: "xmark") {
                        withAnimation(.snappy(duration: 0.22)) {
                            self.selected = nil
                        }
                    }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .frame(width: 28, height: 28)
                }
                if !previewItems.isEmpty {
                    HStack(spacing: 6) {
                        ForEach(Array(previewItems.enumerated()), id: \.offset) { _, item in
                            ItemIcon(id: item.id)
                                .frame(width: 26, height: 26)
                                .padding(4)
                                .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                        }
                    }
                }
            }
            .padding(14)
            .glassEffect(.regular, in: .rect(cornerRadius: 20))
            .glassEffectID("worldBottomHUD", in: hudNamespace)
        } else {
            Button {
                showingChestSearch = true
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                    Text("搜索 \(save.chests.count) 个宝箱或物品...")
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 13)
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .glassEffect(.regular, in: .capsule)
            .glassEffectID("worldBottomHUD", in: hudNamespace)
        }
    }

    private func chestSearchList(onPick: @escaping (Int, Bool) -> Void) -> some View {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let results = term.isEmpty ? save.chests : save.chests.filter { box in
            box.label.localizedCaseInsensitiveContains(term) || box.items.contains { matches($0, term) }
        }
        return VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("物品名、ID 或宝箱名", text: $query)
                    .autocorrectionDisabled()
                if !query.isEmpty {
                    Button("清除", systemImage: "xmark.circle.fill") { query = "" }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.plain)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(.quaternary.opacity(0.75), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .padding(.horizontal, 12)
            .padding(.vertical, 8)

            if results.isEmpty {
                ContentUnavailableView("没有匹配的宝箱", systemImage: "shippingbox")
                    .frame(maxHeight: .infinity)
            } else {
                List {
                    Section("\(results.count) 个宝箱") {
                        ForEach(results) { box in
                            let isSelected = selected == box.id
                            let itemCount = box.items.filter { $0.id > 0 }.count
                            HStack(spacing: 8) {
                                Button {
                                    onPick(box.id, false)
                                } label: {
                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack {
                                            Text(box.label)
                                                .font(.subheadline.weight(.semibold))
                                                .foregroundStyle(.primary)
                                                .lineLimit(1)
                                            Spacer()
                                            Text("\(itemCount)/\(box.items.count)")
                                                .font(.caption2.monospacedDigit())
                                                .foregroundStyle(.secondary)
                                        }
                                        Text(save.compassLocation(x: box.x, y: box.y))
                                            .font(.caption.monospacedDigit())
                                            .foregroundStyle(.secondary)
                                        if !term.isEmpty {
                                            let hits = box.items.filter { matches($0, term) }
                                            if !hits.isEmpty {
                                                Text(hits.map { "\(GameCatalog.itemName($0.id)) ×\($0.stack)" }.joined(separator: "、"))
                                                    .font(.caption)
                                                    .foregroundStyle(Color.accentColor)
                                                    .lineLimit(2)
                                            }
                                        }
                                    }
                                    .padding(.vertical, 2)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)

                                if !isWide {
                                    Button("直接编辑", systemImage: "pencil.circle") {
                                        onPick(box.id, true)
                                    }
                                    .labelStyle(.iconOnly)
                                    .buttonStyle(.borderless)
                                    .foregroundStyle(Color.accentColor)
                                }
                            }
                            .listRowBackground(isSelected ? Color.accentColor.opacity(0.14) : nil)
                        }
                    }
                }
                .listStyle(.insetGrouped)
            }
        }
    }

    @ViewBuilder
    private var chestInspector: some View {
        NavigationStack {
            Group {
                if let selected, save.chests.indices.contains(selected) {
                    let box = save.chests[selected]
                    ChestInspectorView(
                        box: $save.chests[selected],
                        compass: save.compassLocation(x: box.x, y: box.y)
                    ) {
                        focusTrigger += 1
                    }
                    .id(selected)
                } else {
                    ContentUnavailableView(
                        "选择宝箱",
                        systemImage: "shippingbox",
                        description: Text("点选地图上的金色标记，或从左侧列表中选择宝箱查看内容。")
                    )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(uiColor: .systemGroupedBackground))
        }
    }

    private func matches(_ item: GameItem, _ term: String) -> Bool {
        item.id > 0 && (
            String(item.id) == term ||
            GameCatalog.itemName(item.id).localizedCaseInsensitiveContains(term) ||
            GameCatalog.englishName(item.id).localizedCaseInsensitiveContains(term)
        )
    }
}

private struct ChestInspectorView: View {
    @Binding var box: WorldChest
    let compass: String
    let locate: () -> Void
    @State private var selectedSlot: Int?
    @Namespace private var slotCursor

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 10) {
                    TextField("宝箱名称", text: $box.name)
                        .textFieldStyle(.roundedBorder)
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Label(compass, systemImage: "safari")
                                .font(.caption.weight(.medium).monospacedDigit())
                            Text(box.coordinate)
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("定位", systemImage: "scope", action: locate)
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                    }
                }
                .padding(12)
                .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                HStack {
                    Text("宝箱物品")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("\(box.items.filter { $0.id > 0 }.count) / \(box.items.count)")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .contentTransition(.numericText())
                }

                LazyVGrid(columns: Array(repeating: GridItem(.fixed(48), spacing: 6), count: 5), spacing: 6) {
                    ForEach(box.items.indices, id: \.self) { index in
                        ItemSlot(
                            item: $box.items[index],
                            stackable: true,
                            allowsFavorite: false,
                            selected: selectedSlot == index,
                            size: 48,
                            selectionNamespace: slotCursor
                        ) {
                            withAnimation(.spring(duration: 0.25, bounce: 0.16)) {
                                selectedSlot = index
                            }
                        }
                    }
                }

                if let slot = selectedSlot, box.items.indices.contains(slot) {
                    Divider()
                    SlotInspectorPanel(
                        title: "槽位 #\(slot + 1)",
                        item: $box.items[slot],
                        stackable: true,
                        allowsFavorite: false,
                        embedded: true
                    )
                    .id(slot)
                } else {
                    Text("点选上方任意格子即可在此原地编辑物品、数量与词缀。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.top, 4)
                }
            }
            .padding(16)
        }
    }
}

private struct ChestEditorSheet: View {
    @Binding var box: WorldChest
    let compass: String
    let locate: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 10) {
                        TextField("宝箱名称", text: $box.name)
                            .textFieldStyle(.roundedBorder)
                        Button("定位", systemImage: "scope", action: locate)
                            .buttonStyle(.bordered)
                    }
                    HStack {
                        Text("\(compass) (\(box.coordinate))")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text("共 \(box.items.filter { $0.id > 0 }.count) / \(box.items.count) 格")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .contentTransition(.numericText())
                    }
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 5), spacing: 8) {
                        ForEach(box.items.indices, id: \.self) { index in
                            ItemSlot(
                                item: $box.items[index],
                                allowsFavorite: false,
                                size: 54
                            )
                        }
                    }
                }
                .padding(16)
            }
            .navigationTitle(box.label)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

private struct WorldPropertiesView: View {
    @Binding var save: WorldSave
    @State private var presetTrigger = 0

    private var clock: String {
        let seconds = Int(min(max(save.time, 0), 54000)) + (save.daytime ? 16200 : 70200)
        return String(format: "%02d:%02d", seconds / 3600 % 24, seconds / 60 % 60)
    }

    private var skyTint: Color {
        if save.daytime {
            if save.eclipse { return .orange }
            if save.time < 9000 || save.time > 45000 { return .orange }
            return .cyan
        } else {
            return save.bloodMoon ? .red : .indigo
        }
    }

    private var skySymbol: String {
        if save.daytime {
            return save.eclipse ? "sun.max.trianglebadge.exclamationmark" : "sun.max.fill"
        }
        return save.bloodMoon ? "moon.circle.fill" : "moon.stars.fill"
    }

    var body: some View {
        Form {
            Section("世界信息") {
                LabeledContent("名称") {
                    TextField("世界名称", text: $save.name)
                        .multilineTextAlignment(.trailing)
                }
                Picker("难度", selection: $save.mode) {
                    Text("经典").tag(0)
                    Text("专家").tag(1)
                    Text("大师").tag(2)
                    Text("旅途").tag(3)
                }
                LabeledContent("种子", value: save.seed)
                    .textSelection(.enabled)
                LabeledContent("尺寸", value: "\(save.width) × \(save.height)")
                LabeledContent("邪恶群落") {
                    Text(save.crimson ? "猩红之地" : "腐化之地")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background((save.crimson ? Color.red : Color.purple).opacity(0.15), in: Capsule())
                        .foregroundStyle(save.crimson ? .red : .purple)
                }
                WorldCoordinateField(title: "出生点 X", value: $save.spawnX, limit: save.width)
                WorldCoordinateField(title: "出生点 Y", value: $save.spawnY, limit: save.height)
                LabeledContent("世界 ID", value: String(save.worldID))
                    .monospacedDigit()
            }
            WorldRecordLinks(save: $save, progress: false)
            Section("时间与天象") {
                Picker("时段", selection: Binding(get: { save.daytime }, set: { day in
                    setTime(day: day, time: min(max(save.time, 0), day ? 53999 : 32399))
                })) {
                    Text("白天").tag(true)
                    Text("夜晚").tag(false)
                }
                .pickerStyle(.segmented)

                VStack(spacing: 10) {
                    HStack {
                        Label(
                            save.daytime ? (save.eclipse ? "日食" : "白昼时间") : (save.bloodMoon ? "血月" : "夜间时间"),
                            systemImage: skySymbol
                        )
                        .foregroundStyle(skyTint)
                        .contentTransition(.symbolEffect(.replace))
                        Spacer()
                        Text(clock)
                            .font(.title3.weight(.semibold).monospacedDigit())
                            .contentTransition(.numericText())
                    }
                    Slider(value: $save.time, in: 0...(save.daytime ? 53999 : 32399), step: 60)
                        .tint(skyTint)
                    HStack(spacing: 8) {
                        presetButton("黎明", day: true, time: 0)
                        presetButton("正午", day: true, time: 27000)
                        presetButton("黄昏", day: false, time: 0)
                        presetButton("午夜", day: false, time: 16200)
                    }
                }
                .padding(10)
                .background(
                    LinearGradient(
                        colors: [skyTint.opacity(0.14), skyTint.opacity(0.03)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                )
                .animation(.smooth(duration: 0.35), value: skyTint)
                .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))

                Picker("月相", selection: $save.moonPhase) {
                    let phases = ["满月", "亏凸月", "下弦月", "残月", "新月", "娥眉月", "上弦月", "盈凸月"]
                    ForEach(phases.indices, id: \.self) { index in
                        Text(phases[index]).tag(index)
                    }
                }
                if save.daytime {
                    Toggle("日食", isOn: $save.eclipse)
                } else {
                    Toggle("血月", isOn: $save.bloodMoon)
                }
            }
        }
        .sensoryFeedback(.selection, trigger: presetTrigger)
    }

    private func setTime(day: Bool, time: Double) {
        var updated = save
        updated.daytime = day
        updated.time = time
        if day { updated.bloodMoon = false } else { updated.eclipse = false }
        withAnimation(.snappy(duration: 0.28)) { save = updated }
    }

    private func presetButton(_ title: String, day: Bool, time: Double) -> some View {
        Button(title) {
            presetTrigger += 1
            setTime(day: day, time: time)
        }
        .buttonStyle(.bordered)
        .controlSize(.mini)
        .frame(maxWidth: .infinity)
    }
}

private struct WorldProgressView: View {
    @Binding var save: WorldSave

    var body: some View {
        Form {
            WorldRecordLinks(save: $save, progress: true)
            bossSection("困难模式前", ids: [10, 0, 1, 3, 2, 17])
            Section {
                Toggle("困难模式（血肉墙）", isOn: $save.hardmode)
            } footer: {
                Text("只更改困难模式标记，不会生成神圣与邪恶地形，也不会还原已有地形。")
            }
            bossSection("困难模式", ids: [16, 5, 4, 6, 8, 9, 11, 15, 13, 14])
            bossSection("事件", ids: [12])
        }
    }

    private func bossSection(_ title: String, ids: [Int]) -> some View {
        let done = ids.filter { save.defeated[$0] }.count
        return Section {
            ForEach(ids, id: \.self) { i in
                Toggle(WorldSave.bosses[i], isOn: Binding(get: { save.defeated[i] }, set: { value in
                    var flags = save.defeated
                    flags[i] = value
                    if (4...6).contains(i) { flags[7] = flags[4...6].contains(true) }
                    save.defeated = flags
                }))
            }
        } header: {
            HStack {
                Text(title)
                Spacer()
                Text("\(done) / \(ids.count)")
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }
        }
    }
}
