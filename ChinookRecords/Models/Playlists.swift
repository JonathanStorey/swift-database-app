import Foundation
import SwiftDatabase

// Many-to-many: Playlist.tracks / Track.playlists (`.nullify`, the default).
// Many-to-many with `.deleteOrphans`: Playlist.moods / Mood.playlists, so a mood no playlist holds goes away.

struct Playlist: Codable, Identifiable, Hashable, Sendable {
    var id: Int
    @Indexed var name: String = ""
    var notes: String = ""
    @References var tracks: References<Track>
    @References(deleteRule: .deleteOrphans) var moods: References<Mood>

    init(id: Int, name: String) {
        self.id = id
        self.name = name
    }
}

/// A mood's id is its lowercased name, so two devices that each add "Chill" make one mood.
struct Mood: Codable, Identifiable, Hashable, Sendable {
    var id: String
    var name: String
    @References(from: \Playlist.moods) var playlists: References<Playlist>

    init(name: String) {
        id = name.lowercased()
        self.name = name
    }
}
