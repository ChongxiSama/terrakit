import SwiftUI

struct LibrarySearchView: View {
    let files: [SaveFile]
    let select: (LibraryHit) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var index: LibrarySearch?
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Group {
                if let index {
                    LibraryResults(index: index, query: query, select: select)
                } else if let errorMessage {
                    ContentUnavailableView("搜索失败", systemImage: "exclamationmark.triangle", description: Text(errorMessage))
                } else {
                    ProgressView("正在读取 \(files.count) 份存档…")
                }
            }
            .navigationTitle("全局物品搜索")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, prompt: "中文、英文或物品 ID")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
        }
        .task {
            let work = Task.detached(priority: .userInitiated) { [files] in
                try LibrarySearch.scan(files)
            }
            do {
                index = try await withTaskCancellationHandler {
                    try await work.value
                } onCancel: {
                    work.cancel()
                }
            } catch {
                if !Task.isCancelled { errorMessage = error.localizedDescription }
            }
        }
    }
}

private struct LibraryResults: View {
    let index: LibrarySearch
    let query: String
    let select: (LibraryHit) -> Void
    @State private var items: [LibraryItem] = []
    @State private var searchedQuery: String?

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        List {
            if !index.failures.isEmpty {
                DisclosureGroup("未计入 \(index.failures.count) 份存档") {
                    ForEach(index.failures.keys.sorted { $0.path < $1.path }, id: \.self) { url in
                        VStack(alignment: .leading) {
                            Text(url.lastPathComponent)
                            Text(index.failures[url] ?? "").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            if items.isEmpty {
                if searchedQuery != nil {
                    ContentUnavailableView("没有匹配的物品", systemImage: "magnifyingglass")
                }
            } else {
                Section("\(items.count) 种物品 · 人物和世界宝箱") {
                    ForEach(items) { item in
                        NavigationLink(value: item.id) {
                            HStack(spacing: 12) {
                                ItemIcon(id: item.id).frame(width: 34, height: 34)
                                VStack(alignment: .leading) {
                                    Text(GameCatalog.itemName(item.id))
                                    Text("#\(item.id) · \(item.hits.count) 处")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text("×\(item.total)").monospacedDigit()
                            }
                        }
                    }
                }
            }
        }
        .task(id: trimmedQuery) {
            let current = trimmedQuery
            if !current.isEmpty {
                try? await Task.sleep(for: .milliseconds(120))
                guard !Task.isCancelled else { return }
            }
            let result = await Task.detached(priority: .userInitiated) { [index] in
                index.matches(current)
            }.value
            guard !Task.isCancelled else { return }
            items = result
            searchedQuery = current
        }
        .navigationDestination(for: Int.self) { id in
            if let item = index.items[id] {
                List(item.hits) { hit in
                    Button { select(hit) } label: {
                        HStack {
                            Image(systemName: hit.file.kind.symbol)
                            VStack(alignment: .leading) {
                                Text(hit.file.url.lastPathComponent).foregroundStyle(.primary)
                                Text(hit.location).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text("×\(hit.count)").monospacedDigit()
                            Image(systemName: "chevron.right").font(.caption)
                        }
                    }
                }
                .navigationTitle(GameCatalog.itemName(id))
            }
        }
    }
}
