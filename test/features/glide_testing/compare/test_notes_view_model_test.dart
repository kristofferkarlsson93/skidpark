import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skidpark/common/database/database.dart';
import 'package:skidpark/common/database/repository/glide_test_repository.dart';
import 'package:skidpark/features/glide_testing/compare/test_notes_view_model.dart';

void main() {
  late AppDatabase database;
  late GlideTestRepository repository;
  late int testId;
  late TestNotesViewModel editor;
  const original = 'Kall nysnö.\nSP1: blå valla.\nSP2: grövre struktur.';

  setUp(() async {
    database = AppDatabase(NativeDatabase.memory());
    repository = GlideTestRepository(database);
    testId = await database
        .into(database.storedGlideTest)
        .insert(
          StoredGlideTestCompanion.insert(
            title: 'Test',
            notes: const Value(original),
          ),
        );
    editor = TestNotesViewModel(repository, testId)..updateSavedNotes(original);
  });

  tearDown(() async {
    editor.dispose();
    await database.close();
  });

  test(
    'whole-session undo survives several saves and finishing the edit',
    () async {
      editor.beginEditing();
      editor.changeText('Fel text');
      expect(await editor.save(), isTrue);
      editor.changeText('');
      expect(await editor.finishEditing(), isTrue);
      expect((await repository.getTestById(testId))!.notes, isNull);
      expect(editor.canUndo, isTrue);
      expect(await editor.undo(), isTrue);
      expect((await repository.getTestById(testId))!.notes, original);
      expect(editor.canUndo, isFalse);
    },
  );

  test('failure keeps the draft and undo copy available for retry', () async {
    editor.beginEditing();
    editor.changeText('Nytt innehåll');
    await database.customStatement(
      "CREATE TRIGGER fail_notes BEFORE UPDATE ON stored_glide_test BEGIN SELECT RAISE(ABORT, 'save failure'); END;",
    );
    expect(await editor.finishEditing(), isFalse);
    expect(editor.isEditing, isTrue);
    expect(editor.hasUnsavedChanges, isTrue);
    expect(editor.hasSaveError, isTrue);
    editor.updateSavedNotes(original);
    expect(editor.text, 'Nytt innehåll');
    await database.customStatement('DROP TRIGGER fail_notes');
    expect(await editor.finishEditing(), isTrue);
    expect(editor.hasSaveError, isFalse);
    expect((await repository.getTestById(testId))!.notes, 'Nytt innehåll');
    expect(await editor.undo(), isTrue);
    expect((await repository.getTestById(testId))!.notes, original);
  });

  test(
    'typing and undo during a delayed write preserve the latest text',
    () async {
      editor.dispose();
      final delayed = _DelayedNotesRepository(database);
      editor = TestNotesViewModel(delayed, testId)..updateSavedNotes(original);
      editor.beginEditing();
      editor.changeText('Första ändringen');
      final saving = editor.save();
      await delayed.started.future;
      editor.changeText('Senaste ändringen');
      final undoing = editor.undo();
      delayed.release.complete();
      expect(await saving, isTrue);
      expect(await undoing, isTrue);
      expect((await repository.getTestById(testId))!.notes, original);
      expect(editor.text, original);
      expect(editor.hasUnsavedChanges, isFalse);
    },
  );

  test(
    'notes and title updates preserve each other and note formatting',
    () async {
      editor.beginEditing();
      const notes = '\nNysnö\n\nSP1: blå\n';
      editor.changeText(notes);
      await repository.updateTitle(testId, '  Nytt testnamn  ');
      expect(await editor.finishEditing(), isTrue);
      await repository.updateTitle(testId, 'Senare namn');
      final stored = (await repository.getTestById(testId))!;
      expect(stored.title, 'Senare namn');
      expect(stored.notes, notes);
    },
  );

  test('example tests and missing tests reject note updates', () async {
    await (database.update(database.storedGlideTest)
          ..where((row) => row.id.equals(testId)))
        .write(const StoredGlideTestCompanion(isExample: Value(true)));
    editor.beginEditing();
    editor.changeText('Fel');
    expect(await editor.save(), isFalse);
    expect((await repository.getTestById(testId))!.notes, original);
    await expectLater(repository.updateNotes(-1, 'Fel'), throwsStateError);
  });
}

class _DelayedNotesRepository extends GlideTestRepository {
  _DelayedNotesRepository(super.database);

  final started = Completer<void>();
  final release = Completer<void>();

  @override
  Future<void> updateNotes(int glideTestId, String notes) async {
    if (!started.isCompleted) {
      started.complete();
      await release.future;
    }
    await super.updateNotes(glideTestId, notes);
  }
}
