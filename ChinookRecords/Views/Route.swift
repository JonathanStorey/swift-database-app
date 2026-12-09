import SwiftDatabase
import SwiftUI

/// Where a navigation link goes. Chinook's ids are all `Int`, so a bare id cannot say which type it names, and a
/// `Reference` cannot be made from a value in hand, so each case names its type.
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
    /// Shows each `Route` in the environment's zone, reading the value through a query on its id so the detail view
    /// edits it through a `Binding` and hears every change made elsewhere.
    func routes() -> some View {
        navigationDestination(for: Route.self) { RouteView(route: $0) }
    }
}

extension EnvironmentValues {
    /// The zone the library reads, from `Preferences.zone`. `@Records(in:)` cannot read it from here, since a query
    /// is made in `init`, so views pass it into the queries they make.
    @Entry var zone: String = Local.defaultZone
}

private struct RouteView: View {
    @Environment(\.zone) private var zone
    let route: Route

    var body: some View {
        switch route {
        case .artist(let id): RecordDestination(Artist.self, id: id, in: zone) { ArtistDetail(artist: $0) }
        case .album(let id): RecordDestination(Album.self, id: id, in: zone) { AlbumDetail(album: $0) }
        case .track(let id): RecordDestination(Track.self, id: id, in: zone) { TrackDetail(track: $0, zone: zone) }
        case .playlist(let id): RecordDestination(Playlist.self, id: id, in: zone) { PlaylistDetail(playlist: $0) }
        case .customer(let id): RecordDestination(Customer.self, id: id, in: zone) { CustomerDetail(customer: $0, zone: zone) }
        case .employee(let id): RecordDestination(Employee.self, id: id, in: zone) { EmployeeDetail(employee: $0, zone: zone) }
        case .invoice(let id): RecordDestination(Invoice.self, id: id, in: zone) { InvoiceDetail(invoice: $0) }
        }
    }
}

/// One value found by id in the current zone, handed to `content` as a `Binding` that drafts each edit.
struct RecordDestination<Value: Codable & Identifiable, Content: View>: View where Value.ID: Codable & Sendable {
    @Records private var found: [Value]
    private let content: (Binding<Value>) -> Content

    init(_ type: Value.Type, id: Value.ID, in zone: String, @ViewBuilder content: @escaping (Binding<Value>) -> Content) {
        _found = Records(where: #Predicate { $0.id == id }, in: zone)
        self.content = content
    }

    var body: some View {
        // `Records.Collection` hands out bindings only through `ForEach`, so a single value goes through one too.
        ForEach($found) { content($0) }
        if found.isEmpty { ContentUnavailableView("Deleted", systemImage: "trash") }
    }
}
