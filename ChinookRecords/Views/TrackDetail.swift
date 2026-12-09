import SwiftDatabase
import SwiftUI

struct TrackDetail: View {
    @Environment(AppDatabase.Context.self) private var context
    @Binding var track: Track
    private let zone: String
    @Referenced private var album: Album?
    @Referenced private var genre: Genre?
    @Referenced private var mediaType: MediaType?
    @Referenced private var playlists: [Playlist]
    @Referenced private var similar: [Track]
    @Records private var genres: [Genre]
    @Records private var allPlaylists: [Playlist]

    init(track: Binding<Track>, zone: String) {
        _track = track
        self.zone = zone
        let value: Track = track.wrappedValue
        _album = Referenced(value.album)
        _genre = Referenced(value.genre)
        _mediaType = Referenced(value.mediaType)
        _playlists = Referenced(value.playlists)
        _similar = Referenced(value.similar)
        // The zone comes in as an argument: a query is made in `init`, where the environment cannot be read.
        _genres = Records(sortBy: [SortDescriptor(\.name)], in: zone)
        _allPlaylists = Records(sortBy: [SortDescriptor(\.name)], in: zone)
    }

    var body: some View {
        Form {
            Section {
                TextField("Name", text: $track.name)
                TextField("Composer", text: Binding($track.composer, replacingNilWith: ""))
                LabeledContent("Length", value: track.duration.formatted(.time(pattern: .minuteSecond)))
                LabeledContent("Size", value: track.bytes.formatted(.byteCount(style: .file)))
                TextField("Price", value: $track.unitPrice, format: .currency(code: "USD"))
                if let album { NavigationLink("On \(album.title)", value: Route.album(album.id)) }
                LabeledContent("Media", value: mediaType?.name ?? "None")
            }
            Section {
                Picker("Rating", selection: $track.rating) {
                    ForEach(Rating.allCases, id: \.self) { Text($0 == .unrated ? "Unrated" : String(repeating: "★", count: $0.rawValue)) }
                }
                // The picker sets the to-one reference through `@Referenced`'s binding. Setting nil removes it.
                Picker("Genre", selection: $genre) {
                    Text("None").tag(Genre?.none)
                    ForEach(genres) { Text($0.name).tag(Optional($0)) }
                }
                LabeledContent("Plays", value: track.plays.rawValue.formatted())
                if let lastPlayed = track.lastPlayed {
                    LabeledContent("Last Played Here", value: lastPlayed.formatted(date: .omitted, time: .standard))
                }
                Button("Play", systemImage: "play.fill") {
                    track.plays.rawValue += 1
                    track.lastPlayed = .now   // @Transient: kept in this draft only, never saved
                }
            }
            Section("Playlists") {
                ForEach(playlists) { NavigationLink($0.name, value: Route.playlist($0.id)) }
                    .onDelete { try? $playlists.remove(atOffsets: $0) }
                Menu("Add to Playlist") {
                    ForEach(allPlaylists.filter { list in !playlists.contains { $0.id == list.id } }) { list in
                        Button(list.name) { $playlists.append(list) }
                    }
                }
            }
            Section("Similar Tracks") {
                // A self-answering many-to-many: adding B to A's similar tracks shows A in B's.
                ForEach(similar) { NavigationLink($0.name, value: Route.track($0.id)) }
                    .onDelete { try? $similar.remove(atOffsets: $0) }
                Button("Add Random Similar Track") {
                    let count: Int = (try? context.count(Track.self, in: zone)) ?? 0
                    let pick: [Track] = (try? context.fetch(Track.self, sortBy: [SortDescriptor(\.id)], offset: Int.random(in: 0..<max(count, 1)), limit: 1, in: zone)) ?? []
                    if let other = pick.first, other.id != track.id { $similar.append(other) }
                }
            }
            SyncStatus(value: track)
        }
        .navigationTitle(track.name)
    }
}

/// What the server knows of a value: its tag, whether it is pending, and why it was last refused.
/// With `Local` the tag and failure are `Never`, so this always reads "Never synced" and pending once saved.
struct SyncStatus<Value: Codable & Identifiable>: View where Value.ID: Codable & Sendable {
    @Environment(AppDatabase.Context.self) private var context
    @Environment(\.zone) private var zone
    let value: Value

    var body: some View {
        Section("Sync") {
            let tag: AppDatabase.Server.Tag? = try? context.tag(of: value, in: zone)
            LabeledContent("Server Tag", value: tag.map { "\($0)" } ?? "Never synced")
            LabeledContent("Pending", value: ((try? context.isPending(value, in: zone)) ?? false) ? "Yes" : "No")
            if let failure = try? context.failure(of: value, in: zone) {
                Label("\(failure)", systemImage: "exclamationmark.icloud")
            }
        }
    }
}

extension Binding {
    /// A binding to an optional string that reads `nil` as `empty` and writes `empty` back as `nil`.
    init(_ source: Binding<String?>, replacingNilWith empty: String) where Value == String {
        self.init(get: { source.wrappedValue ?? empty }, set: { source.wrappedValue = $0 == empty ? nil : $0 })
    }
}
