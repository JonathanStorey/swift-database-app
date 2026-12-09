import Foundation
import SwiftDatabase

extension Database.Context {
    /// The next free integer id for `type` in `zone`: one past the largest, as Chinook's tables number their rows.
    func nextID<T: Codable & Identifiable>(of type: T.Type, in zone: Server.Zone = Server.defaultZone) -> Int where T.ID == Int {
        let last: [T] = (try? fetch(type, sortBy: [SortDescriptor(\T.id, order: .reverse)], limit: 1, in: zone)) ?? []
        return (last.first?.id ?? 0) + 1
    }
}
