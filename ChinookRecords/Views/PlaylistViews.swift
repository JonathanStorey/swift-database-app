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
                        LabeledContent(playlist.name, value: "\(playlist.tracks.count)")
                    }
                }
                .onDelete { try? $playlists.delete(atOffsets: $0) }
            }
            // Moods are deleted with the last playlist holding them (`.deleteOrphans`), which this section shows.
            Section("Moods in Use") {
                ForEach(moods) { mood in LabeledContent(mood.name, value: "\(mood.playlists.count) playlists") }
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
    @Referenced private var tracks: [Track]
    @Referenced private var moods: [Mood]
    @State private var newMood: String = ""
    @State private var isAddingTracks: Bool = false

    init(playlist: Binding<Playlist>) {
        _playlist = playlist
        _tracks = Referenced(playlist.wrappedValue.tracks)
        _moods = Referenced(playlist.wrappedValue.moods)
    }

    var body: some View {
        Form {
            Section {
                TextField("Name", text: $playlist.name)
                TextField("Notes", text: $playlist.notes, axis: .vertical)
            }
            Section("Moods") {
                ForEach(moods) { Text($0.name) }
                    .onDelete { try? $moods.remove(atOffsets: $0) }
                TextField("Add Mood", text: $newMood)
                    .onSubmit {
                        // Mood's id is its lowercased name, so "Chill" here and on another playlist is one mood.
                        if !newMood.isEmpty { $moods.append(Mood(name: newMood)) }
                        newMood = ""
                    }
            }
            Section("\(tracks.count) Tracks") {
                ForEach(tracks) { track in NavigationLink(track.name, value: Route.track(track.id)) }
                    .onDelete { try? $tracks.remove(atOffsets: $0) }
                Button("Add Tracks", systemImage: "plus") { isAddingTracks = true }
            }
        }
        .navigationTitle(playlist.name)
        .sheet(isPresented: $isAddingTracks) {
            NavigationStack { TrackPicker(tracks: $tracks) }
        }
    }
}

/// Searches every track and adds the chosen ones to a playlist through its `@Referenced` list.
private struct TrackPicker: View {
    @Environment(\.dismiss) private var dismiss
    let tracks: References<Track>.Collection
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
        let tracks: References<Track>.Collection

        init(search: String, tracks: References<Track>.Collection) {
            let predicate: Predicate<Track>? = search.isEmpty ? nil : #Predicate { $0.name.localizedStandardContains(search) }
            _found = Records(where: predicate, sortBy: [SortDescriptor(\.name)], batchSize: 50)
            self.tracks = tracks
        }

        var body: some View {
            List(found) { track in
                let isAdded: Bool = tracks.contains { $0.id == track.id }
                Button { if !isAdded { tracks.append(track) } } label: {
                    Label(track.name, systemImage: isAdded ? "checkmark.circle.fill" : "plus.circle")
                }
                .onAppear { if track.id == found.last?.id { $found.loadMore() } }
            }
        }
    }
}
