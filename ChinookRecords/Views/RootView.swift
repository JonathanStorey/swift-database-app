import SwiftDatabase
import SwiftUI

struct RootView: View {
    @Environment(AppDatabase.Context.self) private var context
    @Environment(\.undoManager) private var undoManager
    @DataStorage("preferences") private var preferences = Preferences()

    var body: some View {
        TabView {
            Tab("Library", systemImage: "music.note.house") { NavigationStack { ArtistList(zone: preferences.zone).routes() } }
            Tab("Tracks", systemImage: "music.note.list") { NavigationStack { TrackList(zone: preferences.zone).routes() } }
            Tab("Playlists", systemImage: "list.star") { NavigationStack { PlaylistList(zone: preferences.zone).routes() } }
            Tab("Store", systemImage: "cart") { NavigationStack { StoreView(zone: preferences.zone).routes() } }
            Tab("Settings", systemImage: "gear") { NavigationStack { SettingsView() } }
        }
        // Each view rebuilds its queries when the zone changes, since `@Records` keeps its first query's batches.
        .id(preferences.zone)
        .environment(\.zone, preferences.zone)
        .onChange(of: undoManager, initial: true) { context.undoManager = undoManager }
        .onChange(of: preferences.autosaveSeconds, initial: true) { _, seconds in
            context.autosave = seconds > 0 ? .whenIdle(for: .seconds(seconds)) : .whenInactive
        }
    }
}
