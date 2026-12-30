import SwiftUI
import UIKit
import UniformTypeIdentifiers

private struct MapPNG: FileDocument {
    static let readableContentTypes: [UTType] = [.png]
    let bytes: Data

    init(bytes: Data) { self.bytes = bytes }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        bytes = data
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: bytes)
    }
}

struct WorldMapTools: View {
    let save: WorldSave
    let origin: CGPoint
    let showChests: Bool
    @Binding var layer: MapLayer?
    @Binding var target: CGPoint?
    @Binding var layers: MapLayers
    let editTerrain: (CGPoint) -> Void
    let jump: (CGPoint) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var x = ""
    @State private var y = ""
    @State private var markers = true
    @State private var working = false
    @State private var job: Task<Void, Never>?
    @State private var exporting = false
    @State private var document: MapPNG?
    @State private var error: String?
    @State private var copied = false
    @State private var importing = false
    @State private var importingTexture = false
    @State private var surveyMessage: String?
    @State private var importedFile: URL?

    private var coordinate: CGPoint? {
        guard let a = Int(x), let b = Int(y), (0..<save.width).contains(a), (0..<save.height).contains(b) else { return nil }
        return CGPoint(x: a, y: b)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Text("X")
                        TextField("横坐标", text: $x)
                        Divider()
                        Text("Y")
                        TextField("纵坐标", text: $y)
                    }
                    .keyboardType(.numberPad)
                    .monospacedDigit()
                    HStack {
                        Button(copied ? "已复制" : "复制坐标", systemImage: "doc.on.doc") {
                            guard let coordinate else { return }
                            UIPasteboard.general.string = "\(Int(coordinate.x)), \(Int(coordinate.y))"
                            copied = true
                        }
                        Spacer()
                        Button("定位", systemImage: "scope") {
                            if let coordinate { jump(coordinate); dismiss() }
                        }
                    }
                    .buttonStyle(.borderless)
                    .disabled(coordinate == nil)
                    Button("编辑此处地形", systemImage: "square.and.pencil") {
                        if let coordinate { editTerrain(coordinate); dismiss() }
                    }
                    .disabled(coordinate == nil)
                    if target != nil {
                        Button("清除定位标记") { target = nil }
                    }
                } header: {
                    Text("方块坐标")
                } footer: {
                    Text("长按地图取点。左上角为原点，X 取 0–\(save.width - 1)，Y 取 0–\(save.height - 1)。")
                }
                WorldMapSurveyTools(save: save, layers: $layers, layer: $layer,
                                    importing: $importing, texture: $importingTexture,
                                    message: $surveyMessage, importedFile: $importedFile, job: $job)
                WorldMapPins(save: save, coordinate: coordinate, layers: $layers, jump: jump)
                AtlasPicker(atlas: save.atlas, origin: origin, layer: Binding(get: { layer }, set: { value in
                    layers.survey = nil
                    layers.index = -1
                    layer = value
                })) { point in
                    layers.index = layer.flatMap { save.atlas.points[$0]?.firstIndex(of: point) } ?? -1
                    jump(point)
                    dismiss()
                }
                Section("完整地图 · \(save.width) × \(save.height)") {
                    Toggle("包含出生点、可见宝箱和当前标记", isOn: $markers)
                    Button {
                        Task { await export() }
                    } label: {
                        if working { ProgressView() } else { Label("导出 PNG", systemImage: "square.and.arrow.up") }
                    }
                    .disabled(working)
                    if let error { Text(error).foregroundStyle(.red) }
                }
            }
            .navigationTitle("地图工具")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } }
            }
            .onAppear {
                x = String(min(save.width - 1, max(0, Int(origin.x))))
                y = String(min(save.height - 1, max(0, Int(origin.y))))
            }
            .onDisappear { job?.cancel() }
            .onChange(of: coordinate) { copied = false }
            .fileExporter(isPresented: $exporting, document: document, contentTypes: [.png], defaultFilename: "TerraKit-\(save.worldID)") { result in
                document = nil
                if case .failure(let failure) = result { error = failure.localizedDescription }
            } onCancellation: { document = nil }
            .fileImporter(isPresented: $importing, allowedContentTypes: importingTexture ? [.png] : [.data]) { result in
                switch result {
                case .success(let file): importedFile = file
                case .failure(let failure): surveyMessage = failure.localizedDescription
                }
            }
            .alert("地图工具", isPresented: Binding(get: { surveyMessage != nil }, set: { if !$0 { surveyMessage = nil } })) {
                Button("好", role: .cancel) {}
            } message: { Text(surveyMessage ?? "") }
        }
    }

    private func export() async {
        guard !working else { return }
        working = true
        defer { working = false }
        error = nil
        do {
            let pins = (layers.pins + layers.recordType.pins(save)).map(\.point)
            let overlay = layers.survey?.image
            let data = try await Task.detached(priority: .userInitiated) { [save, markers, layer, target, showChests] in
                try save.mapPNG(markers: markers, layer: layer, target: target, showChests: showChests, custom: pins, overlay: overlay)
            }.value
            document = MapPNG(bytes: data)
            exporting = true
        } catch { self.error = error.localizedDescription }
    }
}

private struct AtlasPicker: View {
    let atlas: WorldAtlas
    let origin: CGPoint
    @Binding var layer: MapLayer?
    let jump: (CGPoint) -> Void

    var body: some View {
        Section {
            Picker("高亮图层", selection: $layer) {
                Text("关闭").tag(nil as MapLayer?)
                ForEach(MapLayer.allCases, id: \.self) { item in
                    Text("\(item.rawValue) · \(atlas.points[item]?.count ?? 0)").tag(item as MapLayer?)
                }
            }
            if let layer, let hits = atlas.points[layer], !hits.isEmpty {
                Button("定位最近的\(layer.rawValue)", systemImage: "location") {
                    func distance(_ point: CGPoint) -> CGFloat { hypot(point.x - origin.x, point.y - origin.y) }
                    if let point = hits.min(by: { distance($0) < distance($1) }) { jump(point) }
                }
                if hits.count <= 24 {
                    ForEach(hits, id: \.self) { point in
                        Button("X \(Int(point.x))   Y \(Int(point.y))") { jump(point) }
                    }
                }
            } else if layer != nil {
                Text("未检测到标记").foregroundStyle(.secondary)
            }
        } header: {
            Text("地点与资源")
        } footer: {
            Text("数字为标记数。矿石和宝石按 8 × 8 格合并。微光湖、神庙与空岛按液体或方块分布估算，可能包含人工建筑。")
        }
    }
}
