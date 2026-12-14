import SwiftDatabase
import SwiftUI

struct PlaylistList: View {
    @Environment(AppDatabase.Context.self) private var context
    @Environment(\.databaseZone) private var zone
    @Records(sortBy: [SortDescriptor(\.name)]) private var playlists: [Playlist]
    @Records(sortBy: [SortDescriptor(\.name)]) private var moods: [Mood]

    var body: some View {
        List {
            Section {
                ForEach($playlists) { $playlist in
                    NavigationLink(value: Route.playlist(playlist.id)) {
                        // A model holds no references, so the count is read through the context.
                        LabeledContent(playlist.name, value: "\((try? context.fetch(playlist.$tracks).count) ?? 0)")
                    }
                }
                .onDelete { try? $playlists.delete(atOffsets: $0) }
            }
            // Moods are deleted with the last playlist holding them (`.deleteOrphans`), which this section shows.
            Section("Moods in Use") {
                ForEach(moods) { mood in LabeledContent(mood.name, value: "\((try? context.fetch(mood.$playlists).count) ?? 0) playlists") }
            }
        }
        .navigationTitle("Playlists")
        .toolbar {
            Button("New Playlist", systemImage: "plus") {
                $playlists.insert(Playlist(id: context.nextID(of: Playlist.self, in: zone), name: "New Playlist"))
            }
        }
    }
}

struct PlaylistDetail: View {
    @Binding var playlist: Playlist
    @References private var tracks: [Track]
    @References private var moods: [Mood]
    @State private var newMood: String = ""
    @State private var isAddingTracks: Bool = false

    init(playlist: Binding<Playlist>) {
        _playlist = playlist
        _tracks = playlist.wrappedValue.$tracks
        _moods = playlist.wrappedValue.$moods
    }

    var body: some View {
        Form {
            Section {
                TextField("Name", text: $playlist.name)
                TextField("Notes", text: $playlist.notes, axis: .vertical)
            }
            Section("Moods") {
                ForEach(moods) { Text($0.name) }
                    .onDelete { $moods.remove(atOffsets: $0) }
                TextField("Add Mood", text: $newMood)
                    .onSubmit {
                        // Mood's id is its lowercased name, so "Chill" here and on another playlist is one mood.
                        if !newMood.isEmpty { $moods.insert(Mood(name: newMood)) }
                        newMood = ""
                    }
            }
            Section("\(tracks.count) Tracks") {
                ForEach(tracks) { track in NavigationLink(track.name, value: Route.track(track.id)) }
                    .onDelete { $tracks.remove(atOffsets: $0) }
                Button("Add Tracks", systemImage: "plus") { isAddingTracks = true }
            }
        }
        .navigationTitle(playlist.name)
        .sheet(isPresented: $isAddingTracks) {
            NavigationStack { TrackPicker(tracks: $tracks) }
        }
    }
}

/// Searches every track and adds the chosen ones to a playlist through its `$tracks`, which stays live in the sheet.
private struct TrackPicker: View {
    @Environment(\.dismiss) private var dismiss
    let tracks: References<Track>
    @State private var search: String = ""

    var body: some View {
        // The sheet inherits the zone, so its query reads the playlist's zone without being told.
        Results(search: search, tracks: tracks)
            .id(search)
            .searchable(text: $search)
            .navigationTitle("Add Tracks")
            .toolbar { Button("Done") { dismiss() } }
    }

    private struct Results: View {
        @Records private var found: [Track]
        let tracks: References<Track>

        init(search: String, tracks: References<Track>) {
            let predicate: Predicate<Track>? = search.isEmpty ? nil : #Predicate { $0.name.localizedStandardContains(search) }
            _found = Records(where: predicate, sortBy: [SortDescriptor(\.name)], batchSize: 50)
            self.tracks = tracks
        }

        var body: some View {
            List(found) { track in
                let isAdded: Bool = tracks.contains { $0.id == track.id }
                Button { if !isAdded { tracks.insert(track) } } label: {
                    Label(track.name, systemImage: isAdded ? "checkmark.circle.fill" : "plus.circle")
                }
                .onAppear { if track.id == found.last?.id { $found.loadMore() } }
            }
        }
    }
}
