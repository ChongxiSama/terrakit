import Foundation

struct GameItem: Equatable, Sendable {
    var id: Int = 0
    var stack: Int = 0
    var prefix: Int = 0
    var favorite: Bool = false

    func validQuantity(version: Int, stackable: Bool = true) -> Bool {
        if id == 0 { return stack == 0 }
        let limit = stackable ? GameCatalog.maxStack(id, version: version) : 1
        return id > 0 && stack > 0 && stack <= limit
    }
}
