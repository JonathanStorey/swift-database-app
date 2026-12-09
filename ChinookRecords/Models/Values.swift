import Foundation
import SwiftDatabase

/// A count that adds the increments from every device rather than keeping the later one.
struct PlayCount: RawRepresentable, Codable, Hashable, Sendable, Mergeable {
    var rawValue: Int

    func merging(with theirs: PlayCount, from base: PlayCount) throws(MergeConflict) -> PlayCount {
        try merging(with: theirs, from: base, using: .rawValue(.sum()))
    }
}

/// Added in a later version, so it fills in for every track saved before it existed.
enum Rating: Int, Codable, CaseIterable, Hashable, Sendable, JSONDefaultable {
    case unrated, one, two, three, four, five

    static var defaultValue: Rating { .unrated }
}

/// Image bytes stored with `@Asset`. When two devices change one, the later wins (no byte merge is meaningful).
struct Artwork: RawRepresentable, Codable, Hashable, Sendable {
    var rawValue: Data
}

/// One value per app, stored under a key with `@DataStorage`, synced and merged property by property.
struct Preferences: Codable, Hashable, Sendable {
    enum TrackSort: String, Codable, CaseIterable, Hashable, Sendable { case name, price, plays }

    var trackSort: TrackSort = .name
    var showsComposer: Bool = true
    var autosaveSeconds: Int = 0
    /// The zone the library tabs read. "Default" is `Local.defaultZone`.
    var zone: String = Local.defaultZone
    var zones: [String] = [Local.defaultZone]
}

/// One value per zone, under a key, such as a crate's display name and color.
struct ZoneSettings: Codable, Hashable, Sendable {
    var displayName: String = ""
    var hue: Double = 0.6
}
