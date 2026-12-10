import SwiftDatabase
import SwiftUI

struct RootView: View {
    @Environment(AppDatabase.Context.self) private var context
    @Environment(\.undoManager) private var undoManager
    @DataStorage("preferences") private var preferences = Preferences()

    var body: some View {
        TabView {
            Tab("Library", systemImage: "music.note.house") { NavigationStack { ArtistList().routes() } }
            Tab("Tracks", systemImage: "music.note.list") { NavigationStack { TrackList().routes() } }
            Tab("Playlists", systemImage: "list.star") { NavigationStack { PlaylistList().routes() } }
            Tab("Store", systemImage: "cart") { NavigationStack { StoreView().routes() } }
            Tab("Settings", systemImage: "gear") { NavigationStack { SettingsView() } }
        }
        // Every `@Records` and `@DataStorage` below reads this zone. Each view starts again from one batch when it changes.
        .id(preferences.zone)
        .databaseZone(preferences.zone)
        .onChange(of: undoManager, initial: true) { context.undoManager = undoManager }
        .onChange(of: preferences.autosaveSeconds, initial: true) { _, seconds in
            context.autosave = seconds > 0 ? .whenIdle(for: .seconds(seconds)) : .whenInactive
        }
    }
}
