import SwiftUI

enum PlayerSection: String, CaseIterable, Identifiable, Hashable {
    case overview
    case inventory
    case gear
    case upgrades
    case buffs
    case research

    var id: String { rawValue }

    var title: String {
        switch self {
        case .overview: "概览与外观"
        case .inventory: "背包与仓库"
        case .gear: "装备与套装"
        case .upgrades: "永久增益"
        case .buffs: "状态效果"
        case .research: "旅途研究"
        }
    }

    var symbol: String {
        switch self {
        case .overview: "person.crop.rectangle"
        case .inventory: "backpack"
        case .gear: "tshirt"
        case .upgrades: "sparkles"
        case .buffs: "bolt.heart"
        case .research: "books.vertical"
        }
    }

    var supportsInspector: Bool {
        self == .inventory || self == .gear
    }
}

enum PlayerCompactTab: Int, CaseIterable, Identifiable {
    case overview
    case inventory
    case gear
    case progress

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .overview: "概览"
        case .inventory: "背包"
        case .gear: "装备"
        case .progress: "进度"
        }
    }

    var symbol: String {
        switch self {
        case .overview: "person.crop.rectangle"
        case .inventory: "backpack"
        case .gear: "tshirt"
        case .progress: "sparkles"
        }
    }
}

struct PlayerEditor: View {
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Binding var save: PlayerSave
    let session: EditorSession
    var initialLocation: String? = nil
    @State private var appliedLocation = false
    @State private var searching = false
    @State private var storagePage = 0
    @State private var gearPage: Int?
    @State private var focus = UUID()
    @State private var section: PlayerSection = .inventory
    @State private var compactTab: PlayerCompactTab = .inventory
    @State private var selectedSlot: PlayerSlotTarget?
    @State private var inspectorPresented = false
    @Namespace private var slotCursor

    private var isWide: Bool { sizeClass == .regular }

    var body: some View {
        Group {
            if isWide {
                wideLayout
            } else {
                compactLayout
            }
        }
        .sheet(isPresented: $searching) {
            PlayerItemSearch(items: save.heldItems, locate: locate)
        }
        .onAppear {
            guard !appliedLocation, let initialLocation else { return }
            appliedLocation = true
            if let hit = save.heldItems.first(where: { $0.location == initialLocation }) { locate(hit) }
        }
        .onChange(of: section) { _, next in
            if !next.supportsInspector {
                selectedSlot = nil
                inspectorPresented = false
            }
        }
    }

    private func locate(_ hit: PlayerItemHit) {
        searching = false
        selectedSlot = hit.id
        section = hit.id.stackable ? .inventory : .gear
        compactTab = hit.id.stackable ? .inventory : .gear
        switch hit.id {
        case .inventory: storagePage = 0
        case .bank(let bank, _): storagePage = bank + 1
        case .outfit(let index, _): gearPage = index == 0 ? save.active : index - 1
        case .accessory: break
        }
        focus = UUID()
        inspectorPresented = isWide
    }

    @ToolbarContentBuilder
    private var searchButton: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) { CopyFromPlayerButton(save: $save) }
        ToolbarItem(placement: .primaryAction) {
            Button("查找持有物品", systemImage: "magnifyingglass") { searching = true }
        }
    }

    private var wideLayout: some View {
        NavigationSplitView {
            List(selection: Binding<PlayerSection?>(get: { section }, set: { if let value = $0 { section = value } })) {
                Section {
                    PlayerSidebarHeader(save: save)
                        .listRowInsets(EdgeInsets(top: 6, leading: 6, bottom: 6, trailing: 6))
                        .listRowBackground(Color.clear)
                }
                Section("人物") {
                    sidebarRow(.overview)
                }
                Section("物品") {
                    sidebarRow(.inventory)
                    sidebarRow(.gear)
                }
                Section("进度") {
                    sidebarRow(.upgrades)
                    sidebarRow(.buffs)
                    sidebarRow(.research)
                }
            }
            .listStyle(.sidebar)
            #if !targetEnvironment(macCatalyst)
            .navigationTitle("人物")
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("存档库", systemImage: "chevron.backward", action: session.close)
                        .keyboardShortcut("w", modifiers: .command)
                }
            }
            .navigationSplitViewColumnWidth(min: 220, ideal: 248, max: 290)
        } detail: {
            wideDetailContent
                .navigationTitle(save.name.isEmpty ? session.fileName : save.name)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    searchButton
                    EditorToolbarContent(
                        session: session,
                        showCloseButton: false,
                        inspectorPresented: section.supportsInspector ? $inspectorPresented : nil
                    )
                }
        }
        .inspector(isPresented: Binding(
            get: { section.supportsInspector && inspectorPresented },
            set: { inspectorPresented = $0 }
        )) {
            inspectorContent
                .inspectorColumnWidth(min: 270, ideal: 310, max: 360)
        }
    }

    private func sidebarRow(_ item: PlayerSection) -> some View {
        Label(item.title, systemImage: item.symbol)
            .tag(item)
    }

    private var compactLayout: some View {
        TabView(selection: $compactTab) {
            compactTabContent(PlayerCompactTab.overview.title) {
                PlayerOverviewView(save: $save, wide: false)
            }
            .tabItem { Label(PlayerCompactTab.overview.title, systemImage: PlayerCompactTab.overview.symbol) }
            .tag(PlayerCompactTab.overview)

            compactTabContent(PlayerCompactTab.inventory.title) {
                PlayerInventoryView(save: $save, page: $storagePage, focus: focus, wide: false, selectedSlot: selectedSlot, cursorNamespace: nil, onSelect: nil)
            }
            .tabItem { Label(PlayerCompactTab.inventory.title, systemImage: PlayerCompactTab.inventory.symbol) }
            .tag(PlayerCompactTab.inventory)

            compactTabContent(PlayerCompactTab.gear.title) {
                PlayerGearView(save: $save, selection: $gearPage, focus: focus, wide: false, selectedSlot: selectedSlot, cursorNamespace: nil, onSelect: nil)
            }
            .tabItem { Label(PlayerCompactTab.gear.title, systemImage: PlayerCompactTab.gear.symbol) }
            .tag(PlayerCompactTab.gear)

            compactTabContent(PlayerCompactTab.progress.title) {
                PlayerProgressView(save: $save)
            }
            .tabItem { Label(PlayerCompactTab.progress.title, systemImage: PlayerCompactTab.progress.symbol) }
            .tag(PlayerCompactTab.progress)
        }
    }

    private func compactTabContent<Content: View>(_ subtitle: String, @ViewBuilder content: () -> Content) -> some View {
        NavigationStack {
            content()
                .navigationTitle(save.name.isEmpty ? session.fileName : save.name)
                .navigationSubtitle(subtitle)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    searchButton
                    EditorToolbarContent(session: session, showCloseButton: true)
                }
        }
    }

    @ViewBuilder
    private var wideDetailContent: some View {
        switch section {
        case .overview:
            PlayerOverviewView(save: $save, wide: true)
        case .inventory:
            PlayerInventoryView(save: $save, page: $storagePage, focus: focus, wide: true, selectedSlot: selectedSlot, cursorNamespace: slotCursor) { target in
                withAnimation(.spring(duration: 0.28, bounce: 0.16)) {
                    selectedSlot = target
                    inspectorPresented = true
                }
            }
        case .gear:
            PlayerGearView(save: $save, selection: $gearPage, focus: focus, wide: true, selectedSlot: selectedSlot, cursorNamespace: slotCursor, onSelect: { target in
                withAnimation(.spring(duration: 0.28, bounce: 0.16)) {
                    selectedSlot = target
                    inspectorPresented = true
                }
            }, onOutfitChange: {
                if case .outfit = selectedSlot {
                    selectedSlot = nil
                    inspectorPresented = false
                }
            })
        case .upgrades:
            PlayerUpgradesList(save: $save)
        case .buffs:
            PlayerBuffs(save: $save)
        case .research:
            PlayerResearch(save: $save)
        }
    }

    @ViewBuilder
    private var inspectorContent: some View {
        NavigationStack {
            Group {
                if let target = selectedSlot, let binding = itemBinding(for: target) {
                    SlotInspectorPanel(
                        title: inspectorTitle(for: target),
                        item: binding,
                        stackable: target.stackable,
                        allowsFavorite: target.allowsFavorite(version: save.version)
                    )
                    .id(target)
                } else {
                    ContentUnavailableView(
                        "选择槽位",
                        systemImage: "square.grid.2x2",
                        description: Text("点击任意物品槽，即可在右侧直接编辑物品、数量与词缀。")
                    )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(uiColor: .systemGroupedBackground))
        }
    }

    private func inspectorTitle(for target: PlayerSlotTarget) -> String {
        if case .outfit(let outfitIndex, _) = target {
            let setNumber = outfitIndex == 0 ? save.active + 1 : outfitIndex
            return "套装 \(setNumber) · \(target.title)"
        }
        return target.title
    }

    private func itemBinding(for target: PlayerSlotTarget) -> Binding<GameItem>? {
        switch target {
        case .inventory(let index):
            guard save.inventory.indices.contains(index) else { return nil }
            return $save.inventory[index]
        case .bank(let bank, let index):
            guard save.banks.indices.contains(bank), save.banks[bank].indices.contains(index) else { return nil }
            return $save.banks[bank][index]
        case .outfit(let outfit, let index):
            guard save.outfits.indices.contains(outfit), save.outfits[outfit].indices.contains(index) else { return nil }
            return $save.outfits[outfit][index]
        case .accessory(let index):
            guard save.accessories.indices.contains(index) else { return nil }
            return $save.accessories[index]
        }
    }
}

private struct PlayerSidebarHeader: View {
    let save: PlayerSave

    private var difficultyLabel: String {
        switch save.difficulty {
        case 0: "经典"
        case 1: "中核"
        case 2: "硬核"
        case 3: "旅途"
        default: "未知"
        }
    }

    private var difficultyTint: Color {
        switch save.difficulty {
        case 1: .orange
        case 2: .red
        case 3: .purple
        default: .teal
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                PlayerPortrait(save: save, scale: 1.55)
                VStack(alignment: .leading, spacing: 6) {
                    Text(save.name)
                        .font(.headline)
                        .lineLimit(2)
                    HStack(spacing: 6) {
                        Text(difficultyLabel)
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(difficultyTint.opacity(0.16), in: Capsule())
                            .foregroundStyle(difficultyTint)
                        Text("v\(save.version)")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
            }
            VStack(spacing: 6) {
                statBar(symbol: "heart.fill", tint: .pink, value: save.life, maxValue: save.maxLife)
                statBar(symbol: "star.fill", tint: .blue, value: save.mana, maxValue: save.maxMana)
            }
        }
        .padding(12)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func statBar(symbol: String, tint: Color, value: Int, maxValue: Int) -> some View {
        let ratio = maxValue > 0 ? min(1, max(0, Double(value) / Double(maxValue))) : 0
        return HStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.caption2)
                .foregroundStyle(tint)
                .frame(width: 14)
            ProgressView(value: ratio)
                .tint(tint)
                .animation(.snappy(duration: 0.3), value: ratio)
            Text("\(value)/\(maxValue)")
                .font(.caption2.monospacedDigit())
                .contentTransition(.numericText())
                .foregroundStyle(.secondary)
                .frame(minWidth: 56, alignment: .trailing)
        }
    }
}

private struct PlayerOverviewView: View {
    @Binding var save: PlayerSave
    let wide: Bool

    var body: some View {
        ScrollView {
            if wide {
                HStack(alignment: .top, spacing: 20) {
                    PlayerStatsPanel(save: $save)
                        .frame(maxWidth: .infinity)
                    PlayerAppearancePanel(save: $save)
                        .frame(maxWidth: .infinity)
                }
                .padding(20)
                .frame(maxWidth: 1080)
                .frame(maxWidth: .infinity)
            } else {
                VStack(spacing: 20) {
                    PlayerStatsPanel(save: $save)
                    PlayerAppearancePanel(save: $save)
                }
                .padding(16)
            }
        }
        .background(Color(uiColor: .systemGroupedBackground))
    }
}

private struct PlayerStatsPanel: View {
    @Binding var save: PlayerSave
    @State private var presetFeedback = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("基础属性")
                .font(.headline)
            VStack(spacing: 0) {
                row("名称") {
                    TextField("人物名", text: $save.name)
                        .multilineTextAlignment(.trailing)
                }
                Divider().padding(.leading, 16)
                row("难度") {
                    Picker("难度", selection: $save.difficulty) {
                        Text("经典").tag(0)
                        Text("中核").tag(1)
                        Text("硬核").tag(2)
                        Text("旅途").tag(3)
                    }
                    .labelsHidden()
                }
            }
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            Text("最多 20 个 UTF-16 编码单元。修改人物名会保留原文件名。")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 4)

            Text("生命与魔力")
                .font(.headline)
                .padding(.top, 4)
            VStack(spacing: 0) {
                numberRow("当前生命", tint: .pink, value: $save.life)
                Divider().padding(.leading, 16)
                numberRow("生命上限", tint: .pink, value: $save.maxLife)
                Divider().padding(.leading, 16)
                numberRow("当前魔力", tint: .blue, value: $save.mana)
                Divider().padding(.leading, 16)
                numberRow("魔力上限", tint: .blue, value: $save.maxMana)
                Divider().padding(.leading, 16)
                HStack(spacing: 8) {
                    Text("快捷预设")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("400 血") {
                        presetFeedback += 1
                        var updated = save
                        updated.maxLife = 400
                        updated.life = 400
                        withAnimation(.snappy(duration: 0.25)) { save = updated }
                    }
                    Button("500 血") {
                        presetFeedback += 1
                        var updated = save
                        updated.maxLife = 500
                        updated.life = 500
                        withAnimation(.snappy(duration: 0.25)) { save = updated }
                    }
                    Button("200 蓝") {
                        presetFeedback += 1
                        var updated = save
                        updated.maxMana = 200
                        updated.mana = 200
                        withAnimation(.snappy(duration: 0.25)) { save = updated }
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
            }
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))

            Text("统计数据")
                .font(.headline)
                .padding(.top, 4)
            VStack(spacing: 0) {
                numberRow("游戏时长（秒）", tint: .secondary, value: $save.playedSeconds)
                Divider().padding(.leading, 16)
                numberRow("高尔夫积分", tint: .secondary, value: $save.golf)
                Divider().padding(.leading, 16)
                numberRow("完成钓鱼任务", tint: .secondary, value: $save.fishing)
                Divider().padding(.leading, 16)
                numberRow("待收税款（铜币）", tint: .secondary, value: $save.tax)
                Divider().padding(.leading, 16)
                numberRow("环境死亡次数", tint: .secondary, value: $save.pveDeaths)
                Divider().padding(.leading, 16)
                numberRow("对战死亡次数", tint: .secondary, value: $save.pvpDeaths)
            }
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            if save.difficulty == 3 {
                Text("旅途能力").font(.headline).padding(.top, 4)
                VStack(spacing: 12) {
                    Toggle("无敌模式", isOn: $save.godMode)
                    Toggle("扩大放置范围", isOn: $save.farPlacement)
                    Divider()
                    JourneySpawnSlider(save: $save)
                }
                .padding(16)
                .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
            }
        }
        .sensoryFeedback(.selection, trigger: presetFeedback)
    }

    private func row<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        HStack {
            Text(title)
            Spacer()
            content()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private func numberRow(_ title: String, tint: Color, value: Binding<Int>) -> some View {
        HStack {
            Text(title)
            Spacer()
            TextField(title, value: value, format: .number.grouping(.never))
                .keyboardType(.numberPad)
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
                .foregroundStyle(tint == .secondary ? .primary : tint)
                .frame(maxWidth: 120)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}

private struct PlayerInventoryView: View {
    @Binding var save: PlayerSave
    @Binding var page: Int
    let focus: UUID
    let wide: Bool
    let selectedSlot: PlayerSlotTarget?
    let cursorNamespace: Namespace.ID?
    let onSelect: ((PlayerSlotTarget) -> Void)?
    private let banks = ["猪猪储蓄罐", "保险箱", "护卫熔炉", "虚空保险库"]
    private let shortBanks = ["猪猪", "保险箱", "熔炉", "虚空"]
    @State private var clipboard: StorageClipboard?
    @State private var pending: StorageAction?
    @State private var warning: String?
    @Namespace private var pillNamespace

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    storagePills
                    storageTools

                    if page == 0 {
                        backpackContent
                            .transition(.opacity)
                    } else {
                        bankContent(page - 1)
                            .transition(.opacity)
                    }
                }
                .animation(.snappy(duration: 0.22), value: page)
                .padding(wide ? 20 : 16)
                .frame(maxWidth: wide ? 860 : .infinity, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .task(id: focus) {
                if let selectedSlot {
                    await Task.yield()
                    proxy.scrollTo(selectedSlot, anchor: .center)
                }
            }
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .onChange(of: save.version) { clipboard = nil }
    }

    private var storageTools: some View {
        let title = page == 0 ? "主背包" : banks[page - 1]
        return HStack {
            if let clipboard {
                Text("\(clipboard.source == nil ? "已复制" : "待移动") · \(GameCatalog.itemName(clipboard.item.id))")
                    .lineLimit(1)
                Button("取消") { self.clipboard = nil }
            } else {
                Text("长按槽位可复制或移动").foregroundStyle(.secondary)
            }
            Spacer()
            if page == 0 { PlayerPresetMenu(save: $save, page: nil) }
            Menu("整理", systemImage: "tray.full") {
                ForEach(StorageAction.allCases, id: \.self) { action in
                    Button(action.rawValue, role: action == .clear ? .destructive : nil) { pending = action }
                }
            }
        }
        .font(.subheadline)
        .confirmationDialog(title, isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }), titleVisibility: .visible, presenting: pending) { action in
            Button(action.rawValue, role: action == .clear ? .destructive : nil) {
                var updated = save
                updated.organize(action, page: page)
                if updated.banks != save.banks || updated.inventory != save.inventory { save = updated }
                clipboard = nil
            }
        } message: { _ in
            Text(page == 0 ? "仅处理主背包，跳过收藏、快捷栏、钱币和弹药。" : "仅处理当前仓库，跳过收藏物品。")
        }
        .alert("无法移动物品", isPresented: Binding(get: { warning != nil }, set: { if !$0 { warning = nil } })) {
            Button("好") {}
        } message: { Text(warning ?? "") }
    }

    private var storagePills: some View {
        let labels = ["背包"] + (wide ? banks : shortBanks)
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(labels.indices, id: \.self) { index in
                    let active = page == index
                    Button {
                        withAnimation(.snappy(duration: 0.22)) { page = index }
                    } label: {
                        Text(labels[index])
                            .font(.subheadline.weight(active ? .semibold : .regular))
                            .foregroundStyle(active ? .white : .primary)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7)
                            .background {
                                if active {
                                    Capsule()
                                        .fill(Color.accentColor)
                                        .matchedGeometryEffect(id: "storagePill", in: pillNamespace)
                                } else {
                                    Capsule()
                                        .fill(Color(uiColor: .secondarySystemGroupedBackground))
                                }
                            }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    @ViewBuilder
    private var backpackContent: some View {
        if wide {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 14) {
                    VStack(alignment: .leading, spacing: 14) {
                        hotbarAndMainBag(columns: 10, slotSize: 48, spacing: 5)
                    }
                    coinsAndAmmoVertical(slotSize: 48, spacing: 5)
                }
                VStack(alignment: .leading, spacing: 14) {
                    hotbarAndMainBag(columns: 10, slotSize: 46, spacing: 5)
                    coinsAndAmmoHorizontal(slotSize: 46, spacing: 5)
                }
                VStack(alignment: .leading, spacing: 14) {
                    hotbarAndMainBag(columns: 5, slotSize: 54, spacing: 6)
                    coinsAndAmmoHorizontal(slotSize: 54, spacing: 6)
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 16) {
                hotbarAndMainBag(columns: 5, slotSize: 54, spacing: 8)
                coinsAndAmmoVerticalCompact(slotSize: 54, spacing: 8)
            }
        }
    }

    private func coinsAndAmmoVerticalCompact(slotSize: CGFloat, spacing: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            slotCard("钱币") {
                fixedGrid(columns: 4, slotSize: slotSize, spacing: spacing) {
                    ForEach(50..<54, id: \.self) { index in
                        slot(
                            item: $save.inventory[index],
                            target: .inventory(index),
                            style: .coin,
                            size: slotSize
                        )
                    }
                }
            }
            slotCard("弹药") {
                fixedGrid(columns: 4, slotSize: slotSize, spacing: spacing) {
                    ForEach(54..<58, id: \.self) { index in
                        slot(
                            item: $save.inventory[index],
                            target: .inventory(index),
                            style: .ammo,
                            size: slotSize
                        )
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func hotbarAndMainBag(columns: Int, slotSize: CGFloat, spacing: CGFloat) -> some View {
        slotCard(columns == 10 ? "快捷栏" : "快捷栏 (1–0)") {
            fixedGrid(columns: columns, slotSize: slotSize, spacing: spacing) {
                ForEach(0..<10, id: \.self) { index in
                    slot(
                        item: $save.inventory[index],
                        target: .inventory(index),
                        style: .hotbar(index),
                        size: slotSize
                    )
                }
            }
        }
        slotCard("主背包") {
            fixedGrid(columns: columns, slotSize: slotSize, spacing: spacing) {
                ForEach(10..<50, id: \.self) { index in
                    slot(
                        item: $save.inventory[index],
                        target: .inventory(index),
                        style: .normal,
                        size: slotSize
                    )
                }
            }
        }
    }

    private func coinsAndAmmoVertical(slotSize: CGFloat, spacing: CGFloat) -> some View {
        slotCard("钱币 · 弹药") {
            HStack(spacing: spacing + 2) {
                VStack(spacing: spacing) {
                    Text("钱币").font(.caption2).foregroundStyle(.secondary)
                    ForEach(50..<54, id: \.self) { index in
                        slot(
                            item: $save.inventory[index],
                            target: .inventory(index),
                            style: .coin,
                            size: slotSize
                        )
                    }
                }
                VStack(spacing: spacing) {
                    Text("弹药").font(.caption2).foregroundStyle(.secondary)
                    ForEach(54..<58, id: \.self) { index in
                        slot(
                            item: $save.inventory[index],
                            target: .inventory(index),
                            style: .ammo,
                            size: slotSize
                        )
                    }
                }
            }
        }
    }

    private func coinsAndAmmoHorizontal(slotSize: CGFloat, spacing: CGFloat) -> some View {
        HStack(alignment: .top, spacing: 14) {
            slotCard("钱币") {
                fixedGrid(columns: 4, slotSize: slotSize, spacing: spacing) {
                    ForEach(50..<54, id: \.self) { index in
                        slot(
                            item: $save.inventory[index],
                            target: .inventory(index),
                            style: .coin,
                            size: slotSize
                        )
                    }
                }
            }
            slotCard("弹药") {
                fixedGrid(columns: 4, slotSize: slotSize, spacing: spacing) {
                    ForEach(54..<58, id: \.self) { index in
                        slot(
                            item: $save.inventory[index],
                            target: .inventory(index),
                            style: .ammo,
                            size: slotSize
                        )
                    }
                }
            }
        }
    }

    private func bankContent(_ bankIndex: Int) -> some View {
        Group {
            if wide {
                ViewThatFits(in: .horizontal) {
                    slotCard(banks[bankIndex]) {
                        fixedGrid(columns: 10, slotSize: 50, spacing: 6) {
                            bankSlots(bankIndex, size: 50)
                        }
                    }
                    slotCard(banks[bankIndex]) {
                        fixedGrid(columns: 5, slotSize: 54, spacing: 6) {
                            bankSlots(bankIndex, size: 54)
                        }
                    }
                }
            } else {
                slotCard(banks[bankIndex]) {
                    fixedGrid(columns: 5, slotSize: 54, spacing: 8) {
                        bankSlots(bankIndex, size: 54)
                    }
                }
            }
        }
        .id(bankIndex)
    }

    @ViewBuilder
    private func bankSlots(_ bankIndex: Int, size: CGFloat) -> some View {
        ForEach(0..<40, id: \.self) { index in
            slot(
                item: $save.banks[bankIndex][index],
                target: .bank(bankIndex, index),
                style: .normal,
                allowsFavorite: bankIndex == 3,
                size: size
            )
        }
    }

    private func slot(
        item: Binding<GameItem>,
        target: PlayerSlotTarget,
        style: SlotStyle,
        allowsFavorite: Bool = true,
        size: CGFloat
    ) -> some View {
        ItemSlot(
            item: item,
            style: style,
            stackable: true,
            allowsFavorite: allowsFavorite,
            selected: selectedSlot == target,
            size: size,
            selectionNamespace: cursorNamespace,
            onSelect: onSelect.map { handler in { handler(target) } },
            transferMenu: style == .coin || style == .ammo ? nil : StorageTransferMenu(
                target: target, item: item.wrappedValue, clipboard: $clipboard
            ) { transfer in
                do {
                    var updated = save
                    try updated.transfer(transfer.item, from: transfer.source, to: target)
                    save = updated
                    if transfer.source != nil { clipboard = nil }
                } catch {
                    warning = error.localizedDescription
                }
            }
        )
        .id(target)
    }

    private func slotCard<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
            content()
        }
        .padding(12)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func fixedGrid<Content: View>(columns: Int, slotSize: CGFloat, spacing: CGFloat, @ViewBuilder content: () -> Content) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(slotSize), spacing: spacing), count: columns), spacing: spacing) {
            content()
        }
    }
}

private struct PlayerGearView: View {
    @Binding var save: PlayerSave
    @Binding var selection: Int?
    let focus: UUID
    let wide: Bool
    let selectedSlot: PlayerSlotTarget?
    let cursorNamespace: Namespace.ID?
    let onSelect: ((PlayerSlotTarget) -> Void)?
    var onOutfitChange: (() -> Void)? = nil

    private let utilityNames = ["宠物", "光源宠物", "矿车", "坐骑", "钩爪"]

    var body: some View {
        let page = selection ?? save.active
        let outfitIndex = page == save.active ? 0 : page + 1
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Picker("套装", selection: Binding(get: { page }, set: { next in
                        if next != page {
                            selection = next
                            onOutfitChange?()
                        }
                    })) {
                        ForEach(0..<3, id: \.self) { id in
                            Text(id == save.active ? "套装 \(id + 1) · 当前" : "套装 \(id + 1)").tag(id)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(maxWidth: wide ? 440 : .infinity)
                    HStack(alignment: .top, spacing: 14) {
                        PlayerPortrait(save: save, scale: 1.8, page: page)
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("穿戴预览").font(.headline)
                                Spacer()
                                PlayerPresetMenu(save: $save, page: page)
                            }
                            let visible = (3..<10).compactMap { save.visibleItem(slot: $0, page: page) }
                            HStack(spacing: 3) {
                                ForEach(visible.indices, id: \.self) { i in
                                    ItemIcon(id: visible[i].id).frame(maxWidth: 28, maxHeight: 28)
                                }
                            }
                            Text("图标示意，时装优先。未模拟染料和动态效果。")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }

                    if wide {
                        ViewThatFits(in: .horizontal) {
                            HStack(alignment: .top, spacing: 18) {
                                gearTableCard(title: "盔甲", outfitIndex: outfitIndex, range: 0..<3)
                                    .frame(minWidth: 300)
                                gearTableCard(title: "共用装备", outfitIndex: nil, range: 0..<5)
                                    .frame(minWidth: 240)
                            }
                            VStack(spacing: 18) {
                                gearTableCard(title: "盔甲", outfitIndex: outfitIndex, range: 0..<3)
                                gearTableCard(title: "共用装备", outfitIndex: nil, range: 0..<5)
                            }
                        }
                        gearTableCard(title: "饰品", outfitIndex: outfitIndex, range: 3..<10)
                    } else {
                        gearTableCard(title: "盔甲", outfitIndex: outfitIndex, range: 0..<3)
                        gearTableCard(title: "饰品", outfitIndex: outfitIndex, range: 3..<10)
                        gearTableCard(title: "共用装备", outfitIndex: nil, range: 0..<5)
                    }
                }
                .padding(wide ? 20 : 16)
                .frame(maxWidth: wide ? 860 : .infinity, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .task(id: focus) {
                if let selectedSlot {
                    await Task.yield()
                    proxy.scrollTo(selectedSlot, anchor: .center)
                }
            }
        }
        .background(Color(uiColor: .systemGroupedBackground))
    }

    private func gearTableCard(title: String, outfitIndex: Int?, range: Range<Int>) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                if outfitIndex != nil {
                    HStack(spacing: 12) {
                        Text("装备").frame(width: 54)
                        Text("时装").frame(width: 54)
                        Text("染料").frame(width: 54)
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                } else {
                    HStack(spacing: 12) {
                        Text("装备").frame(width: 54)
                        Text("染料").frame(width: 54)
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }
            VStack(spacing: 10) {
                if let outfitIndex {
                    ForEach(range, id: \.self) { row in
                        HStack {
                            if row >= 3 {
                                let page = selection ?? save.active
                                let hidden = save.isHidden(row, page: page)
                                Button {
                                    save.setHidden(!hidden, slot: row, page: page)
                                } label: {
                                    Image(systemName: hidden ? "eye.slash" : "eye")
                                        .frame(width: 32, height: 40)
                                }
                                .accessibilityLabel(hidden ? "显示饰品" : "隐藏饰品")
                            }
                            Text(PlayerSlotTarget.slotName(row))
                                .font(.subheadline)
                            Spacer()
                            HStack(spacing: 12) {
                                outfitSlot(outfitIndex: outfitIndex, slotIndex: row, style: row < 3 ? .armor : .accessory)
                                outfitSlot(outfitIndex: outfitIndex, slotIndex: row + 10, style: .vanity)
                                outfitSlot(outfitIndex: outfitIndex, slotIndex: row + 20, style: .dye)
                            }
                        }
                        if row != range.upperBound - 1 {
                            Divider()
                        }
                    }
                } else {
                    ForEach(range, id: \.self) { row in
                        HStack {
                            if row < 2 {
                                let hidden = save.petHidden(row)
                                Button {
                                    save.setPetHidden(!hidden, index: row)
                                } label: {
                                    Image(systemName: hidden ? "eye.slash" : "eye")
                                        .frame(width: 32, height: 40)
                                }
                                .accessibilityLabel(hidden ? "显示\(utilityNames[row])" : "隐藏\(utilityNames[row])")
                            }
                            Text(utilityNames[row])
                                .font(.subheadline)
                            Spacer()
                            HStack(spacing: 12) {
                                accessorySlot(index: row * 2, style: .accessory)
                                accessorySlot(index: row * 2 + 1, style: .dye)
                            }
                        }
                        if row != range.upperBound - 1 {
                            Divider()
                        }
                    }
                }
            }
        }
        .padding(14)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .id(outfitIndex ?? -1)
    }

    private func outfitSlot(outfitIndex: Int, slotIndex: Int, style: SlotStyle) -> some View {
        let target = PlayerSlotTarget.outfit(outfitIndex, slotIndex)
        return ItemSlot(
            item: $save.outfits[outfitIndex][slotIndex],
            style: style,
            stackable: false,
            allowsFavorite: save.version >= 322,
            selected: selectedSlot == target,
            size: 54,
            selectionNamespace: cursorNamespace,
            onSelect: onSelect.map { handler in { handler(target) } }
        )
        .id(target)
    }

    private func accessorySlot(index: Int, style: SlotStyle) -> some View {
        let target = PlayerSlotTarget.accessory(index)
        return ItemSlot(
            item: $save.accessories[index],
            style: style,
            stackable: false,
            allowsFavorite: false,
            selected: selectedSlot == target,
            size: 54,
            selectionNamespace: cursorNamespace,
            onSelect: onSelect.map { handler in { handler(target) } }
        )
        .id(target)
    }
}

private struct PlayerItemSearch: View {
    @Environment(\.dismiss) private var dismiss
    let items: [PlayerItemHit]
    let locate: (PlayerItemHit) -> Void
    @State private var query = ""

    var body: some View {
        let key = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let matches = items.filter { hit in
            let id = hit.item.id
            if let number = Int(key) { return id == number }
            return key.isEmpty || GameCatalog.itemName(id).localizedCaseInsensitiveContains(key)
                || GameCatalog.englishName(id).localizedCaseInsensitiveContains(key)
                || hit.location.localizedCaseInsensitiveContains(key)
        }
        let groups = Dictionary(grouping: matches, by: { $0.item.id })
        NavigationStack {
            List(groups.keys.sorted(), id: \.self) { id in
                let hits = groups[id] ?? []
                Section("\(GameCatalog.itemName(id)) ×\(hits.reduce(0) { $0 + $1.item.stack })") {
                    ForEach(hits) { hit in
                        Button { locate(hit) } label: {
                            HStack {
                                ItemIcon(id: id).frame(width: 30, height: 30)
                                Text(hit.location)
                                Spacer()
                                Text("×\(hit.item.stack)").foregroundStyle(.secondary)
                                Image(systemName: "scope")
                            }
                        }
                    }
                }
            }
            .overlay { if matches.isEmpty { ContentUnavailableView.search(text: key) } }
            .searchable(text: $query, prompt: "中英文名、编号或位置")
            .navigationTitle("持有物品")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("关闭") { dismiss() } }
        }
    }
}

struct StorageClipboard {
    let item: GameItem
    let source: PlayerSlotTarget?
}

struct StorageTransferMenu: View {
    let target: PlayerSlotTarget
    let item: GameItem
    @Binding var clipboard: StorageClipboard?
    let perform: (StorageClipboard) -> Void

    var body: some View {
        if let clipboard, clipboard.source != target, item.id == 0 || clipboard.source != nil {
            let command = clipboard.source == nil ? "粘贴" : item.id == 0 ? "移动到这里" : "交换"
            Button("\(command) · \(GameCatalog.itemName(clipboard.item.id))", systemImage: "arrow.left.arrow.right") {
                perform(clipboard)
            }
        }
        if item.id > 0 {
            Button("复制", systemImage: "doc.on.doc") { clipboard = StorageClipboard(item: item, source: nil) }
            Button("移动或交换", systemImage: "arrow.right.square") {
                clipboard = StorageClipboard(item: item, source: target)
            }
        }
    }
}

private struct JourneySpawnSlider: View {
    @Binding var save: PlayerSave
    @State private var draft: Float?

    var body: some View {
        let value = draft ?? save.spawnSlider
        HStack {
            Text("刷怪倍率")
            Spacer()
            Text(value == 0 ? "关闭" : String(format: "%.2f×", PlayerSave.multiplier(value)))
                .monospacedDigit()
            Button("重置") { save.spawnSlider = 0.5 }
        }
        Slider(value: Binding(get: { draft ?? save.spawnSlider }, set: { draft = $0 }), in: 0...1, step: 0.01) { editing in
            if !editing, let draft {
                save.spawnSlider = draft
                self.draft = nil
            }
        }
        .accessibilityLabel("刷怪倍率")
    }
}
