import SwiftUI

enum SlotStyle: Equatable, Sendable {
    case normal
    case hotbar(Int)
    case coin
    case ammo
    case armor
    case accessory
    case vanity
    case dye

    var placeholderSymbol: String? {
        switch self {
        case .coin: "dollarsign.circle"
        case .ammo: "scope"
        case .armor: "shield"
        case .accessory: "sparkles"
        case .vanity: "tshirt"
        case .dye: "drop.halffull"
        case .normal, .hotbar: nil
        }
    }

    var badgeText: String? {
        if case .hotbar(let index) = self {
            return index == 9 ? "0" : String(index + 1)
        }
        return nil
    }

    var tint: Color {
        switch self {
        case .hotbar: .orange
        case .coin: Color(red: 0.80, green: 0.56, blue: 0.04)
        case .ammo: .teal
        case .armor: .blue
        case .accessory: .indigo
        case .vanity: .purple
        case .dye: .pink
        case .normal: .secondary
        }
    }
}

struct ItemSlot: View {
    @Environment(\.saveVersion) private var version
    @Binding var item: GameItem
    var style: SlotStyle = .normal
    var stackable = true
    var allowsFavorite = true
    var selected = false
    var size: CGFloat = 54
    var selectionNamespace: Namespace.ID? = nil
    var onSelect: (() -> Void)? = nil
    var transferMenu: StorageTransferMenu? = nil
    @State private var editing = false
    @State private var hovering = false
    @State private var actionFeedback = 0

    private var tooltip: String {
        guard item.id > 0 else { return "空槽位" }
        var parts: [String] = []
        if item.prefix > 0 {
            parts.append(GameCatalog.prefixName(item.prefix))
        }
        parts.append(GameCatalog.itemName(item.id))
        var line = parts.joined(separator: " ")
        if item.stack > 1 {
            line += " ×\(item.stack)"
        }
        return "\(line) (#\(item.id))"
    }

    private var fillColor: Color {
        if selected {
            return Color.accentColor.opacity(0.18)
        }
        if item.favorite {
            return Color.orange.opacity(0.1)
        }
        if case .hotbar = style {
            return item.id > 0 ? Color.primary.opacity(0.095) : Color.orange.opacity(0.06)
        }
        if hovering {
            return Color.primary.opacity(0.12)
        }
        return Color.primary.opacity(item.id > 0 ? 0.095 : 0.065)
    }

    private var strokeColor: Color {
        if selected {
            return .accentColor
        }
        if item.favorite {
            return Color.orange.opacity(0.7)
        }
        if hovering {
            return Color.primary.opacity(0.30)
        }
        if case .hotbar = style {
            return Color.orange.opacity(0.32)
        }
        return Color.primary.opacity(item.id > 0 ? 0.20 : 0.16)
    }

    var body: some View {
        Button {
            if let onSelect {
                onSelect()
            } else {
                editing = true
            }
        } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(fillColor)
                    .overlay(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .strokeBorder(selected && selectionNamespace != nil ? Color.clear : strokeColor, lineWidth: selected ? 2 : 1)
                    )
                if selected, let selectionNamespace {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .strokeBorder(Color.accentColor, lineWidth: 2)
                        .matchedGeometryEffect(id: "slotSelection", in: selectionNamespace)
                }
                if item.id == 0 {
                    if let symbol = style.placeholderSymbol {
                        Image(systemName: symbol)
                            .font(.system(size: size * 0.36, weight: .medium))
                            .foregroundStyle(style.tint.opacity(0.62))
                    }
                } else {
                    ItemIcon(id: item.id)
                        .frame(width: size * 0.66, height: size * 0.66)
                        .transition(.scale(scale: 0.75).combined(with: .opacity))
                }
            }
            .frame(width: size, height: size)
            .animation(.snappy(duration: 0.22), value: item.id)
            .overlay(alignment: .topLeading) {
                if let badge = style.badgeText {
                    Text(badge)
                        .font(.system(size: 9, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(item.favorite ? Color.orange : Color.secondary.opacity(0.75))
                        .padding(.leading, 4)
                        .padding(.top, 2)
                } else if item.favorite {
                    Image(systemName: "star.fill")
                        .font(.system(size: 8))
                        .foregroundStyle(.orange)
                        .padding(4)
                }
            }
            .overlay(alignment: .topTrailing) {
                if item.id > 0, item.prefix > 0 {
                    Circle()
                        .fill(Color.accentColor)
                        .overlay(
                            Circle()
                                .strokeBorder(Color(uiColor: .secondarySystemGroupedBackground), lineWidth: 1)
                        )
                        .frame(width: 8, height: 8)
                        .padding(4)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if item.stack > 1 {
                    Text(item.stack.formatted(.number.grouping(.never)))
                        .font(.system(size: 10, weight: .bold).monospacedDigit())
                        .contentTransition(.numericText())
                        .foregroundStyle(.primary)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .background(.ultraThinMaterial, in: Capsule())
                        .padding(3)
                }
            }
        }
        .buttonStyle(SlotPressStyle())
        .onHover { hovering = $0 }
        .sensoryFeedback(.selection, trigger: selected)
        .sensoryFeedback(.impact(flexibility: .soft), trigger: actionFeedback)
        .help(tooltip)
        .accessibilityLabel(tooltip)
        .contextMenu {
            if item.id > 0 {
                transferMenu
                if allowsFavorite {
                    Button(item.favorite ? "取消收藏" : "收藏", systemImage: item.favorite ? "star.slash" : "star") {
                        actionFeedback += 1
                        withAnimation(.snappy(duration: 0.2)) {
                            item.favorite.toggle()
                        }
                    }
                }
                if stackable {
                    Button("补满", systemImage: "plus.square.on.square") {
                        actionFeedback += 1
                        withAnimation(.snappy(duration: 0.2)) {
                            item.stack = max(1, GameCatalog.maxStack(item.id, version: version))
                        }
                    }
                }
                Divider()
                Button("清空", systemImage: "trash", role: .destructive) {
                    actionFeedback += 1
                    withAnimation(.snappy(duration: 0.2)) {
                        item = GameItem()
                    }
                }
            } else {
                Button("选择物品", systemImage: "plus.circle") {
                    if let onSelect {
                        onSelect()
                    } else {
                        editing = true
                    }
                }
            }
        }
        .sheet(isPresented: $editing) {
            SlotEditorSheet(item: item, stackable: stackable, allowsFavorite: allowsFavorite) {
                item = $0
            }
        }
    }
}

private struct SlotPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.92 : 1)
            .animation(.spring(duration: 0.2, bounce: 0.3), value: configuration.isPressed)
    }
}

struct SlotInspectorPanel: View {
    @Environment(\.saveVersion) private var version
    let title: String
    @Binding var item: GameItem
    var stackable = true
    var allowsFavorite = true
    var embedded = false
    @State private var showingPicker = false
    @State private var showingPrefixes = false

    private var limit: Int {
        stackable ? max(1, GameCatalog.maxStack(item.id, version: version)) : 1
    }

    var body: some View {
        Group {
            if embedded {
                VStack(alignment: .leading, spacing: 12) {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                    headerCard
                    if item.id > 0 {
                        controlsCard
                        actionRow
                    }
                }
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        headerCard
                        if item.id > 0 {
                            controlsCard
                            actionRow
                        }
                    }
                    .padding(16)
                }
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
            }
        }
        .sheet(isPresented: $showingPicker) {
            NavigationStack {
                ItemSearch { id in
                    item = GameItem(id: id, stack: 1)
                    showingPicker = false
                }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("取消") { showingPicker = false }
                    }
                }
            }
        }
        .sheet(isPresented: $showingPrefixes) {
            NavigationStack {
                PrefixSearch(itemID: item.id, selected: item.prefix) { id in
                    var updated = item
                    updated.prefix = id
                    if !stackable && updated.id > 0 && updated.stack != 1 {
                        updated.stack = 1
                    }
                    item = updated
                    showingPrefixes = false
                }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("完成") { showingPrefixes = false }
                    }
                }
            }
        }
    }

    private var headerCard: some View {
        Button {
            showingPicker = true
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color.primary.opacity(0.06))
                    if item.id > 0 {
                        ItemIcon(id: item.id).frame(width: 38, height: 38)
                    } else {
                        Image(systemName: "plus")
                            .font(.title3)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(width: 52, height: 52)
                VStack(alignment: .leading, spacing: 3) {
                    if item.id > 0 {
                        Text(GameCatalog.itemName(item.id))
                            .font(.headline)
                            .foregroundStyle(.primary)
                            .lineLimit(2)
                        Text("#\(item.id) · \(GameCatalog.englishName(item.id))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    } else {
                        Text("选择物品")
                            .font(.headline)
                            .foregroundStyle(.primary)
                        Text("搜索中文、英文名或 ID")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.bold())
                    .foregroundStyle(.tertiary)
            }
            .padding(12)
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    private var controlsCard: some View {
        VStack(spacing: 0) {
            if stackable {
                VStack(spacing: 10) {
                    HStack {
                        Text("数量")
                            .foregroundStyle(.secondary)
                        Spacer()
                        TextField("数量", value: $item.stack, format: .number.grouping(.never))
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .monospacedDigit()
                            .frame(width: 72)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .strokeBorder(Color.primary.opacity(0.12), lineWidth: 1)
                            )
                        Stepper("数量", value: Binding(
                            get: { min(max(item.stack, 1), limit) },
                            set: { item.stack = $0 }
                        ), in: 1...limit)
                        .labelsHidden()
                    }
                    if !(1...limit).contains(item.stack) {
                        Text("数量应在 1 到 \(limit) 之间。")
                            .font(.caption)
                            .foregroundStyle(.red)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(12)
                Divider().padding(.leading, 12)
            }
            Button {
                showingPrefixes = true
            } label: {
                HStack {
                    Text("词缀")
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(item.prefix == 0 ? "无" : GameCatalog.prefixName(item.prefix))
                        .foregroundStyle(.primary)
                    Image(systemName: "chevron.right")
                        .font(.caption2.bold())
                        .foregroundStyle(.tertiary)
                }
                .padding(12)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if allowsFavorite {
                Divider().padding(.leading, 12)
                Toggle("收藏槽位", isOn: Binding(
                    get: { item.favorite },
                    set: { newValue in
                        var updated = item
                        updated.favorite = newValue
                        if !stackable && updated.id > 0 && updated.stack != 1 {
                            updated.stack = 1
                        }
                        item = updated
                    }
                ))
                .padding(12)
            }
        }
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }

    private var actionRow: some View {
        HStack(spacing: 10) {
            if stackable {
                Button {
                    item.stack = limit
                } label: {
                    ViewThatFits(in: .horizontal) {
                        Label("补满 (\(String(limit)))", systemImage: "plus.square.on.square")
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        Label("补满", systemImage: "plus.square.on.square")
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .buttonStyle(.bordered)
                .disabled(item.stack == limit)
            }
            Button(role: .destructive) {
                item = GameItem()
            } label: {
                Label("清空", systemImage: "trash")
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .buttonStyle(.bordered)
        }
        .fixedSize(horizontal: false, vertical: true)
        .controlSize(.regular)
    }
}

struct SlotEditorSheet: View {
    @Environment(\.saveVersion) private var version
    @Environment(\.dismiss) private var dismiss
    @State var item: GameItem
    let stackable: Bool
    let allowsFavorite: Bool
    let commit: (GameItem) -> Void
    @State private var showItems = false
    @State private var showPrefixes = false

    private var limit: Int { stackable ? max(1, GameCatalog.maxStack(item.id, version: version)) : 1 }
    private var validStack: Bool { !stackable || (1...limit).contains(item.stack) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button { showItems = true } label: {
                        HStack(spacing: 12) {
                            if item.id > 0 {
                                ItemIcon(id: item.id).frame(width: 44, height: 44)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(GameCatalog.itemName(item.id)).foregroundStyle(.primary)
                                    Text("#\(item.id) · \(GameCatalog.englishName(item.id))")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            } else {
                                Label("选择物品", systemImage: "plus.circle")
                            }
                            Spacer()
                            Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                        }
                    }
                }
                if item.id > 0 {
                    Section {
                        if stackable {
                            HStack {
                                Text("数量")
                                TextField("数量", value: $item.stack, format: .number.grouping(.never))
                                    .keyboardType(.numberPad)
                                    .multilineTextAlignment(.trailing)
                                    .monospacedDigit()
                                Stepper("数量", value: Binding(
                                    get: { min(max(item.stack, 1), limit) },
                                    set: { item.stack = $0 }
                                ), in: 1...limit).labelsHidden()
                            }
                            Button("补满至 \(limit)") { item.stack = limit }
                                .disabled(item.stack == limit)
                        }
                        Button { showPrefixes = true } label: {
                            HStack {
                                Text("词缀").foregroundStyle(.primary)
                                Spacer()
                                Text(item.prefix == 0 ? "无" : GameCatalog.prefixName(item.prefix))
                                    .foregroundStyle(.secondary)
                                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                            }
                        }
                        if allowsFavorite {
                            Toggle("收藏", isOn: $item.favorite)
                        }
                    } footer: {
                        if stackable && !(1...limit).contains(item.stack) {
                            Text("数量应在 1 到 \(limit) 之间。").foregroundStyle(.red)
                        }
                    }
                    Section {
                        Button("清空槽位", role: .destructive) {
                            commit(GameItem())
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle("编辑槽位")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") {
                        var result = item
                        if !stackable && result.id > 0 {
                            result.stack = 1
                        }
                        commit(result)
                        dismiss()
                    }
                    .disabled(item.id == 0 || !validStack)
                }
            }
            .navigationDestination(isPresented: $showItems) {
                ItemSearch { id in
                    item = GameItem(id: id, stack: 1)
                    showItems = false
                }
            }
            .navigationDestination(isPresented: $showPrefixes) {
                PrefixSearch(itemID: item.id, selected: item.prefix) { id in
                    item.prefix = id
                    showPrefixes = false
                }
            }
            .onAppear { if item.id == 0 { showItems = true } }
        }
        .presentationDetents([.medium, .large])
    }
}

private struct SearchKey: Equatable {
    let query: String
    let version: Int
}

struct PrefixSearch: View {
    @Environment(\.saveVersion) private var version
    var itemID: Int? = nil
    let selected: Int
    let choose: (Int) -> Void
    @State private var query = ""
    @State private var matches: [Int] = []

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var allowedIDs: Set<Int>? {
        guard let itemID, itemID > 0 else { return nil }
        return Set(ItemRules.prefixes(for: itemID, version: version))
    }

    private var displayedMatches: [Int] {
        let base = trimmedQuery.isEmpty ? GameCatalog.searchPrefixes(query: "", version: version) : matches
        guard let allowedIDs else { return base }
        return base.filter { allowedIDs.contains($0) || $0 == selected }
    }

    var body: some View {
        List(displayedMatches, id: \.self) { id in
            Button { choose(id) } label: {
                HStack {
                    Text(id == 0 ? "无词缀" : GameCatalog.prefixName(id))
                        .foregroundStyle(.primary)
                    Spacer()
                    if id > 0 {
                        Text("#\(id)")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    if id == selected {
                        Image(systemName: "checkmark")
                            .foregroundStyle(Color.accentColor)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .searchable(text: $query, prompt: "搜索词缀名称或编号")
        .navigationTitle("选择词缀")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: SearchKey(query: trimmedQuery, version: version)) {
            let currentQuery = trimmedQuery
            let currentVersion = version
            if currentQuery.isEmpty {
                matches = GameCatalog.searchPrefixes(query: "", version: currentVersion)
                return
            }
            try? await Task.sleep(for: .milliseconds(120))
            guard !Task.isCancelled else { return }
            let result = await Task.detached(priority: .userInitiated) {
                GameCatalog.searchPrefixes(query: currentQuery, version: currentVersion)
            }.value
            guard !Task.isCancelled else { return }
            matches = result
        }
    }
}

struct ItemSearch: View {
    @Environment(\.saveVersion) private var version
    @AppStorage("favoriteItemIDs") private var favorites = ""
    let select: (Int) -> Void
    @State private var query = ""
    @State private var favoritesOnly = false
    @State private var matches: [Int] = []
    @State private var searchedQuery = ""

    private var favoriteIDs: Set<Int> {
        Set(favorites.split(separator: ",").compactMap { Int($0) })
    }

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var displayedMatches: [Int] {
        let base = trimmedQuery.isEmpty ? GameCatalog.searchItems(query: "", version: version) : matches
        guard favoritesOnly else { return base }
        let starred = favoriteIDs
        return base.filter { starred.contains($0) }
    }

    var body: some View {
        let starred = favoriteIDs
        List(displayedMatches, id: \.self) { id in
            HStack(spacing: 12) {
                Button { select(id) } label: {
                    HStack(spacing: 12) {
                        ItemIcon(id: id)
                            .frame(width: 34, height: 34)
                            .padding(3)
                            .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(GameCatalog.itemName(id)).foregroundStyle(.primary)
                            Text(GameCatalog.englishName(id)).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text("#\(id)")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Button {
                    var updated = starred
                    if !updated.insert(id).inserted { updated.remove(id) }
                    favorites = updated.sorted().map(String.init).joined(separator: ",")
                } label: {
                    Image(systemName: starred.contains(id) ? "star.fill" : "star")
                        .foregroundStyle(.orange)
                        .frame(width: 40, height: 40)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(starred.contains(id) ? "移出常用" : "加入常用")
            }
        }
        .safeAreaInset(edge: .top) {
            Picker("物品范围", selection: $favoritesOnly) {
                Text("全部").tag(false)
                Text("常用").tag(true)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal)
            .padding(.vertical, 6)
            .background(.bar)
        }
        .overlay {
            if displayedMatches.isEmpty && (favoritesOnly || (!trimmedQuery.isEmpty && searchedQuery == trimmedQuery)) {
                ContentUnavailableView.search(text: query)
            }
        }
        .searchable(text: $query, prompt: "中文、英文或物品 ID")
        .navigationTitle("选择物品")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: SearchKey(query: trimmedQuery, version: version)) {
            let currentQuery = trimmedQuery
            let currentVersion = version
            if currentQuery.isEmpty {
                matches = GameCatalog.searchItems(query: "", version: currentVersion)
                searchedQuery = ""
                return
            }
            try? await Task.sleep(for: .milliseconds(120))
            guard !Task.isCancelled else { return }
            let result = await Task.detached(priority: .userInitiated) {
                GameCatalog.searchItems(query: currentQuery, version: currentVersion)
            }.value
            guard !Task.isCancelled else { return }
            matches = result
            searchedQuery = currentQuery
        }
    }
}
