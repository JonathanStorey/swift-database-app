import PhotosUI
import SwiftDatabase
import SwiftUI

// MARK: Artists

struct ArtistList: View {
    @State private var search: String = ""
    let zone: String

    var body: some View {
        ArtistResults(search: search, zone: zone)
            .id(search)   // a new search starts again from one batch
            .searchable(text: $search)
            .navigationTitle("Artists")
    }
}

private struct ArtistResults: View {
    @Environment(AppDatabase.Context.self) private var context
    @Records private var artists: [Artist]
    @State private var failure: DatabaseError?
    private let zone: String

    init(search: String, zone: String) {
        let predicate: Predicate<Artist>? = search.isEmpty ? nil : #Predicate { $0.name.localizedStandardContains(search) }
        _artists = Records(where: predicate, sortBy: [SortDescriptor(\.name)], batchSize: 50, in: zone)
        self.zone = zone
    }

    var body: some View {
        List {
            ForEach(artists) { artist in
                NavigationLink(value: Route.artist(artist.id)) {
                    LabeledContent(artist.name, value: "\(artist.albums.count) albums")
                }
                .onAppear { if artist.id == artists.last?.id { $artists.loadMore() } }
            }
            .onDelete { offsets in
                do throws(DatabaseError) { try $artists.delete(atOffsets: offsets) } catch { failure = error }
            }
            if $artists.count < $artists.totalCount {
                Text("\($artists.count) of \($artists.totalCount)").foregroundStyle(.secondary)
            }
        }
        .toolbar {
            Button("New Artist", systemImage: "plus") {
                $artists.insert(Artist(id: context.nextID(of: Artist.self, in: zone), name: "New Artist"))
            }
        }
        .alert(isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } }), error: failure) {}
    }
}

struct ArtistDetail: View {
    @Environment(AppDatabase.Context.self) private var context
    @Environment(\.zone) private var zone
    @Binding var artist: Artist
    @Referenced private var albums: [Album]

    init(artist: Binding<Artist>) {
        _artist = artist
        _albums = Referenced(artist.wrappedValue.albums)
    }

    var body: some View {
        Form {
            Section {
                TextField("Name", text: $artist.name)
                ArtworkPicker(title: "Portrait", artwork: $artist.portrait)
            }
            Section("Albums") {
                ForEach(albums) { album in
                    NavigationLink(album.title, value: Route.album(album.id))
                }
                .onDelete { offsets in
                    // Removing the reference leaves the album; deleting the artist would cascade to it.
                    try? $albums.remove(atOffsets: offsets)
                }
                Button("Add Album", systemImage: "plus") {
                    $albums.append(Album(id: context.nextID(of: Album.self, in: zone), title: "Untitled"))
                }
            }
        }
        .navigationTitle(artist.name)
    }
}

// MARK: Albums

struct AlbumDetail: View {
    @Environment(AppDatabase.Context.self) private var context
    @Environment(\.zone) private var zone
    @Binding var album: Album
    @Referenced private var artist: Artist?
    @Referenced private var tracks: [Track]
    @DataStorage("preferences") private var preferences = Preferences()
    @State private var copied: String?

    init(album: Binding<Album>) {
        _album = album
        _artist = Referenced(album.wrappedValue.artist)
        _tracks = Referenced(album.wrappedValue.tracks)
    }

    var body: some View {
        Form {
            Section {
                TextField("Title", text: $album.title)
                TextField("Released", value: $album.released, format: .number.grouping(.never))
                ArtworkPicker(title: "Cover", artwork: $album.cover)
                if let artist { NavigationLink("By \(artist.name)", value: Route.artist(artist.id)) }
            }
            Section("Tracks: \(tracks.count), \(Duration.milliseconds(tracks.map(\.milliseconds).reduce(0, +)).formatted(.time(pattern: .hourMinuteSecond)))") {
                ForEach($tracks) { $track in
                    NavigationLink(value: Route.track(track.id)) {
                        TextField("Name", text: $track.name)
                    }
                }
                .onDelete { offsets in try? $tracks.remove(atOffsets: offsets) }
                Button("Add Track", systemImage: "plus") {
                    $tracks.append(Track(id: context.nextID(of: Track.self, in: zone), name: "New Track"))
                }
            }
            Section("Copy to Zone") {
                // A value fetched in one zone goes to another with `insert(_:in:)`. References never cross zones,
                // so the copy arrives without its artist or tracks.
                ForEach(preferences.zones.filter { $0 != zone }, id: \.self) { other in
                    Button("Copy to \(other)") {
                        context.insert(album, in: other)
                        copied = other
                    }
                }
            }
        }
        .navigationTitle(album.title)
        .alert("Copied to \(copied ?? "")", isPresented: Binding(get: { copied != nil }, set: { if !$0 { copied = nil } })) {}
    }
}

/// Picks an image for an `@Asset` property, and clears it.
struct ArtworkPicker: View {
    let title: String
    @Binding var artwork: Artwork?
    @State private var item: PhotosPickerItem?

    var body: some View {
        HStack {
            if let data = artwork?.rawValue, let image = UIImage(data: data) {
                Image(uiImage: image).resizable().scaledToFill().frame(width: 60, height: 60).clipShape(.rect(cornerRadius: 6))
            }
            PhotosPicker(artwork == nil ? "Choose \(title)" : "Replace \(title)", selection: $item, matching: .images)
            if artwork != nil {
                Spacer()
                Button("Remove", role: .destructive) { artwork = nil }.buttonStyle(.borderless)
            }
        }
        .task(id: item) {
            guard let data = try? await item?.loadTransferable(type: Data.self) else { return }
            artwork = Artwork(rawValue: data)
        }
    }
}

// MARK: Tracks

struct TrackList: View {
    @State private var search: String = ""
    @DataStorage("preferences") private var preferences = Preferences()
    let zone: String

    var body: some View {
        TrackResults(search: search, sort: preferences.trackSort, showsComposer: preferences.showsComposer, zone: zone)
            .id("\(search)\(preferences.trackSort)")
            .searchable(text: $search, prompt: "Name or composer")
            .navigationTitle("Tracks")
            .toolbar {
                Picker("Sort", selection: $preferences.trackSort) {
                    ForEach(Preferences.TrackSort.allCases, id: \.self) { Text($0.rawValue.capitalized) }
                }
            }
    }
}

private struct TrackResults: View {
    @Records private var tracks: [Track]
    let showsComposer: Bool

    init(search: String, sort: Preferences.TrackSort, showsComposer: Bool, zone: String) {
        let predicate: Predicate<Track>? = search.isEmpty ? nil : #Predicate {
            $0.name.localizedStandardContains(search) || ($0.composer ?? "").localizedStandardContains(search)
        }
        let sortBy: [SortDescriptor<Track>] = switch sort {
        case .name: [SortDescriptor(\.name)]
        case .price: [SortDescriptor(\.unitPrice, order: .reverse), SortDescriptor(\.name)]
        case .plays: [SortDescriptor(\.plays.rawValue, order: .reverse), SortDescriptor(\.name)]
        }
        _tracks = Records(where: predicate, sortBy: sortBy, batchSize: 100, in: zone)
        self.showsComposer = showsComposer
    }

    var body: some View {
        List(tracks) { track in
            NavigationLink(value: Route.track(track.id)) {
                VStack(alignment: .leading) {
                    Text(track.name)
                    if showsComposer, let composer = track.composer { Text(composer).font(.caption).foregroundStyle(.secondary) }
                }
                .badge(track.plays.rawValue)
            }
            .onAppear { if track.id == tracks.last?.id { $tracks.loadMore() } }
        }
        .overlay { if tracks.isEmpty { ContentUnavailableView.search } }
    }
}
