# Pain points in swift-database

Friction and design gaps found while building Chinook Records against swift-database `main` (96b706d). Each entry
names where it showed up in this app and what would remove it. Entries marked **verify** are suspicions that need a
run on a device or simulator to confirm.

## Servers

1. **The server is chosen at compile time.** Views read `@Environment(AppDatabase.Context.self)`, and the context's
   type names its server, so a runtime server picker (Settings › Server) can only store a choice and reopen the
   database at launch, and every view still compiles against one `typealias AppDatabase`. The property wrappers are
   already server-agnostic through `RecordsContext`, but the context is not. A server-erased way to reach `save()`,
   `rollback()`, `hasChanges`, `undoManager`, `count` and `fetch` (an environment value or a protocol the context
   conforms to) would let the app switch servers without touching its views. (`ChinookRecordsApp.swift`)
   - This is OK, no "real" need to switch servers in a live program -- probably a bad idea. Just run this as a local
3. **Zones are typed by the server, so app code that names a zone is tied to `Local`.** The app stores zones as
   `String` in `Preferences`, which is `Local.Zone`. A CloudKit zone is a struct with an owner, so every
   `zone: String` parameter (27 of them) changes when a syncable server arrives. (`Values.swift`, every view)
   - I think that is fine, see #1
5. **The wrappers erase their zone to `any Sendable`.** `@Records(in:)` and `@DataStorage(_:in:)` accept any
   `Hashable & Codable & Sendable` zone, so passing a `String` to a database whose server's zone is a struct
   compiles, and only fails at run time, where the wrapper logs and shows nothing. The context's methods check the
   type; the wrappers cannot, because they do not know the server.
   - is this also "fixed" if we keep our server typed, right?

## Zones in views

4. **The zone cannot come from the environment.** A query is made in `init`, where the environment cannot be read,
   so the zone is threaded by hand through every view that makes a `@Records` or `@DataStorage`: `ArtistList`,
   `TrackDetail`, `CustomerDetail`, `EmployeeDetail`, `RecordDestination` and more. The app keeps an `\.zone`
   environment value of its own only to hand it to the next `init`. A `.database(zone:)` modifier read by the wrappers
   in `update()` (as they already read the context) would remove all of it, and would fix the next point too.
5. **Changing zone needs `.id(zone)` on the whole tab view.** `@Records` keeps its first query, so the root view
   rebuilds every tab when the zone changes. (`RootView.swift`)
6. **The context's reference calls take no zone, but the batch's do.** `Batch.insert(_:into:at:in:)` names a zone;
   `Context.insert(_:into:at:)` uses the holder's fetched zone. The rule is documented, but it means copying an album
   to another zone with `context.insert(album, in: other)` arrives without its artist or tracks, and there is no
   context call that copies a value with its references. (`AlbumDetail`, Copy to Zone)
7. **Context reference calls need `Source: Sendable`, batch calls do not.** Harmless here because every model is
   `Sendable`, but an unexplained difference between two overloads of the same operation.
   // I don't understand the difficulty with Zones, here. For the local database there should be only one unsettable Zone. Probably don't even want to make it options. DefaultZone, but maybe with a .default via dot-syntax.

## Reading single values

8. **No single-value wrapper and no binding by index.** A detail view reached by id needs `@Records(where: id ==)` and
   then `ForEach($found)` over at most one value, because `Records.Collection.binding(at:)` is internal. Every detail
   view in this app goes through `RecordDestination` for that reason. A public `subscript(binding:)` or a
   `@Record(id:in:)` wrapper would make it direct.
   // I don't really think a @Record wrapper adds anything that can not be accomplished with Bindings and @Referenced.
10. **A `Reference` cannot be made from a value or an id.** `Reference.init` is internal, so a navigation value can be
   a `Reference<Album>` only when one was read from a property. Lists from `@Records` have values, not references.
   Chinook's ids are all `Int`, so `navigationDestination(for: Int.self)` cannot tell an album from a track either,
   and the app needs its own `Route` enum. A public `Reference(_ value:)` / `Reference(id:)` would let each type be
   its own navigation destination.
   // I think this is intentional. I don't think I want References<T> to be created... why not .navigationDestination(for: Reference<Album>)?
12. **Reading a reference of a reference needs a nested view.** An invoice line's track is a reference held by a value
    that is itself read through `@Referenced`, and `@Referenced` is made in `init` from a value in hand, so the row
    needs a second view (`InvoiceLineRow.LineContent`) that is created once the line has been read.
    // Interesting... not sure what the solution would look like. Not sure if we could expand @Reference(.expanded) and change its type to the primary type?
11a. **A to-one `@Referenced` cannot be assigned.** `@Referenced var card: LoyaltyCard?` has a get-only
    `wrappedValue`, so `card = edited` does not compile, while `$card` is a `Binding` that takes the same assignment.
    Every write goes through `$card.wrappedValue = …`, unlike `@State`, `@Binding` and `@DataStorage`, whose
    `wrappedValue` is `nonmutating set`. (`CustomerDetail`, loyalty card)
    // I get that. Maybe we can expose something on the binding to take the actual value?
11b. **`Database` does not expose its server type.** `AppDatabase.Server.Tag` does not compile, since `Server` is
    only the generic parameter's name. The app keeps a second alias, `AppServer`, to name `Tag` and `Zone`. A
    `typealias Server = Server`-style member (as `Context` could carry too) would let one alias do.

## Writing

11. **No integer ids.** Chinook numbers its rows. New values get `nextID(of:in:)`, a fetch of the largest id plus one,
    which collides as soon as two devices add an artist offline. The docs steer to `UUID`, which is the right answer,
    but an app importing an existing integer-keyed dataset has nothing to fall back on.
    // maybe worth documenting, but this could also be considered a feature
12. **Relating values in a batch takes whole values, not ids.** Seeding 18,000 references from Chinook's foreign keys
    means building a dictionary of every value just to hand `batch.insert(_:into:at:in:)` two full structs per
    reference. An `insert(id:into:at:)` overload (already on the deferred list) would let a seed relate by id.
13. **Seeding has no "first open" signal.** `onSetup` runs on every launch, so the seed counts artists each time to
    decide whether to run. Fine, but an app migrating data would want to know whether the file was just created.

## Models

0. **The memberwise initializer only works inside the model's own file.** The macros store each reference in a
   `private var _albums`, and a private stored property makes Swift's synthesized memberwise initializer `fileprivate`,
   so `LoyaltyCard(number:)` from a view fails with "expected 'from:'". Models.md says "the memberwise initializer
   still works and leaves the references out", which is only true in the same file. Every model here now carries a
   hand-written `init`. Making the peer storage `internal` (with an underscore name) or generating an `init` would fix it.

14. **`@Transient` cannot survive a `Binding` edit.** **verify** `TrackDetail`'s Play button sets `lastPlayed`
    through the row's binding, which drafts the value and then reads it back from the context. If the draft is
    stored encoded, the transient is `nil` again at once, and `@Transient` is useless for anything edited through
    `@Records` or `@Referenced` bindings.
    // interesting... maybe can just get rid of @Transient... honestly if feels out of place on a struct
16. **Sorting or filtering through a `RawRepresentable` wrapper.** **verify** `PlayCount` encodes as a bare `Int`,
    but `SortDescriptor(\.plays.rawValue)` and `#Predicate { $0.plays.rawValue > 0 }` name a `rawValue` key that is
    not in the JSON. Either they map `rawValue` to the value itself, or they sort by null and match nothing.
    (Tracks tab › Sort › Plays, Settings › Reset Every Play Count)
    // that is a good proposal
18. **No `@Encrypted`.** The coordinator listed it as part of the surface, but it is not in swift-database (it was
    planned for swift-record's `encryptedValues`). Nothing in a local-only app can exercise it.
    // yes, scrub @Encrypted from Database
20. **`@Asset` needs a `RawRepresentable` wrapper for anything but `Data`.** An image property is `Artwork`, a
    one-property struct around `Data`. That is the documented design, noted only because every asset in an app ends
    up with such a wrapper.

## Documentation

18. **Setup.md still describes `Context.zone`.** "A context works in one zone at a time, its `zone`, which starts as
    the server's default" (Setup.md, Group values into zones) predates PR 36, which removed it.
19. **`localizedStandardContains("")` is `false`.** Not swift-database's doing, but every searchable list needs a
    `nil` predicate for an empty search, and the docs' `SearchResults` example would show nothing until the user
    types. Worth a line in SwiftUI.md.

## Tooling

20. **The app cannot be type-checked on Linux.** SwiftUI and PhotosUI are Apple-only, and Docker Hub limits blocked
    a Linux Swift image anyway, so this app was written without a compiler and relies on macOS CI.
