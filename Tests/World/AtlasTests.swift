import Foundation
import CoreGraphics

@main
enum AtlasTests {
    static func main() throws {
        for id in [23,24,25,32,112,163,398,400,636,661,199,200,201,203,205,234,352,399,401,662,109,110,113,115,116,117,164,402,403,492] {
            var cell = TerrainCell(tile: id, second: 2)
            precondition(SurveyQuery.biome(id) != 0)
            cell.convert(to: 0)
            precondition(SurveyQuery.biome(cell.tile) == 0 && cell.second == 2)
            if [661,662].contains(id) { precondition(cell.tile == 60) }
        }
        var frames = [Bool](repeating: false, count: 500)
        for tile in [21, 187, 105, 467] { frames[tile] = true }
        let cells = [
            TerrainCell(tile: 187, u: 918, framed: true),
            TerrainCell(tile: 187, u: 936, framed: true),
            TerrainCell(tile: 105, wall: 62, framed: true),
            TerrainCell(tile: 21, u: 72, framed: true),
            TerrainCell(tile: 467, u: 468, framed: true),
            TerrainCell(tile: 141, second: 2, third: 32),
            TerrainCell(tile: 25, second: 4), TerrainCell(tile: 203, second: 8),
            TerrainCell(tile: 403, wall: 320)
        ]
        let data = Data(cells.flatMap { $0.bytes() } + TerrainCell(tile: 1).bytes(repeatCount: 2))
        func survey(_ query: SurveyQuery, _ id: Int = 0) throws -> AtlasSurvey {
            try AtlasSurvey(data: data, width: 4, height: 3, frames: frames, query: query, id: id)
        }
        for (query, expected) in [(SurveyQuery.sword, 1), (.statue, 1), (.locked, 2), (.spider, 1), (.explosive, 1),
                                  (.trap, 1), (.wire, 3), (.yellow, 1), (.red, 1), (.green, 1), (.blue, 1), (.pollution, 3)] {
            let result = try survey(query)
            precondition(result.count == expected)
            precondition(result.counts == [9,1,1,1])
        }
        let walls = try survey(.wall, 320)
        precondition(walls.point(at: 0) == CGPoint(x: 2, y: 2))
        let tiles = try survey(.tile, 1)
        precondition(tiles.count == 3 && tiles.point(at: 1) == CGPoint(x: 3, y: 1))
        precondition(tiles.point(at: -1) == nil && tiles.point(at: 3) == nil)
        precondition((try? survey(.tile, 500)) == nil)
        let raw = Data([63, 1, 0, 0, 114, 101, 108, 111, 103, 105, 99, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 65, 42, 0, 0, 0, 1, 0, 0, 0, 3, 0, 0, 0, 1, 0, 1, 0, 4, 0, 8, 0, 8, 0, 8, 0, 1, 1, 1, 1, 99, 72, 98, 172, 103, 100, 0, 0])
        let chunks = Data([63, 129, 0, 0, 114, 101, 108, 111, 103, 105, 99, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 65, 42, 0, 0, 0, 1, 0, 0, 0, 3, 0, 0, 0, 1, 0, 1, 0, 4, 0, 8, 0, 8, 0, 8, 0, 1, 1, 1, 1, 45, 0, 0, 0, 120, 156, 237, 197, 177, 13, 0, 0, 4, 0, 48, 252, 255, 51, 145, 184, 193, 212, 46, 205, 232, 88, 117, 3, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 255, 6, 123, 124, 2, 2])
        for (source, count) in [(raw, 1), (chunks, 2)] {
            let explored = try AtlasExploration(data: source, worldID: 42, width: 3, height: 1)
            precondition(explored.count == count)
            precondition((try? AtlasExploration(data: source, worldID: 43, width: 3, height: 1)) == nil)
            precondition((try? AtlasExploration(data: source.dropLast(), worldID: 42, width: 3, height: 1)) == nil)
        }
        print("OK atlas · search, wiring, biomes, map formats")
    }
}
