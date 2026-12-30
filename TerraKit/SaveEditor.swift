import SwiftUI
import CoreGraphics

protocol GameSave: Sendable {
    init(data: Data) throws
    init(data: Data, onProgress: (@Sendable (Double, CGImage?) -> Void)?) throws
    func encoded() throws -> Data
    func matchesReadback(_ copy: Self) throws -> Bool
    func changes(from old: Self, checkingOnly: Bool) -> SaveChanges
    var name: String { get }
    var version: Int { get }
}

extension GameSave {
    func verifiedData() throws -> Data {
        let bytes = try encoded()
        let verify = try Self(data: bytes)
        guard verify.version == version, verify.name == name, try matchesReadback(verify) else { throw FileIssue.verification }
        return bytes
    }

    init(data: Data, onProgress: (@Sendable (Double, CGImage?) -> Void)?) throws {
        onProgress?(0.5, nil)
        try self.init(data: data)
        onProgress?(1, nil)
    }
}

extension PlayerSave: GameSave {
    func matchesReadback(_ copy: Self) -> Bool {
        changes(from: copy, checkingOnly: true).count == 0 && playTicks == copy.playTicks
    }
}

extension WorldSave: GameSave {
    func matchesReadback(_ copy: Self) throws -> Bool {
        let expected = try editedTerrainBytes()
        guard expected == copy.terrainBytes(), chests == copy.chests, signs == copy.signs,
              entities.count == copy.entities.count, npcs.count == copy.npcs.count else { return false }
        return zip(entities, copy.entities).allSatisfy { a, b in
            a.items == b.items && a.logic == b.logic && a.pose == b.pose && a.on == b.on
        }
    }
}

struct EditorSession {
    let fileName: String
    let dirty: Bool
    let canUndo: Bool
    let canRedo: Bool
    let changeHistory: (Bool) -> Void
    let canBackup: Bool
    let close: () -> Void
    let showBackups: () -> Void
    let requestSave: () -> Void
}

struct EditorToolbarContent: ToolbarContent {
    let session: EditorSession
    var showCloseButton = true
    var inspectorPresented: Binding<Bool>? = nil

    var body: some ToolbarContent {
        if showCloseButton {
            ToolbarItem(placement: .cancellationAction) {
                Button("关闭", systemImage: "xmark", action: session.close)
                    .keyboardShortcut("w", modifiers: .command)
            }
        }
        ToolbarItemGroup(placement: .primaryAction) {
            Menu("编辑历史", systemImage: "arrow.uturn.backward.circle") {
                Button("撤销", systemImage: "arrow.uturn.backward") { session.changeHistory(false) }
                    .keyboardShortcut("z")
                    .disabled(!session.canUndo)
                Button("重做", systemImage: "arrow.uturn.forward") { session.changeHistory(true) }
                    .keyboardShortcut("z", modifiers: [.command, .shift])
                    .disabled(!session.canRedo)
            }
            .disabled(!session.canUndo && !session.canRedo)
            Button("备份", systemImage: "clock.arrow.circlepath", action: session.showBackups)
                .disabled(!session.canBackup)
            if let inspectorPresented {
                Button("检查器", systemImage: "sidebar.right") {
                    withAnimation(.snappy(duration: 0.25)) {
                        inspectorPresented.wrappedValue.toggle()
                    }
                }
            }
            Button("保存", action: session.requestSave)
                .buttonStyle(.borderedProminent)
                .disabled(!session.dirty)
                .keyboardShortcut("s", modifiers: .command)
        }
    }
}

struct SaveEditor<Save: GameSave, Editor: View>: View {
    let store: SaveStore
    let onClose: () -> Void
    @ViewBuilder let editor: (Binding<Save>, EditorSession) -> Editor
    @State private var document: Save?
    @State private var original = Data()
    @State private var dirty = false
    @State private var busy = false
    @State private var loadingTask: Task<Void, Never>?
    @State private var loadProgress: Double = 0
    @State private var loadPreview: CGImage?
    @State private var message: String?
    @State private var history = EditHistory<Save>()
    @State private var baseline: Save?
    @State private var restoring = false
    @AppStorage("backupRetention") private var retention = 0
    @State private var cleanupFailure: String?
    @State private var showingBackups = false
    @State private var confirmDiscard = false
    @State private var confirmSave = false
    @State private var savedToast = false
    @State private var toastTask: Task<Void, Never>?

    private var session: EditorSession {
        EditorSession(
            fileName: store.file.url.lastPathComponent,
            dirty: dirty,
            canUndo: history.canUndo,
            canRedo: history.canRedo,
            changeHistory: { redo in
                guard !busy, let current = document else { return }
                let next = redo ? history.redo(current) : history.undo(current)
                if let next {
                    document = next
                    updateDirty(next)
                }
            },
            canBackup: !original.isEmpty,
            close: {
                if dirty { confirmDiscard = true } else { onClose() }
            },
            showBackups: { showingBackups = true },
            requestSave: { confirmSave = true }
        )
    }

    var body: some View {
        ZStack {
            if let binding = Binding($document) {
                editor(Binding(get: { binding.wrappedValue }, set: { value in
                    let current = binding.wrappedValue
                    guard value.changes(from: current, checkingOnly: true).count > 0 else { return }
                    history.record(current)
                    if let world = value as? WorldSave, let prior = current as? WorldSave, world.map !== prior.map {
                        history.limitSnapshots(to: 3) { ($0 as? WorldSave).map { ObjectIdentifier($0.map) } }
                    }
                    binding.wrappedValue = value
                    updateDirty(value)
                }), session)
                .environment(\.saveVersion, binding.wrappedValue.version)
                .transition(.opacity)
            } else if !busy {
                NavigationStack {
                    ContentUnavailableView(
                        "无法打开存档",
                        systemImage: "doc.badge.ellipsis",
                        description: Text(store.file.url.lastPathComponent)
                    )
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("返回", action: onClose)
                        }
                    }
                }
            } else if store.file.kind == .world {
                WorldLoadingCanvas(
                    fileName: store.file.name,
                    fileSize: store.file.size,
                    progress: loadProgress,
                    preview: loadPreview,
                    onCancel: {
                        loadingTask?.cancel()
                        onClose()
                    }
                )
                .transition(.opacity)
            } else {
                Color(uiColor: .systemGroupedBackground)
                    .ignoresSafeArea()
            }
        }
        .animation(.smooth(duration: 0.24), value: document != nil)
        .disabled(busy && document != nil)
        .overlay {
            if busy && (document != nil || store.file.kind == .player) {
                VStack(spacing: 12) {
                    ProgressView()
                        .controlSize(.regular)
                    Text(document == nil ? "正在读取人物存档" : "正在校验并保存")
                        .font(.subheadline.weight(.medium))
                }
                .padding(.horizontal, 26)
                .padding(.vertical, 20)
                .glassEffect(.regular, in: .rect(cornerRadius: 20))
                .transition(.scale(scale: 0.94).combined(with: .opacity))
            }
        }
        .task(id: store.file.url) {
            let task = Task { await open() }
            loadingTask = task
            await withTaskCancellationHandler { await task.value } onCancel: { task.cancel() }
        }
        .overlay(alignment: .top) {
            if savedToast {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                    Text("已保存")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.primary)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .glassEffect(.regular, in: .capsule)
                .shadow(color: .black.opacity(0.12), radius: 12, y: 4)
                .padding(.top, 12)
                .allowsHitTesting(false)
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .onDisappear { toastTask?.cancel() }
        .sheet(isPresented: $showingBackups) {
            if let document {
                BackupBrowser(store: store, document: document, dirty: dirty, retention: $retention) { url in
                    showingBackups = false
                    Task { await open(backup: url) }
                }
            }
        }
        .sheet(isPresented: $confirmSave) {
            if let document, let baseline {
                SaveReview(store: store, document: document, baseline: baseline, restoring: restoring) {
                    confirmSave = false
                    Task { await save() }
                }
            }
        }
        .alert("放弃未保存的修改？", isPresented: $confirmDiscard) {
            Button("放弃修改", role: .destructive) { onClose() }
            Button("继续编辑", role: .cancel) {}
        }
        .alert("已保存，但未能清理旧备份", isPresented: Binding(get: { cleanupFailure != nil }, set: { _ in })) {
            Button("好") { cleanupFailure = nil; onClose() }
        } message: { Text(cleanupFailure ?? "") }
        .alert("存档操作失败", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("好", role: .cancel) {}
        } message: { Text(message ?? "") }
    }

    private func updateDirty(_ value: Save) {
        guard let baseline else { return }
        dirty = restoring || value.changes(from: baseline, checkingOnly: true).count > 0
    }

    private func open(backup: URL? = nil) async {
        guard !busy else { return }
        busy = true
        loadProgress = 0
        loadPreview = nil
        defer { busy = false }
        do {
            let bytes = try await cancellableWork { [store] in
                if let backup { return try store.load(backup) }
                return try store.read()
            }
            if backup == nil { original = bytes }
            let (stream, continuation) = AsyncStream<(Double, CGImage?)>.makeStream()
            let progressTask = Task { @MainActor in
                for await (value, image) in stream {
                    loadProgress = max(loadProgress, value)
                    if let image { loadPreview = image }
                }
            }
            defer {
                continuation.finish()
                progressTask.cancel()
            }
            let loaded = try await cancellableWork {
                let result = try Save(data: bytes) { value, image in
                    continuation.yield((value, image))
                }
                continuation.finish()
                return result
            }
            loadProgress = 1
            if backup == nil { baseline = loaded }
            restoring = backup != nil
            history.reset()
            document = loaded
            loadPreview = nil
            dirty = backup != nil
        } catch {
            if !(error is CancellationError) {
                message = error.localizedDescription
            }
        }
    }

    private func save() async {
        guard let document, !busy else { return }
        busy = true
        defer { busy = false }
        do {
            let (bytes, cleanupError) = try await Task.detached(priority: .userInitiated) { [store, original, retention] () -> (Data, String?) in
                let bytes = try document.verifiedData()
                var cleanupError: String?
                if let latest = try store.write(bytes, replacing: original), retention > 0 {
                    do { try store.prune(keeping: retention, protecting: latest) }
                    catch { cleanupError = error.localizedDescription }
                }
                return (bytes, cleanupError)
            }.value
            original = bytes
            baseline = document
            restoring = false
            dirty = false
            cleanupFailure = cleanupError
            if cleanupError == nil {
                showSavedToast()
            }
        } catch {
            message = error.localizedDescription
        }
    }

    private func showSavedToast() {
        toastTask?.cancel()
        withAnimation(.snappy(duration: 0.25)) {
            savedToast = true
        }
        toastTask = Task {
            try? await Task.sleep(for: .seconds(1.8))
            guard !Task.isCancelled else { return }
            withAnimation(.smooth(duration: 0.25)) {
                savedToast = false
            }
        }
    }
}

private struct WorldLoadingCanvas: View {
    let fileName: String
    let fileSize: Int
    let progress: Double
    let preview: CGImage?
    let onCancel: () -> Void
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.displayScale) private var displayScale
    @State private var appeared = false

    private var isDark: Bool { colorScheme == .dark }
    private var clamped: Double { min(1, max(0, progress)) }

    private var aspectRatio: CGFloat {
        guard let preview, preview.height > 0 else { return 3.5 }
        return CGFloat(preview.width) / CGFloat(preview.height)
    }

    var body: some View {
        VStack(spacing: 24) {
            liveTerrainFrame
                .aspectRatio(aspectRatio, contentMode: .fit)
                .frame(maxWidth: 760)
                .scaleEffect(appeared ? 1 : 0.97)
                .opacity(appeared ? 1 : 0)

            HStack(spacing: 14) {
                ProgressView()
                    .controlSize(.small)
                    .tint(isDark ? .white : .secondary)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 8) {
                        Text(fileName)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(isDark ? Color.white : Color.primary)
                            .lineLimit(1)
                        Text(fileSize.formatted(.byteCount(style: .file)))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(isDark ? Color.white.opacity(0.55) : Color.secondary)
                    }
                    Text(preview == nil ? "读取世界数据…" : "正在逐列绘制地形 · \(Int((clamped * 100).rounded()))%")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(isDark ? Color.white.opacity(0.75) : Color.secondary)
                        .contentTransition(.numericText())
                        .animation(.snappy(duration: 0.2), value: Int((clamped * 100).rounded()))
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .glassEffect(.regular, in: .capsule)
            .opacity(appeared ? 1 : 0)
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(alignment: .topLeading) {
            Button("取消", systemImage: "chevron.backward", action: onCancel)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(isDark ? Color.white.opacity(0.85) : Color.primary.opacity(0.85))
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .glassEffect(.regular, in: .capsule)
                .padding(16)
        }
        .background {
            ZStack {
                if isDark {
                    Color(red: 0.05, green: 0.06, blue: 0.09)
                } else {
                    Color(uiColor: .systemGroupedBackground)
                }

                Canvas { context, size in
                    let step: CGFloat = 28
                    let scale = max(1, displayScale)
                    let px = 1 / scale
                    var grid = Path()
                    for x in stride(from: 0, through: size.width, by: step) {
                        let alignedX = floor(x * scale) / scale
                        grid.addRect(CGRect(x: alignedX, y: 0, width: px, height: size.height))
                    }
                    for y in stride(from: 0, through: size.height, by: step) {
                        let alignedY = floor(y * scale) / scale
                        grid.addRect(CGRect(x: 0, y: alignedY, width: size.width, height: px))
                    }
                    context.fill(grid, with: .color(isDark ? Color.white.opacity(0.05) : Color.primary.opacity(0.05)))
                }
            }
            .ignoresSafeArea()
        }
        .onAppear {
            withAnimation(.smooth(duration: 0.25)) {
                appeared = true
            }
        }
    }

    private var liveTerrainFrame: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let height = proxy.size.height
            let scanX = width * clamped

            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(isDark ? Color.white.opacity(0.03) : Color.primary.opacity(0.04))

                if let preview {
                    Image(decorative: preview, scale: 1)
                        .resizable()
                        .interpolation(.none)
                        .frame(width: width, height: height)
                        .mask(alignment: .leading) {
                            Rectangle()
                                .frame(width: max(0, scanX), height: height)
                        }
                }

                if clamped > 0.01 && clamped < 0.995 {
                    LinearGradient(
                        colors: [.clear, Color.white.opacity(0.28), Color.white.opacity(0.9)],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                    .frame(width: min(26, max(4, scanX)), height: height)
                    .offset(x: max(0, scanX - min(26, max(4, scanX))))
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.14), lineWidth: 1)
            )
        }
    }
}
