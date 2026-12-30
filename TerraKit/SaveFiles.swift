import Foundation
import CryptoKit

func cancellableWork<T: Sendable>(_ operation: @escaping @Sendable () throws -> T) async throws -> T {
    try Task.checkCancellation()
    let worker = Task.detached(priority: .userInitiated) {
        try Task.checkCancellation()
        return try operation()
    }
    return try await withTaskCancellationHandler {
        let result = try await worker.value
        try Task.checkCancellation()
        return result
    } onCancel: {
        worker.cancel()
    }
}

enum SaveKind: String, CaseIterable, Sendable {
    case player = "plr"
    case world = "wld"

    var folder: String { self == .player ? "Players" : "Worlds" }
    var title: String { self == .player ? "人物" : "世界" }
    var symbol: String { self == .player ? "person.fill" : "globe.asia.australia.fill" }
    var limit: Int { (self == .player ? 4 : 128) * 1024 * 1024 }
}

struct SaveFile: Identifiable, Sendable {
    let url: URL
    let kind: SaveKind
    let modified: Date
    let size: Int
    var id: URL { url }
    var name: String { url.deletingPathExtension().lastPathComponent }
}

enum FileIssue: String, LocalizedError {
    case invalidName = "名称为空、过长或包含无效字符。"
    case duplicate = "目标文件已存在，请更换名称。"
    case wrongFolder = "请选择包含 Players 或 Worlds 的 Terraria 文件夹，也可以单独选择这两个文件夹。"
    case unsafe = "文件不是普通存档，或大小超出允许范围。"
    case conflict = "游戏或其他程序已修改这份存档。未覆盖文件，请重新打开后再编辑。"
    case verification = "写入后校验失败，请检查原文件和备份。"
    case unavailable = "无法访问存档，请重新选择 Terraria 文件夹。"
    case modded = "检测到 tModLoader 扩展文件，无法安全写回。"
    var errorDescription: String? { rawValue }
}

final class LibraryFolder: Sendable {
    let url: URL
    private let granted: Bool

    init(_ url: URL) {
        self.url = url
        granted = url.startAccessingSecurityScopedResource()
    }

    deinit {
        if granted { url.stopAccessingSecurityScopedResource() }
    }

    func bookmark() throws -> Data {
        #if targetEnvironment(macCatalyst)
        let options: URL.BookmarkCreationOptions = .withSecurityScope
        #else
        let options: URL.BookmarkCreationOptions = .minimalBookmark
        #endif
        return try url.bookmarkData(options: options, includingResourceValuesForKeys: nil, relativeTo: nil)
    }

    static func reopen(_ data: Data) throws -> LibraryFolder {
        var stale = false
        var options: URL.BookmarkResolutionOptions = [.withoutUI]
        #if targetEnvironment(macCatalyst)
        options.insert(.withSecurityScope)
        #endif
        let url = try URL(resolvingBookmarkData: data, options: options, relativeTo: nil, bookmarkDataIsStale: &stale)
        return LibraryFolder(url)
    }

    func scan() throws -> [SaveFile] {
        let fm = FileManager.default
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey, .contentModificationDateKey]
        var result: [SaveFile] = []
        var found = false
        for kind in SaveKind.allCases {
            let dir = url.lastPathComponent == kind.folder ? url : url.appendingPathComponent(kind.folder, isDirectory: true)
            guard fm.fileExists(atPath: dir.path) else { continue }
            let info = try dir.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            guard info.isDirectory == true, info.isSymbolicLink != true else { continue }
            found = true
            let files = try fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: Array(keys), options: [.skipsHiddenFiles])
            for file in files where file.pathExtension.lowercased() == kind.rawValue {
                guard let values = try? file.resourceValues(forKeys: keys),
                      values.isRegularFile == true, values.isSymbolicLink != true else { continue }
                result.append(SaveFile(url: file, kind: kind, modified: values.contentModificationDate ?? .distantPast, size: values.fileSize ?? 0))
            }
        }
        guard found else { throw FileIssue.wrongFolder }
        return result.sorted { $0.modified > $1.modified }
    }
}

struct BackupNote: Codable, Sendable, Equatable {
    var name = ""
    var note = ""
}

struct SaveStore: Sendable {
    let file: SaveFile
    let backups: URL

    init(_ file: SaveFile, base: URL = URL.applicationSupportDirectory) {
        self.file = file
        let key = SHA256.hash(data: Data(file.url.standardizedFileURL.path.utf8)).map { String(format: "%02x", $0) }.joined()
        backups = base.appending(path: "Backups").appending(path: key)
    }

    private func isBackup(_ url: URL) -> Bool {
        let stem = url.deletingPathExtension().lastPathComponent
        guard url.deletingLastPathComponent().standardizedFileURL.path == backups.standardizedFileURL.path,
              url.pathExtension == file.kind.rawValue, stem.count == 50, stem.dropFirst(13).first == "-",
              Int64(stem.prefix(13)) != nil, UUID(uuidString: String(stem.suffix(36))) != nil else { return false }
        return (try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])).map {
            $0.isRegularFile == true && $0.isSymbolicLink != true
        } ?? false
    }

    func note(for url: URL) throws -> BackupNote {
        guard isBackup(url) else { throw FileIssue.unsafe }
        let metadata = url.appendingPathExtension("json")
        guard FileManager.default.fileExists(atPath: metadata.path) else { return BackupNote() }
        return try JSONDecoder().decode(BackupNote.self, from: load(metadata))
    }

    func annotate(_ url: URL, with note: BackupNote) throws {
        guard isBackup(url) else { throw FileIssue.unsafe }
        guard note.name.count <= 64, note.note.count <= 500,
              !note.name.contains("\0"), !note.note.contains("\0") else { throw FileIssue.invalidName }
        try JSONEncoder().encode(note).write(to: url.appendingPathExtension("json"), options: .atomic)
    }

    func removeBackup(_ url: URL) throws {
        guard isBackup(url) else { throw FileIssue.unsafe }
        let fm = FileManager.default
        let metadata = url.appendingPathExtension("json")
        if fm.fileExists(atPath: metadata.path) {
            guard try metadata.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else { throw FileIssue.unsafe }
            try fm.removeItem(at: metadata)
        }
        try fm.removeItem(at: url)
    }

    func prune(keeping count: Int, protecting latest: URL) throws {
        guard count > 0, isBackup(latest) else { throw FileIssue.unsafe }
        for url in try history().filter({ $0 != latest }).dropFirst(count - 1) {
            try removeBackup(url)
        }
    }

    func export(_ data: Data, named name: String, to folder: URL) throws -> URL {
        try Self.create(data, kind: file.kind, named: name, to: folder, excluding: file.url)
    }

    static func create(_ data: Data, kind: SaveKind, named name: String, to folder: URL, excluding source: URL? = nil) throws -> URL {
        let stem = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !stem.isEmpty, stem.utf8.count <= 250, !stem.hasPrefix("."),
              stem.rangeOfCharacter(from: CharacterSet(charactersIn: "/:\\").union(.controlCharacters)) == nil else {
            throw FileIssue.invalidName
        }
        guard folder.isFileURL, (1...kind.limit).contains(data.count) else { throw FileIssue.unsafe }
        let access = folder.startAccessingSecurityScopedResource()
        defer { if access { folder.stopAccessingSecurityScopedResource() } }
        let target = folder.appendingPathComponent(stem).appendingPathExtension(kind.rawValue)
        guard target.standardizedFileURL != source?.standardizedFileURL else { throw FileIssue.duplicate }
        var error: NSError?
        var result: Result<Void, Error>?
        NSFileCoordinator().coordinate(writingItemAt: target, options: [], error: &error) { url in
            result = Result {
                guard !FileManager.default.fileExists(atPath: url.path) else { throw FileIssue.duplicate }
                try data.write(to: url, options: .withoutOverwriting)
                let written = SaveFile(url: url, kind: kind, modified: .now, size: data.count)
                guard try SaveStore(written).load(url) == data else { throw FileIssue.verification }
            }
        }
        if let error { throw error }
        guard let result else { throw FileIssue.unavailable }
        try result.get()
        return target
    }

    func history() throws -> [URL] {
        guard FileManager.default.fileExists(atPath: backups.path) else { return [] }
        return try FileManager.default.contentsOfDirectory(at: backups, includingPropertiesForKeys: nil)
            .filter(isBackup)
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
    }

    func load(_ url: URL) throws -> Data {
        let attrs = try FileManager.default.attributesOfItem(atPath: url.path)
        guard attrs[.type] as? FileAttributeType == .typeRegular,
              let size = attrs[.size] as? Int, (1...file.kind.limit).contains(size) else { throw FileIssue.unsafe }
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        guard let data = try handle.read(upToCount: size + 1), data.count == size else { throw FileIssue.conflict }
        return data
    }

    func read() throws -> Data {
        var error: NSError?
        var result: Result<Data, Error>?
        NSFileCoordinator().coordinate(readingItemAt: file.url, options: [], error: &error) { url in
            result = Result { try load(url) }
        }
        if let error { throw error }
        guard let result else { throw FileIssue.unavailable }
        return try result.get()
    }

    @discardableResult
    func write(_ data: Data, replacing original: Data) throws -> URL? {
        guard (1...file.kind.limit).contains(data.count) else { throw FileIssue.unsafe }
        var error: NSError?
        var result: Result<URL?, Error>?
        NSFileCoordinator().coordinate(writingItemAt: file.url, options: .forReplacing, error: &error) { url in
            result = Result {
                let fm = FileManager.default
                let sidecar = url.deletingPathExtension().appendingPathExtension("t" + file.kind.rawValue)
                guard !fm.fileExists(atPath: sidecar.path) else { throw FileIssue.modded }
                guard try load(url) == original else { throw FileIssue.conflict }
                guard data != original else { return nil }
                try fm.createDirectory(at: backups, withIntermediateDirectories: true)
                let stamp = Int64(Date.now.timeIntervalSince1970 * 1000)
                let backup = backups.appending(path: "\(stamp)-\(UUID()).\(file.kind.rawValue)")
                try original.write(to: backup, options: .withoutOverwriting)
                guard try load(backup) == original else { throw FileIssue.verification }
                guard try load(url) == original else { throw FileIssue.conflict }
                try data.write(to: url, options: .atomic)
                guard try load(url) == data else { throw FileIssue.verification }
                return backup
            }
        }
        if let error { throw error }
        guard let result else { throw FileIssue.unavailable }
        return try result.get()
    }
}
