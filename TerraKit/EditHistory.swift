struct EditHistory<Value> {
    private var past: [Value] = []
    private var future: [Value] = []

    var canUndo: Bool { !past.isEmpty }
    var canRedo: Bool { !future.isEmpty }

    mutating func record(_ previous: Value) {
        if past.count == 40 { past.removeFirst() }
        past.append(previous)
        future.removeAll()
    }

    mutating func limitSnapshots<Key: Hashable>(to count: Int, by key: (Value) -> Key) {
        var keys = Set<Key>()
        for i in past.indices.reversed() {
            keys.insert(key(past[i]))
            if keys.count > count {
                past.removeFirst(i+1)
                break
            }
        }
    }

    mutating func undo(_ current: Value) -> Value? {
        guard let previous = past.popLast() else { return nil }
        future.append(current)
        return previous
    }

    mutating func redo(_ current: Value) -> Value? {
        guard let next = future.popLast() else { return nil }
        past.append(current)
        return next
    }

    mutating func reset() {
        self = Self()
    }
}
