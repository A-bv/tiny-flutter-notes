import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import 'package:field_notes/data/repositories/note_repository.dart';
import 'package:field_notes/data/services/connectivity_service.dart';
import 'package:field_notes/data/services/database_service.dart';
import 'package:field_notes/data/services/fake_note_api.dart';
import 'package:field_notes/data/services/http_note_api.dart';
import 'package:field_notes/data/services/note_api.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'providers.g.dart';

/// This file is the app's dependency-injection graph, the Flutter
/// equivalent of an iOS DI container. Each provider builds one object and
/// declares what it depends on. Tests swap any node with `overrides:` to
/// inject fakes or failures.

/// Provides the on-device database and closes it on shutdown.
@Riverpod(keepAlive: true)
DatabaseService databaseService(Ref ref) {
  final database = DatabaseService();
  ref.onDispose(database.close);
  return database;
}

/// Base URL of a real notes server, injected at build time:
/// `flutter run --dart-define=API_URL=https://your-server`. Empty (the
/// default) keeps the in-memory fake, so the app runs anywhere with zero
/// setup.
const String _apiUrl = String.fromEnvironment('API_URL');

/// Provides the notes API. Nothing above this provider knows which
/// implementation it got — that is the point of the [NoteApi] seam.
@Riverpod(keepAlive: true)
NoteApi noteApi(Ref ref) {
  if (_apiUrl.isNotEmpty) {
    final dio = Dio(
      BaseOptions(
        // The analyzer const-folds the dart-define to its '' default and
        // flags this as redundant; at runtime it is the real URL.
        // ignore: avoid_redundant_argument_values
        baseUrl: _apiUrl,
        connectTimeout: const Duration(seconds: 5),
        receiveTimeout: const Duration(seconds: 5),
      ),
    );
    ref.onDispose(dio.close);
    return HttpNoteApi(dio);
  }
  return FakeNoteApi();
}

/// Provides the connectivity signal and disposes it on shutdown.
///
/// The service stays a plain toggle so tests can drive it with no platform
/// channel. The running app connects it to the real device signal by calling
/// [feedConnectivity] once from main(); see there.
@Riverpod(keepAlive: true)
ConnectivityService connectivityService(Ref ref) {
  final service = ConnectivityService();
  ref.onDispose(service.dispose);
  return service;
}

/// Connects a [ConnectivityService] to the real device signal from
/// connectivity_plus: it seeds the service with the current state, then
/// keeps it in step with every later change, which is what lets the
/// repository retry pending uploads on reconnect. Called once from main()
/// and awaited, so the first frame already has the real state and an app
/// launched offline shows the offline banner at once; tests skip it and
/// flip the service themselves. Best-effort, so where the platform channel
/// is unavailable the service keeps its default.
Future<StreamSubscription<List<ConnectivityResult>>> feedConnectivity(
  ConnectivityService service,
) async {
  bool isOnline(List<ConnectivityResult> results) =>
      results.any((result) => result != ConnectivityResult.none);

  final connectivity = Connectivity();
  try {
    service.isOnline = isOnline(await connectivity.checkConnectivity());
  } on Object catch (_) {
    // Best-effort: keep the optimistic default when the first check fails.
  }
  return connectivity.onConnectivityChanged.listen(
    (results) => service.isOnline = isOnline(results),
    onError: (Object _) {},
  );
}

/// Provides the repository, wiring the three services together.
@Riverpod(keepAlive: true)
NoteRepository noteRepository(Ref ref) {
  final repository = NoteRepository(
    database: ref.watch(databaseServiceProvider),
    api: ref.watch(noteApiProvider),
    connectivity: ref.watch(connectivityServiceProvider),
  );
  ref.onDispose(repository.dispose);
  return repository;
}

/// Streams connectivity changes, starting with the current value, so the
/// list screen can show an offline banner.
@riverpod
Stream<bool> connectivityStatus(Ref ref) async* {
  final service = ref.watch(connectivityServiceProvider);
  yield service.isOnline;
  yield* service.onStatusChange;
}

/// Streams the latest background-sync error (null when the last sync was
/// fine), so the list screen can warn the user.
@riverpod
Stream<String?> syncError(Ref ref) {
  return ref.watch(noteRepositoryProvider).syncErrors;
}
