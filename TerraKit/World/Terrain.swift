import Foundation
import CoreGraphics

enum TerrainError: String, LocalizedError {
    case invalid = "方块数据或蓝图格式无效。"
    case bounds = "选区超出范围，单次蓝图最多 128 × 128 格。"
    case protected = "包含多格物件或特殊实体。请避开这些物件，或只选择完整的木桌、木椅和工作台。"
    case unsupported = "方块不受当前世界版本支持。"
    case placement = "家具需要空位和连续的平坦地面。"
    case limit = "本次修改已达到 65,536 格，请先保存世界。"
    var errorDescription: String? { rawValue }
}

struct TerrainCell: Equatable, Sendable {
    var tile = -1
    var wall = 0
    var liquid = 0
    var amount = 0
    var u = 0
    var v = 0
    var paint = 0
    var wallPaint = 0
    var second = 0
    var third = 0
    var fourth = 0
    var framed = false

    static let furniture = [14: (3, 2), 15: (1, 2), 18: (2, 1)]
    static let biomes = [[1,25,203,117],[2,23,199,109],[53,112,234,116],[161,163,200,164],[397,398,399,402],[396,400,401,403],
                         [60,661,662,-1],[477,-1,-1,492],[3,24,201,110],[73,-1,-1,113],[52,636,205,115],[-1,32,352,-1]]
    static let variants: [Int: (group: Int, biome: Int)] = {
        var result = [Int: (Int, Int)]()
        for (group, row) in biomes.enumerated() {
            for (biome, id) in row.enumerated() where id >= 0 { result[id] = (group, biome) }
        }
        return result
    }()

    var furnitureBase: Bool {
        guard framed, let shape = Self.furniture[tile] else { return false }
        return v / 18 % shape.1 == shape.1 - 1
    }

    var supportsFurniture: Bool { tile >= 0 && !framed && second & 112 == 0 && third & 4 == 0 }

    static let biomeWalls = [[1,3,83,28],[216,217,218,219],[187,220,221,222]]

    mutating func convert(to biome: Int) {
        guard (0...3).contains(biome) else { return }
        if let variant = Self.variants[tile], variant.biome != biome {
            let target = Self.biomes[variant.group][biome]
            if target >= 0 {
                tile = target
                u = 0
                v = 0
            } else if biome == 0 {
                tile = -1
                framed = false
                u = 0
                v = 0
                paint = 0
                second &= ~112
                third &= ~6
                fourth &= ~10
            }
        }
        if let set = Self.biomeWalls.first(where: { $0.contains(wall) }) { wall = set[biome] }
    }

    func bytes(repeatCount: Int = 0) -> [UInt8] {
        var h = repeatCount > 255 ? 128 : (repeatCount > 0 ? 64 : 0)
        var b = second & 254
        var c = third & 38
        let d = fourth
        var body = [UInt8]()
        if tile >= 0 {
            h |= 2
            body.append(UInt8(truncatingIfNeeded: tile))
            if tile > 255 { h |= 32; body.append(UInt8(truncatingIfNeeded: tile >> 8)) }
            if framed {
                for n in [u, v] { body += [UInt8(truncatingIfNeeded: n), UInt8(truncatingIfNeeded: n >> 8)] }
            }
            if paint > 0 { c |= 8; body.append(UInt8(truncatingIfNeeded: paint)) }
        }
        if wall > 0 {
            h |= 4
            body.append(UInt8(truncatingIfNeeded: wall))
            if wallPaint > 0 { c |= 16; body.append(UInt8(truncatingIfNeeded: wallPaint)) }
        }
        if liquid > 0 && amount > 0 {
            h |= (liquid == 4 ? 1 : liquid) << 3
            if liquid == 4 { c |= 128 }
            body.append(UInt8(truncatingIfNeeded: amount))
        }
        if wall > 255 { c |= 64; body.append(UInt8(truncatingIfNeeded: wall >> 8)) }
        if repeatCount > 0 { body.append(UInt8(truncatingIfNeeded: repeatCount)) }
        if repeatCount > 255 { body.append(UInt8(truncatingIfNeeded: repeatCount >> 8)) }
        if d != 0 { c |= 1 }
        if c != 0 { b |= 1 }
        if b != 0 { h |= 1 }
        return [h,b,c,d].enumerated().compactMap { i, n in i == 0 || n != 0 ? UInt8(n) : nil } + body
    }
}

struct TerrainCursor {
    let data: Data
    let frames: [Bool]
    var offset = 0

    @inline(__always) mutating func byte() throws -> Int {
        guard offset < data.count else { throw TerrainError.invalid }
        defer { offset += 1 }
        return Int(data[data.startIndex + offset])
    }

    mutating func next() throws -> (TerrainCell, Int) {
        let h = try byte()
        let b = h & 1 != 0 ? try byte() : 0
        let c = b & 1 != 0 ? try byte() : 0
        var cell = TerrainCell()
        cell.second = b & 254
        cell.third = c & 38
        cell.fourth = c & 1 != 0 ? try byte() : 0
        if h & 2 != 0 {
            cell.tile = try byte()
            if h & 32 != 0 { cell.tile |= try byte() << 8 }
            guard frames.indices.contains(cell.tile) else { throw TerrainError.invalid }
            cell.framed = frames[cell.tile]
            if cell.framed {
                cell.u = try byte() | byte() << 8
                cell.v = try byte() | byte() << 8
            }
            if c & 8 != 0 { cell.paint = try byte() }
        }
        if h & 4 != 0 {
            cell.wall = try byte()
            if c & 16 != 0 { cell.wallPaint = try byte() }
        }
        cell.liquid = h >> 3 & 3
        if cell.liquid != 0 {
            cell.amount = try byte()
            if c & 128 != 0 { cell.liquid = 4 }
        }
        if c & 64 != 0 { cell.wall |= try byte() << 8 }
        var n = 1
        if h >> 6 != 0 { n += try byte() }
        if h >> 6 > 1 { n += try byte() << 8 }
        return (cell,n)
    }
}

struct TerrainGrid: Sendable {
    let data: Data
    let width: Int
    let height: Int
    let frames: [Bool]
    private let columns: [Int]

    init(data: Data, width: Int, height: Int, frames: [Bool]) throws {
        guard (1...20000).contains(width), (1...10000).contains(height), width * height <= 25_000_000 else { throw TerrainError.bounds }
        self.data = data
        self.width = width
        self.height = height
        self.frames = frames
        var reader = TerrainCursor(data: data, frames: frames)
        var starts = [Int]()
        for x in 0..<width {
            if x % 64 == 0 { try Task.checkCancellation() }
            starts.append(reader.offset)
            var remaining = height
            while remaining > 0 { remaining -= try reader.next().1 }
            guard remaining == 0 else { throw TerrainError.invalid }
        }
        guard reader.offset == data.count else { throw TerrainError.invalid }
        columns = starts
    }

    func region(x: Int, y: Int, w: Int, h: Int, edits: TerrainEdits) throws -> [TerrainCell] {
        guard (1...128).contains(w), (1...128).contains(h), x >= 0, y >= 0, x <= width - w, y <= height - h else { throw TerrainError.bounds }
        var result = [TerrainCell](repeating: TerrainCell(), count: w*h)
        for col in x..<(x+w) {
            var reader = TerrainCursor(data: data, frames: frames, offset: columns[col])
            var row = 0
            while row < y+h {
                let (cell,n) = try reader.next()
                if row + n > y {
                    for j in max(row,y)..<min(row+n,y+h) {
                        result[(j-y)*w+col-x] = edits.cells[col*height+j] ?? cell
                    }
                }
                row += n
            }
        }
        return result
    }
}

struct TerrainEdits: Equatable, Sendable {
    fileprivate var cells = [Int: TerrainCell]()
    var count: Int { cells.count }

    func difference(from other: Self) -> Int {
        let changed = cells.reduce(0) { $0 + (other.cells[$1.key] == $1.value ? 0 : 1) }
        return changed + other.cells.keys.reduce(0) { $0 + (cells[$1] == nil ? 1 : 0) }
    }

    mutating func put(_ cell: TerrainCell, original: TerrainCell, x: Int, y: Int, height: Int) {
        cells[x*height+y] = cell == original ? nil : cell
    }

    func encoded(original: Data, frames: [Bool], width: Int, height: Int) throws -> Data {
        if cells.isEmpty { return original }
        guard cells.count <= 65536, width > 0, height > 0, width <= 20000, height <= 10000 else { throw TerrainError.limit }
        let keys = cells.keys.sorted()
        guard keys[0] >= 0, keys[keys.count-1] < width*height else { throw TerrainError.bounds }
        var reader = TerrainCursor(data: original, frames: frames)
        var result = Data()
        var index = 0
        var start = 0
        var position = 0
        while index < keys.count {
            if position % height == 0 { try Task.checkCancellation() }
            let before = reader.offset
            let (old,n) = try reader.next()
            let end = position+n
            guard n <= height - position % height else { throw TerrainError.invalid }
            if keys[index] < end {
                result.append(original[(original.startIndex+start)..<(original.startIndex+before)])
                start = reader.offset
                var at = position
                while index < keys.count && keys[index] < end {
                    let key = keys[index]
                    guard let value = cells[key], value.tile == -1 || (frames.indices.contains(value.tile) && value.framed == frames[value.tile]) else { throw TerrainError.unsupported }
                    if at < key { result.append(contentsOf: old.bytes(repeatCount: key-at-1)) }
                    result.append(contentsOf: value.bytes())
                    at = key+1
                    index += 1
                }
                if at < end { result.append(contentsOf: old.bytes(repeatCount: end-at-1)) }
            }
            position = end
        }
        result.append(original[(original.startIndex+start)...])
        return result
    }
}

struct Blueprint: Codable, Sendable {
    let width: Int
    let height: Int
    let version: Int
    let data: Data

    init(_ cells: [TerrainCell], width: Int, height: Int, version: Int) throws {
        self.width = width
        self.height = height
        self.version = version
        try Self.validate(cells, width, height)
        data = Data(cells.flatMap { $0.bytes() })
    }

    func unpack(frames: [Bool], version: Int) throws -> [TerrainCell] {
        guard version == self.version else { throw TerrainError.unsupported }
        guard (1...128).contains(width), (1...128).contains(height), data.count <= 400000 else { throw TerrainError.invalid }
        var reader = TerrainCursor(data: data, frames: frames)
        var cells = [TerrainCell]()
        for _ in 0..<(width * height) {
            let (cell, n) = try reader.next()
            guard n == 1, cell.wall <= (version < 315 ? 346 : 366), cell.paint <= 31, cell.wallPaint <= 31,
                  cell.second >> 4 <= 5, cell.fourth & ~30 == 0 else { throw TerrainError.invalid }
            cells.append(cell)
        }
        guard reader.offset == data.count else { throw TerrainError.invalid }
        try Self.validate(cells, width, height)
        return cells
    }

    static func validate(_ cells: [TerrainCell], _ w: Int, _ h: Int) throws {
        guard (1...128).contains(w), (1...128).contains(h), cells.count == w*h else { throw TerrainError.bounds }
        for (i, cell) in cells.enumerated() where cell.framed {
            guard let (a,b) = TerrainCell.furniture[cell.tile], cell.u % 18 == 0, cell.v % 18 == 0,
                  cell.u / 18 < a, cell.v / 18 < b else { throw TerrainError.protected }
            let x = i % w - cell.u / 18
            let y = i / w - cell.v / 18
            guard x >= 0, y >= 0, x+a <= w, y+b <= h else { throw TerrainError.protected }
            for dx in 0..<a {
                for dy in 0..<b {
                    let part = cells[(y+dy)*w+x+dx]
                    guard part.tile == cell.tile, part.u == dx*18, part.v == dy*18 else { throw TerrainError.protected }
                }
            }
        }
    }
}

enum TerrainTool: String, CaseIterable {
    case block = "方块", wall = "墙体", liquid = "液体", wire = "电线", paint = "涂漆", biome = "群系", furniture = "家具", copy = "复制", paste = "粘贴"

    var options: [(Int, String)] {
        switch self {
        case .block: [(-1,"清除"),(0,"土"),(1,"石头"),(2,"草"),(30,"木材"),(38,"灰砖"),(53,"沙"),(59,"泥"),(161,"冰"),(25,"黑檀石"),(203,"猩红石"),(117,"珍珠石")]
        case .wall: [(0,"清除"),(1,"石墙"),(4,"木墙"),(5,"灰砖墙"),(21,"玻璃墙")]
        case .liquid: [(0,"排空"),(1,"水"),(2,"熔岩"),(3,"蜂蜜"),(4,"微光")]
        case .wire: [(0,"清除全部"),(2,"红线"),(4,"蓝线"),(8,"绿线"),(32,"黄线"),(-2,"移除红线"),(-4,"移除蓝线"),(-8,"移除绿线"),(-32,"移除黄线")]
        case .paint: [(0,"清除"),(1,"红"),(2,"橙"),(3,"黄"),(5,"绿"),(7,"青"),(9,"蓝"),(10,"紫"),(12,"粉"),(25,"黑"),(26,"白")]
        case .biome: [(0,"净化"),(1,"腐化"),(2,"猩红"),(3,"神圣")]
        case .furniture: [(-1,"拆除"),(14,"木桌"),(15,"木椅"),(18,"工作台")]
        case .copy, .paste: []
        }
    }
}

struct TerrainPage {
    let x: Int
    let y: Int
    let w: Int
    let h: Int
    private let above: [TerrainCell]
    private let below: [TerrainCell]
    let base: [TerrainCell]
    var cells: [TerrainCell]

    init(grid: TerrainGrid, edits: TerrainEdits, x: Int, y: Int, size: Int) throws {
        w = min(size, grid.width)
        h = min(size, grid.height)
        self.x = min(max(0, x), grid.width-w)
        self.y = min(max(0, y), grid.height-h)
        base = try grid.region(x: self.x, y: self.y, w: w, h: h, edits: TerrainEdits())
        above = self.y > 0 ? try grid.region(x: self.x, y: self.y-1, w: w, h: 1, edits: edits) : []
        below = self.y+h < grid.height ? try grid.region(x: self.x, y: self.y+h, w: w, h: 1, edits: edits) : []
        var values = base
        for i in values.indices {
            let key = (self.x+i%w)*grid.height+self.y+i/w
            if let edit = edits.cells[key] { values[i] = edit }
        }
        cells = values
    }

    func selection(_ first: Int, _ last: Int) -> [Int] {
        let xs = min(first%w,last%w)...max(first%w,last%w)
        let ys = min(first/w,last/w)...max(first/w,last/w)
        return ys.flatMap { row in xs.map { row*w+$0 } }
    }

    func copied(_ first: Int, _ last: Int, version: Int) throws -> Blueprint {
        try Blueprint(selection(first,last).map { cells[$0] }, width: abs(first%w-last%w)+1, height: abs(first/w-last/w)+1, version: version)
    }

    private mutating func apply(_ next: [TerrainCell], targets: [Int]) throws {
        for i in targets {
            if next[i].furnitureBase && !cells[i].furnitureBase {
                let floor = i+w < next.count ? next[i+w] : (below.isEmpty ? TerrainCell() : below[i%w])
                guard floor.supportsFurniture else { throw TerrainError.placement }
            }
            if cells[i].supportsFurniture && !next[i].supportsFurniture {
                let top = i >= w ? next[i-w] : (above.isEmpty ? TerrainCell() : above[i])
                guard !top.furnitureBase else { throw TerrainError.placement }
            }
        }
        cells = next
    }

    mutating func stamp(at i: Int, tool: TerrainTool, value: Int, blueprint: Blueprint?, frames: [Bool], version: Int) throws {
        if tool == .furniture && value == -1 {
            guard cells.indices.contains(i) else { throw TerrainError.bounds }
            let anchor = cells[i]
            guard let (width,height) = TerrainCell.furniture[anchor.tile], anchor.framed, anchor.u < width*18, anchor.v < height*18 else { throw TerrainError.protected }
            let left = i % w - anchor.u / 18
            let top = i / w - anchor.v / 18
            guard left >= 0, top >= 0, left+width <= w, top+height <= h else { throw TerrainError.protected }
            let start = top*w+left
            let indices = selection(start, start+(height-1)*w+width-1)
            try Blueprint.validate(indices.map { cells[$0] }, width, height)
            for index in indices {
                cells[index].tile = -1
                cells[index].framed = false
                cells[index].u = 0
                cells[index].v = 0
                cells[index].paint = 0
                cells[index].third &= ~6
                cells[index].fourth &= ~10
            }
            return
        }
        let a: Int
        let b: Int
        var source = [TerrainCell]()
        if tool == .paste, let blueprint {
            source = try blueprint.unpack(frames: frames, version: version)
            a = blueprint.width
            b = blueprint.height
        } else if tool == .furniture, let shape = TerrainCell.furniture[value], frames.indices.contains(value), frames[value] {
            (a,b) = shape
        } else { throw TerrainError.invalid }
        guard cells.indices.contains(i), i%w+a <= w, i/w+b <= h else { throw TerrainError.bounds }
        let targets = selection(i, i+(b-1)*w+a-1)
        guard targets.allSatisfy({ !cells[$0].framed }) else { throw TerrainError.protected }
        var next = cells
        if tool == .paste {
            for (target, cell) in zip(targets, source) { next[target] = cell }
        } else {
            guard targets.allSatisfy({ cells[$0].tile == -1 }) else { throw TerrainError.placement }
            for target in targets {
                next[target].tile = value
                next[target].framed = true
                next[target].u = (target%w-i%w)*18
                next[target].v = (target/w-i/w)*18
            }
        }
        try apply(next, targets: targets)
    }

    mutating func draw(_ targets: [Int], tool: TerrainTool, value: Int, frames: [Bool]) throws {
        guard tool == .block || (tool == .wall && (0...346).contains(value)) || tool.options.contains(where: { $0.0 == value }),
              targets.allSatisfy({ cells.indices.contains($0) }) else { throw TerrainError.invalid }
        if tool == .block {
            guard value == -1 || (frames.indices.contains(value) && !frames[value]) else { throw TerrainError.unsupported }
            guard !targets.contains(where: { cells[$0].framed }) else { throw TerrainError.protected }
        }
        var next = cells
        for i in targets {
            var cell = next[i]
            switch tool {
            case .block:
                cell.tile = value
                cell.second &= ~112
                cell.third &= ~6
                cell.fourth &= ~10
                cell.paint = 0
                if value >= 0 { cell.liquid = 0; cell.amount = 0 }
            case .wall:
                cell.wall = value
                cell.wallPaint = 0
                cell.fourth &= ~20
            case .liquid:
                if cell.tile == -1 || value == 0 { cell.liquid = value; cell.amount = value == 0 ? 0 : 255 }
            case .wire:
                if value == 0 { cell.second &= ~14; cell.third &= ~32 }
                else if value == 32 { cell.third |= 32 }
                else if value == -32 { cell.third &= ~32 }
                else if value > 0 { cell.second |= value }
                else { cell.second &= ~(-value) }
            case .paint:
                if cell.tile >= 0 { cell.paint = value } else if cell.wall > 0 { cell.wallPaint = value }
            case .biome:
                cell.convert(to: value)
                if cell.tile >= 0 && cell.tile != next[i].tile {
                    guard frames.indices.contains(cell.tile) else { throw TerrainError.unsupported }
                    cell.framed = frames[cell.tile]
                }
            default: throw TerrainError.invalid
            }
            next[i] = cell
        }
        try apply(next, targets: targets)
    }

    func commit(to edits: inout TerrainEdits, height: Int) throws {
        var next = edits
        for i in cells.indices {
            next.put(cells[i], original: base[i], x: x+i%w, y: y+i/w, height: height)
        }
        guard next.count <= 65536 else { throw TerrainError.limit }
        edits = next
    }
}
