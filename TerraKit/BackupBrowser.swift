import SwiftUI
import UniformTypeIdentifiers

private struct ChangeList: View {
    let changes: SaveChanges

    var body: some View {
        Section("可编辑内容 · \(changes.count) 项变化") {
            if changes.count == 0 { Text("未发现可编辑内容的变化").foregroundStyle(.secondary) }
            ForEach(changes.lines.indices, id: \.self) { index in
                Text(changes.lines[index])
            }
            if changes.count > changes.lines.count {
                Text("仅显示前 \(changes.lines.count) 项").foregroundStyle(.secondary)
            }
        }
    }
}

private struct ExportCopy<Save: GameSave>: View {
    let store: SaveStore
    let document: Save
    @State private var name = ""
    @State private var choosing = false
    @State private var naming = false
    @State private var exporting = false
    @State private var message: String?

    var body: some View {
        Button("另存为副本", systemImage: "doc.on.doc") {
            name = store.file.name + "-副本"
            naming = true
        }
        .disabled(exporting)
        .alert("另存为副本", isPresented: $naming) {
            TextField("文件名", text: $name)
            Button("选择文件夹") { choosing = true }
            Button("取消", role: .cancel) {}
        } message: {
            Text("自动添加 .\(store.file.kind.rawValue) 扩展名，仅导出当前存档，不包含附属文件。")
        }
        .fileImporter(isPresented: $choosing, allowedContentTypes: [.folder]) { result in
            Task {
                exporting = true
                defer { exporting = false }
                do {
                    let folder = try result.get()
                    let url = try await Task.detached(priority: .userInitiated) { [store, document, name] in
                        try store.export(document.verifiedData(), named: name, to: folder)
                    }.value
                    message = "已导出 \(url.lastPathComponent)"
                } catch { message = error.localizedDescription }
            }
        }
        .alert("另存为副本", isPresented: Binding(get: { message != nil }, set: { _ in message = nil })) {
            Button("好", role: .cancel) {}
        } message: { Text(message ?? "") }
    }
}

struct SaveReview<Save: GameSave>: View {
    let store: SaveStore
    let document: Save
    let baseline: Save
    let restoring: Bool
    let save: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var changes: SaveChanges?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("请先退出游戏。保存时将备份并替换 \(store.file.url.lastPathComponent)。")
                    if restoring {
                        Text("将恢复完整备份，包括下方未列出的数据。").foregroundStyle(.orange)
                    }
                    ExportCopy(store: store, document: document)
                }
                if let changes { ChangeList(changes: changes) } else { ProgressView() }
            }
            .navigationTitle("保存前检查")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("保存", action: save).disabled(changes == nil) }
            }
            .task {
                changes = await Task.detached { [document, baseline] in
                    document.changes(from: baseline, checkingOnly: false)
                }.value
            }
        }
    }
}

private struct BackupRecord: Identifiable, Sendable {
    let id: URL
    let note: BackupNote
}

struct BackupBrowser<Save: GameSave>: View {
    let store: SaveStore
    let document: Save
    let dirty: Bool
    @Binding var retention: Int
    let restore: (URL) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var backups: [BackupRecord] = []
    @State private var reloadTrigger = 0
    @State private var message: String?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    LabeledContent("文件", value: store.file.url.lastPathComponent)
                    LabeledContent("存档版本", value: "v\(document.version)")
                    ExportCopy(store: store, document: document)
                }
                Section {
                    Picker("每份存档保留", selection: $retention) {
                        Text("全部").tag(0)
                        ForEach([3, 5, 10, 20, 50], id: \.self) { count in
                            Text("\(count) 份").tag(count)
                        }
                    }
                } footer: {
                    Text("此设置适用于所有存档。每次成功保存后将删除该存档超出数量的旧备份，含已命名备份。")
                }
                Section {
                    if backups.isEmpty { Text("暂无备份").foregroundStyle(.secondary) }
                    ForEach(backups) { record in
                        let url = record.id
                        let note = record.note
                        let stamp = Double(url.lastPathComponent.prefix(13)) ?? 0
                        let date = Date(timeIntervalSince1970: stamp / 1000).formatted(
                            .dateTime
                                .year()
                                .month(.defaultDigits)
                                .day(.defaultDigits)
                                .hour()
                                .minute()
                                .second()
                                .locale(Locale(identifier: "zh_CN"))
                        )
                        NavigationLink {
                            BackupDetail(store: store, document: document, url: url, dirty: dirty, restore: restore, note: note) {
                                reloadTrigger += 1
                            }
                        } label: {
                            VStack(alignment: .leading) {
                                Text(note.name.isEmpty ? date : note.name)
                                if !note.name.isEmpty { Text(date).font(.caption).foregroundStyle(.secondary) }
                                if !note.note.isEmpty { Text(note.note).font(.caption).lineLimit(2) }
                            }
                        }
                    }
                } header: {
                    Text("本机备份")
                } footer: {
                    Text(dirty ? "请先保存或放弃当前修改，再载入备份。" : "载入后可预览，点击保存才会替换当前存档。")
                }
            }
            .task(id: reloadTrigger) {
                do {
                    let loaded = try await Task.detached { [store] in
                        try store.history().map { url in
                            BackupRecord(id: url, note: (try? store.note(for: url)) ?? BackupNote())
                        }
                    }.value
                    guard !Task.isCancelled else { return }
                    backups = loaded
                } catch {
                    if !Task.isCancelled { message = error.localizedDescription }
                }
            }
            .navigationTitle("存档与备份")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("完成") { dismiss() } }
            .alert("无法读取备份", isPresented: Binding(get: { message != nil }, set: { _ in message = nil })) {
                Button("好", role: .cancel) {}
            } message: { Text(message ?? "") }
        }
    }
}

private struct BackupDetail<Save: GameSave>: View {
    let store: SaveStore
    let document: Save
    let url: URL
    let dirty: Bool
    let restore: (URL) -> Void
    @State var note: BackupNote
    let onChanged: () -> Void
    @State private var removing = false
    @State private var comparing = false
    @State private var changes: SaveChanges?
    @State private var message: String?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Form {
            Section {
                TextField("备份名称", text: $note.name)
                TextField("备注", text: $note.note, axis: .vertical)
                Button("保存名称与备注") {
                    do {
                        try store.annotate(url, with: note)
                        onChanged()
                        dismiss()
                    } catch { message = error.localizedDescription }
                }
            }
            Section {
                Button("载入备份") { restore(url) }.disabled(dirty)
                Button("对比当前内容与备份") {
                    comparing = true
                    Task {
                        defer { comparing = false }
                        do {
                            changes = try await Task.detached(priority: .userInitiated) { [store, document, url] in
                                try Save(data: store.load(url)).changes(from: document, checkingOnly: false)
                            }.value
                        } catch { message = error.localizedDescription }
                    }
                }
                if comparing { ProgressView() }
            } footer: {
                Text("按当前内容 → 备份展示可编辑字段。载入后保存会替换整个文件。")
            }
            if let changes { ChangeList(changes: changes) }
            Button("删除备份", role: .destructive) { removing = true }
        }
        .disabled(comparing)
        .navigationTitle("备份详情")
        .alert("永久删除这份备份及备注？", isPresented: $removing) {
            Button("删除", role: .destructive) {
                do {
                    try store.removeBackup(url)
                    onChanged()
                    dismiss()
                } catch { message = error.localizedDescription }
            }
            Button("取消", role: .cancel) {}
        }
        .alert("备份操作失败", isPresented: Binding(get: { message != nil }, set: { _ in message = nil })) {
            Button("好", role: .cancel) {}
        } message: { Text(message ?? "") }
    }
}
