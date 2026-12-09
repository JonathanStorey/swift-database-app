import SwiftDatabase
import SwiftUI

/// The database every view reads. Only `Local` exists today. A syncable server is picked by adding a `Backend` case and
/// pointing `AppServer` at it: views name the context type, so the alias is the one place to change.
typealias AppServer = Local
typealias AppDatabase = Database<AppServer>

/// The servers the app can open its database with, chosen in Settings and read at launch.
enum Backend: String, CaseIterable, Identifiable {
    case local

    var id: Self { self }

    var title: String {
        switch self {
        case .local: "On This Device"
        }
    }
}

@main struct ChinookRecordsApp: App {
    @AppStorage("backend") private var backend: Backend = .local

    var body: some Scene {
        WindowGroup {
            switch backend {
            case .local:
                RootView()
                    .database(for: .chinook) { result in
                        guard case .success(let database) = result else { return }
                        // The database is Sendable, so the seed runs off the main actor in one transaction.
                        Task.detached { try database.seedChinook() }
                    }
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
