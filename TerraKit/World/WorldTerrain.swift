import Foundation

extension WorldSave {
    func editedTerrainBytes() throws -> Data {
        try terrain.encoded(original: terrainBytes(), frames: tileFrames, width: width, height: height)
    }

    func terrainDifference(from old: WorldSave) throws -> Int {
        if terrainSourceID == old.terrainSourceID { return terrain.difference(from: old.terrain) }
        guard width == old.width, height == old.height else { throw TerrainError.bounds }
        var left = TerrainCursor(data: try old.editedTerrainBytes(), frames: old.tileFrames)
        var right = TerrainCursor(data: try editedTerrainBytes(), frames: tileFrames)
        if left.data == right.data && tileFrames == old.tileFrames { return 0 }
        var a = (TerrainCell(), 0)
        var b = (TerrainCell(), 0)
        var changes = 0
        for x in 0..<width {
            if x % 64 == 0 { try Task.checkCancellation() }
            var remaining = height
            while remaining > 0 {
                if a.1 == 0 { a = try left.next() }
                if b.1 == 0 { b = try right.next() }
                guard a.1 <= remaining, b.1 <= remaining else { throw TerrainError.invalid }
                let run = min(a.1,b.1)
                if a.0 != b.0 { changes += run }
                remaining -= run
                a.1 -= run
                b.1 -= run
            }
        }
        guard left.offset == left.data.count, right.offset == right.data.count else { throw TerrainError.invalid }
        return changes
    }

    mutating func applyTerrain(_ edits: TerrainEdits) throws {
        guard edits != terrain else { return }
        let bytes = try edits.encoded(original: terrainBytes(), frames: tileFrames, width: width, height: height)
        var next = WorldAtlas()
        if let point = atlas.points[.dungeon]?.first {
            next.addDungeon(x: Int(point.x), y: Int(point.y), width: width, height: height)
        }
        let visual = try WorldRaster.draw(data: bytes, range: 0..<bytes.count, width: width, height: height,
                                          ground: terrainGround, rock: terrainRock, frames: tileFrames, atlas: &next)
        atlas = next
        map = visual
        terrain = edits
    }
}
