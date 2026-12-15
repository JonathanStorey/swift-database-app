# Chinook Records

An iOS app that stress tests [swift-database](https://github.com/JonathanStorey/swift-database) with the public
[Chinook](https://github.com/lerocha/chinook-database) sample database: 275 artists, 347 albums, 3,503 tracks, 18
playlists, 59 customers, 412 invoices and 2,240 invoice lines, related by about 18,000 references.

Open `ChinookRecords.xcodeproj`. iOS 26, Xcode 26.4 or later. The project is generated from `project.yml` by
[XcodeGen](https://github.com/yonaskolb/XcodeGen): after changing `project.yml`, run `xcodegen generate` and commit
the project with it.

⌘U runs `ChinookRecordsTests`: the seed checked against Chinook's row and reference counts, the queries the views
run, and timings for the seed, a sorted fetch of every track and a reference read per invoice line, printed in the
test log. CI runs them on an iPhone simulator.

## What it exercises

| Feature | Where |
|---|---|
| One-to-many `.cascade` | `Artist.albums`, `Album.tracks`, `Customer.invoices`, `Invoice.lines` |
| One-to-many answered by a to-one | `Genre.tracks` answers `Track.genre` |
| One-to-many on one type | `Employee.reports` / `Employee.manager` (Store › Employees) |
| One-to-one `.cascade` | `Customer.card` / `LoyaltyCard.holder` |
| Many-to-many | `Playlist.tracks` / `Track.playlists` |
| Many-to-many `.deleteOrphans` | `Playlist.moods` / `Mood.playlists` |
| Self-answering many-to-many | `Track.similar` |
| One-sided to-one | `Track.mediaType`, `InvoiceLine.track` |
| `@Asset` | `Artist.portrait`, `Album.cover` |
| `@Indexed` | names, titles, `Track.unitPrice`, `Invoice.date`, `Customer.email` |
| `Mergeable` | `PlayCount` (plays, loyalty points add across devices) |
| `JSONDefaultable` | `Rating` |
| `@Records` with batches, search, insert, delete | every list |
| `@References` lists, `@Reference` pickers (`$x.binding`) | detail views, `InvoiceLineRow` |
| `@Record`, `databaseZone(_:)` | every detail view a `Route` shows, `RootView` |
| `@DataStorage`, per app and per zone | `Preferences`, `ZoneSettings` |
| Zones | Settings › Zones: add, seed, rename, delete; Album › Copy to Zone |
| Context save, rollback, undo, autosave, `hasChanges` | Settings › Edits |
| `tag(of:)`, `isPending`, `failure(of:)` | `SyncStatus` on tracks and customers |
| Bulk edits as context drafts, `insert(id:into:at:)`, background transactions | seeding, Settings › Batch Operations |
| `database.observe` | Settings › Activity |

[PAIN_POINTS.md](PAIN_POINTS.md) records every friction found in swift-database while building it.
