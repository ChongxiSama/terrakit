import SwiftUI
import UniformTypeIdentifiers

struct WorldMapSurveyTools: View {
    let save: WorldSave
    @Binding var layers: MapLayers
    @Binding var layer: MapLayer?
    @State private var query = SurveyQuery.sword
    @State private var identifier = ""
    @State private var loading = false
    @Binding var importing: Bool
    @Binding var texture: Bool
    @Binding var message: String?
    @Binding var importedFile: URL?
    @Binding var job: Task<Void, Never>?

    var body: some View {
        Group {
            Section {
                Picker("查找", selection: $query) {
                    ForEach(SurveyQuery.allCases, id: \.self) { item in
                        Text(item.rawValue).tag(item)
                    }
                }
                if query.needsID {
                    TextField(query == .wall ? "墙 ID 1–65535" : "方块 ID 0–\(save.tileFrames.count - 1)", text: $identifier)
                        .keyboardType(.numberPad)
                }
                Button("扫描并高亮", systemImage: "magnifyingglass") {
                    let id = Int(identifier) ?? -1
                    if (query == .tile && !save.tileFrames.indices.contains(id)) || (query == .wall && !(1...65535).contains(id)) {
                        message = "请输入范围内的编号。"
                        return
                    }
                    run { [save, query] in
                        let result = try AtlasSurvey(data: save.editedTerrainBytes(), width: save.width, height: save.height,
                                                     frames: save.tileFrames, query: query, id: id)
                        return .survey(result)
                    }
                }
                if let survey = layers.survey {
                    LabeledContent(survey.title, value: "\(survey.count) 格")
                    let total = max(1, survey.counts.reduce(0,+))
                    ForEach([1,2,3], id: \.self) { index in
                        let name = ["", "腐化", "猩红", "神圣"][index]
                        let ratio = Double(survey.counts[index]) / Double(total)
                        LabeledContent(name) {
                            Text("\(survey.counts[index]) 格 · \(ratio, format: .percent.precision(.fractionLength(2)))")
                        }
                    }
                    Button("清除扫描结果") { layers.survey = nil; layers.index = -1 }
                }
            } header: {
                Text("地形与电路")
            } footer: {
                Text("按含方块的格数统计，腐化为紫色、猩红为红色、神圣为粉色。多色线交叠显示白色。蜘蛛洞按天然蜘蛛墙定位。")
            }
            Section {
                if let mask = layers.mask {
                    LabeledContent("已探索") { Text(Double(mask.count) / Double(save.width * save.height), format: .percent.precision(.fractionLength(2))) }
                    Button("关闭探索遮罩") { layers.mask = nil }
                }
                Button("导入角色探索记录（.map）", systemImage: "map") {
                    texture = false
                    importing = true
                }
                if layers.textures != nil {
                    Button("关闭高清纹理") { layers.textures = nil }
                } else {
                    Button("开启程序生成纹理", systemImage: "square.grid.3x3.fill") {
                        run { [save] in .textures(try MapTextures(save: save, png: nil)) }
                    }
                }
                Button("导入 PNG 纹理图集", systemImage: "photo") {
                    texture = true
                    importing = true
                }
            } header: {
                Text("探索与高清纹理")
            } footer: {
                Text("未探索区域会变暗。放大至每格 6 点以上查看纹理。自有图集宽 256 像素，按方块 ID 排列，每格 16 × 16。")
            }
        }
        .disabled(loading)
        .onChange(of: importedFile) { _, file in
            guard let file else { return }
            importedFile = nil
            handleImport(file)
        }
        if loading {
            Section {
                HStack {
                    ProgressView("正在读取地图")
                    Spacer()
                    Button("取消") { job?.cancel() }
                }
            }
        }
    }

    private func handleImport(_ file: URL) {
        let png = texture
        guard file.pathExtension.lowercased() == (png ? "png" : "map") else {
            message = (png ? ExplorationError.texture : ExplorationError.invalid).localizedDescription
            return
        }
        run { [save] in
            let access = file.startAccessingSecurityScopedResource()
            defer { if access { file.stopAccessingSecurityScopedResource() } }
            let limit = (png ? 16 : 128) * 1024 * 1024
            let info = try file.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey, .isSymbolicLinkKey])
            guard info.isRegularFile == true, info.isSymbolicLink != true,
                  let size = info.fileSize, (1...limit).contains(size) else { throw ExplorationError.size }
            let handle = try FileHandle(forReadingFrom: file)
            defer { try? handle.close() }
            guard let data = try handle.read(upToCount: size + 1), data.count == size else { throw ExplorationError.size }
            if png { return .textures(try MapTextures(save: save, png: data)) }
            return .exploration(try AtlasExploration(data: data, worldID: save.worldID, width: save.width, height: save.height))
        }
    }

    private enum ResultLayer: Sendable {
        case survey(AtlasSurvey), textures(MapTextures), exploration(AtlasExploration)
    }

    private func run(_ operation: @escaping @Sendable () throws -> ResultLayer) {
        guard !loading else { return }
        loading = true
        job = Task {
            defer { loading = false; job = nil }
            let worker = Task.detached(priority: .userInitiated, operation: operation)
            do {
                let result = try await withTaskCancellationHandler { try await worker.value } onCancel: { worker.cancel() }
                try Task.checkCancellation()
                switch result {
                case .survey(let survey):
                    layers.survey = survey
                    layers.index = -1
                    layer = nil
                case .textures(let textures): layers.textures = textures
                case .exploration(let exploration): layers.mask = exploration
                }
            } catch is CancellationError {
            } catch { message = error.localizedDescription }
        }
    }
}

struct WorldMapPins: View {
    let save: WorldSave
    let coordinate: CGPoint?
    @Binding var layers: MapLayers
    let jump: (CGPoint) -> Void
    @State private var name = ""
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Section("我的标记") {
            TextField("标记名称", text: $name)
            Button("标记此坐标", systemImage: "mappin.and.ellipse") {
                guard let coordinate else { return }
                let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
                layers.pins.append(WorldPin(name: title.isEmpty ? "标记 \(layers.pins.count + 1)" : title,
                                            x: Int(coordinate.x), y: Int(coordinate.y)))
                layers.storePins(save)
                name = ""
            }
            .disabled(coordinate == nil || name.utf8.count > 100 || layers.pins.count >= 500)
            ForEach(layers.pins) { pin in
                Button("\(pin.name) · \(pin.x), \(pin.y)") { jump(pin.point); dismiss() }
            }
            .onDelete { indices in
                layers.pins.remove(atOffsets: indices)
                layers.storePins(save)
            }
        }
        Section("世界记录") {
            Picker("显示", selection: $layers.recordType) {
                ForEach(MapRecords.allCases, id: \.self) { type in Text(type.rawValue).tag(type) }
            }
            if layers.recordType != .off {
                let pins = layers.recordType.pins(save)
                NavigationLink("定位 · \(pins.count)") {
                    List(pins) { pin in
                        Button("\(pin.name) · \(pin.x), \(pin.y)") { jump(pin.point); dismiss() }
                    }
                    .navigationTitle(layers.recordType.rawValue)
                }
            }
        }
    }
}
