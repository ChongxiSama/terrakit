import Foundation

@main
enum TerrainTests {
    static func main() throws {
        var frames = [Bool](repeating: false, count: 700)
        for id in [14,15,18,21] { frames[id] = true }
        let stone = TerrainCell(tile: 1, wall: 301, paint: 9, wallPaint: 7, second: 14, third: 32, fourth: 8)
        let raw = Data(stone.bytes(repeatCount: 399) + TerrainCell(liquid: 4, amount: 200).bytes(repeatCount: 399))
        let grid = try TerrainGrid(data: raw, width: 2, height: 400, frames: frames)
        var edits = TerrainEdits()
        var page = try TerrainPage(grid: grid, edits: edits, x: 0, y: 70, size: 8)
        precondition(page.cells[0] == stone && page.cells[1].liquid == 4)
        try page.draw([0,2,6], tool: .biome, value: 1, frames: frames)
        try page.draw([1], tool: .liquid, value: 0, frames: frames)
        try page.draw([4], tool: .wire, value: -32, frames: frames)
        try page.commit(to: &edits, height: 400)
        let data = try edits.encoded(original: raw, frames: frames, width: 2, height: 400)
        let newGrid = try TerrainGrid(data: data, width: 2, height: 400, frames: frames)
        let rows = try newGrid.region(x: 0, y: 69, w: 2, h: 6, edits: TerrainEdits())
        precondition(rows[0] == stone && rows[2].tile == 25 && rows[3].liquid == 0 && rows[6].third == 0 && rows[10] == stone)
        precondition((try? TerrainGrid(data: raw.dropLast(), width: 2, height: 400, frames: frames)) == nil)
        let empty = try TerrainGrid(data: Data(repeating: 0, count: 64), width: 8, height: 8, frames: frames)
        var target = try TerrainPage(grid: empty, edits: TerrainEdits(), x: 0, y: 0, size: 8)
        try target.draw([16,17,18], tool: .block, value: 1, frames: frames)
        try target.stamp(at: 0, tool: .furniture, value: 14, blueprint: nil, frames: frames, version: 279)
        precondition((try? target.copied(0,1,version: 279)) == nil)
        let floating = try target.copied(0,10,version: 279)
        let before = target.cells
        precondition((try? target.stamp(at: 4, tool: .paste, value: 0, blueprint: floating, frames: frames, version: 279)) == nil)
        precondition((try? target.draw([16], tool: .block, value: -1, frames: frames)) == nil)
        let air = try target.copied(7,7,version: 279)
        precondition((try? target.stamp(at: 16, tool: .paste, value: 0, blueprint: air, frames: frames, version: 279)) == nil)
        precondition(target.cells == before)
        var across = TerrainEdits()
        try target.commit(to: &across, height: 8)
        var floor = try TerrainPage(grid: empty, edits: across, x: 0, y: 2, size: 4)
        precondition((try? floor.draw([0], tool: .block, value: -1, frames: frames)) == nil)
        let blueprint = try target.copied(0,18,version: 279)
        let decoded = try JSONDecoder().decode(Blueprint.self, from: JSONEncoder().encode(blueprint))
        try target.stamp(at: 4, tool: .paste, value: 0, blueprint: decoded, frames: frames, version: 279)
        precondition(target.cells[4].tile == 14 && target.cells[14].u == 36)
        precondition((try? target.draw([0], tool: .block, value: -1, frames: frames)) == nil)
        precondition((try? decoded.unpack(frames: frames, version: 329)) == nil)
        try target.stamp(at: 14, tool: .furniture, value: -1, blueprint: nil, frames: frames, version: 279)
        precondition(target.cells[4].tile == -1 && target.cells[14].tile == -1 && target.cells[0].tile == 14)
        precondition((try? target.draw([4], tool: .block, value: 21, frames: frames)) == nil)
        try target.draw([4], tool: .block, value: 300, frames: frames)
        precondition(target.cells[4].tile == 300)
        for path in CommandLine.arguments.dropFirst() {
            let bytes = try Data(contentsOf: URL(fileURLWithPath: path))
            var save = try WorldSave(data: bytes)
            let compass = save.compassLocation(x: 1, y: 42)
            let oldY = save.spawnY
            save.spawnY = Int.max
            precondition(save.compassLocation(x: 1, y: 42) == compass)
            precondition((try? save.encoded()) == nil)
            save.spawnY = oldY
            let original = try save.encoded()
            precondition(original == bytes)
            let full = try TerrainGrid(data: save.terrainBytes(), width: save.width, height: save.height, frames: save.tileFrames)
            var area = try TerrainPage(grid: full, edits: TerrainEdits(), x: save.spawnX, y: 30, size: 32)
            guard let slot = area.cells.firstIndex(where: { $0.tile == -1 }) else { preconditionFailure() }
            try area.draw([slot], tool: .block, value: 1, frames: save.tileFrames)
            var changed = TerrainEdits()
            try area.commit(to: &changed, height: save.height)
            try save.applyTerrain(changed)
            let output = try save.encoded()
            let read = try WorldSave(data: output)
            let expected = try save.editedTerrainBytes()
            precondition(read.terrainBytes() == expected && read.chests == save.chests)
            let roundtrip = try read.encoded()
            precondition(roundtrip == output)
            print("Terrain round trip v\(save.version) · \(save.width) × \(save.height)")
        }
        print("Terrain tests passed")
    }
}
