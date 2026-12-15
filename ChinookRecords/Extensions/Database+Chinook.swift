import Foundation
import SwiftDatabase

extension Database {
    /// Fills `zone` with the bundled Chinook sample data, in one transaction, unless it already holds artists.
    ///
    /// Written against `Database<Server>` rather than `LocalDatabase`, so the seed works for any server picked later.
    /// Returns how many values and references it wrote, or `0` when the zone was already seeded.
    @discardableResult
    func seedChinook(in zone: Zone = .default) throws -> Int {
        guard try fetchCount(Artist.self, in: zone) == 0 else { return 0 }
        let url: URL = Bundle.main.url(forResource: "Chinook", withExtension: "json")!
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let seed: ChinookSeed = try decoder.decode(ChinookSeed.self, from: Data(contentsOf: url))

        return try transaction { batch in
            // Values first. Chinook numbers its rows, so each value keeps its Chinook id and the references below need only ids.
            let artists: [Artist] = seed.artists.map { Artist(id: $0.id, name: $0.name) }
            let albums: [Album] = seed.albums.map { Album(id: $0.id, title: $0.title) }
            let genres: [Genre] = seed.genres.map { Genre(id: $0.id, name: $0.name) }
            let mediaTypes: [MediaType] = seed.mediaTypes.map { MediaType(id: $0.id, name: $0.name) }
            let tracks: [Track] = seed.tracks.map {
                Track(id: $0.id, name: $0.name, composer: $0.composer, milliseconds: $0.milliseconds, bytes: $0.bytes,
                      unitPrice: Decimal(string: $0.unitPrice) ?? 0)
            }
            let playlists: [Playlist] = seed.playlists.map { Playlist(id: $0.id, name: $0.name) }
            let employees: [Employee] = seed.employees.map {
                Employee(id: $0.id, firstName: $0.firstName, lastName: $0.lastName, title: $0.title ?? "",
                         birthDate: $0.birthDate, hireDate: $0.hireDate, address: $0.address, phone: $0.phone, email: $0.email ?? "")
            }
            let customers: [Customer] = seed.customers.map {
                Customer(id: $0.id, lastName: $0.lastName, firstName: $0.firstName, company: $0.company,
                         address: $0.address, phone: $0.phone, email: $0.email ?? "")
            }
            let invoices: [Invoice] = seed.invoices.map { Invoice(id: $0.id, date: $0.date, billing: $0.address) }
            let lines: [InvoiceLine] = seed.invoiceLines.map {
                InvoiceLine(id: $0.id, unitPrice: Decimal(string: $0.unitPrice) ?? 0, quantity: $0.quantity)
            }
            batch.insert(artists, in: zone)
            batch.insert(albums, in: zone)
            batch.insert(genres, in: zone)
            batch.insert(mediaTypes, in: zone)
            batch.insert(tracks, in: zone)
            batch.insert(playlists, in: zone)
            batch.insert(employees, in: zone)
            batch.insert(customers, in: zone)
            batch.insert(invoices, in: zone)
            batch.insert(lines, in: zone)
            var written: Int = artists.count + albums.count + genres.count + mediaTypes.count + tracks.count + playlists.count
                + employees.count + customers.count + invoices.count + lines.count

            // Then the references, each a row of its own, written by id. Chinook's foreign keys become one side of each relationship.
            for row in seed.albums { batch.insert(id: row.id, into: row.artist, at: \Artist.$albums, in: zone) }
            for row in seed.tracks {
                if let album: Int = row.album { batch.insert(id: row.id, into: album, at: \Album.$tracks, in: zone) }
                if let genre: Int = row.genre { batch.insert(id: genre, into: row.id, at: \Track.$genre, in: zone) }
                batch.insert(id: row.mediaType, into: row.id, at: \Track.$mediaType, in: zone)
            }
            for pair in seed.playlistTracks { batch.insert(id: pair[1], into: pair[0], at: \Playlist.$tracks, in: zone) }
            for row in seed.employees {
                if let manager: Int = row.manager { batch.insert(id: row.id, into: manager, at: \Employee.$reports, in: zone) }
            }
            for row in seed.customers {
                if let rep: Int = row.supportRep { batch.insert(id: row.id, into: rep, at: \Employee.$customers, in: zone) }
            }
            for row in seed.invoices { batch.insert(id: row.id, into: row.customer, at: \Customer.$invoices, in: zone) }
            for row in seed.invoiceLines {
                batch.insert(id: row.id, into: row.invoice, at: \Invoice.$lines, in: zone)
                batch.insert(id: row.track, into: row.id, at: \InvoiceLine.$track, in: zone)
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
