# Field Notes: a tiny offline-first notes app, built test-first

![Field Notes](.github/field-notes-og.png)

A deliberately small Flutter app with the pieces a real app has: offline
storage, background sync, networking, theming, accessibility, and a full
test pyramid. Nearly every behavior was written **test-first**, one at a
time, so the git history reads as a step-by-step build you can follow. The
theme and the commits tagged `(non-TDD)` are the exceptions.

<p align="center">
  <a href="https://github.com/A-bv/tiny-flutter-notes/actions/workflows/ci.yaml"><img src="https://github.com/A-bv/tiny-flutter-notes/actions/workflows/ci.yaml/badge.svg" alt="CI"></a>
  <img src="https://img.shields.io/badge/Flutter-3.44-02569B?logo=flutter&logoColor=white" alt="Flutter 3.44">
  <img src="https://img.shields.io/badge/platform-iOS%20%7C%20Android-8A8A8A" alt="Platform iOS | Android">
  <img src="https://img.shields.io/badge/coverage-%E2%89%A585%25-2ea043" alt="Coverage at least 85 percent">
  <a href="https://pub.dev/packages/very_good_analysis"><img src="https://img.shields.io/badge/style-very__good__analysis-B22C89" alt="style: very good analysis"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-informational" alt="License: MIT"></a>
</p>

## What it does

Write a note; it saves on the device instantly and uploads in the
background. Delete a note and it disappears at once, reconciling with the
server later.

The offline-first machinery is built and test-covered: queue writes while
offline, flush them on reconnect, and restore from the server after a
reinstall. The connectivity signal comes from the device through
connectivity_plus, so the offline banner and the resync on reconnect work in
the running app. The shipped build still talks to an in-memory fake backend
by default; point it at a real server with `--dart-define=API_URL=...` to
exercise the upload and restore paths live (see **Architecture**).

<p align="center">
  <img src=".github/screenshots/notes-list.png" width="280" alt="Notes list, each note synced from the server">
  &nbsp;&nbsp;&nbsp;
  <img src=".github/screenshots/new-note.png" width="280" alt="The new-note screen">
</p>

## Run it

```bash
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

## How it was built with TDD

TDD means building in tiny steps, each the same three-part cycle. The
git history makes every step visible:

- 🔴 **`test:`** write one small failing test for a behavior you don't
  have yet. Run it. It fails, because the code isn't there.
- 🟢 **`feat:`** write the least code that makes it pass.
- 🔵 **`refactor:`** clean up while the tests stay green.

Almost nothing is written unless a test asked for it. The theme (visual,
not unit-tested) and the infrastructure commits (scaffold, CI, docs,
tagged `(non-TDD)`) are the exceptions, so the test-first spine stays
clear.

Here is one full cycle, *"a sync must do nothing while offline"*:

🔴 the failing test:

```dart
test('syncPending does nothing while offline', () async {
  connectivity.isOnline = false;
  final repo = makeRepository();
  await repo.createNote('Buy milk');

  await repo.syncPending();

  expect(api.uploaded, isEmpty);
  expect((await onlyNote()).syncStatus, SyncStatus.pending);
});
```

🟢 the code that makes it pass:

```dart
Future<void> syncPending() async {
  if (!_connectivity.isOnline) return; // ← added
  ...
}
```

Each collaborator (the note API, connectivity) enters the codebase only
in the cycle whose test first needs it, so the design is pulled into
existence by the tests, not sketched up front.

📖 **[Read the full build log →](docs/build-log.md)**. It maps the
test-first build layer by layer, with the framework each layer introduced,
and is the clearest way to see *how* this was built.

## Testing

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

## More

- [docs/build-log.md](docs/build-log.md): the test-first build, layer by layer, and which framework each one introduced.
- [docs/BUILD_GUIDE.md](docs/BUILD_GUIDE.md): build this app from scratch, step by step.
- [docs/decisions.md](docs/decisions.md): what was deliberately *not* built, and why.
- [docs/quality-checklist.md](docs/quality-checklist.md): the elements of a high-quality Flutter app, and where this one stands.
