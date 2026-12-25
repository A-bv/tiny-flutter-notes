import 'package:field_notes/ui/note_create/note_create_view.dart';
import 'package:field_notes/ui/note_create/note_create_viewmodel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Records the text passed to save, without touching the repository.
class _RecordingViewModel extends NoteCreateViewModel {
  final List<String> saved = <String>[];

  @override
  AsyncValue<void> build() => const AsyncData<void>(null);

  @override
  Future<void> save(String text) async => saved.add(text);
}

/// Stays in the loading state, as if a save were in flight.
class _SavingViewModel extends NoteCreateViewModel {
  @override
  AsyncValue<void> build() => const AsyncLoading<void>();
}

void main() {
  FilledButton saveButton(WidgetTester tester) =>
      tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Save'));

  testWidgets('Save is disabled while the field is blank', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: NoteCreateView())),
    );
    await tester.pump();

    expect(saveButton(tester).onPressed, isNull);

    await tester.enterText(find.byType(TextField), 'Buy milk');
    await tester.pump();
    expect(saveButton(tester).onPressed, isNotNull);

    await tester.enterText(find.byType(TextField), '   ');
    await tester.pump();
    expect(saveButton(tester).onPressed, isNull);
  });

  testWidgets('Save is disabled while a save is running', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          noteCreateViewModelProvider.overrideWith(_SavingViewModel.new),
        ],
        child: const MaterialApp(home: NoteCreateView()),
      ),
    );
    await tester.enterText(find.byType(TextField), 'Buy milk');
    await tester.pump();

    expect(saveButton(tester).onPressed, isNull);
  });

  testWidgets('typing and tapping Save calls save with the text', (
    tester,
  ) async {
    final vm = _RecordingViewModel();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [noteCreateViewModelProvider.overrideWith(() => vm)],
        child: const MaterialApp(home: NoteCreateView()),
      ),
    );

    await tester.enterText(find.byType(TextField), 'Buy milk');
    await tester.pump(); // let Save enable now that the field has text
    await tester.tap(find.text('Save'));
    await tester.pump();

    expect(vm.saved, ['Buy milk']);
  });
}
