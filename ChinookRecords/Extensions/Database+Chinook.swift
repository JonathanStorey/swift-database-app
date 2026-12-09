import Foundation
import SwiftDatabase

extension Database {
    /// Fills `zone` with the bundled Chinook sample data, in one transaction, unless it already holds artists.
    ///
    /// Written against `Database<Server>` rather than `LocalDatabase`, so the seed works for any server picked later.
    /// Returns how many values and references it wrote, or `0` when the zone was already seeded.
    @discardableResult
    func seedChinook(in zone: Server.Zone = Server.defaultZone) throws -> Int {
        guard try count(Artist.self, in: zone) == 0 else { return 0 }
        let url: URL = Bundle.main.url(forResource: "Chinook", withExtension: "json")!
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let seed: ChinookSeed = try decoder.decode(ChinookSeed.self, from: Data(contentsOf: url))

        return try transaction { batch in
            // Values first, keyed by their Chinook ids so the references below can find them.
            let artists: [Int: Artist] = Dictionary(uniqueKeysWithValues: seed.artists.map { ($0.id, Artist(id: $0.id, name: $0.name)) })
            let albums: [Int: Album] = Dictionary(uniqueKeysWithValues: seed.albums.map { ($0.id, Album(id: $0.id, title: $0.title)) })
            let genres: [Int: Genre] = Dictionary(uniqueKeysWithValues: seed.genres.map { ($0.id, Genre(id: $0.id, name: $0.name)) })
            let mediaTypes: [Int: MediaType] = Dictionary(uniqueKeysWithValues: seed.mediaTypes.map { ($0.id, MediaType(id: $0.id, name: $0.name)) })
            let tracks: [Int: Track] = Dictionary(uniqueKeysWithValues: seed.tracks.map {
                ($0.id, Track(id: $0.id, name: $0.name, composer: $0.composer, milliseconds: $0.milliseconds, bytes: $0.bytes,
                              unitPrice: Decimal(string: $0.unitPrice) ?? 0))
            })
            let playlists: [Int: Playlist] = Dictionary(uniqueKeysWithValues: seed.playlists.map { ($0.id, Playlist(id: $0.id, name: $0.name)) })
            let employees: [Int: Employee] = Dictionary(uniqueKeysWithValues: seed.employees.map {
                ($0.id, Employee(id: $0.id, firstName: $0.firstName, lastName: $0.lastName, title: $0.title ?? "",
                                 birthDate: $0.birthDate, hireDate: $0.hireDate, address: $0.address, phone: $0.phone, email: $0.email ?? ""))
            })
            let customers: [Int: Customer] = Dictionary(uniqueKeysWithValues: seed.customers.map {
                ($0.id, Customer(id: $0.id, lastName: $0.lastName, firstName: $0.firstName, company: $0.company,
                                 address: $0.address, phone: $0.phone, email: $0.email ?? ""))
            })
            let invoices: [Int: Invoice] = Dictionary(uniqueKeysWithValues: seed.invoices.map {
                ($0.id, Invoice(id: $0.id, date: $0.date, billing: $0.address))
            })
            let lines: [InvoiceLine] = seed.invoiceLines.map {
                InvoiceLine(id: $0.id, unitPrice: Decimal(string: $0.unitPrice) ?? 0, quantity: $0.quantity)
            }
            batch.insert(Array(artists.values), in: zone)
            batch.insert(Array(albums.values), in: zone)
            batch.insert(Array(genres.values), in: zone)
            batch.insert(Array(mediaTypes.values), in: zone)
            batch.insert(Array(tracks.values), in: zone)
            batch.insert(Array(playlists.values), in: zone)
            batch.insert(Array(employees.values), in: zone)
            batch.insert(Array(customers.values), in: zone)
            batch.insert(Array(invoices.values), in: zone)
            batch.insert(lines, in: zone)
            var written: Int = artists.count + albums.count + genres.count + mediaTypes.count + tracks.count + playlists.count
                + employees.count + customers.count + invoices.count + lines.count

            // Then the references, each a row of its own. Chinook's foreign keys become one side of each relationship.
            for row in seed.albums { batch.insert(albums[row.id]!, into: artists[row.artist]!, at: \.albums, in: zone) }
            for row in seed.tracks {
                let track: Track = tracks[row.id]!
                if let album: Int = row.album { batch.insert(track, into: albums[album]!, at: \.tracks, in: zone) }
                if let genre: Int = row.genre { batch.insert(genres[genre]!, into: track, at: \.genre, in: zone) }
                batch.insert(mediaTypes[row.mediaType]!, into: track, at: \.mediaType, in: zone)
            }
            for pair in seed.playlistTracks { batch.insert(tracks[pair[1]]!, into: playlists[pair[0]]!, at: \.tracks, in: zone) }
            for row in seed.employees {
                if let manager: Int = row.manager { batch.insert(employees[row.id]!, into: employees[manager]!, at: \.reports, in: zone) }
            }
            for row in seed.customers {
                if let rep: Int = row.supportRep { batch.insert(customers[row.id]!, into: employees[rep]!, at: \.customers, in: zone) }
            }
            for row in seed.invoices { batch.insert(invoices[row.id]!, into: customers[row.customer]!, at: \.invoices, in: zone) }
            for (line, row) in zip(lines, seed.invoiceLines) {
                batch.insert(line, into: invoices[row.invoice]!, at: \.lines, in: zone)
                batch.insert(tracks[row.track]!, into: line, at: \.track, in: zone)
            }
            written += seed.albums.count + seed.tracks.count * 3 + seed.playlistTracks.count + seed.employees.count
                + seed.customers.count + seed.invoices.count + seed.invoiceLines.count * 2
            return written
        }
    }
}

/// The bundled JSON, as `Resources/Chinook.json` lays it out: Chinook's tables with their foreign keys.
private struct ChinookSeed: Decodable {
    struct Named: Decodable { var id: Int; var name: String }
    struct AlbumRow: Decodable { var id: Int; var title: String; var artist: Int }
    struct TrackRow: Decodable {
        var id: Int; var name: String; var album: Int?; var mediaType: Int; var genre: Int?
        var composer: String?; var milliseconds: Int; var bytes: Int; var unitPrice: String
    }
    struct PersonRow: Decodable {
        var id: Int; var firstName: String; var lastName: String; var title: String?; var company: String?
        var manager: Int?; var supportRep: Int?; var birthDate: Date?; var hireDate: Date?
        var street: String?; var city: String?; var state: String?; var country: String?; var postalCode: String?
        var phone: String?; var email: String?
        var address: Address { Address(street: street ?? "", city: city ?? "", state: state, country: country ?? "", postalCode: postalCode) }
    }
    struct InvoiceRow: Decodable {
        var id: Int; var customer: Int; var date: Date
        var street: String?; var city: String?; var state: String?; var country: String?; var postalCode: String?
        var address: Address { Address(street: street ?? "", city: city ?? "", state: state, country: country ?? "", postalCode: postalCode) }
    }
    struct LineRow: Decodable { var id: Int; var invoice: Int; var track: Int; var unitPrice: String; var quantity: Int }

    var artists: [Named]
    var albums: [AlbumRow]
    var genres: [Named]
    var mediaTypes: [Named]
    var tracks: [TrackRow]
    var playlists: [Named]
    var playlistTracks: [[Int]]
    var employees: [PersonRow]
    var customers: [PersonRow]
    var invoices: [InvoiceRow]
    var invoiceLines: [LineRow]
}
