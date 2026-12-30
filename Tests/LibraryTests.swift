import Foundation

@main
enum LibraryTests {
    static func main() async throws {
        var legacy = try PlayerSave(newName: "验证", difficulty: 0, version: 279)
        var oldWorld = try WorldSave(data: WorldSaveTests.fixture(279))
        for n in [0, 2] {
            let invalid = GameItem(id: 3507, stack: n)
            legacy.inventory[10] = invalid
            precondition((try? legacy.encoded()) == nil)
            legacy.inventory[10] = GameItem()
            legacy.banks[2][0] = invalid
            precondition((try? legacy.encoded()) == nil)
            legacy.banks[2][0] = GameItem()
            oldWorld.chests[0].items[0] = invalid
            precondition((try? oldWorld.encoded()) == nil)
        }
        oldWorld.chests[0].items[0] = GameItem()
        let first = oldWorld
        var patch = TerrainEdits()
        let grid = try TerrainGrid(data: first.terrainBytes(), width: first.width, height: first.height, frames: first.tileFrames)
        let originalCell = try grid.region(x: 1, y: 0, w: 1, h: 1, edits: patch)[0]
        patch.put(TerrainCell(tile: 0), original: originalCell, x: 1, y: 0, height: first.height)
        try oldWorld.applyTerrain(patch)
        let savedWorld = try WorldSave(data: oldWorld.encoded())
        for (a,b) in [(first,oldWorld), (oldWorld,first), (first,savedWorld), (savedWorld,first)] {
            let difference = b.changes(from: a)
            precondition(difference.count == 1 && difference.lines.first?.contains("1 格") == true)
        }
        precondition(oldWorld.changes(from: savedWorld).count == 0)
        let task = Task {
            try await cancellableWork {
                for _ in 0..<1000 {
                    try Task.checkCancellation()
                    Thread.sleep(forTimeInterval: 0.001)
                }
            } as Void
        }
        try await Task.sleep(for: .milliseconds(20))
        task.cancel()
        do { try await task.value; preconditionFailure() } catch is CancellationError {}

        var history = EditHistory<Int>()
        precondition(history.undo(0) == nil && history.redo(0) == nil)
        for i in 0..<50 { history.record(i) }
        for i in (10..<50).reversed() { precondition(history.undo(i + 1) == i) }
        precondition(!history.canUndo && history.canRedo)
        precondition(history.redo(10) == 11)
        history.record(11)
        precondition(!history.canRedo)
        history.reset()
        precondition(!history.canUndo && !history.canRedo)

        for i in 0..<12 { history.record(i) }
        history.limitSnapshots(to: 2) { $0 / 3 }
        for i in (6..<12).reversed() { precondition(history.undo(i + 1) == i) }
        precondition(!history.canUndo)
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: directory) }
        func makeFile(_ name: String, _ kind: SaveKind, _ data: Data) throws -> SaveFile {
            let url = directory.appending(path: name).appendingPathExtension(kind.rawValue)
            try data.write(to: url)
            return SaveFile(url: url, kind: kind, modified: .now, size: data.count)
        }
        var player = try PlayerSave(data: PlayerSaveTests.fixture(326, pkcs: true))
        var world = try WorldSave(data: WorldSaveTests.fixture(326))
        for version in [279,329] {
            for difficulty in 0...3 {
                let fresh = try PlayerSave(newName: "新人物🌲", difficulty: difficulty, version: version)
                let raw = try fresh.encoded()
                var copy = try PlayerSave(data: raw)
                precondition(copy.name == fresh.name && copy.version == version && copy.difficulty == difficulty)
                precondition(copy.inventory == fresh.inventory && copy.maxLife == 100 && copy.maxMana == 20)
                let unchanged = try copy.encoded()
                precondition(unchanged == raw)
                let torch = GameItem(id: 8, stack: 2)
                try copy.copyFromPlayer([torch])
                precondition(copy.inventory[10] == torch && fresh.inventory[10] == GameItem())
                let initial = copy.inventory
                precondition((try? copy.copyFromPlayer([torch,GameItem(id: 65535, stack: 1)])) == nil)
                precondition((try? copy.copyFromPlayer(Array(repeating: torch, count: 50))) == nil)
                precondition(copy.inventory == initial)
                let file = try SaveStore.create(raw, kind: .player, named: "p-\(version)-\(difficulty)", to: directory)
                precondition((try? SaveStore.create(raw, kind: .player, named: "p-\(version)-\(difficulty)", to: directory)) == nil)
                let reopened = try PlayerSave(data: Data(contentsOf: file))
                precondition(reopened.name == fresh.name)
            }
        }
        let before = player
        let beforeWorld = world
        var edits = EditHistory<PlayerSave>()
        edits.record(player)
        player.name += "新"
        player.research["IronBar"] = 800
        precondition(player.changes(from: before).count == 2)
        guard let previous = edits.undo(player) else { preconditionFailure() }
        precondition(previous.changes(from: before, checkingOnly: true).count == 0)
        precondition(edits.redo(previous)?.changes(from: before).count == 2)
        player = previous
        let id = 8
        player.inventory[11] = GameItem(id: id, stack: 5)
        player.banks[2][1] = GameItem(id: id, stack: 7)
        let playerCount = player.heldItems.filter { $0.item.id == id }.reduce(0) { $0 + $1.item.stack }
        world.chests[0].items[0] = GameItem(id: id, stack: 4)
        world.chests[0].items[1] = GameItem(id: id, stack: 6)
        precondition(world.changes(from: beforeWorld).count == 2)
        precondition(world.changes(from: beforeWorld, checkingOnly: true).count > 0)
        precondition(beforeWorld.changes(from: beforeWorld).count == 0)
        let files = try [
            makeFile("player", .player, player.encoded()),
            makeFile("invalid", .world, Data([0])),
            makeFile("world", .world, world.encoded())
        ]
        let index = try LibrarySearch.scan(files)
        precondition(index.failures.count == 1 && index.failures[files[1].url] != nil)
        let results = index.matches(" 8 ")
        precondition(results.count == 1 && results[0].total == playerCount + 10)
        precondition(results[0].hits.last?.chest == 0 && results[0].hits.last?.count == 10)
        precondition(results[0].hits.contains { $0.location == PlayerSlotTarget.bank(2, 1).title })
        precondition(index.matches(GameCatalog.englishName(id).uppercased()).contains { $0.id == id })
        precondition(index.matches(GameCatalog.itemName(id)).contains { $0.id == id })
        precondition(index.matches("-1").isEmpty)
        print("EditHistory and LibrarySearch tests passed")
    }
}
