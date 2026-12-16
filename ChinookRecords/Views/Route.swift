import SwiftDatabase
import SwiftUI

/// Where a navigation link goes, carrying the value to show. The detail view reads it with `@Record`, which shows the
/// newest value with its id, so a route pushed a while ago never shows a stale copy.
enum Route: Hashable {
    case artist(Artist)
    case album(Album)
    case track(Track)
    case playlist(Playlist)
    case customer(Customer)
    case employee(Employee)
    case invoice(Invoice)
}

extension View {
    /// Shows each `Route` in the environment's zone, each detail view editing its value with `@Record` and hearing
    /// every change made elsewhere.
    func routes() -> some View {
        navigationDestination(for: Route.self) { RouteView(route: $0) }
    }
}

private struct RouteView: View {
    let route: Route

    var body: some View {
        switch route {
        case .artist(let artist): ArtistDetail(artist: artist)
        case .album(let album): AlbumDetail(album: album)
        case .track(let track): TrackDetail(track: track)
        case .playlist(let playlist): PlaylistDetail(playlist: playlist)
        case .customer(let customer): CustomerDetail(customer: customer)
        case .employee(let employee): EmployeeDetail(employee: employee)
        case .invoice(let invoice): InvoiceDetail(invoice: invoice)
        }
    }
}
