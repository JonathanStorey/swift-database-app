import SwiftDatabase
import SwiftUI

struct SettingsView: View {
    @Environment(AppDatabase.Context.self) private var context
    @Environment(\.undoManager) private var undoManager
    @DataStorage("preferences") private var preferences = Preferences()
    @State private var newZone: String = ""
    @State private var activity = Activity()
    @State private var failure: DatabaseError?
    @State private var message: String?

    var body: some View {
        Form {
            Section("Edits") {
                LabeledContent("Unsaved Changes", value: context.hasChanges ? "Yes" : "No")
                Button("Save") { run { try context.save() } }.disabled(!context.hasChanges)
                Button("Discard Unsaved Changes", role: .destructive) { context.rollback() }.disabled(!context.hasChanges)
                HStack {
                    Button("Undo") { undoManager?.undo() }.disabled(!(undoManager?.canUndo ?? false))
                    Spacer()
                    Button("Redo") { undoManager?.redo() }.disabled(!(undoManager?.canRedo ?? false))
                }
                .buttonStyle(.borderless)
                Picker("Autosave", selection: $preferences.autosaveSeconds) {
                    Text("When Inactive").tag(0)
                    Text("After 5 Seconds Idle").tag(5)
                    Text("After 30 Seconds Idle").tag(30)
                }
            }

            Section("Display") {
                Toggle("Show Composers", isOn: $preferences.showsComposer)
            }

            ZonesSection(preferences: $preferences, newZone: $newZone, run: run)

            Section("Contents of \(preferences.zone.name)") {
                Counts(zone: preferences.zone)
            }

            Section("Batch Operations") {
                Button("Raise Prices Under $1 by 10%") {
                    run {
                        let zone: Zone = preferences.zone
                        let tracks: [Track] = try context.fetch(Track.self, where: #Predicate { $0.unitPrice < 1 }, in: zone)
                        for var track in tracks {
                            track.unitPrice *= Decimal(string: "1.1")!
                            context.insert(track, in: zone)
                        }
                        message = "Raised \(tracks.count) prices as drafts. Save or discard them above."
                    }
                }
                Button("Reset Every Play Count") {
                    run {
                        let zone: Zone = preferences.zone
                        let tracks: [Track] = try context.fetch(Track.self, where: #Predicate { $0.plays.rawValue > 0 }, in: zone)
                        for var track in tracks {
                            track.plays.rawValue = 0
                            context.insert(track, in: zone)
                        }
                        message = "Reset \(tracks.count) play counts as drafts. Save or discard them above."
                    }
                }
                Button("Delete Unrated Tracks Under 30 Seconds", role: .destructive) {
                    run {
                        let unrated: Rating = .unrated   // #Predicate refuses `.unrated` without its type
                        let deleted: [Track] = try context.delete(Track.self, where: #Predicate { $0.milliseconds < 30_000 && $0.rating == unrated }, in: preferences.zone)
                        message = "Deleted \(deleted.count) tracks as drafts. Save or discard them above."
                    }
                }
                Button("Insert 1,000 Playlists in the Background") {
                    let database: AppDatabase = context.database
                    let zone: Zone = preferences.zone
                    Task.detached {
                        let start: ContinuousClock.Instant = .now
                        let first: Int = (try database.fetch(Playlist.self, sortBy: [SortDescriptor(\.id, order: .reverse)], limit: 1, in: zone).first?.id ?? 0) + 1
                        try database.transaction { batch in
                            batch.insert((first..<first + 1000).map { Playlist(id: $0, name: "Stress \($0)") }, in: zone)
                        }
                        let elapsed: Duration = .now - start
                        await MainActor.run { message = "Inserted 1,000 playlists in \(elapsed.formatted(.units(allowed: [.milliseconds])))." }
                    }
                }
                Button("Fetch Every Track") {
                    run {
                        let start: ContinuousClock.Instant = .now
                        let tracks: [Track] = try context.fetch(Track.self, sortBy: [SortDescriptor(\.name)], in: preferences.zone)
                        message = "Fetched \(tracks.count) tracks in \((ContinuousClock.now - start).formatted(.units(allowed: [.milliseconds])))."
                    }
                }
            }

            Section("Activity") {
                LabeledContent("Transactions Seen", value: activity.count.formatted())
                if let last = activity.last { Text(last).font(.caption) }
            }
        }
        .navigationTitle("Settings")
        .task { activity.follow(context.database) }
        .alert(isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } }), error: failure) {}
        .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {}
    }

    /// Runs `body`, showing a `DatabaseError` it throws in an alert.
    private func run(_ body: () throws -> Void) {
        do { try body() } catch let error as DatabaseError { failure = error } catch { message = "\(error)" }
    }
}

/// Every zone the app knows, which one the library reads, and each zone's own stored settings.
private struct ZonesSection: View {
    @Environment(AppDatabase.Context.self) private var context
    @Binding var preferences: Preferences
    @Binding var newZone: String
    let run: (() throws -> Void) -> Void

    var body: some View {
        Section {
            Picker("Library Reads", selection: $preferences.zone) {
                ForEach(preferences.zones, id: \.self) { ZoneName(zone: $0).tag($0) }
            }
            ForEach(preferences.zones, id: \.self) { zone in
                ZoneRow(zone: zone, run: run)
            }
            .onDelete { offsets in
                for zone in offsets.map({ preferences.zones[$0] }) where zone != .default {
                    // Every value in the zone, as deletions that sync. Drafts until saved.
                    run { try context.delete(zone: zone) }
                    preferences.zones.removeAll { $0 == zone }
                    if preferences.zone == zone { preferences.zone = .default }
                }
            }
            TextField("New Zone", text: $newZone)
                .onSubmit {
                    // A name the user typed is checked first, since an invalid one traps as a `Zone`.
                    if Zone.isValid(newZone), !preferences.zones.contains(Zone(newZone)) { preferences.zones.append(Zone(newZone)) }
                    newZone = ""
                }
        } header: { Text("Zones") } footer: {
            Text("Values and their references live in one zone. Copy an album to another zone from its page.")
        }
    }
}

private struct ZoneName: View {
    @DataStorage private var settings: ZoneSettings
    let zone: Zone

    init(zone: Zone) {
        self.zone = zone
        _settings = DataStorage(wrappedValue: ZoneSettings(), "zone", in: zone)
    }

    var body: some View {
        Text(settings.displayName.isEmpty ? zone.name : settings.displayName)
    }
}

private struct ZoneRow: View {
    @Environment(AppDatabase.Context.self) private var context
    @DataStorage private var settings: ZoneSettings
    let zone: Zone
    let run: (() throws -> Void) -> Void

    init(zone: Zone, run: @escaping (() throws -> Void) -> Void) {
        self.zone = zone
        self.run = run
        // One value per zone, under the same key in each.
        _settings = DataStorage(wrappedValue: ZoneSettings(), "zone", in: zone)
    }

    var body: some View {
        VStack(alignment: .leading) {
            HStack {
                Circle().fill(Color(hue: settings.hue, saturation: 0.7, brightness: 0.9)).frame(width: 12, height: 12)
                TextField(zone.name, text: $settings.displayName)
            }
            Slider(value: $settings.hue, in: 0...1)
            Button("Seed with Chinook") {
                let database: AppDatabase = context.database
                Task.detached { try database.seedChinook(in: zone) }
            }
            .buttonStyle(.borderless)
        }
    }
}

private struct Counts: View {
    @Environment(AppDatabase.Context.self) private var context
    let zone: Zone

    var body: some View {
        // Each count is observed, so it refreshes as values come and go.
        row("Artists", Artist.self)
        row("Albums", Album.self)
        row("Tracks", Track.self)
        row("Playlists", Playlist.self)
        row("Moods", Mood.self)
        row("Customers", Customer.self)
        row("Loyalty Cards", LoyaltyCard.self)
        row("Invoices", Invoice.self)
        row("Invoice Lines", InvoiceLine.self)
    }

    private func row<T: Codable & Identifiable>(_ title: String, _ type: T.Type) -> some View where T.ID: Codable & Sendable {
        LabeledContent(title, value: ((try? context.fetchCount(type, in: zone)) ?? 0).formatted())
    }
}

/// Follows every transaction the database commits, as `database.observe(_:)` reports it.
@MainActor @Observable private final class Activity {
    private(set) var count: Int = 0
    private(set) var last: String?
    @ObservationIgnored private var observer: AppDatabase.Observer?

    func follow(_ database: AppDatabase) {
        guard observer == nil else { return }
        observer = database.observe { [weak self] transaction in
            let summary: String = "\(transaction.author ?? "The app") changed \(transaction.ids.count) values"
            Task { @MainActor in
                self?.count += 1
                self?.last = summary
            }
        }
    }
}
