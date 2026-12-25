import 'dart:async';

import 'package:field_notes/data/providers.dart';
import 'package:field_notes/domain/models/note.dart';
import 'package:field_notes/ui/note_create/note_create_view.dart';
import 'package:field_notes/ui/notes_list/note_list_item.dart';
import 'package:field_notes/ui/notes_list/notes_list_viewmodel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The notes list screen: the app's home.
///
/// It watches the list view model and renders one state at a time —
/// loading, data (the list or an empty message), and error.
class NotesListView extends ConsumerWidget {
  /// Creates the list screen.
  const NotesListView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notes = ref.watch(notesListViewModelProvider);
    final online = ref.watch(connectivityStatusProvider).value ?? true;
    final syncError = ref.watch(syncErrorProvider).value;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Field Notes'),
        actions: [
          IconButton(
            icon: const Icon(Icons.add),
            tooltip: 'New note',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const NoteCreateView()),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          if (!online) const _OfflineBanner(),
          if (syncError != null) _SyncErrorBanner(message: syncError),
          Expanded(
            child: switch (notes) {
              AsyncData(:final value) => _NotesBody(
                notes: value,
                onDelete: (note) =>
                    unawaited(_confirmDelete(context, ref, note)),
              ),
              AsyncError() => const _ErrorState(),
              _ => const Center(child: CircularProgressIndicator()),
            },
          ),
        ],
      ),
    );
  }

  /// Confirms before deleting: a delete is irreversible here, so the note
  /// goes only if the user accepts. Cancelling leaves it untouched.
  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    Note note,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete this note?'),
        content: const Text('This cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed ?? false) {
      await ref.read(notesListViewModelProvider.notifier).delete(note);
    }
  }
}

class _OfflineBanner extends StatelessWidget {
  const _OfflineBanner();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // A live region so screen readers announce the status change at once.
    return Semantics(
      liveRegion: true,
      child: Container(
        width: double.infinity,
        color: scheme.secondaryContainer,
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
        child: Text(
          'Offline — changes will sync when reconnected',
          textAlign: TextAlign.center,
          style: TextStyle(color: scheme.onSecondaryContainer),
        ),
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Text(
          "Something went wrong loading your notes. They're safe on this "
          'device — reopen the app to try again.',
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}

class _SyncErrorBanner extends StatelessWidget {
  const _SyncErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // A live region so a screen reader announces the failure at once.
    return Semantics(
      liveRegion: true,
      child: Container(
        width: double.infinity,
        color: scheme.errorContainer,
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
        child: Text(
          message,
          textAlign: TextAlign.center,
          style: TextStyle(color: scheme.onErrorContainer),
        ),
      ),
    );
  }
}

class _NotesBody extends StatelessWidget {
  const _NotesBody({required this.notes, required this.onDelete});

  final List<Note> notes;
  final void Function(Note note) onDelete;

  @override
  Widget build(BuildContext context) {
    if (notes.isEmpty) {
      final scheme = Theme.of(context).colorScheme;
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.edit_note, size: 72, color: scheme.primary),
            const SizedBox(height: 12),
            Text(
              'No notes yet',
              style: TextStyle(fontSize: 18, color: scheme.onSurface),
            ),
            const SizedBox(height: 4),
            Text(
              'Tap + to write your first one',
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: notes.length,
      itemBuilder: (context, index) {
        final note = notes[index];
        return NoteListItem(note: note, onDelete: () => onDelete(note));
      },
    );
  }
}
