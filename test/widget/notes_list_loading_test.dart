import 'dart:async';

import 'package:field_notes/data/providers.dart';
import 'package:field_notes/domain/models/note.dart';
import 'package:field_notes/ui/notes_list/notes_list_view.dart';
import 'package:field_notes/ui/notes_list/notes_list_viewmodel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// A view model whose stream never emits, to hold the list in its loading
/// state.
class _LoadingViewModel extends NotesListViewModel {
  @override
  Stream<List<Note>> build() => Completer<List<Note>>().future.asStream();
}

void main() {
  testWidgets('shows a spinner while the notes are loading', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          notesListViewModelProvider.overrideWith(_LoadingViewModel.new),
          // Override the sync-error stream so the view never builds the real
          // repository and database; this test is only about the spinner.
          syncErrorProvider.overrideWith((ref) => Stream<String?>.value(null)),
        ],
        child: const MaterialApp(home: NotesListView()),
      ),
    );
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });
}
