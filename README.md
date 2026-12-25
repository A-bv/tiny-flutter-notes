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

The app follows MVVM (Model, View, ViewModel), as the official Flutter architecture guide describes it. The code has six layers:

- **Entry** starts the app: the App.
- **Presentation** is what the user sees and taps: the Screens.
  - e.g. the list of notes, the new-note screen.
- **Logic** is the work behind a screen: its ViewModel. A ViewModel has no UI code, so tests run it directly.
  - e.g. the new-note screen has one, to save the note and report an error.
- **Data** decides where data goes: the Repository saves it on the device first, then syncs it with the server. The app has one so that it works with no network.
  - e.g. a note written with no network appears in the list at once.
- **Persistence** saves data on the device: the Local store.
- **Networking** talks to the server: the Service sends and fetches data, and the Connection monitor tells whether the device is online. The app has a Connection monitor so that the Repository knows when to sync. The Web API is the **Server**, outside the app.
  - e.g. with no server address, a fake Service keeps the notes in memory, so the app runs with no server.

In MVVM terms, a Screen is the View, and the Models are the plain data that the layers pass to each other.

- e.g. a note with its text and its sync status. It has three Models: a networking model as the Web API sends it, a domain model as the Screens show it, and a persistence model as the Local store saves it. The domain model is plain Dart, in `domain/`.

<p align="center">
  <a href="docs/architecture-dark.png">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="docs/architecture-dark.png">
      <img src="docs/architecture-light.png" width="100%" alt="Architecture diagram: when the app starts, the App starts the Screens and feeds the Connection monitor. Screens send actions to the ViewModel, which reads and saves through the Repository. The Repository reads and writes the Local store, checks the Connection monitor and syncs through the Service. The Service calls the Web API over HTTPS.">
    </picture>
  </a>
  <br>
  <sub>Full size: <a href="docs/architecture-light.png">light</a> · <a href="docs/architecture-dark.png">dark</a></sub>
</p>

<details>
<summary><b>Built with</b></summary>

| Role | Kind | Name |
| --- | --- | --- |
| App | `LIBRARY` | dependency injection library: [Riverpod](https://pub.dev/packages/flutter_riverpod), with [riverpod_annotation](https://pub.dev/packages/riverpod_annotation) |
| ViewModel | `LIBRARY` | state library: Riverpod too |
| Repository | `LIBRARY` | [uuid](https://pub.dev/packages/uuid), for a note's id |
| Local store | `LIBRARY` | database library: [Drift](https://pub.dev/packages/drift), with [drift_flutter](https://pub.dev/packages/drift_flutter) |
| Connection monitor | `LIBRARY` | connectivity library: [connectivity_plus](https://pub.dev/packages/connectivity_plus) |
| Service | `LIBRARY` | HTTP library: [dio](https://pub.dev/packages/dio) |
| Web API | `EXTERNAL` | a notes server of your own, given with `API_URL` |

</details>
<details>
<summary><b>Architecture alternatives</b></summary>

Why not another architecture:

- **Logic in widgets** keeps a screen's state inside the screen, with `setState`. Logic there cannot be tested without building the UI.
- **Server first** reads from the server and caches its answers. Here the Local store is the source of truth, so the app works with no network.
- **Clean Architecture** adds use-case layers between the ViewModels and the Repository. Here each action is one Repository call, so these layers would pass calls through.

</details>

### Workflow

1. **Launch.** The *App* connects the *Connection monitor* to the device's signal and opens the first *Screen*.
   - e.g. `main()` calls `feedConnectivity`.
2. **Next screen.** Tapping + on the list opens the new-note screen.
   - e.g. `Navigator.push`.
3. **Action.** When you tap Save, the screen asks its *ViewModel* to save the note.
   - e.g. `NoteCreateViewModel.save`.
4. **Saving.** The ViewModel asks the *Repository*, which saves the note in the *Local store* as pending. The screen closes and the list shows the note at once.
   - e.g. `NoteRepository.createNote`.
5. **Sync.** When the Connection monitor says the device is online, the Repository uploads the pending notes through the *Service* to the *Web API* and marks them synced.
   - e.g. `NoteRepository.syncPending`.

### Logic

- **Riverpod:** each ViewModel is a Riverpod notifier, and its screen rebuilds when its state changes.
- **Loading and errors:** a ViewModel's state is an `AsyncValue`, which is loading, an error or the data, so the screen shows each one.
  - e.g. the new-note screen shows a message when a save fails.
- **Dependency injection:** `data/providers.dart` creates the Repository, the Local store, the Service and the Connection monitor, so tests replace any of them with a fake.

### Data

- **Source of truth:** every note on screen comes from the Local store. The Repository saves the server's notes there first, so they reach the screen the same way.
- **Deletes:** a deleted note leaves the list at once and stays in the Local store, marked for deletion. The next sync removes it from the server, then from the device.
- **Pull:** each sync also saves the server's notes that the device has never seen.
- **Retry:** a note that stays pending is sent again at the next save or delete, when the device comes back online and at the next launch.
- **One sync at a time:** sync passes run one after another, so two syncs never upload the same note at the same time.
- **Sync errors:** a note the server refuses stays pending and does not block the others. The list watches the Repository's sync errors directly, with no ViewModel, and shows a banner.

### Persistence

- **Drift:** a typed SQLite database. A query can be watched as a stream, so the list refreshes when a note is saved, synced or deleted.

### Networking

- **Two Services:** an in-memory fake, the default, and a dio client share one interface, so the Repository works with either.
  - e.g. `NoteApi`. The dio client is chosen with `--dart-define=API_URL=...`.
- **Typed errors:** the dio client turns each failure into one error with a message for the user, so the banner shows it.
  - e.g. `ApiException`: no connection, a timeout, a refused request.
- **Timeouts:** a request with no answer ends with an error, so a sync does not hang.
  - e.g. 5 seconds to connect, 5 seconds for an answer.
- **Signal:** `connectivity_plus` reports the device's connection, and the App feeds it to the Connection monitor. The monitor is a plain switch, so tests flip it without a device.
- **Banner:** the list watches the Connection monitor directly, with no ViewModel, and shows a banner while the device is offline.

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
hand-written source** (generated `*.g.dart` excluded). The E2E runs on an
Android emulator in its own CI job.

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
