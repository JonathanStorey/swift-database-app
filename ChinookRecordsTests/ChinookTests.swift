import Foundation
import SwiftDatabase
import Testing
@testable import ChinookRecords

/// The bundled Chinook data seeded into an in-memory database, checked against the counts in `Chinook.json`, then the
/// queries the views run, with timings printed so a slower swift-database shows up in the log.
///
/// Each test opens its own database, so they run in any order. Counts come from the JSON itself: a change to the seed
/// that drops a row or a reference fails here, not in the simulator.
@MainActor @Suite(.serialized)   // one at a time, so the printed timings are not shared with other tests' seeds
struct ChinookTests {
    let database: AppDatabase
    let context: AppDatabase.Context

    init() throws {
        let database: AppDatabase = try AppDatabase(for: .chinook, file: nil)
        let elapsed: Duration = try ContinuousClock().measure { try database.seedChinook() }
        print("Seeded Chinook in \(elapsed.formatted(.units(allowed: [.milliseconds])))")
        self.database = database
        context = AppDatabase.Context(database)
    }

    // MARK: Seed

    @Test func everyTableIsSeeded() throws {
        #expect(try database.fetchCount(Artist.self) == 275)
        #expect(try database.fetchCount(Album.self) == 347)
        #expect(try database.fetchCount(Genre.self) == 25)
        #expect(try database.fetchCount(MediaType.self) == 5)
        #expect(try database.fetchCount(Track.self) == 3503)
        #expect(try database.fetchCount(Playlist.self) == 18)
        #expect(try database.fetchCount(Employee.self) == 8)
        #expect(try database.fetchCount(Customer.self) == 59)
        #expect(try database.fetchCount(Invoice.self) == 412)
        #expect(try database.fetchCount(InvoiceLine.self) == 2240)
    }

    @Test func seedingAgainWritesNothing() throws {
        #expect(try database.seedChinook() == 0)
        #expect(try database.fetchCount(Artist.self) == 275)
    }

    @Test func everyTrackHasItsAlbumGenreAndMediaType() throws {
        #expect(try database.fetchCount(Track.self, where: #Predicate { $0.album == nil }) == 0)
        #expect(try database.fetchCount(Track.self, where: #Predicate { $0.genre == nil }) == 0)
        #expect(try database.fetchCount(Track.self, where: #Predicate { $0.mediaType == nil }) == 0)
        #expect(try database.fetchCount(Track.self, where: #Predicate { $0.genre?.id == 1 }) == 1297, "Rock")
    }

    @Test func referencesReadFromEitherSide() throws {
        let acdc: Artist = try #require(try context.fetch(Artist.self, id: 1))
        #expect(try context.fetch(acdc.albums).count == 2)

        let music: Playlist = try #require(try context.fetch(Playlist.self, id: 1))
        #expect(try context.fetch(music.tracks).count == 3290)

        let manager: Employee = try #require(try context.fetch(Employee.self, id: 1))
        #expect(try context.fetch(manager.reports).count == 2)
        let rep: Employee = try #require(try context.fetch(Employee.self, id: 3))
        #expect(try context.fetch(rep.customers).count == 21)

        let customer: Customer = try #require(try context.fetch(Customer.self, id: 1))
        #expect(try context.fetch(customer.invoices).count == 7)
    }

    // MARK: Queries the views run

    @Test func artistSearch() throws {
        let search: String = "black"
        let found: [Artist] = try context.fetch(Artist.self, where: #Predicate { $0.name.localizedStandardContains(search) },
                                                sortBy: [SortDescriptor(\.name)])
        #expect(found.count == 5)
        #expect(found.map(\.name) == found.map(\.name).sorted { $0.localizedStandardCompare($1) == .orderedAscending })
    }

    @Test func priceIncreaseReachesEveryCheapTrack() throws {
        #expect(try database.fetchCount(Track.self, where: #Predicate { $0.unitPrice < 1 }) == 3290)
        for var track in try context.fetch(Track.self, where: #Predicate { $0.unitPrice < 1 }) {
            track.unitPrice *= Decimal(string: "1.1")!
            context.insert(track)
        }
        #expect(try context.fetchCount(Track.self, where: #Predicate { $0.unitPrice < 1 }) == 0, "Drafts show at once.")
        try context.save()
        #expect(try database.fetchCount(Track.self, where: #Predicate { $0.unitPrice < 1 }) == 0)
    }

    @Test func aDraftShowsInQueriesBeforeItSaves() throws {
        var track: Track = try #require(try context.fetch(Track.self, id: 1))
        track.name = "Zzz Last"
        context.insert(track)
        let last: Track? = try context.fetch(Track.self, sortBy: [SortDescriptor(\.name, order: .reverse)], limit: 1).first
        #expect(last?.id == 1)
        let saved: Predicate<Track> = #Predicate { $0.id == 1 && $0.name == "Zzz Last" }
        #expect(try database.fetchCount(Track.self, where: saved) == 0, "Not saved yet.")
        try context.save()
        #expect(try database.fetchCount(Track.self, where: saved) == 1)
    }

    // MARK: Timings

    @Test func timings() throws {
        let clock = ContinuousClock()
        var tracks: [Track] = []
        let sorted: Duration = try clock.measure { tracks = try context.fetch(Track.self, sortBy: [SortDescriptor(\.name)]) }
        #expect(tracks.count == 3503)

        let lines: [InvoiceLine] = try context.fetch(InvoiceLine.self)
        var named: Int = 0
        let hops: Duration = try clock.measure {
            for line in lines where try context.fetch(line.track) != nil { named += 1 }
        }
        #expect(named == 2240)

        let format: Duration.UnitsFormatStyle = .units(allowed: [.milliseconds])
        print("3,503 tracks sorted by name: \(sorted.formatted(format))")
        print("Track of each of 2,240 invoice lines: \(hops.formatted(format))")
    }
}
