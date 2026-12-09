import Foundation
import SwiftDatabase

// The catalog: artists, albums, tracks, genres, media types.
// Relationship kinds covered here:
// - one-to-many with `.cascade`: Artist.albums / Album.artist, Album.tracks / Track.album
// - one-to-many answered by a to-one: Track.genre / Genre.tracks
// - one-sided to-one: Track.mediaType
// - many-to-many on one type, answered by itself: Track.similar

struct Artist: Codable, Identifiable, Hashable, Sendable {
    var id: Int
    @Indexed var name: String = ""
    /// A portrait the user picks, kept beside the value rather than in its JSON.
    @Asset var portrait: Artwork? = nil
    @References(deleteRule: .cascade) var albums: References<Album>

    init(id: Int, name: String = "") {
        self.id = id
        self.name = name
    }
}

struct Album: Codable, Identifiable, Hashable, Sendable {
    var id: Int
    @Indexed var title: String = ""
    var released: Int? = nil
    @Asset var cover: Artwork? = nil
    @Reference(from: \Artist.albums) var artist: Reference<Artist>
    @References(deleteRule: .cascade) var tracks: References<Track>

    init(id: Int, title: String = "") {
        self.id = id
        self.title = title
    }
}

struct Track: Codable, Identifiable, Hashable, Sendable {
    var id: Int
    @Indexed var name: String = ""
    var composer: String? = nil
    var milliseconds: Int = 0
    var bytes: Int = 0
    @Indexed var unitPrice: Decimal = 0
    /// Plays from every device add up.
    var plays: PlayCount = PlayCount(rawValue: 0)
    /// Added after the first version: `JSONDefaultable` fills saved values that lack it.
    var rating: Rating = .unrated
    /// When this device last played it, kept only in memory: never stored or synced, `nil` after every fetch.
    @Transient var lastPlayed: Date? = nil

    @Reference(from: \Album.tracks) var album: Reference<Album>
    @Reference var genre: Reference<Genre>
    @Reference var mediaType: Reference<MediaType>
    @References(from: \Playlist.tracks) var playlists: References<Playlist>
    @References(from: \Track.self) var similar: References<Track>

    var duration: Duration { .milliseconds(milliseconds) }

    init(id: Int, name: String = "", composer: String? = nil, milliseconds: Int = 0, bytes: Int = 0, unitPrice: Decimal = 0) {
        self.id = id
        self.name = name
        self.composer = composer
        self.milliseconds = milliseconds
        self.bytes = bytes
        self.unitPrice = unitPrice
    }
}

struct Genre: Codable, Identifiable, Hashable, Sendable {
    var id: Int
    @Indexed var name: String = ""
    @References(from: \Track.genre) var tracks: References<Track>

    init(id: Int, name: String) {
        self.id = id
        self.name = name
    }
}

/// Answers nothing: `Track.mediaType` is a one-sided reference.
struct MediaType: Codable, Identifiable, Hashable, Sendable {
    var id: Int
    var name: String = ""
}
