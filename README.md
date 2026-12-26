# Field Notes

**Write notes with no connection: each one is saved on your device first, then synced to a server in the background.**

[![CI](https://github.com/A-bv/tiny-flutter-notes/actions/workflows/ci.yaml/badge.svg)](https://github.com/A-bv/tiny-flutter-notes/actions/workflows/ci.yaml)
![Flutter 3.44](https://img.shields.io/badge/Flutter-3.44-02569B?logo=flutter&logoColor=white)
![iOS | Android](https://img.shields.io/badge/platform-iOS%20%7C%20Android-8A8A8A)
![Coverage at least 85%](https://img.shields.io/badge/coverage-%E2%89%A585%25-2ea043)
[![style: very good analysis](https://img.shields.io/badge/style-very__good__analysis-B22C89)](https://pub.dev/packages/very_good_analysis)
[![License: MIT](https://img.shields.io/badge/License-MIT-lightgrey)](LICENSE)

Field Notes is a Flutter app kept deliberately tiny, so the whole codebase is readable in one sitting.

![Field Notes](.github/field-notes-og.png)

<p align="center">
  <img src=".github/screenshots/notes-list.png" width="280" alt="Notes list, each note synced from the server">
  &nbsp;&nbsp;&nbsp;
  <img src=".github/screenshots/new-note.png" width="280" alt="The new-note screen">
</p>

## Features

- **Background sync:** notes written offline upload once the device is back online. A deleted note disappears at once and is removed from the server later.
- **Connection-aware:** one banner shows when the device is offline, another when a sync fails.
- **Light and dark themes:** they follow the system setting.

## Architecture

The app follows MVVM (Model, View, ViewModel) with a Repository, as the official [Flutter architecture guide](https://docs.flutter.dev/app-architecture/guide) describes it:

- **Model:** the data.
- **View:** UI elements that show the data and send the user's actions to their ViewModel.
- **ViewModel:** gets the data, holds the screen's state and handles the logic behind its UI elements.
  - e.g. `NotesListViewModel` holds the list's notes and deletes the one the user removes.
- **Repository:** gets and saves the data for the ViewModels, and decides where: on the device, on a server or both.

On the diagram, the Screens are the Views.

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

- **Views without ViewModels** keep a screen's state and logic inside the screen, with `setState`. Here a save can fail and the list can be loading or in error, so this logic sits in ViewModels, which tests run with no UI.
- **Server first** reads from the server and caches its answers. Here the Local store is the source of truth, so the app works with no network.
- **Clean Architecture** adds extra layers between the ViewModels and the Repository. Here each action is one Repository call, so these layers would have no work to do.

</details>

### Workflow

- **Save:** the screen asks its ViewModel, which asks the Repository to save the note in the Local store as pending.
  - e.g. `NoteRepository.createNote`.
- **Sync:** when the Connection monitor says the device is online, the Repository sends the pending notes to the Web API through the Service and marks them synced.
  - e.g. `NoteRepository.syncPending`.

### Presentation

- **Navigation:** `Navigator` opens the new-note screen from the list, and closes it when the note is saved.
- **Banners:** the list watches the Connection monitor and the Repository's sync errors directly, with no ViewModel.

### Logic

- **Riverpod:** each ViewModel is a Riverpod notifier, and its screen rebuilds when its state changes.
- **States:** a ViewModel's state is an `AsyncValue`, which is loading, an error or the data, and its screen reacts to each one.
  - e.g. the new-note screen shows a message when a save fails.
- **Dependency injection:** Riverpod providers create the Repository, the Local store, the Service and the Connection monitor, so a fake can replace each one.
  - e.g. `data/providers.dart`.

### Networking

- **Two Services:** an in-memory fake and a dio client share one interface, so the Repository works with either.
  - e.g. `NoteApi`, with `FakeNoteApi` and `HttpNoteApi`.
- **Errors:** the dio client turns each failure into one type of error, with a message for the user, which the sync banner shows.
  - e.g. `ApiException`: no connection, a timeout, a refused request.
- **Timeout:** a stalled request ends with an error, so a sync does not hang.
  - e.g. 5 seconds to connect, 5 seconds for an answer.
- **Connection monitor:** it holds whether the device is online, and the App feeds it what the device reports.
  - e.g. `feedConnectivity`, called in `main()`.

### Persistence

- **Drift:** a typed SQLite database. The Repository watches a query, so the list refreshes when a note is saved, synced or deleted.

### Data

- **Models:** a note has three: a networking model as the Web API sends it, a domain model as the Screens show it, and a persistence model as the Local store saves it.
  - e.g. `NoteDto`, `Note` and `LocalNote`.
- **Deletes:** a deleted note stays in the Local store, marked for deletion, until a sync has removed it from the server.
- **Pull:** each sync also saves the server's notes that the device has never seen.
- **Retry:** a note that stays pending is sent again at the next save, delete, reconnection or launch.
- **One sync at a time:** sync passes run one after another, so two syncs never upload the same note at the same time.
- **Sync errors:** a note the server refuses stays pending and does not block the others.

## Build & run

Requires Flutter 3.44 or later.

```bash
git clone https://github.com/A-bv/tiny-flutter-notes
cd tiny-flutter-notes
flutter pub get
flutter run
```

It runs against an in-memory fake server, so it needs no setup. The generated files (`*.g.dart`) are committed. Regenerate them only after changing a model, a provider or the database:

```bash
dart run build_runner build --delete-conflicting-outputs
```

To use your own server, which needs the three routes of the [server contract](docs/server-contract.md):

```bash
flutter run --dart-define=API_URL=https://your-server
```

To build the app from scratch, step by step, follow the [build guide](docs/BUILD_GUIDE.md).

## Tests

- **Unit tests:** the domain, the database, the repository, the serializer and the view models, against a real in-memory database.
- **Widget tests:** each screen state, delete, the banners, and what a screen reader announces.
- **Golden tests:** a note row in each sync state, compared with a recorded picture.
- **End-to-end test:** writing a note and seeing it in the list, through the running app.
- **CI:** it runs all of them, the last one on an Android emulator, and fails when less than 85% of the hand-written code is covered.
- **Run:** `flutter test` for the first three, and `flutter test integration_test` on a device or emulator for the last one.

Most of the app was written test-first, in small steps you can follow in the git history and the [build log](docs/build-log.md). The [quality checklist](docs/quality-checklist.md) shows how it measures up.

## Accessibility

**Grade: 1/3.** Some checks done, no full WCAG 2.1 AA review.

- **Works:** a screen reader announces the banners, and the icon buttons have spoken names.
- **To fix:** the app stays in portrait.
- **Not checked:** contrast, large text, keyboard use and Reduce Motion.

## Author

Built and maintained by [A-bv](https://github.com/A-bv) · [LinkedIn](https://www.linkedin.com/in/bba4).

## License

MIT. See [LICENSE](LICENSE).
