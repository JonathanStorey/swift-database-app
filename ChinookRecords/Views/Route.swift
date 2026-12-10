import SwiftDatabase
import SwiftUI

/// Where a navigation link goes. Chinook's ids are all `Int`, so a bare id cannot say which type it names, and each
/// case names its type.
enum Route: Hashable {
    case artist(Artist.ID)
    case album(Album.ID)
    case track(Track.ID)
    case playlist(Playlist.ID)
    case customer(Customer.ID)
    case employee(Employee.ID)
    case invoice(Invoice.ID)
}

extension View {
    /// Shows each `Route` in the environment's zone, reading the value with `@Record` so the detail view edits it
    /// through a `Binding` and hears every change made elsewhere.
    func routes() -> some View {
        navigationDestination(for: Route.self) { RouteView(route: $0) }
    }
}

private struct RouteView: View {
    let route: Route

    var body: some View {
        switch route {
        case .artist(let id): RecordDestination(value: Record(Artist.self, id: id)) { ArtistDetail(artist: $0) }
        case .album(let id): RecordDestination(value: Record(Album.self, id: id)) { AlbumDetail(album: $0) }
        case .track(let id): RecordDestination(value: Record(Track.self, id: id)) { TrackDetail(track: $0) }
        case .playlist(let id): RecordDestination(value: Record(Playlist.self, id: id)) { PlaylistDetail(playlist: $0) }
        case .customer(let id): RecordDestination(value: Record(Customer.self, id: id)) { CustomerDetail(customer: $0) }
        case .employee(let id): RecordDestination(value: Record(Employee.self, id: id)) { EmployeeDetail(employee: $0) }
        case .invoice(let id): RecordDestination(value: Record(Invoice.self, id: id)) { InvoiceDetail(invoice: $0) }
        }
    }
}

/// One value found by id in the environment's zone, handed to `content` as a `Binding` that drafts each edit, or
/// "Deleted" once it is gone. Its memberwise initializer takes the `Record`.
struct RecordDestination<Value: Codable & Identifiable, Content: View>: View where Value.ID: Codable & Sendable {
    @Record var value: Value?
    @ViewBuilder let content: (Binding<Value>) -> Content

    var body: some View {
        if let binding = Binding($value) {
            content(binding)
        } else {
            ContentUnavailableView("Deleted", systemImage: "trash")
        }
    }
}
