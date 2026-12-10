import SwiftDatabase
import SwiftUI

/// The database every view reads. The app runs on `Local` only: a server is chosen when the app is built, never while
/// it runs, and views name the context type, so these aliases are the one place to change it.
typealias AppServer = Local
typealias AppDatabase = Database<AppServer>

@main struct ChinookRecordsApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
                .database(for: .chinook) { result in
                    guard case .success(let database) = result else { return }
                    // The database is Sendable, so the seed runs off the main actor in one transaction.
                    Task.detached { try database.seedChinook() }
                }
        }
    }
}

extension [any Codable.Type] {
    /// Every type Chinook Records stores, models and values stored under a key alike.
    static var chinook: [any Codable.Type] {
        [Artist.self, Album.self, Track.self, Genre.self, MediaType.self, Playlist.self, Mood.self,
         Employee.self, Customer.self, LoyaltyCard.self, Invoice.self, InvoiceLine.self,
         Preferences.self, ZoneSettings.self]
    }
}
