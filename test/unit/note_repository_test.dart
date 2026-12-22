import 'dart:async';

import 'package:field_notes/data/repositories/note_repository.dart';
import 'package:field_notes/data/services/connectivity_service.dart';
import 'package:field_notes/data/services/database_service.dart';
import 'package:field_notes/data/services/fake_note_api.dart';
import 'package:field_notes/data/services/note_api.dart';
import 'package:field_notes/domain/models/note.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late DatabaseService db;
  late FakeNoteApi api;
  late ConnectivityService connectivity;

  setUp(() {
    db = DatabaseService.memory();
    api = FakeNoteApi();
    connectivity = ConnectivityService();
  });
  tearDown(() async {
    connectivity.dispose();
    await db.close();
  });

  NoteRepository makeRepository() {
    final repo = NoteRepository(
      database: db,
      api: api,
      connectivity: connectivity,
    );
    addTearDown(repo.dispose);
    return repo;
  }

  Future<Note> onlyNote() async => (await db.watchNotes().first)
      .map(
        (r) => Note(
          id: r.id,
          text: r.body,
          createdAt: r.createdAt,
          syncStatus: SyncStatus.values.asNameMap()[r.syncStatus]!,
        ),
      )
      .single;

  test('createNote saves a note locally as pending', () async {
    final repo = makeRepository();

    await repo.createNote('Buy milk');

    final notes = await repo.watchNotes().first;
    expect(notes, hasLength(1));
    expect(notes.single.text, 'Buy milk');
    expect(notes.single.syncStatus, SyncStatus.pending);
  });

  test('createNote rejects blank text and stores nothing', () async {
    final repo = makeRepository();

    await expectLater(() => repo.createNote('   '), throwsArgumentError);
    expect(await repo.watchNotes().first, isEmpty);
  });

  test('syncPending uploads pending notes and marks them synced', () async {
    // Start offline so createNote does not auto-trigger a sync; this
    // keeps the test focused on syncPending as a unit.
    connectivity.isOnline = false;
    final repo = makeRepository();
    await repo.createNote('Buy milk');

    connectivity.isOnline = true;
    await repo.syncPending();

    expect(api.uploaded.single.text, 'Buy milk');
    expect((await onlyNote()).syncStatus, SyncStatus.synced);
  });

  test('syncPending does nothing while offline', () async {
    connectivity.isOnline = false;
    final repo = makeRepository();
    await repo.createNote('Buy milk');

    await repo.syncPending();

    expect(api.uploaded, isEmpty);
    expect((await onlyNote()).syncStatus, SyncStatus.pending);
  });

  test('createNote triggers an upload when online', () async {
    final repo = makeRepository();

    await repo.createNote('Buy milk');
    await pumpEventQueue();

    expect(api.uploaded.single.text, 'Buy milk');
  });

  test('deleteNote hides a note offline with no server call', () async {
    connectivity.isOnline = false;
    final repo = makeRepository();
    await repo.createNote('Buy milk');
    final note = (await repo.watchNotes().first).single;

    await repo.deleteNote(note);

    expect(await repo.watchNotes().first, isEmpty);
    expect(api.deleted, isEmpty); // offline: the sync worker hasn't run
  });

  test('deleteNote tombstones a synced note and hides it', () async {
    final repo = makeRepository();
    await repo.createNote('Buy milk');
    await pumpEventQueue(); // uploads, so the note becomes synced
    final synced = (await repo.watchNotes().first).single;
    expect(synced.syncStatus, SyncStatus.synced);

    connectivity.isOnline = false; // observe the tombstone before it flushes
    await repo.deleteNote(synced);

    expect(await repo.watchNotes().first, isEmpty);
    expect(await db.pendingNotes('pendingDeletion'), hasLength(1));
  });

  test('syncPending flushes tombstones to the server and locally', () async {
    final repo = makeRepository();
    await repo.createNote('Buy milk');
    await pumpEventQueue(); // synced and on the server
    final synced = (await repo.watchNotes().first).single;

    connectivity.isOnline = false;
    await repo.deleteNote(synced); // tombstoned
    connectivity.isOnline = true;
    await repo.syncPending();

    expect(api.deleted, [synced.id]);
    expect(await db.allNotes(), isEmpty);
  });

  test('syncPending adopts server notes the device does not have', () async {
    api.remote.add(
      Note(
        id: 'srv',
        text: 'From another device',
        createdAt: DateTime(2026),
        syncStatus: SyncStatus.synced,
      ),
    );
    final repo = makeRepository();

    await repo.syncPending();

    final texts = (await repo.watchNotes().first).map((n) => n.text);
    expect(texts, contains('From another device'));
  });

  test('a new repository pulls server notes at startup', () async {
    api.remote.add(
      Note(
        id: 'srv',
        text: 'from the server',
        createdAt: DateTime(2026),
        syncStatus: SyncStatus.synced,
      ),
    );

    final repo = makeRepository(); // online, so it syncs at construction
    await pumpEventQueue();

    final texts = (await repo.watchNotes().first).map((n) => n.text);
    expect(texts, contains('from the server'));
  });

  test('after dispose, a connectivity change triggers no sync', () async {
    connectivity.isOnline = false;
    final repo = NoteRepository(
      database: db,
      api: api,
      connectivity: connectivity,
    );
    await repo.createNote('Buy milk'); // pending while offline

    repo.dispose();
    connectivity.isOnline = true; // a live repo would flush here
    await pumpEventQueue();

    expect(api.uploaded, isEmpty); // the connectivity subscription is gone
  });

  test('overlapping sync passes upload a note only once', () async {
    connectivity.isOnline = false;
    final repo = makeRepository();
    await repo.createNote('Buy milk');
    connectivity.isOnline = true;

    await Future.wait([repo.syncPending(), repo.syncPending()]);

    expect(api.uploaded, hasLength(1));
  });

  test('a failed sync is reported on syncErrors', () async {
    connectivity.isOnline = false;
    final repo = makeRepository();
    await repo.createNote('Buy milk');
    api.failure = const ApiException('Server unavailable');
    connectivity.isOnline = true;

    final errors = <String?>[];
    final sub = repo.syncErrors.listen(errors.add);
    await repo.syncPending();
    await pumpEventQueue();
    await sub.cancel();

    expect(errors, contains('Server unavailable'));
  });

  test('reconnecting flushes queued notes', () async {
    connectivity.isOnline = false;
    final repo = makeRepository();
    await repo.createNote('Buy milk'); // pending while offline

    connectivity.isOnline = true; // the repository should notice
    await pumpEventQueue();

    expect(api.uploaded.single.text, 'Buy milk');
  });

  test('deleting a note while its upload is in flight does not bring it '
      'back', () async {
    final uploadGate = Completer<void>();
    final gatedApi = _GatedNoteApi(uploadGate.future);
    final repo = NoteRepository(
      database: db,
      api: gatedApi,
      connectivity: connectivity,
    );
    addTearDown(repo.dispose);

    await repo.createNote('Buy milk'); // triggers a sync that parks in upload
    await pumpEventQueue(); // let the sync reach the gated upload
    final note = (await repo.watchNotes().first).single;

    final deletion = repo.deleteNote(note); // delete mid-upload
    uploadGate.complete(); // release the upload
    await deletion;
    await repo.syncPending(); // a further pass that could re-pull it
    await pumpEventQueue();

    expect(await repo.watchNotes().first, isEmpty);
    expect(await db.allNotes(), isEmpty);
  });

  test('deleteNote hides the note at once, even while an upload is in '
      'flight', () async {
    final uploadGate = Completer<void>();
    final gatedApi = _GatedNoteApi(uploadGate.future);
    final repo = NoteRepository(
      database: db,
      api: gatedApi,
      connectivity: connectivity,
    );
    addTearDown(repo.dispose);

    await repo.createNote('Buy milk');
    await pumpEventQueue(); // the sync is now parked in the gated upload
    final note = (await repo.watchNotes().first).single;

    await repo.deleteNote(note);
    // Gone from the list before the upload is even released.
    expect(await repo.watchNotes().first, isEmpty);

    uploadGate.complete();
    await repo.syncPending();
    await pumpEventQueue();
    expect(await repo.watchNotes().first, isEmpty);
  });

  test('a delete after a lost upload response still removes the server '
      'copy', () async {
    final api = _StoreThenFailApi();
    final repo = NoteRepository(
      database: db,
      api: api,
      connectivity: connectivity,
    );
    addTearDown(repo.dispose);

    await repo.createNote('Buy milk'); // upload stores it, then loses the reply
    await pumpEventQueue();
    final note = (await repo.watchNotes().first).single;
    expect(note.syncStatus, SyncStatus.pending); // still pending locally
    expect(api.remote, hasLength(1)); // but the server kept it

    await repo.deleteNote(note);
    await repo.syncPending();
    await pumpEventQueue();

    expect(await repo.watchNotes().first, isEmpty);
    expect(api.remote, isEmpty); // the server copy is gone, not left to re-pull
  });

  test('a note the server keeps rejecting does not block the others', () async {
    connectivity.isOnline = false;
    final api = _RejectOneApi(rejectText: 'poison');
    final repo = NoteRepository(
      database: db,
      api: api,
      connectivity: connectivity,
    );
    addTearDown(repo.dispose);

    await repo.createNote('poison'); // the server will always reject this one
    await repo.createNote('good'); // this one must still get through
    connectivity.isOnline = true;
    await repo.syncPending();
    await pumpEventQueue();

    expect(api.uploaded.map((n) => n.text), contains('good'));
  });
}

/// A [NoteApi] whose [upload] blocks on a gate, so a test can hold a note
/// "in flight" and delete it while the upload is still running.
class _GatedNoteApi implements NoteApi {
  _GatedNoteApi(this._uploadGate);

  final Future<void> _uploadGate;
  final List<Note> remote = <Note>[];

  @override
  Future<void> upload(Note note) async {
    await _uploadGate;
    remote
      ..removeWhere((n) => n.id == note.id)
      ..add(note);
  }

  @override
  Future<void> delete(String id) async => remote.removeWhere((n) => n.id == id);

  @override
  Future<List<Note>> fetchAll() async => List<Note>.of(remote);
}

/// A [NoteApi] that rejects the upload of one note (by text) every time and
/// accepts the rest, to prove one bad record does not block a whole pass.
class _RejectOneApi implements NoteApi {
  _RejectOneApi({required this.rejectText});

  final String rejectText;
  final List<Note> uploaded = <Note>[];
  final List<Note> remote = <Note>[];

  @override
  Future<void> upload(Note note) async {
    if (note.text == rejectText) throw const ApiException('rejected');
    uploaded.add(note);
    remote
      ..removeWhere((n) => n.id == note.id)
      ..add(note);
  }

  @override
  Future<void> delete(String id) async => remote.removeWhere((n) => n.id == id);

  @override
  Future<List<Note>> fetchAll() async => List<Note>.of(remote);
}

/// A [NoteApi] whose [upload] stores the note but always throws, as if the
/// server kept every note and only the response was ever lost (a timeout).
/// So a note stays `pending` locally while the server really has it.
class _StoreThenFailApi implements NoteApi {
  final List<Note> remote = <Note>[];

  @override
  Future<void> upload(Note note) async {
    remote
      ..removeWhere((n) => n.id == note.id)
      ..add(note);
    throw const ApiException('response lost');
  }

  @override
  Future<void> delete(String id) async => remote.removeWhere((n) => n.id == id);

  @override
  Future<List<Note>> fetchAll() async => List<Note>.of(remote);
}
