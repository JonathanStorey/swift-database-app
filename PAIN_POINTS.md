# Pain points in swift-database

Friction and design gaps found while building Chinook Records against swift-database `main`, grouped into the
changes that would answer them. Jonathan's notes from the first review are kept as **Jonathan:** lines.

## Status (December 10)

| Group | Outcome | Where |
|---|---|---|
| A. Zones | **Resolved differently.** A concrete library `Zone` replaced server-typed zones, so points 1 to 4 are gone. `.databaseZone(_:)` puts the zone in the environment, `@Records` and `@DataStorage` without `in:` read it, and no view takes a zone parameter any more. Points 5 and 6 stay open (below). | database #43, #44 |
| B. List to detail | **Resolved.** `@Record` reads one value by id, so every route here is `RecordDestination(value: Record(Album.self, id: id))`. The `Route` enum stays as plain navigation data. | database #45 |
| C. `@Referenced` | **Settled by design, no change.** Wrapped values are get-only everywhere: edits go through `$card`. Chains still take a nested view (point 10). | wrapper review 12/9 |
| D. Models | **Resolved.** `@Transient` removed, rawValue key paths already worked (now tested), Models.md says to write an `init`. | database #46 |
| E. Writing | **Resolved.** Integer and `Date` ids documented as an app's own choice. The seed now writes references with `batch.insert(id:into:at:in:)` and keeps no dictionaries. 17 and 18 left as they are. | database #46 |
| F. Docs | **Resolved**, except 22 (Linux type-check), which stays a CI job on macOS. | database #44, #46 |

Closed after review:
- **5.** By design. Context reference calls write in the holder's zone, so a fetched value can't make a cross-zone
  reference. Copying a value with everything under it to a shared zone becomes its own call with swift-record sharing.
- **6.** Fixed in database #47: context reference calls no longer require `Source: Sendable`.
- **10.** No library change. One view per reference hop, or `context.fetch(line.track)` for a read-only hop.
  `InvoiceLineRow` is now one view.

## A. One server, and `Local` has one zone

1. **The server is chosen at compile time.** Views read `@Environment(AppDatabase.Context.self)`, whose type names the
   server, so a runtime server picker can only reopen the database at launch.
   **Jonathan:** OK. No real need to switch servers in a live program. Run this as a local app.
2. **Zones are typed by the server**, so the app's 27 `zone: String` parameters are tied to `Local.Zone`.
   **Jonathan:** Fine, see 1.
3. **The wrappers erase their zone to `any Sendable`.** `@Records(in:)` and `@DataStorage(_:in:)` accept any
   `Hashable & Codable & Sendable`, so a wrong zone type compiles and fails at run time with a log line.
   **Jonathan:** Is this also fixed if we keep our server typed?
   **Answer:** No. The wrappers never learn the server type, so a fixed `AppDatabase` does not help them. It stops
   mattering for `Local` once it has one zone, and comes back with the first syncable server.
4. **The zone cannot come from the environment**, because a query is made in `init`, so it is threaded through every
   view's initializer, and changing it needs `.id(zone)` on the whole tab view.
5. **Context reference calls take no zone, batch ones do**, so copying an album to another zone loses its references.
6. **Context reference calls need `Source: Sendable`, batch calls do not.**

**Jonathan:** For the local database there should be only one unsettable zone, `DefaultZone`, maybe with `.default`.

**Proposal A:** `Local.Zone = DefaultZone`, so `in:` disappears from every `LocalDatabase` call site in practice,
and this app drops its picker, its zones and the `\.zone` environment value. Points 3 to 5 then only matter to a
syncable server, and are revisited with swift-record. Cost: `Local` can no longer exercise zones, so zone coverage
moves to swift-database's own test servers, and Setup.md's "Begin local, then add a server" loses its zone rules.
Point 6 is a small fix either way.

## B. Getting from a list to a detail view

7. **No binding by id or index.** A detail view reached by id needs `@Records(where: id ==)` and `ForEach($found)`
   over one value, because `Records.Collection.binding(at:)` is internal.
   **Jonathan:** A `@Record` wrapper adds nothing that Bindings and `@Referenced` cannot do.
8. **A `Reference` cannot be made from a value or an id**, so the app has its own `Route` enum.
   **Jonathan:** Intentional. Why not `.navigationDestination(for: Reference<Album>.self)`?
   **Answer:** That works wherever the list came from a reference property, such as an artist's albums. A top-level
   `@Records` list holds values, not references, so it has nothing to navigate with.

**Proposal B:** keep apps from making references, but let the library hand them out: `@Records` rows expose a
`Reference` the same way `@Referenced` rows do (`$albums.references`, or a `reference` on each row binding). Then
every list navigates with `Reference<Album>` and a destination reads it with `@Referenced`, which also makes the
`Route` enum and `RecordDestination` unnecessary.

## C. `@Referenced` ergonomics

9. **A to-one `@Referenced` cannot be assigned.** `card = edited` does not compile, only `$card.wrappedValue = …`.
   **Jonathan:** Maybe expose something on the binding to take the actual value?
10. **Reading a reference of a reference needs a nested view** (invoice line, then its track).
    **Jonathan:** Not sure what the solution looks like. Maybe `@Reference(.expanded)` changing its type?

**Proposal C:** give `Referenced` a `nonmutating set` where `Value` is optional, as `@State` and `@DataStorage` have,
so `card = edited` works. For chains, an initializer through a key path, `Referenced(line, through: \.track)`,
reading the line and then its track in one wrapper. An expanded `@Reference` would put fetched values inside a
struct, which breaks "a value is what was stored", so I would not do that.

## D. Models

11. **The memberwise initializer only works inside the model's own file.** The macros' `private var _albums` makes
    the synthesized initializer `fileprivate`, though Models.md says it still works. Every model here has a
    hand-written `init`.
12. **`@Transient` cannot survive a `Binding` edit** (verify): a drafted value is read back decoded, so the transient
    is `nil` again at once.
    **Jonathan:** Maybe just get rid of `@Transient`. It feels out of place on a struct.
13. **Sorting or filtering through a `RawRepresentable` wrapper** (verify): `PlayCount` encodes as a bare `Int`, but
    `\.plays.rawValue` names a `rawValue` key that is not in the JSON.
    **Jonathan:** That is a good proposal.
14. **`@Asset` needs a `RawRepresentable` wrapper for anything but `Data`.** Documented design, noted only.

**Proposal D:** remove `@Transient` (a struct caches in the view, or in a computed property). Map a key path through
a single-value `RawRepresentable` to the value itself in predicates and sorts. Correct Models.md on the memberwise
initializer, since internal storage would appear as an initializer parameter.

## E. Writing

15. **No integer ids.** `nextID(of:in:)` collides across devices. **Jonathan:** Worth documenting, could be a feature.
16. **Relating values in a batch takes whole values, not ids**, so the seed builds a dictionary of every value.
17. **Seeding has no "first open" signal.** `onSetup` runs every launch.
18. **`Database` does not expose its server type**, so the app needs `AppServer` beside `AppDatabase`.

**Proposal E:** document integer ids as an app's own rule. Add `Batch.insert(id:into:at:)`. Leave 17 and 18.

## F. Documentation and cleanup

19. **Setup.md still describes `Context.zone`**, removed in PR 36 (moot under Proposal A, which rewrites that section).
20. **`localizedStandardContains("")` is `false`**, so the `SearchResults` example shows nothing until the user types.
21. **No `@Encrypted`.** **Jonathan:** Scrub `@Encrypted` from Database.
    **Answer:** swift-database has none left. The only match is a test comment about CloudKit's encrypted data reset.
22. **The app cannot be type-checked on Linux**, so it relies on macOS CI.

## G. Port to `@References` and `@Reference` (December 14)

Database PR 63 retired `@Referenced` and the id-carrying `Reference`/`References` types. Each model property is now
`@References var tracks: [Track]` or `@Reference var album: Album?`, a view takes `_tracks = playlist.$tracks`, and
writes use `$tracks.insert(_:)`, `$tracks.remove(_:)` and `at: \Album.$tracks`.

23. **`onDelete` had nothing to call.** `@Referenced`'s list had `remove(atOffsets:)`.
    **Fixed in database PR 63:** `References.remove(atOffsets:)`.
24. **A count in a list row now loads every target.** `artist.albums.count`, `customer.invoices.count`,
    `playlist.tracks.count` and `mood.playlists.count` were free while a fetched value carried ids. A model now holds
    none, so each row reads `(try? context.fetch(artist.$albums).count) ?? 0`, which decodes every album to count
    them. A playlist row decodes up to 3,290 tracks.
    **Fixed in database PR 65:** `context.fetchCount(artist.$albums)` counts what `fetch` reads, drafts included and
    deleted values left out, without decoding any. `count(_:where:in:)` is `fetchCount(_:where:in:)`, as SwiftData
    names it. The rows above use it.
25. **Editing a to-one target takes the binding.** `$card.binding.wrappedValue = edited` drafts the edit, since
    `$card.insert(edited)` returns `false` for the card it already holds. Works, reads long.
26. **Pickers bind `$genre.binding`, not `$genre`.** One word more than `@Referenced` took, and the same as the docs.


## H. Relationships named by their property (December 15)

Database PR 67 names a relationship by the property itself outside a view. The app now reads
`context.fetchCount(artist.albums)`, seeds with `at: \Artist.albums`, and queries `#Predicate { $0.manager == nil }`
and `$0.genre?.id == 1`. `$albums` remains only where a view is handed its storage, `_albums = artist.$albums`.
