import SwiftUI
import UniformTypeIdentifiers

private struct PresetDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    let data: Data

    init(_ preset: PlayerPreset) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        data = try encoder.encode(preset)
    }

    init(configuration: ReadConfiguration) throws {
        guard let bytes = configuration.file.regularFileContents, bytes.count <= PlayerPreset.maxBytes else {
            throw PlayerFailure.transfer("方案文件不可用。")
        }
        data = bytes
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

struct PlayerPresetMenu: View {
    @Binding var save: PlayerSave
    let page: Int?
    @State private var importing = false
    @State private var exporting = false
    @State private var document: PresetDocument?
    @State private var pending: PlayerPreset?
    @State private var message: String?

    private var title: String { page.map { "套装 \($0 + 1)" } ?? "背包" }

    var body: some View {
        Menu("方案", systemImage: "square.and.arrow.up.on.square") {
            Button("导出\(title)方案", systemImage: "square.and.arrow.up") {
                do {
                    document = try PresetDocument(PlayerPreset(save: save, page: page))
                    exporting = true
                } catch { message = error.localizedDescription }
            }
            Button("导入\(title)方案", systemImage: "square.and.arrow.down") { importing = true }
        }
        .fileExporter(isPresented: $exporting, document: document, contentType: .json, defaultFilename: "TerraKit-\(title)") { result in
            if case .failure(let error) = result { message = error.localizedDescription }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            do {
                let url = try result.get()
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                let values = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
                guard values.isRegularFile == true, values.isSymbolicLink != true else {
                    throw PlayerFailure.transfer("请选择普通 JSON 文件。")
                }
                let handle = try FileHandle(forReadingFrom: url)
                defer { try? handle.close() }
                let data = try handle.read(upToCount: PlayerPreset.maxBytes + 1) ?? Data()
                pending = try PlayerPreset(data: data, version: save.version, page: page)
            } catch { message = error.localizedDescription }
        }
        .confirmationDialog("替换\(title)？", isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }), titleVisibility: .visible, presenting: pending) { preset in
            Button("替换", role: .destructive) {
                do { save = try preset.applying(to: save, page: page) }
                catch { message = error.localizedDescription }
            }
        } message: { _ in
            Text(page == nil ? "替换背包全部 58 格，包括快捷栏、钱币、弹药和收藏。仓库保持不变。" : "替换所选套装、时装、染料、显示设置及共用装备。其他套装保持不变。")
        }
        .alert("方案操作失败", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("好") {}
        } message: { Text(message ?? "") }
    }
}
