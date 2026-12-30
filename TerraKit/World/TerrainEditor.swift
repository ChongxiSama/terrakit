import SwiftUI
import UniformTypeIdentifiers

private struct BlueprintFile: FileDocument {
    static let readableContentTypes: [UTType] = [.json]
    let value: Blueprint

    init(_ value: Blueprint) { self.value = value }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents, data.count <= 600000 else { throw TerrainError.invalid }
        value = try JSONDecoder().decode(Blueprint.self, from: data)
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        try FileWrapper(regularFileWithContents: JSONEncoder().encode(value))
    }
}

struct TerrainEditor: View {
    @Binding var save: WorldSave
    var origin: CGPoint? = nil
    @Environment(\.dismiss) private var dismiss
    @State private var grid: TerrainGrid?
    @State private var page: TerrainPage?
    @State private var edits = TerrainEdits()
    @State private var history = EditHistory<[TerrainCell]>()
    @State private var tool: TerrainTool = .block
    @State private var value = 1
    @State private var custom = ""
    @State private var brush = false
    @State private var selection = Set<Int>()
    @State private var size = 32
    @State private var x = ""
    @State private var y = ""
    @State private var blueprint: Blueprint?
    @State private var exporting = false
    @State private var importing = false
    @State private var busy = false
    @State private var message: String?
    @State private var confirm = false
    @State private var touched = false
    @State private var info = "拖动框选，松手应用。带附属数据的物件受保护。"

    var body: some View {
        NavigationStack {
            Group {
                if let page {
                    VStack(spacing: 12) {
                        navigation(page)
                        palette
                        TerrainCanvas(page: page, selection: $selection, brush: brush && tool != .copy, apply: apply)
                            .aspectRatio(CGFloat(page.w)/CGFloat(page.h), contentMode: .fit)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                            .frame(maxWidth: 720, maxHeight: .infinity)
                        Text(info).font(.footnote).foregroundStyle(.secondary)
                        tools
                    }
                    .padding()
                    .frame(maxWidth: 760, maxHeight: .infinity)
                    .frame(maxWidth: .infinity)
                } else if busy {
                    ProgressView("读取地形…")
                } else {
                    ContentUnavailableView("无法载入地形", systemImage: "square.grid.3x3")
                }
            }
            .navigationTitle("地形编辑")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { if touched { confirm = true } else { dismiss() } }
                }
                ToolbarItemGroup(placement: .primaryAction) {
                    Button("撤销", systemImage: "arrow.uturn.backward") { moveHistory(false) }.disabled(!history.canUndo)
                    Button("重做", systemImage: "arrow.uturn.forward") { moveHistory(true) }.disabled(!history.canRedo)
                    Button("应用") { Task { await finish() } }.disabled(!touched)
                }
            }
            .disabled(busy)
            .overlay { if busy && page != nil { ProgressView("更新地图…").padding().background(.regularMaterial, in: .rect(cornerRadius: 14)) } }
            .alert("地形编辑", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("好") {}
            } message: { Text(message ?? "") }
            .confirmationDialog("放弃本次地形修改？", isPresented: $confirm, titleVisibility: .visible) {
                Button("放弃修改", role: .destructive) { dismiss() }
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
                do {
                    let url = try result.get()
                    let access = url.startAccessingSecurityScopedResource()
                    defer { if access { url.stopAccessingSecurityScopedResource() } }
                    let values = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
                    guard values.isRegularFile == true, values.isSymbolicLink != true else {
                        throw TerrainError.invalid
                    }
                    let handle = try FileHandle(forReadingFrom: url)
                    defer { try? handle.close() }
                    guard let bytes = try handle.read(upToCount: 600001), bytes.count <= 600000 else { throw TerrainError.invalid }
                    let decoded = try JSONDecoder().decode(Blueprint.self, from: bytes)
                    _ = try decoded.unpack(frames: save.tileFrames, version: save.version)
                    blueprint = decoded
                    tool = .paste
                } catch { message = error.localizedDescription }
            }
            .fileExporter(isPresented: $exporting, document: blueprint.map(BlueprintFile.init), contentType: .json, defaultFilename: "TerraKit-建筑") { result in
                if case .failure(let error) = result { message = error.localizedDescription }
            }
            .task { await load() }
        }
        .interactiveDismissDisabled(touched || busy)
    }

    private func navigation(_ page: TerrainPage) -> some View {
        HStack {
            TextField("X", text: $x)
            TextField("Y", text: $y)
            Button("跳转") {
                guard let a = Int(x), let b = Int(y), (0..<save.width).contains(a), (0..<save.height).contains(b) else {
                    message = TerrainError.bounds.localizedDescription
                    return
                }
                go(a,b)
            }
            Menu("\(size) 格") {
                ForEach([8,16,32,64,128], id: \.self) { n in
                    Button("\(n) × \(n)") { go(page.x, page.y, n) }
                }
            }
        }
        .keyboardType(.numberPad)
        .textFieldStyle(.roundedBorder)
    }

    private var palette: some View {
        HStack {
            Picker("工具", selection: $tool) {
                ForEach(TerrainTool.allCases, id: \.self) { t in
                    Text(t.rawValue).tag(t).disabled(t == .paste && blueprint == nil)
                }
            }
            .onChange(of: tool) {
                custom = ""
                value = tool.options.first(where: { $0.0 > 0 })?.0 ?? 0
            }
            if !tool.options.isEmpty {
                Picker("材料", selection: $value) {
                    if tool == .block || tool == .wall { Text("自定 ID").tag(-100) }
                    ForEach(tool.options, id: \.0) { row in Text(row.1).tag(row.0) }
                }
            }
            if value == -100 {
                TextField("ID", text: $custom)
                    .textFieldStyle(.roundedBorder)
                    .keyboardType(.numberPad)
                    .frame(maxWidth: 74)
            }
            Spacer()
            if tool != .copy && tool != .paste && tool != .furniture {
                Button(brush ? "画笔" : "框选", systemImage: brush ? "paintbrush" : "rectangle.dashed") { brush.toggle() }
            }
        }
        .font(.subheadline)
    }

    private var tools: some View {
        VStack(spacing: 10) {
            if let page {
                HStack(spacing: 26) {
                    Button("左", systemImage: "arrow.left") { go(page.x-page.w, page.y) }
                    Button("上", systemImage: "arrow.up") { go(page.x, page.y-page.h) }
                    Text("左上 (\(page.x), \(page.y))").font(.caption.monospacedDigit())
                    Button("下", systemImage: "arrow.down") { go(page.x, page.y+page.h) }
                    Button("右", systemImage: "arrow.right") { go(page.x+page.w, page.y) }
                }
                .labelStyle(.iconOnly)
            }
            HStack {
                Button("导入蓝图") { importing = true }
                if let blueprint {
                    Text("\(blueprint.width) × \(blueprint.height)").font(.caption)
                    Button("粘贴") { tool = .paste }
                    Button("导出蓝图") { exporting = true }
                }
            }
            Text("复制时框选建筑，粘贴时点击左上角。换区会保留修改并重置区内撤销记录。应用后还需保存世界。")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private func load() async {
        guard grid == nil else { return }
        busy = true
        defer { busy = false }
        do {
            grid = try await Task.detached(priority: .userInitiated) { [world = save] in
                try TerrainGrid(data: world.terrainBytes(), width: world.width, height: world.height, frames: world.tileFrames)
            }.value
            edits = save.terrain
            go(Int(origin?.x ?? CGFloat(save.spawnX))-size/2, Int(origin?.y ?? CGFloat(save.spawnY))-size/2)
        } catch { message = error.localizedDescription }
    }

    private func go(_ a: Int, _ b: Int, _ newSize: Int? = nil) {
        guard let grid else { return }
        do {
            try page?.commit(to: &edits, height: grid.height)
            size = newSize ?? size
            let next = try TerrainPage(grid: grid, edits: edits, x: a, y: b, size: size)
            page = next
            history.reset()
            x = String(next.x)
            y = String(next.y)
            selection = []
        } catch { message = error.localizedDescription }
    }

    private func moveHistory(_ redo: Bool) {
        guard var updated = page else { return }
        if let cells = redo ? history.redo(updated.cells) : history.undo(updated.cells) {
            updated.cells = cells
            page = updated
        }
    }

    private func apply(_ first: Int, _ last: Int) {
        defer { selection = [] }
        guard var updated = page else { return }
        do {
            let original = updated.cells
            switch tool {
            case .copy:
                blueprint = try updated.copied(first,last,version: save.version)
                tool = .paste
                info = "已复制，点选粘贴位置。"
                return
            case .paste, .furniture:
                try updated.stamp(at: last, tool: tool, value: value, blueprint: blueprint, frames: save.tileFrames, version: save.version)
            default:
                let chosen = value == -100 ? Int(custom) : value
                guard let chosen, value != -100 || chosen >= 0 else { throw TerrainError.invalid }
                try updated.draw(Array(selection), tool: tool, value: chosen, frames: save.tileFrames)
            }
            let cell = updated.cells[last]
            info = "X \(updated.x+last%updated.w) · Y \(updated.y+last/updated.w) · 方块 \(cell.tile < 0 ? "空" : String(cell.tile)) · 墙 \(cell.wall)"
            if original != updated.cells {
                history.record(original)
                page = updated
                touched = true
            }
        } catch { message = error.localizedDescription }
    }

    private func finish() async {
        guard let grid, !busy else { return }
        busy = true
        defer { busy = false }
        do {
            try page?.commit(to: &edits, height: grid.height)
            let next = try await Task.detached(priority: .userInitiated) { [world = save, edits] in
                var updated = world
                try updated.applyTerrain(edits)
                return updated
            }.value
            save = next
            dismiss()
        } catch { message = error.localizedDescription }
    }
}

private struct TerrainCanvas: View {
    let page: TerrainPage
    @Binding var selection: Set<Int>
    let brush: Bool
    let apply: (Int, Int) -> Void
    @State private var previous: Int?

    var body: some View {
        GeometryReader { geometry in
            Canvas { context, size in
                let dx = size.width / CGFloat(page.w)
                let dy = size.height / CGFloat(page.h)
                for (i, cell) in page.cells.enumerated() {
                    let box = CGRect(x: CGFloat(i%page.w)*dx, y: CGFloat(i/page.w)*dy, width: dx, height: dy)
                    let rgb = WorldRaster.previewRGB(cell)
                    let color = Color(red: Double(rgb >> 16)/255, green: Double(rgb >> 8 & 255)/255, blue: Double(rgb & 255)/255)
                    context.fill(Path(box), with: .color(color))
                    if dx >= 9 { context.stroke(Path(box), with: .color(.black.opacity(0.25)), lineWidth: 0.5) }
                    if cell.framed { context.stroke(Path(box.insetBy(dx: 1, dy: 1)), with: .color(.white.opacity(0.7)), lineWidth: 1) }
                    let colors: [Color] = [.red,.blue,.green,.yellow]
                    let wires = (cell.second >> 1 & 7) | (cell.third >> 2 & 8)
                    for j in 0..<4 where wires & (1 << j) != 0 {
                        let line = CGRect(x: box.minX, y: box.minY + CGFloat(j)*dy/4, width: dx, height: max(1,dy/5))
                        context.fill(Path(line), with: .color(colors[j]))
                    }
                    if selection.contains(i) { context.fill(Path(box), with: .color(.white.opacity(0.5))) }
                }
            }
            .contentShape(Rectangle())
            .highPriorityGesture(DragGesture(minimumDistance: 0).onChanged { gesture in
                let first = index(gesture.startLocation, geometry.size)
                let last = index(gesture.location, geometry.size)
                if brush {
                    let from = previous ?? first
                    let dx = last%page.w-from%page.w
                    let dy = last/page.w-from/page.w
                    let steps = max(1, abs(dx), abs(dy))
                    for n in 0...steps {
                        let row = from/page.w + dy*n/steps
                        selection.insert(row*page.w + from%page.w + dx*n/steps)
                    }
                } else {
                    selection = Set(page.selection(first,last))
                }
                previous = last
            }.onEnded { gesture in
                previous = nil
                apply(index(gesture.startLocation,geometry.size),index(gesture.location,geometry.size))
            })
        }
    }

    private func index(_ point: CGPoint, _ size: CGSize) -> Int {
        let x = min(page.w-1,max(0,Int(point.x*CGFloat(page.w)/max(1,size.width))))
        let y = min(page.h-1,max(0,Int(point.y*CGFloat(page.h)/max(1,size.height))))
        return y*page.w+x
    }
}
