import Foundation
import SwiftUI

struct PlayerProgressView: View {
    enum SubTab: Int, CaseIterable, Identifiable {
        case upgrades
        case buffs
        case research

        var id: Int { rawValue }
        var title: String {
            switch self {
            case .upgrades: "永久增益"
            case .buffs: "状态效果"
            case .research: "旅途研究"
            }
        }
    }

    @Binding var save: PlayerSave
    @State private var subTab: SubTab = .upgrades

    var body: some View {
        VStack(spacing: 0) {
            Picker("进度类别", selection: $subTab) {
                ForEach(SubTab.allCases) { tab in
                    Text(tab.title).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            switch subTab {
            case .upgrades:
                PlayerUpgradesList(save: $save)
            case .buffs:
                PlayerBuffs(save: $save)
            case .research:
                PlayerResearch(save: $save)
            }
        }
        .background(Color(uiColor: .systemGroupedBackground))
    }
}

struct PlayerUpgradesList: View {
    @Binding var save: PlayerSave
    private let names = [
        "恶魔之心",
        "已解锁火把神的恩宠",
        "自动转换生物群系火把",
        "工匠面包",
        "生命水晶（微光）",
        "神盾果",
        "奥术水晶",
        "银河珍珠",
        "软糖虫",
        "仙灵佳肴",
        "已击败撒旦军队"
    ]

    var body: some View {
        let enabledCount = save.upgrades.filter { $0 }.count
        List {
            Section {
                ForEach(names.indices, id: \.self) { index in
                    Toggle(names[index], isOn: Binding(
                        get: { save.upgrades[index] },
                        set: { enabled in
                            var upgrades = save.upgrades
                            upgrades[index] = enabled
                            if index == 1 && !enabled { upgrades[2] = false }
                            if index == 2 && enabled { upgrades[1] = true }
                            save.upgrades = upgrades
                        }
                    ))
                }
            } header: {
                Text("已解锁 \(enabledCount) / \(names.count)")
            }
        }
        .frame(maxWidth: 740)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(uiColor: .systemGroupedBackground))
    }
}

struct PlayerBuffs: View {
    @Binding var save: PlayerSave
    @State private var editing: Int?

    private var activeIndices: [Int] {
        save.buffs.indices.filter { save.buffs[$0].id > 0 }
    }

    var body: some View {
        List {
            Section {
                if activeIndices.isEmpty {
                    ContentUnavailableView(
                        "无生效状态",
                        systemImage: "bolt.heart",
                        description: Text("点下方按钮可添加增益或减益效果。")
                    )
                    .listRowBackground(Color.clear)
                } else {
                    ForEach(activeIndices, id: \.self) { index in
                        let buff = save.buffs[index]
                        Button { editing = index } label: {
                            HStack(spacing: 12) {
                                BuffIcon(id: buff.id)
                                    .frame(width: 32, height: 32)
                                Text(GameCatalog.buffName(buff.id))
                                    .foregroundStyle(.primary)
                                Spacer()
                                Text(durationText(buff.ticks))
                                    .font(.subheadline.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .swipeActions {
                            Button("移除", role: .destructive) { remove(index) }
                        }
                    }
                }
            } header: {
                Text("当前状态 (\(activeIndices.count) / \(save.buffs.count))")
            } footer: {
                Text("60 帧等于 1 秒。部分临时效果在游戏加载后会自动清除。")
            }
            Section {
                Button("添加状态效果", systemImage: "plus.circle") {
                    editing = save.buffs.firstIndex { $0.id == 0 }
                }
                .disabled(!save.buffs.contains { $0.id == 0 })
            }
        }
        .sheet(isPresented: Binding(get: { editing != nil }, set: { if !$0 { editing = nil } })) {
            if let index = editing {
                BuffEditor(buff: save.buffs[index], version: save.version) { value in
                    if let value {
                        save.buffs[index] = value
                    } else {
                        remove(index)
                    }
                    editing = nil
                }
            }
        }
        .frame(maxWidth: 740)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(uiColor: .systemGroupedBackground))
    }

    private func durationText(_ ticks: Int) -> String {
        let totalSeconds = ticks / 60
        if totalSeconds >= 3600 {
            return "\(totalSeconds / 3600) 时 \(totalSeconds % 3600 / 60) 分"
        }
        if totalSeconds >= 60 {
            return "\(totalSeconds / 60) 分 \(totalSeconds % 60) 秒"
        }
        return "\(totalSeconds) 秒"
    }

    private func remove(_ index: Int) {
        var list = save.buffs
        list.remove(at: index)
        list.append(PlayerBuff(id: 0, ticks: 0))
        save.buffs = list
    }
}

private struct BuffSearchKey: Equatable {
    let query: String
    let version: Int
}

private struct BuffEditor: View {
    @State var buff: PlayerBuff
    let version: Int
    let commit: (PlayerBuff?) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""
    @State private var matchedBuffs: [Int] = []

    private var trimmedSearch: String {
        search.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var displayedBuffs: [Int] {
        trimmedSearch.isEmpty ? GameCatalog.searchBuffs(query: "", version: version) : matchedBuffs
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    LabeledContent("持续帧数") {
                        TextField("帧", value: $buff.ticks, format: .number.grouping(.never))
                            .multilineTextAlignment(.trailing)
                            .keyboardType(.numberPad)
                            .monospacedDigit()
                    }
                    HStack(spacing: 10) {
                        Button("1 分钟") { buff.ticks = 3600 }
                        Button("10 分钟") { buff.ticks = 36000 }
                        Button("1 小时") { buff.ticks = 216000 }
                        Spacer()
                        if buff.id > 0 {
                            Button("移除", role: .destructive) { commit(nil) }
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
                ForEach(displayedBuffs, id: \.self) { id in
                    Button {
                        buff.id = id
                        if buff.ticks == 0 { buff.ticks = 3600 }
                    } label: {
                        HStack(spacing: 12) {
                            BuffIcon(id: id).frame(width: 30, height: 30)
                            Text(GameCatalog.buffName(id)).foregroundStyle(.primary)
                            Spacer()
                            if id == buff.id {
                                Image(systemName: "checkmark").foregroundStyle(Color.accentColor)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .searchable(text: $search, prompt: "效果名称或编号")
            .navigationTitle(buff.id == 0 ? "添加效果" : GameCatalog.buffName(buff.id))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { commit(buff) }
                        .disabled(buff.id == 0 || !(1...Int(Int32.max)).contains(buff.ticks))
                }
            }
            .task(id: BuffSearchKey(query: trimmedSearch, version: version)) {
                let currentQuery = trimmedSearch
                let currentVersion = version
                if currentQuery.isEmpty {
                    matchedBuffs = GameCatalog.searchBuffs(query: "", version: currentVersion)
                    return
                }
                try? await Task.sleep(for: .milliseconds(120))
                guard !Task.isCancelled else { return }
                let result = await Task.detached(priority: .userInitiated) {
                    GameCatalog.searchBuffs(query: currentQuery, version: currentVersion)
                }.value
                guard !Task.isCancelled else { return }
                matchedBuffs = result
            }
        }
        .presentationDetents([.medium, .large])
    }
}

private struct ResearchFilterKey: Equatable {
    let version: Int
    let query: String
    let filter: PlayerResearch.Filter
    let research: [String: Int]?
}

struct PlayerResearch: View {
    enum Filter: Int, CaseIterable, Identifiable {
        case all
        case incomplete
        case completed

        var id: Int { rawValue }
        var title: String {
            switch self {
            case .all: "全部"
            case .incomplete: "未完成"
            case .completed: "已完成"
            }
        }
    }

    @Binding var save: PlayerSave
    @State private var query = ""
    @State private var filter: Filter = .all
    @State private var confirmed = false
    @State private var allowNonJourneyEditing = false
    @State private var rows: [GameCatalog.ResearchEntry]
    @State private var loadedVersion: Int
    @State private var filteredRows: [GameCatalog.ResearchEntry]
    @State private var completedCount: Int
    @State private var searchedQuery = ""

    init(save: Binding<PlayerSave>) {
        self._save = save
        let version = save.wrappedValue.version
        let initialRows = GameCatalog.researchEntries(version: version)
        let research = save.wrappedValue.research
        self._rows = State(initialValue: initialRows)
        self._loadedVersion = State(initialValue: version)
        self._filteredRows = State(initialValue: initialRows)
        self._completedCount = State(initialValue: Self.countCompleted(in: initialRows, research: research))
    }

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var isJourney: Bool {
        save.difficulty == 3
    }

    private var canEdit: Bool {
        isJourney || allowNonJourneyEditing
    }

    private var difficultyName: String {
        switch save.difficulty {
        case 0: "经典"
        case 1: "中核"
        case 2: "硬核"
        case 3: "旅途"
        default: "未知"
        }
    }

    private var displayedRows: [GameCatalog.ResearchEntry] {
        (trimmedQuery.isEmpty && filter == .all) ? rows : filteredRows
    }

    var body: some View {
        let matches = displayedRows
        VStack(spacing: 0) {
            headerBar
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 10)
            List {
                Section {
                    if !isJourney {
                        nonJourneyBanner
                    }
                    HStack {
                        Text("已完成")
                        Spacer()
                        Text("\(completedCount) / \(rows.count)")
                            .monospacedDigit()
                            .contentTransition(.numericText())
                            .foregroundStyle(.secondary)
                    }
                    ProgressView(value: Double(completedCount), total: Double(max(1, rows.count)))
                        .animation(.snappy(duration: 0.3), value: completedCount)
                }
                Section("\(matches.count) 项") {
                    if !trimmedQuery.isEmpty && searchedQuery == trimmedQuery && matches.isEmpty {
                        ContentUnavailableView.search(text: query)
                            .listRowBackground(Color.clear)
                    } else {
                        ForEach(matches) { row in
                            let amount = save.research[row.key, default: 0]
                            HStack(spacing: 12) {
                                ItemIcon(id: row.id).frame(width: 32, height: 32)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(row.name)
                                    Text("\(amount) / \(row.amount)")
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Stepper("研究数量", value: Binding(
                                    get: { amount },
                                    set: { save.research[row.key] = $0 }
                                ), in: 0...row.amount)
                                .labelsHidden()
                                .disabled(!canEdit)
                                Button {
                                    save.research[row.key] = amount >= row.amount ? nil : row.amount
                                } label: {
                                    Image(systemName: amount >= row.amount ? "checkmark.circle.fill" : "circle")
                                        .font(.title3)
                                        .foregroundStyle(amount >= row.amount ? Color.accentColor : Color.secondary)
                                }
                                .buttonStyle(.plain)
                                .disabled(!canEdit)
                                .opacity(canEdit ? 1 : 0.45)
                                .accessibilityLabel(amount >= row.amount ? "清空研究" : "完成研究")
                            }
                        }
                    }
                }
            }
        }
        .frame(maxWidth: 740)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(uiColor: .systemGroupedBackground))
        .onChange(of: save.research) { _, updated in
            completedCount = Self.countCompleted(in: rows, research: updated)
        }
        .task(id: ResearchFilterKey(
            version: save.version,
            query: trimmedQuery,
            filter: filter,
            research: filter == .all ? nil : save.research
        )) {
            let currentVersion = save.version
            let currentQuery = trimmedQuery
            let currentFilter = filter
            let currentResearch = save.research

            if currentVersion != loadedVersion {
                let loaded = await Task.detached(priority: .userInitiated) {
                    GameCatalog.researchEntries(version: currentVersion)
                }.value
                guard !Task.isCancelled else { return }
                rows = loaded
                loadedVersion = currentVersion
                completedCount = Self.countCompleted(in: loaded, research: currentResearch)
            }

            if currentQuery.isEmpty && currentFilter == .all {
                filteredRows = rows
                searchedQuery = ""
                return
            }

            if !currentQuery.isEmpty {
                try? await Task.sleep(for: .milliseconds(120))
                guard !Task.isCancelled else { return }
            }

            let snapshotRows = rows
            let result = await Task.detached(priority: .userInitiated) {
                Self.filterEntries(snapshotRows, query: currentQuery, filter: currentFilter, research: currentResearch)
            }.value
            guard !Task.isCancelled else { return }
            filteredRows = result
            searchedQuery = currentQuery
        }
        .confirmationDialog("完成当前版本的全部物品研究？", isPresented: $confirmed, titleVisibility: .visible) {
            Button("完成全部研究") {
                var progress = save.research
                for row in rows { progress[row.key] = row.amount }
                save.research = progress
            }
        }
    }

    private var headerBar: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                searchField
                    .frame(minWidth: 200)
                filterPicker
                    .fixedSize(horizontal: true, vertical: false)
                completeAllButton
                    .fixedSize(horizontal: true, vertical: false)
            }
            VStack(spacing: 8) {
                searchField
                HStack(spacing: 10) {
                    filterPicker
                    completeAllButton
                        .fixedSize(horizontal: true, vertical: false)
                }
            }
        }
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField("搜索物品名称或编号", text: $query)
                .autocorrectionDisabled()
            if !query.isEmpty {
                Button("清除", systemImage: "xmark.circle.fill") { query = "" }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }

    private var filterPicker: some View {
        Picker("筛选", selection: $filter) {
            ForEach(Filter.allCases) { item in
                Text(item.title).tag(item)
            }
        }
        .pickerStyle(.segmented)
    }

    private var completeAllButton: some View {
        Button("全部完成") { confirmed = true }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .disabled(rows.isEmpty || !canEdit)
    }

    private var nonJourneyBanner: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .font(.title3)
                VStack(alignment: .leading, spacing: 2) {
                    Text("当前为「\(difficultyName)」模式，研究进度仅在旅途模式中生效")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.primary)
                    Text("可一键转为旅途模式，或开启允许编辑以修改研究数据。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            HStack(spacing: 12) {
                Button("转为旅途模式") {
                    withAnimation(.snappy(duration: 0.22)) {
                        save.difficulty = 3
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(.purple)
                .controlSize(.small)

                Spacer(minLength: 8)

                Toggle("允许编辑", isOn: $allowNonJourneyEditing)
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .fixedSize()
                    .font(.subheadline)
            }
        }
        .padding(.vertical, 4)
        .listRowBackground(Color.orange.opacity(0.10))
    }

    private nonisolated static func countCompleted(
        in entries: [GameCatalog.ResearchEntry],
        research: [String: Int]
    ) -> Int {
        var total = 0
        for row in entries where research[row.key, default: 0] >= row.amount {
            total += 1
        }
        return total
    }

    private nonisolated static func filterEntries(
        _ entries: [GameCatalog.ResearchEntry],
        query: String,
        filter: Filter,
        research: [String: Int]
    ) -> [GameCatalog.ResearchEntry] {
        let numericTarget = Int(query)
        var result: [GameCatalog.ResearchEntry] = []
        result.reserveCapacity(query.isEmpty ? entries.count : 64)
        for (index, row) in entries.enumerated() {
            if index & 127 == 0, Task.isCancelled { return [] }
            if filter != .all {
                let done = research[row.key, default: 0] >= row.amount
                if filter == .incomplete && done { continue }
                if filter == .completed && !done { continue }
            }
            if !query.isEmpty {
                if let numericTarget {
                    if row.id != numericTarget { continue }
                } else if !row.name.localizedCaseInsensitiveContains(query) &&
                          !row.key.localizedCaseInsensitiveContains(query) {
                    continue
                }
            }
            result.append(row)
        }
        return result
    }
}
