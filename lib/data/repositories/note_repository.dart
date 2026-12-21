import 'dart:async';

import 'package:field_notes/data/services/connectivity_service.dart';
import 'package:field_notes/data/services/database_service.dart';
import 'package:field_notes/data/services/note_api.dart';
import 'package:field_notes/domain/models/note.dart';
import 'package:uuid/uuid.dart';

/// The single source of truth for notes and the offline-first brain of
/// the app.
///
/// The UI only ever watches [watchNotes]; the local database is the
/// source of truth. Writes save locally first, then sync when the
/// device is online.
class NoteRepository {
  /// Creates the repository over the on-device [database], [api], and
  /// [connectivity] signal.
  NoteRepository({
    required DatabaseService database,
    required NoteApi api,
    required ConnectivityService connectivity,
  }) : _db = database,
       _api = api,
       _connectivity = connectivity {
    _connectivitySub = _connectivity.onStatusChange.listen((online) {
      if (online) unawaited(syncPending());
    });
    // Sync at startup too: this restores notes after a reinstall without
    // waiting for a user action.
    if (_connectivity.isOnline) unawaited(syncPending());
  }

  final DatabaseService _db;
  final NoteApi _api;
  final ConnectivityService _connectivity;
  final Uuid _uuid = const Uuid();

  StreamSubscription<bool>? _connectivitySub;
  Future<void> _syncQueue = Future<void>.value();
  final StreamController<String?> _syncErrors =
      StreamController<String?>.broadcast();

  /// Emits an error message when a sync pass fails, or `null` when one
  /// succeeds. The list screen turns this into a banner.
  Stream<String?> get syncErrors => _syncErrors.stream;

  /// Streams all notes, newest first, mapped from database rows to the
  /// shared domain [Note]. The UI subscribes to this and nothing else.
  Stream<List<Note>> watchNotes() {
    return _db.watchNotes().map(
      (rows) => rows
          .where((row) => row.syncStatus != SyncStatus.pendingDeletion.name)
          .map(_toDomain)
          .toList(),
    );
  }

  /// Creates a note from [text] and stores it locally as `pending`, so the
  /// list updates instantly, then kicks off a background sync when online.
  /// The upload never blocks the save.
  Future<void> createNote(String text) async {
    final body = text.trim();
    if (body.isEmpty) {
      throw ArgumentError.value(text, 'text', 'A note cannot be empty');
    }
    final note = Note(
      // A UUID, not a timestamp: two notes created in the same
      // microsecond would otherwise share an id and overwrite each other.
      id: _uuid.v4(),
      text: body,
      createdAt: DateTime.now(),
      syncStatus: SyncStatus.pending,
    );
    await _db.upsert(_toCompanion(note));
    // Fire-and-forget: the save is done once the note is on the device;
    // the upload happens in the background so the UI never waits on it.
    if (_connectivity.isOnline) unawaited(syncPending());
  }

  /// Deletes the note with [note]'s id.
  ///
  /// Serialized behind the sync queue so it can never interleave with an
  /// in-flight upload of the same note — by the time it runs, the stored
  /// status tells the truth, not the possibly-stale UI snapshot. A note
  /// the server already has is tombstoned for the sync worker to remove;
  /// one the server never saw is dropped from the device outright.
  Future<void> deleteNote(Note note) {
    final work = _syncQueue.then((_) => _deleteOnce(note.id));
    _syncQueue = work.then((_) {}, onError: (Object _) {});
    return work;
  }

  Future<void> _deleteOnce(String id) async {
    final row = await _db.findById(id);
    if (row == null) return;
    final status =
        SyncStatus.values.asNameMap()[row.syncStatus] ?? SyncStatus.pending;
    if (status == SyncStatus.synced) {
      // The server has it: keep the row as a tombstone for the sync worker
      // and hide it from the list right away.
      await _db.upsert(
        _toCompanion(
          _toDomain(row).copyWith(syncStatus: SyncStatus.pendingDeletion),
        ),
      );
      if (_connectivity.isOnline) unawaited(syncPending());
    } else if (status == SyncStatus.pending) {
      // Serialized after any running sync, so a still-`pending` row was
      // never uploaded — drop it locally with no server call.
      await _db.deleteById(id);
    }
    // pendingDeletion: already a tombstone, nothing to do.
  }

  /// Runs one full sync pass: uploads pending notes, flushes tombstoned
  /// deletions, then pulls unknown server notes. Does nothing while
  /// offline.
  ///
  /// Passes are serialized: a call made while one is running queues a
  /// fresh pass behind it, so nothing runs twice at once and no trigger
  /// is lost when connectivity flaps.
  Future<void> syncPending() {
    final pass = _syncQueue.then((_) => _syncOnce());
    _syncQueue = pass.then((_) {}, onError: (Object _) {});
    return pass;
  }

  Future<void> _syncOnce() async {
    if (!_connectivity.isOnline) return;
    try {
      final toUpload = await _db.pendingNotes(SyncStatus.pending.name);
      for (final row in toUpload) {
        final note = _toDomain(row);
        await _api.upload(note);
        await _db.upsert(
          _toCompanion(note.copyWith(syncStatus: SyncStatus.synced)),
        );
      }
      final toDelete = await _db.pendingNotes(SyncStatus.pendingDeletion.name);
      for (final row in toDelete) {
        await _api.delete(row.id);
        await _db.deleteById(row.id);
      }
      // Pull: adopt server notes this device has never seen. Additive on
      // purpose — at last-write-wins scope, deletions made elsewhere do
      // not propagate here (that needs server-side tombstones).
      final known = (await _db.allNotes()).map((row) => row.id).toSet();
      for (final note in await _api.fetchAll()) {
        if (!known.contains(note.id)) {
          await _db.upsert(_toCompanion(note));
        }
      }
      _report(null);
    } on ApiException catch (error) {
      _report(error.message);
    } on Object catch (error) {
      // Anything unexpected (a database fault, a bug) surfaces on the
      // banner rather than becoming an uncaught async error — these run
      // fire-and-forget, so there is no caller to catch them.
      _report('Sync failed: $error');
    }
  }

  void _report(String? message) {
    if (!_syncErrors.isClosed) _syncErrors.add(message);
  }

  /// Cancels the connectivity subscription and closes the error stream.
  /// Called when the owning provider is disposed.
  void dispose() {
    unawaited(_connectivitySub?.cancel());
    unawaited(_syncErrors.close());
  }

  Note _toDomain(LocalNote row) {
    return Note(
      id: row.id,
      text: row.body,
      createdAt: row.createdAt,
      syncStatus:
          SyncStatus.values.asNameMap()[row.syncStatus] ?? SyncStatus.pending,
    );
  }

  LocalNotesCompanion _toCompanion(Note note) {
    return LocalNotesCompanion.insert(
      id: note.id,
      body: note.text,
      createdAt: note.createdAt,
      syncStatus: note.syncStatus.name,
    );
  }
}
