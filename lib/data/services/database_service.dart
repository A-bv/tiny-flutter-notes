import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'database_service.g.dart';

/// One row per note as stored on the device.
///
/// The stored shape is deliberately flat and string-typed for the sync
/// status so the schema never has to migrate when a new status is
/// added — the mapping to the domain enum lives in the repository.
class LocalNotes extends Table {
  /// The note's stable id (a UUID), also the primary key.
  TextColumn get id => text()();

  /// The note body.
  TextColumn get body => text()();

  /// Creation time, used to sort newest first.
  DateTimeColumn get createdAt => dateTime()();

  /// The sync status name (`pending`, `synced`, `pendingDeletion`).
  TextColumn get syncStatus => text()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// The on-device database and the app's source of truth for notes.
///
/// Exposes hand-written query methods rather than generated DAOs so the
/// repository reads like plain Dart. Tests use [DatabaseService.memory]
/// for a fast, isolated database with nothing on disk.
@DriftDatabase(tables: [LocalNotes])
class DatabaseService extends _$DatabaseService {
  /// Opens the real on-device database.
  DatabaseService() : super(_open());

  /// Opens a throwaway in-memory database for tests.
  DatabaseService.memory() : super(NativeDatabase.memory());

  @override
  int get schemaVersion => 1;

  /// Streams every stored note as raw rows, newest first; the
  /// repository maps them to the shared domain `Note`.
  ///
  /// The row id breaks createdAt ties, so notes written in the same second
  /// keep a stable order instead of shuffling between reads.
  Stream<List<LocalNote>> watchNotes() {
    return (select(localNotes)..orderBy([
          (n) => OrderingTerm.desc(n.createdAt),
          (n) => OrderingTerm.desc(n.id),
        ]))
        .watch();
  }

  /// Inserts [note], or replaces the existing row with the same id.
  ///
  /// One method for both create and update keeps the repository simple:
  /// it never has to ask whether a note already exists.
  Future<void> upsert(LocalNotesCompanion note) =>
      into(localNotes).insertOnConflictUpdate(note);

  /// Deletes the note with the given [id], if any.
  Future<void> deleteById(String id) =>
      (delete(localNotes)..where((n) => n.id.equals(id))).go();

  /// Returns every row whose sync status equals [status] — the sync
  /// worker's queue of notes to upload or deletions to flush.
  Future<List<LocalNote>> pendingNotes(String status) =>
      (select(localNotes)..where((n) => n.syncStatus.equals(status))).get();

  /// Returns every stored row regardless of status, so a pull can tell
  /// which server notes this device already has.
  Future<List<LocalNote>> allNotes() => select(localNotes).get();

  /// Moves the note [id] from the [from] status to [to], but only while it
  /// is still in [from]. One atomic statement, so a concurrent tombstone
  /// cannot slip between a read and a write: the sync worker marks a note
  /// synced with it only while a delete has not tombstoned it mid-upload.
  Future<void> markStatus(
    String id, {
    required String from,
    required String to,
  }) =>
      (update(localNotes)
            ..where((n) => n.id.equals(id) & n.syncStatus.equals(from)))
          .write(LocalNotesCompanion(syncStatus: Value(to)));
}

QueryExecutor _open() => driftDatabase(name: 'field_notes');
