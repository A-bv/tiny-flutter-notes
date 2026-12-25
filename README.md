# Field Notes: a tiny offline-first notes app, built test-first

![Field Notes](.github/field-notes-og.png)

**An offline-first Flutter notes app, built test-first on the official Flutter architecture: small on purpose, yet carrying the pieces a real app has.**

<p align="center">
  <a href="https://github.com/A-bv/tiny-flutter-notes/actions/workflows/ci.yaml"><img src="https://github.com/A-bv/tiny-flutter-notes/actions/workflows/ci.yaml/badge.svg" alt="CI"></a>
  <img src="https://img.shields.io/badge/Flutter-3.44-02569B?logo=flutter&logoColor=white" alt="Flutter 3.44">
  <img src="https://img.shields.io/badge/platform-iOS%20%7C%20Android-8A8A8A" alt="Platform iOS | Android">
  <img src="https://img.shields.io/badge/coverage-%E2%89%A585%25-2ea043" alt="Coverage at least 85 percent">
  <a href="https://pub.dev/packages/very_good_analysis"><img src="https://img.shields.io/badge/style-very__good__analysis-B22C89" alt="style: very good analysis"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-informational" alt="License: MIT"></a>
</p>

Field Notes keeps your notes on the device first and syncs them in the
background. It is deliberately tiny, so the whole app stays readable in one
sitting, yet it exercises the parts a production app has to get right.

<p align="center">
  <img src=".github/screenshots/notes-list.png" width="280" alt="Notes list, each note synced from the server">
  &nbsp;&nbsp;&nbsp;
  <img src=".github/screenshots/new-note.png" width="280" alt="The new-note screen">
</p>

## Features

- **Offline-first storage.** A note saves to an on-device Drift database at
  once and the list renders from it, so the app works with no network.
- **Background sync.** Writes queue while offline and flush on reconnect; a
  delete disappears immediately and reconciles with the server later.
- **A real networking seam.** The `NoteApi` seam swaps an in-memory fake for
  a dio HTTP client with `--dart-define=API_URL=...`.
- **Connectivity-aware UI.** An offline banner and a sync-failed banner,
  driven by the device's real connectivity.
- **Light and dark theming**, following the system brightness.
- **Accessibility.** Semantic labels and live regions behind the banners.
- **A full test pyramid.** Unit, widget, golden, and end-to-end tests, with
  coverage gated in CI.

## Architecture

The app has two layers over a shared domain, on the official Flutter
architecture guidance (MVVM). Dependencies point inward. `ui` depends on
`data` and on `domain`. `data` depends on `domain`. `domain` depends on
nothing.

- **ui/** holds the screens and their Riverpod view models. A view decides
  what to show. A view model decides how state changes.
- **data/** holds the rules and the sources. `providers.dart` wires the
  repository and the services. The repository is the offline-first sync
  worker.
- **domain/** holds `Note` and its `SyncStatus`. It is plain Dart with no
  Flutter import.

```
  ui/   screens + Riverpod view models
   │                                   │
   │ watches the notes                 │ imports the Note type
   ▼                                   │
  data/  providers.dart wires:         │
   │       NoteRepository       the rules and the sync worker
   │       DatabaseService      the source of truth for notes (Drift)
   │       NoteApi              the server seam (FakeNoteApi, or dio)
   │       ConnectivityService  the online/offline signal
   │ maps rows to                      │
   ▼                                   ▼
  domain/  Note, SyncStatus            (plain Dart, no Flutter)
```

How a note travels after you tap Save:

```
   tap "Save"
       │
       ▼
   view model ──▶ repository ──┬──▶ Drift DB   saved at once as "pending".
                               │       │        The list re-renders from the
                               │       └─▶ stream  database it watches.
                               │
                               └──▶ NoteApi ──▶ server   in the background,
                                    fake by default,     "pending" turns "synced".
                                    dio with API_URL
```

What the UI reads. The notes come from the local database. The repository
exposes them as one stream, and the list watches that stream and renders
it. The list also watches two separate signals, each its own small
provider. One is the connectivity state, behind the offline banner. The
other is the last sync error, behind the sync-failed banner.

Two limits to read this by. The default `NoteApi` is an in-memory fake.
`--dart-define=API_URL` swaps in the real dio client. `ConnectivityService`
is a manual switch, and nothing in `lib/` flips it, even with `API_URL`
set. So the sync worker is built and tested, but in the running app the
offline banner never appears and the reconnect flush never fires. A failed
upload still retries, on the next save or at the next launch.

## Build & run

Needs Flutter 3.44 or later.

```bash
git clone https://github.com/A-bv/tiny-flutter-notes
cd tiny-flutter-notes
flutter pub get
flutter run
```

Out of the box the app uses an in-memory fake server, so it runs anywhere
with zero setup. The generated files (`*.g.dart`) are committed, so you
run the code generator only if you change a model, a provider, or the
database:

```bash
dart run build_runner build --delete-conflicting-outputs
```

Point it at a real backend with a build-time define:

```bash
flutter run --dart-define=API_URL=https://your-server
```

The fake and the real dio client are interchangeable behind the `NoteApi`
seam. A real backend needs three routes over the note shape
`{ "id", "text", "createdAt" }`. `GET /notes` returns every note,
`POST /notes` stores one, and `DELETE /notes/{id}` removes one (a `404`
is treated as already-removed).

To build this app from scratch, step by step, follow
[docs/BUILD_GUIDE.md](docs/BUILD_GUIDE.md).

## Tests

The full pyramid. The unit, widget, and golden levels run with
`flutter test`; the E2E runs on a device or simulator with
`flutter test integration_test`:

| Level | Tool | What it covers |
|---|---|---|
| Unit | `flutter_test` + real in-memory Drift | domain, database, repository, DTO, view models |
| Widget | `WidgetTester` | every screen state, delete, banners, a11y live regions |
| Golden | Alchemist | the list item's look, per sync status |
| E2E | `integration_test` | create-a-note through the real app |

CI runs format → analyze → `flutter test` and **gates coverage at 85% on
hand-written source** (generated `*.g.dart` excluded). The E2E is a local
check, not yet wired into CI.

Nearly every behavior here was written test-first, in tiny
red → green → refactor steps (🔴 `test:`, 🟢 `feat:`, 🔵 `refactor:`), so the
git history reads as a step-by-step build; the theme and the commits tagged
`(non-TDD)` are the exceptions. 📖 **[Read the full build log →](docs/build-log.md)**
to follow it layer by layer, with the framework each layer introduced. For
where this app stands against the marks of a high-quality Flutter app, see
[docs/quality-checklist.md](docs/quality-checklist.md).

## Trade-offs

- **Riverpod over Bloc**: less boilerplate at this scale, and it does DI
  *and* state in one tool. Bloc earns its place on a large team that wants
  explicit event rules.
- **Drift** for local storage: Isar is abandoned and Hive stalled, so
  Drift is the maintenance-safe reactive database.
- **A fake backend as the default**: the app is the artifact, not a
  server. The real dio client is built and tested, and `--dart-define`
  switches to it.
- **No edit conflicts, additive pull**: notes are immutable, so there is
  nothing to merge. The pull only *adds* server notes the device hasn't
  seen. Cross-device *deletion* needs server-side tombstones, out of scope
  here and documented in [decisions.md](docs/decisions.md).

## Author

Built and maintained by [A-bv](https://github.com/A-bv) · [LinkedIn](https://www.linkedin.com/in/bba4).

## License

MIT. See [LICENSE](LICENSE).
