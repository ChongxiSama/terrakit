import Foundation

@main
enum SaveStoreTests {
    static func main() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appending(path: UUID().uuidString)
        let players = root.appending(path: "Players")
        let worlds = root.appending(path: "Worlds")
        for dir in [players, worlds] {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        let url = players.appending(path: "角色🌙.plr")
        let old = Data([1, 2, 3])
        let new = Data([4, 5])
        try old.write(to: url)
        try old.write(to: players.appending(path: "角色🌙.plr.bak"))
        try fm.createSymbolicLink(at: players.appending(path: "redirect.plr"), withDestinationURL: url)
        try old.write(to: worlds.appending(path: "WORLD.WLD"))
        let files = try LibraryFolder(root).scan()
        precondition(files.count == 2)
        guard let player = files.first(where: { $0.kind == .player }) else { throw FileIssue.unavailable }
        let store = SaveStore(player, base: root)
        let read = try store.read()
        precondition(read == old)
        try store.write(new, replacing: old)
        let first = try store.history()
        precondition(first.count == 1)
        let original = try store.load(first[0])
        precondition(original == old)
        do {
            try store.write(old, replacing: old)
            preconditionFailure()
        } catch FileIssue.conflict {}
        let intact = try store.read()
        precondition(intact == new)
        try store.write(original, replacing: new)
        let restored = try store.read()
        precondition(restored == old)
        try old.write(to: url.deletingPathExtension().appendingPathExtension("tplr"))
        do {
            try store.write(new, replacing: old)
            preconditionFailure()
        } catch FileIssue.modded {}
        let count = try store.history().count
        precondition(count == 2)
        let history = try store.history()
        let note = BackupNote(name: "月亮🌙", note: "首次保存")
        try store.annotate(history[0], with: note)
        let savedNote = try store.note(for: history[0])
        precondition(savedNote == note)
        let copy = try store.export(new, named: "人物副本", to: players)
        let bytes = try store.load(copy)
        precondition(bytes == new && copy.pathExtension == "plr")
        do {
            _ = try store.export(old, named: "人物副本", to: players)
            preconditionFailure()
        } catch FileIssue.duplicate {}
        do {
            _ = try store.export(old, named: "../人物", to: players)
            preconditionFailure()
        } catch FileIssue.invalidName {}
        do {
            try store.removeBackup(url)
            preconditionFailure()
        } catch FileIssue.unsafe {}
        let unchanged = try store.read()
        precondition(unchanged == old)
        try store.prune(keeping: 1, protecting: history[1])
        let left = try store.history()
        precondition(left == [history[1]])
        precondition(!fm.fileExists(atPath: history[0].appendingPathExtension("json").path))
        try store.removeBackup(history[1])
        let empty = try store.history()
        precondition(empty.isEmpty)
        print("SaveStore tests passed")
    }
}
