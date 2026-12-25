# Field Notes

**A notes app that saves each note on your device first and syncs it to a server in the background, so it keeps working with no connection.**

<p align="center">
  <a href="https://github.com/A-bv/tiny-flutter-notes/actions/workflows/ci.yaml"><img src="https://github.com/A-bv/tiny-flutter-notes/actions/workflows/ci.yaml/badge.svg" alt="CI"></a>
  <img src="https://img.shields.io/badge/Flutter-3.44-02569B?logo=flutter&logoColor=white" alt="Flutter 3.44">
  <img src="https://img.shields.io/badge/platform-iOS%20%7C%20Android-8A8A8A" alt="Platform iOS | Android">
  <img src="https://img.shields.io/badge/coverage-%E2%89%A585%25-2ea043" alt="Coverage at least 85 percent">
  <a href="https://pub.dev/packages/very_good_analysis"><img src="https://img.shields.io/badge/style-very__good__analysis-B22C89" alt="style: very good analysis"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-informational" alt="License: MIT"></a>
</p>

Field Notes is a Flutter app kept deliberately tiny, so the whole codebase
is readable in one sitting, and built test-first.

![Field Notes](.github/field-notes-og.png)

<p align="center">
  <img src=".github/screenshots/notes-list.png" width="280" alt="Notes list, each note synced from the server">
  &nbsp;&nbsp;&nbsp;
  <img src=".github/screenshots/new-note.png" width="280" alt="The new-note screen">
</p>

## Features

- **Local first.** A note is saved on the device the moment you write it,
  and the list reads straight from there.
- **Background sync.** Notes written offline upload once the device is back
  online, and a deleted note disappears at once and is removed from the
  server later.
- **Connection-aware.** One banner shows when the device is offline, another
  when a sync fails.
- **Light and dark themes**, following the system setting.
- **Accessible.** Labels and live regions so a screen reader announces the
  banners.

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

Out of the box it runs against an in-memory fake server, so it needs no
setup. The generated files (`*.g.dart`) are committed; regenerate them only
after changing a model, a provider, or the database:

```bash
dart run build_runner build --delete-conflicting-outputs
```

Point it at your own server with a build-time setting:

```bash
flutter run --dart-define=API_URL=https://your-server
```

Your server needs three routes; see the [server contract](docs/server-contract.md).

To build the app from scratch, step by step, follow the
[build guide](docs/BUILD_GUIDE.md).

## Tests

- **Unit:** the domain, the database, the repository, the serializer, and
  the view models, against a real in-memory database.
- **Widget:** each screen state, delete, the banners, and the live regions a
  screen reader announces.
- **Golden:** a note row in each sync state.
- **End-to-end:** writing a note and seeing it in the list, through the
  running app.

Run the first three with `flutter test`; run the end-to-end on a device or
emulator with `flutter test integration_test`. CI runs them, gates coverage
at 85% on hand-written code, and runs the end-to-end on an Android emulator
in its own job.

Most of the app was written test-first, in small red, green, refactor steps
you can follow in the git history; a few later changes, such as wiring the
real connectivity, came with their feature instead. See the
[build log](docs/build-log.md) for the step-by-step story and the
[quality checklist](docs/quality-checklist.md) for how it measures up.

## Author

Built and maintained by [A-bv](https://github.com/A-bv) · [LinkedIn](https://www.linkedin.com/in/bba4).

## License

MIT. See [LICENSE](LICENSE).
