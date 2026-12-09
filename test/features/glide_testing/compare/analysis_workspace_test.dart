import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' as drift;
import 'package:drift/native.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:provider/provider.dart';
import 'package:skidpark/common/database/database.dart';
import 'package:skidpark/common/database/repository/glide_test_repository.dart';
import 'package:skidpark/common/database/repository/ski_repository.dart';
import 'package:skidpark/common/database/repository/test_run_repository.dart';
import 'package:skidpark/common/services/volume_press_handler.dart';
import 'package:skidpark/common/input/hands_free_controls_factory.dart';
import 'package:skidpark/common/shared_widgets/hands_free_input_handler.dart';
import 'package:skidpark/features/glide_testing/compare/compare_runs_view_model.dart';
import 'package:skidpark/features/glide_testing/compare/models/analysis_page.dart';
import 'package:skidpark/features/glide_testing/compare/screens/glide_test_compare_screen.dart';
import 'package:skidpark/features/glide_testing/compare/widgets/analysis_workspace.dart';
import 'package:skidpark/features/glide_testing/compare/widgets/compare_graph.dart';
import 'package:skidpark/features/glide_testing/compare/widgets/test_info.dart';
import 'package:skidpark/features/glide_testing/ski_selection/test_ski_selection_screen.dart';
import 'package:skidpark/features/glide_testing/models/test_run_candidate.dart';
import 'package:skidpark/features/glide_testing/test_runs/models/raw_gps_event.dart';
import 'package:skidpark/features/glide_testing/test_runs/models/raw_accelerometer_event.dart';
import 'package:skidpark/features/glide_testing/test_runs/models/sensor_recording_metadata.dart';
import 'package:skidpark/theme/app_theme.dart';
import 'package:skidpark/features/glide_testing/import/glide_test_import_service.dart';

void main() {
  final fjatenExport = File(
    'user_data/exported_tests/kristoffer_2_Fjten_slutbacken_2026-01-09.json',
  );
  testWidgets(
    'Fjäten import plots zero-speed finishes for all runs and ski averages',
    (tester) async {
      final database = AppDatabase(NativeDatabase.memory());
      final testId = await GlideTestImportService(database)
          .importJson(fjatenExport.readAsStringSync(), asExample: false);
      await GlideTestRepository(database).setUseSensorFusion(testId, false);
      final fixture = _Fixture(database, testId);
      addTearDown(fixture.dispose);
      await fixture.open(tester);

      void expectStoppedCurves(int count) {
        final graph = find.descendant(
          of: find.byType(CompareGraph),
          matching: find.byType(LineChart),
        );
        final curves = tester.widget<LineChart>(graph).data.lineBarsData;
        expect(curves, hasLength(count));
        for (final (index, curve) in curves.indexed) {
          expect(curve.spots.last.x, greaterThan(0));
          expect(curve.spots.any((point) => point.y > 0), isTrue);
          expect(curve.spots.last.y, 0, reason: 'Curve ${index + 1} of $count');
        }
      }

      expect(_viewModel(tester).useSensorFusion, isFalse);
      expectStoppedCurves(8);

      await tester.tap(find.byTooltip('Filtrera'));
      await _settleInput(tester);
      await tester.tap(find.text('Medelåk per skida'));
      await _settleInput(tester);
      expect(_viewModel(tester).useAverageView, isTrue);
      expectStoppedCurves(4);
      await _unmount(tester);
    },
    skip: !fjatenExport.existsSync(),
  );

  testWidgets('test feedback explains raw data and can be cancelled', (
    tester,
  ) async {
    final fixture = await _Fixture.create(runCount: 1);
    addTearDown(fixture.dispose);
    await fixture.open(tester);
    await tester.tap(find.byTooltip('Fler alternativ'));
    await _settleInput(tester);
    await tester.tap(find.text('Skicka test till Glidlabbet'));
    await _settleInput(tester);
    expect(find.textContaining('GPS-positioner'), findsOneWidget);
    expect(find.text('Fortsätt till mejl'), findsOneWidget);
    expect(fixture.location.checkCount, 0);
    await tester.tap(find.text('Avbryt'));
    await _settleInput(tester);
    expect(find.byType(AlertDialog), findsNothing);
    expect(_viewModel(tester).testRuns, hasLength(1));
    await tester.tap(find.byTooltip('Fler alternativ'));
    await _settleInput(tester);
    expect(find.text('Exportera test'), findsOneWidget);
    Navigator.of(tester.element(find.byType(AnalysisWorkspace))).pop();
    await _settleInput(tester);
    await _unmount(tester);
  });

  testWidgets('ski selection actions remain reachable above a phone keyboard', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    final fixture = await _Fixture.create();
    addTearDown(fixture.dispose);
    final repository = GlideTestRepository(fixture.database);
    await repository.replaceSkisForTest(fixture.testId, [1]);
    await fixture.open(tester);
    await Scrollable.ensureVisible(
      tester.element(find.text('Ändra skidor')),
      alignment: .5,
    );
    await _settleInput(tester);
    await tester.tap(find.text('Ändra skidor'));
    await _settleInput(tester);
    final nameField = find.widgetWithText(TextField, 'Skidans namn');
    final showEntry = find.text('Lägg till ny skida');
    await tester.ensureVisible(showEntry);
    await tester.tap(showEntry);
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await _settleInput(tester);
    final add = find.widgetWithText(OutlinedButton, 'Lägg till');
    expect(tester.getBottomRight(add).dy, lessThanOrEqualTo(440));
    expect(nameField.hitTestable(), findsOneWidget);
    expect(add.hitTestable(), findsOneWidget);
    expect(find.text('Spara skidurval').hitTestable(), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Avbryt'));
    await _settleInput(tester);
    expect(find.byType(TestSkiSelectionScreen), findsNothing);
    expect(await repository.getSkiIdsForTest(fixture.testId), [1]);
    await _unmount(tester);
  });

  for (final runCount in [0, 2]) {
    testWidgets(
      'ski selection can cancel and save without altering $runCount existing runs',
      (tester) async {
        final fixture = await _Fixture.create(runCount: runCount);
        addTearDown(fixture.dispose);
        final repository = GlideTestRepository(fixture.database);
        final first = await fixture.database
            .select(fixture.database.storedSki)
            .getSingle();
        final secondId = await fixture.database
            .into(fixture.database.storedSki)
            .insert(StoredSkiCompanion.insert(name: 'SP2'));
        await repository.replaceSkisForTest(fixture.testId, [first.id]);
        await repository.updateDetails(
          fixture.testId,
          title: 'Test',
          notes: 'Svag vind',
        );
        await fixture.open(tester);
        if (runCount > 0) {
          await tester.tap(find.widgetWithText(Tab, 'Testet'));
          await _settleInput(tester);
        }
        Future<void> openSelection() async {
          await Scrollable.ensureVisible(
            tester.element(find.widgetWithText(TextButton, 'Ändra skidor')),
            alignment: .5,
          );
          await _settleInput(tester);
          await tester.tap(find.widgetWithText(TextButton, 'Ändra skidor'));
          await _settleInput(tester);
        }

        await openSelection();
        expect(find.byType(TestSkiSelectionScreen), findsOneWidget);
        expect(find.byType(TextFormField), findsNothing);
        expect(
          tester
              .widget<CheckboxListTile>(
                find.widgetWithText(CheckboxListTile, 'SP1'),
              )
              .value,
          isTrue,
        );
        expect(
          tester
              .widget<CheckboxListTile>(
                find.widgetWithText(CheckboxListTile, 'SP2'),
              )
              .value,
          isFalse,
        );
        fixture.volume.emitLong(VolumeButton.down);
        await tester.pump(const Duration(milliseconds: 350));
        expect(fixture.location.checkCount, 0);
        await tester.tap(find.text('SP2'));
        await tester.tap(find.widgetWithText(TextButton, 'Avbryt'));
        await _settleInput(tester);
        expect(await repository.getSkiIdsForTest(fixture.testId), [first.id]);

        await openSelection();
        await tester.tap(find.widgetWithText(OutlinedButton, 'Ingen'));
        await tester.tap(find.text('Spara skidurval'));
        await _settleInput(tester);
        expect(find.text('Välj minst en skida till testet.'), findsOneWidget);
        await tester.tap(find.text('SP2'));
        await tester.tap(find.text('Spara skidurval'));
        await _settleInput(tester);
        expect(await repository.getSkiIdsForTest(fixture.testId), [secondId]);
        expect(_viewModel(tester).selectedSkis.map((ski) => ski.name), ['SP2']);
        expect(_viewModel(tester).testRuns.length, runCount);
        final saved = (await repository.getTestById(fixture.testId))!;
        expect(saved.title, 'Test');
        expect(saved.notes, 'Svag vind');
        await tester.tap(find.byTooltip('Fler alternativ'));
        await _settleInput(tester);
        expect(find.text('Redigera testinfo'), findsNothing);
        expect(find.text('Exportera test'), findsOneWidget);
        Navigator.of(tester.element(find.byType(AnalysisWorkspace))).pop();
        await _settleInput(tester);
        fixture.volume.emitLong(VolumeButton.down);
        await tester.pump(const Duration(milliseconds: 350));
        await _settleInput(tester);
        expect(fixture.location.checkCount, 1);
        await _unmount(tester);
      },
    );
  }

  testWidgets('test details save without changing skis or analysis settings', (
    tester,
  ) async {
    final fixture = await _Fixture.create(runCount: 2);
    addTearDown(fixture.dispose);
    final ski = await fixture.database
        .select(fixture.database.storedSki)
        .getSingle();
    await fixture.database
        .into(fixture.database.glideTestSki)
        .insert(
          GlideTestSkiCompanion.insert(
            glideTestId: fixture.testId,
            skiId: ski.id,
            sortOrder: 0,
          ),
        );
    await GlideTestRepository(fixture.database)
        .setUseSensorFusion(fixture.testId, true);
    await fixture.open(tester);
    await tester.tap(find.widgetWithText(Tab, 'Testet'));
    await _settleInput(tester);
    expect(find.byType(TextFormField), findsNothing);
    expect(
      tester
          .widget<ExpansionTile>(
            find.widgetWithText(ExpansionTile, 'Så gör du ett glidtest'),
          )
          .initiallyExpanded,
      isFalse,
    );
    await tester.tap(find.byTooltip('Redigera testnamn'));
    await _settleInput(tester);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Testnamn'),
      '  Kall nysnö  ',
    );
    await tester.tap(find.widgetWithText(Tab, 'Översikt'));
    await _settleInput(tester);
    expect(_viewModel(tester).hasUnsavedDetails, isTrue);
    expect(find.byType(TextFormField), findsNothing);
    fixture.volume.emitLong(VolumeButton.down);
    await tester.pump(const Duration(milliseconds: 350));
    expect(fixture.location.checkCount, 0);
    await tester.tap(find.widgetWithText(Tab, 'Testet'));
    await _settleInput(tester);
    expect(
      find.widgetWithText(TextFormField, '  Kall nysnö  '),
      findsOneWidget,
    );
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Spara'));
    await tester.tap(find.widgetWithText(FilledButton, 'Spara'));
    await _settleInput(tester);
    await tester.ensureVisible(find.text('Lägg till anteckning'));
    await tester.tap(find.text('Lägg till anteckning'));
    await _settleInput(tester);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Anteckningar om testet'),
      'SP1 kändes stabilare.',
    );
    await tester.ensureVisible(find.text('Klar'));
    await tester.tap(find.text('Klar'));
    await _settleInput(tester);
    final saved = await GlideTestRepository(fixture.database)
        .getTestById(fixture.testId);
    expect(saved!.title, 'Kall nysnö');
    expect(saved.notes, 'SP1 kändes stabilare.');
    expect(saved.useSensorFusion, isTrue);
    expect(
      await fixture.database.select(fixture.database.glideTestSki).get(),
      hasLength(1),
    );
    expect(_viewModel(tester).testRuns, hasLength(2));
    expect(find.byType(TextFormField), findsNothing);
    expect(find.text('SP1 kändes stabilare.'), findsOneWidget);
    await _unmount(tester);
  });

  testWidgets(
    'ski selection preserves order, retries failed saves and protects unsaved choices',
    (tester) async {
      final fixture = await _Fixture.create();
      addTearDown(fixture.dispose);
      final repository = GlideTestRepository(fixture.database);
      final secondId = await fixture.database
          .into(fixture.database.storedSki)
          .insert(StoredSkiCompanion.insert(name: 'SP2'));
      await repository.replaceSkisForTest(fixture.testId, [secondId, 1]);
      await fixture.open(tester);
      Future<void> openSelection() async {
        await Scrollable.ensureVisible(
          tester.element(find.widgetWithText(TextButton, 'Ändra skidor')),
          alignment: .5,
        );
        await _settleInput(tester);
        await tester.tap(find.text('Ändra skidor'));
        await _settleInput(tester);
      }

      await openSelection();
      await tester.tap(find.text('Spara skidurval'));
      await _settleInput(tester);
      expect(await repository.getSkiIdsForTest(fixture.testId), [secondId, 1]);

      await openSelection();
      await tester.tap(find.text('SP1'));
      await fixture.database.customStatement(
        "CREATE TRIGGER fail_selection BEFORE DELETE ON glide_test_ski BEGIN SELECT RAISE(ABORT, 'save failure'); END;",
      );
      await tester.tap(find.text('Spara skidurval'));
      await _settleInput(tester);
      expect(
        find.text(
          'Kunde inte spara skidurvalet. Dina val finns kvar. Försök igen.',
        ),
        findsOneWidget,
      );
      expect(
        tester
            .widget<CheckboxListTile>(
              find.widgetWithText(CheckboxListTile, 'SP1'),
            )
            .value,
        isFalse,
      );
      expect(
        tester
            .widget<CheckboxListTile>(
              find.widgetWithText(CheckboxListTile, 'SP2'),
            )
            .value,
        isTrue,
      );
      expect(await repository.getSkiIdsForTest(fixture.testId), [secondId, 1]);
      await fixture.database.customStatement('DROP TRIGGER fail_selection;');
      await tester.tap(find.text('Spara skidurval'));
      await _settleInput(tester);
      expect(await repository.getSkiIdsForTest(fixture.testId), [secondId]);

      await openSelection();
      await tester.tap(find.text('SP1'));
      await _settleInput(tester);
      await tester.binding.handlePopRoute();
      await _settleInput(tester);
      expect(find.text('Lämna utan att spara?'), findsOneWidget);
      await tester.tap(find.text('Fortsätt välja'));
      await _settleInput(tester);
      expect(
        tester
            .widget<CheckboxListTile>(
              find.widgetWithText(CheckboxListTile, 'SP1'),
            )
            .value,
        isTrue,
      );
      await tester.binding.handlePopRoute();
      await _settleInput(tester);
      await tester.tap(find.text('Lämna'));
      await _settleInput(tester);
      expect(find.byType(TestSkiSelectionScreen), findsNothing);
      expect(await repository.getSkiIdsForTest(fixture.testId), [secondId]);
      await _unmount(tester);
    },
  );

  testWidgets(
    'empty test validates name and can undo automatically cleared notes',
    (tester) async {
      final fixture = await _Fixture.create();
      addTearDown(fixture.dispose);
      final repository = GlideTestRepository(fixture.database);
      await repository.updateDetails(
        fixture.testId,
        title: 'Test',
        notes: 'Befintlig anteckning',
      );
      await fixture.open(tester);
      await tester.tap(find.byTooltip('Redigera testnamn'));
      await _settleInput(tester);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Testnamn'),
        '  ',
      );
      await tester.ensureVisible(find.widgetWithText(FilledButton, 'Spara'));
      await tester.tap(find.widgetWithText(FilledButton, 'Spara'));
      await _settleInput(tester);
      expect(find.text('Ange ett testnamn.'), findsOneWidget);
      expect((await repository.getTestById(fixture.testId))!.title, 'Test');
      await tester.tap(find.widgetWithText(TextButton, 'Avbryt'));
      await _settleInput(tester);
      expect(find.text('Befintlig anteckning'), findsOneWidget);
      await tester.drag(
        find.byKey(const PageStorageKey('empty-test-info')),
        const Offset(0, 500),
      );
      await _settleInput(tester);
      await tester.ensureVisible(find.text('Redigera'));
      await tester.tap(find.text('Redigera'));
      await _settleInput(tester);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Anteckningar om testet'),
        '',
      );
      await tester.pump(const Duration(milliseconds: 750));
      await _settleInput(tester);
      expect((await repository.getTestById(fixture.testId))!.notes, isNull);
      await Scrollable.ensureVisible(
        tester.element(find.text('Klar')),
        alignment: .5,
      );
      await _settleInput(tester);
      await tester.tap(find.text('Klar'));
      await _settleInput(tester);
      await tester.ensureVisible(find.text('Ångra ändringar'));
      await tester.tap(find.text('Ångra ändringar'));
      await _settleInput(tester);
      expect(
        (await repository.getTestById(fixture.testId))!.notes,
        'Befintlig anteckning',
      );
      expect(fixture.location.checkCount, 0);
      await _unmount(tester);
    },
  );

  testWidgets('failed detail save retains the draft for retry', (tester) async {
    final fixture = await _Fixture.create();
    addTearDown(fixture.dispose);
    await fixture.open(tester);
    await fixture.database.customStatement(
      "CREATE TRIGGER fail_details BEFORE UPDATE ON stored_glide_test BEGIN SELECT RAISE(ABORT, 'save failure'); END;",
    );
    await tester.tap(find.byTooltip('Redigera testnamn'));
    await _settleInput(tester);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Testnamn'),
      'Spara den här texten',
    );
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Spara'));
    await tester.tap(find.widgetWithText(FilledButton, 'Spara'));
    await _settleInput(tester);
    expect(
      find.text('Kunde inte spara. Texten finns kvar. Försök igen.'),
      findsOneWidget,
    );
    expect(
      find.widgetWithText(TextFormField, 'Spara den här texten'),
      findsOneWidget,
    );
    await fixture.database.customStatement('DROP TRIGGER fail_details;');
    await tester.tap(find.widgetWithText(FilledButton, 'Spara'));
    await _settleInput(tester);
    expect(
      (await GlideTestRepository(fixture.database).getTestById(fixture.testId))!
          .title,
      'Spara den här texten',
    );
    await _unmount(tester);
  });

  testWidgets('notes autosave with the keyboard on a small phone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    final fixture = await _Fixture.create(runCount: 1);
    addTearDown(fixture.dispose);
    await fixture.open(tester);
    await tester.tap(find.widgetWithText(Tab, 'Testet'));
    await _settleInput(tester);
    await tester.tap(find.text('Lägg till anteckning'));
    await _settleInput(tester);
    expect(
      tester
          .widget<EditableText>(find.byType(EditableText).last)
          .focusNode
          .hasFocus,
      isTrue,
    );
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Anteckningar om testet'),
      'Kall nysnö, svag vind.',
    );
    await _settleInput(tester);
    await tester.pump(const Duration(milliseconds: 750));
    await _settleInput(tester);
    expect(find.text('Sparat automatiskt'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Spara'), findsNothing);
    expect(
      (await GlideTestRepository(fixture.database).getTestById(fixture.testId))!
          .notes,
      'Kall nysnö, svag vind.',
    );
    expect(tester.takeException(), isNull);
    await _unmount(tester);
  });

  for (final hasExistingNotes in [false, true]) {
    testWidgets(
      'iPhone note editor stays above the tabs as the keyboard opens with existing notes: $hasExistingNotes',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        tester.view.padding = const FakeViewPadding(top: 47, bottom: 34);
        tester.view.viewPadding = const FakeViewPadding(top: 47, bottom: 34);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPadding);
        addTearDown(tester.view.resetViewPadding);
        addTearDown(tester.view.resetViewInsets);
        final fixture = await _Fixture.create(runCount: 1);
        addTearDown(fixture.dispose);
        final notes = hasExistingNotes
            ? List.generate(
                40,
                (index) => 'Rad ${index + 1}: kall nysnö.',
              ).join('\n')
            : '';
        await GlideTestRepository(fixture.database)
            .updateNotes(fixture.testId, notes);
        await fixture.open(tester);
        await tester.tap(find.widgetWithText(Tab, 'Testet'));
        await _settleInput(tester);
        await tester.tap(
          find.text(hasExistingNotes ? 'Redigera' : 'Lägg till anteckning'),
        );
        await _settleInput(tester);
        final field = find.widgetWithText(
          TextFormField,
          'Anteckningar om testet',
        );
        final editable = find.descendant(
          of: field,
          matching: find.byType(EditableText),
        );
        final input = tester.widget<EditableText>(editable);
        expect(input.focusNode.hasFocus, isTrue);

        // Exercise keyboard animation without helping the app scroll the field.
        for (final keyboardHeight in [150.0, 330.0]) {
          tester.view.padding = const FakeViewPadding(top: 47);
          tester.view.viewInsets = FakeViewPadding(bottom: keyboardHeight);
          await _settleInput(tester);
          final fieldBounds = tester.getRect(field);
          final tabsTop = tester
              .getTopLeft(find.widgetWithText(Tab, 'Testet'))
              .dy;
          final toolbarBottom = tester.getBottomLeft(find.byType(AppBar)).dy;
          expect(fieldBounds.bottom, lessThanOrEqualTo(tabsTop));
          expect(fieldBounds.top, greaterThanOrEqualTo(toolbarBottom));
          expect(field.hitTestable(), findsOneWidget);
          final renderEditable = tester
              .state<EditableTextState>(editable)
              .renderEditable;
          final caret = renderEditable.getLocalRectForCaret(
            input.controller.selection.extent,
          );
          final caretTop = renderEditable.localToGlobal(caret.topLeft).dy;
          final caretBottom = renderEditable
              .localToGlobal(caret.bottomRight)
              .dy;
          expect(caretTop, greaterThanOrEqualTo(fieldBounds.top));
          expect(caretBottom, lessThanOrEqualTo(tabsTop));
        }
        expect(input.controller.text, notes);
        expect(fixture.location.checkCount, 0);
        expect(tester.takeException(), isNull);
        await _unmount(tester);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );
  }

  for (final runCount in [0, 1]) {
    testWidgets(
      'long notes scroll inside the editor with a keyboard and $runCount runs',
      (tester) async {
        tester.view.physicalSize = const Size(360, 740);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetViewInsets);
        final fixture = await _Fixture.create(runCount: runCount);
        addTearDown(fixture.dispose);
        final repository = GlideTestRepository(fixture.database);
        final notes = List.generate(
          40,
          (index) => 'Rad ${index + 1}: kall nysnö.',
        ).join('\n');
        await repository.updateNotes(fixture.testId, notes);
        await fixture.open(tester);
        if (runCount > 0) {
          await tester.tap(find.widgetWithText(Tab, 'Testet'));
          await _settleInput(tester);
        }
        await Scrollable.ensureVisible(
          tester.element(find.text('Redigera')),
          alignment: .5,
        );
        await _settleInput(tester);
        await tester.tap(find.text('Redigera'));
        await _settleInput(tester);
        tester.view.viewInsets = const FakeViewPadding(bottom: 300);
        await _settleInput(tester);
        final field = find.widgetWithText(
          TextFormField,
          'Anteckningar om testet',
        );
        await Scrollable.ensureVisible(tester.element(field), alignment: 1);
        await _settleInput(tester);
        final editable = find.descendant(
          of: field,
          matching: find.byType(EditableText),
        );
        final scrollable = find.descendant(
          of: editable,
          matching: find.byType(Scrollable),
        );
        final position = tester.state<ScrollableState>(scrollable).position;
        expect(position.maxScrollExtent, greaterThan(0));
        position.jumpTo(0);
        await tester.pump();
        await tester.drag(field, const Offset(0, -80));
        await _settleInput(tester);
        final scrolledDown = position.pixels;
        expect(scrolledDown, greaterThan(0));
        await tester.drag(field, const Offset(0, 80));
        await _settleInput(tester);
        expect(position.pixels, lessThan(scrolledDown));
        expect(
          tester.widget<EditableText>(editable).focusNode.hasFocus,
          isTrue,
        );
        expect(tester.widget<TextFormField>(field).controller!.text, notes);
        expect((await repository.getTestById(fixture.testId))!.notes, notes);
        await tester.enterText(field, '$notes\nNy rad');
        await tester.pump(const Duration(milliseconds: 750));
        await _settleInput(tester);
        expect(
          (await repository.getTestById(fixture.testId))!.notes,
          '$notes\nNy rad',
        );
        expect(tester.takeException(), isNull);
        await _unmount(tester);
      },
    );
  }

  testWidgets(
    'back flushes notes before the autosave delay and reopening retains them',
    (tester) async {
      final fixture = await _Fixture.create();
      addTearDown(fixture.dispose);
      await fixture.open(tester, pushed: true);
      await tester.tap(find.text('Lägg till anteckning'));
      await _settleInput(tester);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Anteckningar om testet'),
        'Sista raden i spåret',
      );
      await tester.binding.handlePopRoute();
      await _settleInput(tester);
      expect(find.text('Lämna utan att spara?'), findsNothing);
      expect(find.byType(AnalysisWorkspace), findsNothing);
      expect(
        (await GlideTestRepository(fixture.database)
                .getTestById(fixture.testId))!
            .notes,
        'Sista raden i spåret',
      );
      await fixture.open(tester);
      expect(find.text('Sista raden i spåret'), findsOneWidget);
      await _unmount(tester);
    },
  );

  testWidgets('failed note autosave keeps text, guards leaving and can retry', (
    tester,
  ) async {
    final fixture = await _Fixture.create();
    addTearDown(fixture.dispose);
    await fixture.open(tester, pushed: true);
    await fixture.database.customStatement(
      "CREATE TRIGGER fail_notes BEFORE UPDATE ON stored_glide_test BEGIN SELECT RAISE(ABORT, 'save failure'); END;",
    );
    await tester.tap(find.text('Lägg till anteckning'));
    await _settleInput(tester);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Anteckningar om testet'),
      'Behåll utkastet',
    );
    await tester.pump(const Duration(milliseconds: 750));
    await _settleInput(tester);
    expect(
      find.text('Kunde inte spara. Texten finns kvar. Försök igen.'),
      findsOneWidget,
    );
    await tester.binding.handlePopRoute();
    await _settleInput(tester);
    expect(find.text('Lämna utan att spara?'), findsOneWidget);
    await tester.tap(find.text('Fortsätt skriva'));
    await _settleInput(tester);
    expect(
      find.widgetWithText(TextFormField, 'Behåll utkastet'),
      findsOneWidget,
    );
    await fixture.database.customStatement('DROP TRIGGER fail_notes');
    await tester.ensureVisible(find.text('Försök igen'));
    await tester.tap(find.text('Försök igen'));
    await _settleInput(tester);
    expect(
      (await GlideTestRepository(fixture.database).getTestById(fixture.testId))!
          .notes,
      'Behåll utkastet',
    );
    expect(find.text('Sparat automatiskt'), findsOneWidget);
    await _unmount(tester);
  });

  testWidgets(
    'blur and app backgrounding flush notes without waiting for debounce',
    (tester) async {
      final fixture = await _Fixture.create();
      addTearDown(fixture.dispose);
      await fixture.open(tester);
      await tester.tap(find.text('Lägg till anteckning'));
      await _settleInput(tester);
      final field = find.widgetWithText(
        TextFormField,
        'Anteckningar om testet',
      );
      await tester.enterText(field, 'Sparat vid fokusbyte');
      FocusManager.instance.primaryFocus!.unfocus();
      await _settleInput(tester);
      final repository = GlideTestRepository(fixture.database);
      expect(
        (await repository.getTestById(fixture.testId))!.notes,
        'Sparat vid fokusbyte',
      );
      await tester.enterText(field, 'Sparat vid appbyte');
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await _settleInput(tester);
      expect(
        (await repository.getTestById(fixture.testId))!.notes,
        'Sparat vid appbyte',
      );
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await _unmount(tester);
    },
  );

  testWidgets('new run saves notes without requiring a separate done tap', (
    tester,
  ) async {
    final fixture = await _Fixture.create();
    addTearDown(fixture.dispose);
    await fixture.open(tester);
    await tester.tap(find.text('Lägg till anteckning'));
    await _settleInput(tester);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Anteckningar om testet'),
      'Redo för nästa åk',
    );
    final newRun = find.widgetWithText(FilledButton, 'Nytt åk');
    expect(tester.widget<FilledButton>(newRun).onPressed, isNotNull);
    await tester.tap(newRun);
    await _settleInput(tester);
    expect(
      (await GlideTestRepository(fixture.database).getTestById(fixture.testId))!
          .notes,
      'Redo för nästa åk',
    );
    expect(_viewModel(tester).notesEditor.isEditing, isFalse);
    expect(fixture.location.checkCount, 1);
    await _unmount(tester);
  });

  testWidgets('leaving a dirty test asks before discarding', (tester) async {
    final fixture = await _Fixture.create();
    addTearDown(fixture.dispose);
    await fixture.open(tester, pushed: true);
    await tester.tap(find.byTooltip('Redigera testnamn'));
    await _settleInput(tester);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Testnamn'),
      'Utkast',
    );
    await tester.binding.handlePopRoute();
    await _settleInput(tester);
    expect(find.text('Lämna utan att spara?'), findsOneWidget);
    await tester.tap(find.text('Fortsätt skriva'));
    await _settleInput(tester);
    expect(_viewModel(tester).hasUnsavedDetails, isTrue);
    await tester.binding.handlePopRoute();
    await _settleInput(tester);
    await tester.tap(find.text('Lämna'));
    await _settleInput(tester);
    expect(find.byType(AnalysisWorkspace), findsNothing);
    expect(
      (await GlideTestRepository(fixture.database).getTestById(fixture.testId))!
          .notes,
      isNull,
    );
    await _unmount(tester);
  });

  testWidgets(
    'sensor fusion switch updates the overview graph and can restore GPS alone',
    (tester) async {
      final fixture = await _Fixture.create(
        runCount: 1,
        withAcceleration: true,
      );
      addTearDown(fixture.dispose);
      await fixture.open(tester);
      final original = tester
          .widget<CompareGraph>(find.byType(CompareGraph))
          .lines
          .single
          .positionData;
      await tester.tap(find.byTooltip('Filtrera'));
      await _settleInput(tester);
      await tester.tap(find.text('Sensorfusion'));
      await _settleInput(tester);
      expect(_viewModel(tester).useSensorFusion, isTrue);
      final fused = tester
          .widget<CompareGraph>(find.byType(CompareGraph))
          .lines
          .single
          .positionData;
      expect(
        fused.map((point) => point.speed),
        isNot(original.map((point) => point.speed)),
      );
      expect(
        fused.last.distanceTraveled,
        isNot(original.last.distanceTraveled),
      );
      await tester.tap(find.text('Sensorfusion'));
      await _settleInput(tester);
      expect(_viewModel(tester).useSensorFusion, isFalse);
      final restored = tester
          .widget<CompareGraph>(find.byType(CompareGraph))
          .lines
          .single
          .positionData;
      expect(
        restored.map((point) => point.speed),
        original.map((point) => point.speed),
      );
      Navigator.of(tester.element(find.byType(AnalysisWorkspace))).pop();
      await _settleInput(tester);
      await _unmount(tester);
    },
  );

  testWidgets(
    'removing the highlighted ski restores the other curves and reference',
    (tester) async {
      final fixture = await _Fixture.create(runCount: 2, alternateSkis: true);
      addTearDown(fixture.dispose);
      await fixture.open(tester);
      final viewModel = _viewModel(tester);
      viewModel.toggleAverageView(true);
      final firstSki = viewModel.currentDisplayRuns.first;
      viewModel.setReference(firstSki.id);
      viewModel.toggleHighlightedRun(firstSki.id);
      viewModel.toggleSelectedTestRun(
        viewModel.testRuns.firstWhere((run) => run.skiId == firstSki.skiId),
      );
      await _settleInput(tester);
      expect(viewModel.highlightedRunId, isNull);
      expect(viewModel.referenceId, viewModel.currentDisplayRuns.single.id);
      await _unmount(tester);
    },
  );
  testWidgets(
    'difference reference and profile threshold follow the shared selection',
    (tester) async {
      final fixture = await _Fixture.create(runCount: 3);
      addTearDown(fixture.dispose);
      await fixture.open(tester);
      final vm = _viewModel(tester);
      await tester.tap(find.widgetWithText(Tab, 'Fartskillnad'));
      await _settleInput(tester);
      expect(find.text('Släppunkt'), findsNothing);
      expect(find.text('Referens'), findsOneWidget);
      expect(find.byType(Slider), findsNothing);
      expect(find.text('Snabbare'), findsOneWidget);
      await tester.ensureVisible(find.text('Vid en punkt'));
      await tester.tap(find.text('Vid en punkt'));
      await _settleInput(tester);
      expect(find.byType(Slider), findsOneWidget);
      await tester.drag(find.text('Skillnad i km/h'), const Offset(0, 320));
      await _settleInput(tester);
      await tester.tap(find.byTooltip('Så läser du Fartskillnad'));
      await _settleInput(tester);
      expect(find.byType(AlertDialog), findsOneWidget);
      await tester.tap(find.text('Stäng'));
      await _settleInput(tester);
      final second = vm.testRuns[1];
      vm.setReference(second.id);
      await _settleInput(tester);
      expect(
        tester
            .widget<DropdownButton<int>>(find.byType(DropdownButton<int>))
            .value,
        second.id,
      );
      vm.toggleSelectedTestRun(second);
      await _settleInput(tester);
      final fallback = vm.referenceId;
      expect(fallback, isNot(second.id));
      vm.toggleSelectedTestRun(second);
      expect(vm.referenceId, fallback);
      vm.toggleSelectedTestRun(second);
      await tester.tap(find.widgetWithText(Tab, 'Åkprofil'));
      await _settleInput(tester);
      await tester.tap(find.byTooltip('Så läser du Åkprofil'));
      await _settleInput(tester);
      expect(find.byType(AlertDialog), findsOneWidget);
      await tester.tap(find.text('Stäng'));
      await _settleInput(tester);
      final chart = tester.widget<CompareGraph>(find.byType(CompareGraph));
      expect(
        chart.lines.first.positionData,
        same(vm.currentDisplayRuns.first.positionData),
      );
      vm.setSpeedThreshold(16);
      await _settleInput(tester);
      expect(
        tester.widget<CompareGraph>(find.byType(CompareGraph)).threshold,
        16,
      );
      vm.toggleAverageView(true);
      await _settleInput(tester);
      expect(find.text('2 av 3 åk · Medel per skida'), findsOneWidget);
      expect(fixture.location.checkCount, 0);
      expect(tester.takeException(), isNull);
      await _unmount(tester);
    },
  );
  testWidgets('edit and reset profile ranges independently across selections', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final fixture = await _Fixture.create(runCount: 2, gpsSampleCount: 55);
    addTearDown(fixture.dispose);
    await fixture.open(tester);
    final vm = _viewModel(tester);
    final original = vm.windows;
    await tester.tap(find.widgetWithText(Tab, 'Åkprofil'));
    await _settleInput(tester);
    vm.setSpeedThreshold(20);
    await _settleInput(tester);
    await tester.tap(find.text('Ändra sträcka').first);
    await _settleInput(tester);
    RangeSlider slider() =>
        tester.widget<RangeSlider>(find.byType(RangeSlider));
    expect(
      tester.widget<CompareGraph>(find.byType(CompareGraph)).window,
      original.early,
    );
    slider().onChanged!(RangeValues(0, original.early!.end.toDouble()));
    await _settleInput(tester);
    slider().onChanged!(const RangeValues(0, 5));
    await _settleInput(tester);
    expect(vm.windows.early, (start: 0, end: 10));
    expect(
      tester.widget<CompareGraph>(find.byType(CompareGraph)).window,
      vm.windows.early,
    );
    expect(vm.windows.late, original.late);
    expect(find.text('2 av 2 åk kan jämföras'), findsOneWidget);
    vm.toggleSelectedTestRun(vm.testRuns.last);
    await _settleInput(tester);
    expect(find.text('1 av 1 åk kan jämföras'), findsOneWidget);
    await tester.tap(find.widgetWithText(Tab, 'Översikt'));
    await _settleInput(tester);
    await tester.tap(find.widgetWithText(Tab, 'Åkprofil'));
    await _settleInput(tester);
    expect(vm.windows.early, (start: 0, end: 10));
    await tester.tap(find.text('Ändra sträcka').first);
    await _settleInput(tester);
    final reset = find.text(
      'Återställ till ${original.early!.start}–${original.early!.end} m',
    );
    await tester.ensureVisible(reset);
    await tester.tap(reset);
    await _settleInput(tester);
    expect(vm.windows.early, original.early);
    expect(vm.windows.late, original.late);
    await _unmount(tester);
  });
  testWidgets('profile handles a saved run without GPS samples', (
    tester,
  ) async {
    final fixture = await _Fixture.create(runCount: 1, gpsSampleCount: 0);
    addTearDown(fixture.dispose);
    await fixture.open(tester);
    await tester.tap(find.widgetWithText(Tab, 'Åkprofil'));
    await _settleInput(tester);
    expect(
      find.text('Åken saknar användbara hastighetspunkter.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
    await _unmount(tester);
  });
  testWidgets('an empty test shows the guide and keeps new run available', (
    tester,
  ) async {
    final fixture = await _Fixture.create();
    addTearDown(fixture.dispose);
    await fixture.open(tester);

    expect(find.byType(TestInfoEditor), findsOneWidget);
    expect(find.byType(TabBar), findsNothing);
    expect(find.byType(CompareGraph), findsNothing);
    expect(find.text('Så gör du ett glidtest'), findsOneWidget);
    expect(find.text('Gör flera åk med varje skidpar'), findsOneWidget);
    expect(find.text('Nytt åk'), findsOneWidget);
    expect(find.text('Lägg till anteckning'), findsOneWidget);
    expect(find.text('Anteckningar om testet'), findsNothing);
    expect(
      tester.getTopLeft(find.text('Skidor i testet')).dy,
      lessThan(tester.getTopLeft(find.text('Lägg till anteckning')).dy),
    );
    expect(fixture.location.checkCount, 0);
    await _unmount(tester);
  });

  for (final runCount in [0, 1]) {
    testWidgets(
      'long notes show and edit the complete text with $runCount runs',
      (tester) async {
        tester.view.physicalSize = const Size(360, 740);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final fixture = await _Fixture.create(runCount: runCount);
        addTearDown(fixture.dispose);
        const notes =
            'Kall nysnö.\n'
            'Svag sidvind.\n'
            'SP1: blå valla.\n'
            'SP2: grövre struktur.\n'
            'Gör fler åk innan skillnaden bedöms.';
        final repository = GlideTestRepository(fixture.database);
        await repository.updateDetails(
          fixture.testId,
          title: 'Test',
          notes: notes,
        );
        await fixture.open(tester);
        if (runCount > 0) {
          await tester.tap(find.widgetWithText(Tab, 'Testet'));
          await _settleInput(tester);
        }

        Future<void> revealAndTap(Finder target) async {
          await Scrollable.ensureVisible(tester.element(target), alignment: .5);
          await _settleInput(tester);
          await tester.tap(target);
          await _settleInput(tester);
        }

        expect(find.text('Visa hela anteckningen'), findsNothing);
        expect(find.text('Visa mindre'), findsNothing);
        expect(tester.widget<Text>(find.text(notes)).maxLines, isNull);
        expect((await repository.getTestById(fixture.testId))!.notes, notes);

        await revealAndTap(find.text('Redigera'));
        final field = find.widgetWithText(
          TextFormField,
          'Anteckningar om testet',
        );
        expect(tester.widget<TextFormField>(field).controller!.text, notes);
        await tester.enterText(field, 'Kort anteckning');
        await revealAndTap(find.text('Klar'));
        expect(find.text('Kort anteckning'), findsOneWidget);
        expect(find.text('Visa hela anteckningen'), findsNothing);
        expect(
          (await repository.getTestById(fixture.testId))!.notes,
          'Kort anteckning',
        );
        expect(fixture.location.checkCount, 0);
        expect(tester.takeException(), isNull);
        await _unmount(tester);
      },
    );
  }

  testWidgets('an empty example keeps its recording and edit restrictions', (
    tester,
  ) async {
    final fixture = await _Fixture.create(isExample: true);
    addTearDown(fixture.dispose);
    await fixture.open(tester);

    expect(find.byType(TestInfoEditor), findsOneWidget);
    expect(find.text('Nytt åk'), findsNothing);
    expect(find.byTooltip('Redigera testnamn'), findsNothing);
    fixture.volume.emitLong(VolumeButton.down);
    await tester.pump(const Duration(milliseconds: 300));
    expect(fixture.location.checkCount, 0);
    await tester.tap(find.byTooltip('Fler alternativ'));
    await _settleInput(tester);
    expect(find.text('Redigera testinfo'), findsNothing);
    await _unmount(tester);
  });

  testWidgets('tabs preserve selection and keep the graph at sixty percent', (
    tester,
  ) async {
    final fixture = await _Fixture.create(runCount: 2);
    addTearDown(fixture.dispose);
    await fixture.open(tester);
    final viewModel = _viewModel(tester);
    final workspace = tester.getRect(find.byType(AnalysisWorkspace));
    final graph = tester.getRect(find.byType(CompareGraph).first);
    expect(graph.top, workspace.top);
    expect(graph.height, closeTo(workspace.height * .6, .01));
    expect(find.text('2 av 2 åk · Enskilda åk'), findsOneWidget);

    await tester.tap(find.byTooltip('Filtrera'));
    await _settleInput(tester);
    await tester.tap(find.text('Avmarkera alla'));
    await _settleInput(tester);
    Navigator.of(tester.element(find.byType(AnalysisWorkspace))).pop();
    await _settleInput(tester);

    expect(find.byType(TabBar), findsOneWidget);
    expect(find.byType(TestInfoEditor), findsNothing);
    expect(
      find.text('Välj ett eller flera åk i kontrollpanelen'),
      findsOneWidget,
    );
    expect(find.text('0 av 2 åk · Enskilda åk'), findsOneWidget);

    await tester.tap(find.widgetWithText(Tab, 'Fartskillnad'));
    await _settleInput(tester);
    expect(viewModel.activeAnalysisPage, AnalysisPage.speedDifference);
    expect(viewModel.currentSelectedTestRuns, isEmpty);
    expect(find.text('Ingen data vald'), findsOneWidget);
    await tester.tap(find.widgetWithText(Tab, 'Testet'));
    await _settleInput(tester);
    expect(find.text('Så gör du ett glidtest'), findsOneWidget);
    expect(viewModel.currentSelectedTestRuns, isEmpty);
    await tester.tap(find.widgetWithText(Tab, 'Översikt'));
    await _settleInput(tester);
    expect(find.text('0 av 2 åk · Enskilda åk'), findsOneWidget);
    expect(fixture.location.checkCount, 0);
    expect(
      DefaultTabController.of(tester.element(find.byType(TabBar))).index,
      AnalysisPage.overview.index,
    );
    await _unmount(tester);
  });

  testWidgets('guide expansion and scrolling survive tab changes on a phone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final fixture = await _Fixture.create(runCount: 1);
    addTearDown(fixture.dispose);
    await fixture.open(tester);
    await tester.tap(find.widgetWithText(Tab, 'Testet'));
    await _settleInput(tester);
    await tester.tap(find.text('Så gör du ett glidtest'));
    await _settleInput(tester);
    final details = find.byKey(const PageStorageKey('test-guide'));
    await tester.dragUntilVisible(
      find.text('Jämför åken'),
      details,
      const Offset(0, -150),
    );
    await _settleInput(tester);
    await tester.tap(find.text('Jämför åken'));
    await _settleInput(tester);
    await tester.drag(details, const Offset(0, -150));
    await _settleInput(tester);
    final scrollable = tester.state<ScrollableState>(
      find.descendant(of: details, matching: find.byType(Scrollable)).first,
    );
    final offset = scrollable.position.pixels;
    expect(offset, greaterThan(0));
    _viewModel(tester).setCurrentAnalysisPage(AnalysisPage.overview);
    await _settleInput(tester);
    await tester.drag(find.byType(CompareGraph).first, const Offset(-200, 0));
    await _settleInput(tester);
    expect(_viewModel(tester).activeAnalysisPage, AnalysisPage.overview);
    await tester.tap(find.widgetWithText(Tab, 'Testet'));
    await _settleInput(tester);
    final restoredScrollable = tester.state<ScrollableState>(
      find
          .descendant(
            of: find.byKey(const PageStorageKey('test-guide')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(restoredScrollable.position.pixels, closeTo(offset, 1));
    expect(find.text('Bedöm variationen'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _unmount(tester);
  });

  testWidgets('drawer has settings without a guide link or method heading', (
    tester,
  ) async {
    final fixture = await _Fixture.create(runCount: 2);
    addTearDown(fixture.dispose);
    await fixture.open(tester);
    expect(find.text('GPS + sensorer'), findsNothing);
    expect(find.text('GPS'), findsNothing);
    await tester.tap(find.byTooltip('Filtrera'));
    await _settleInput(tester);
    expect(find.text('Hjälp med test och analys'), findsNothing);
    expect(find.text('Sensorfusion'), findsOneWidget);
    Navigator.of(tester.element(find.byType(AnalysisWorkspace))).pop();
    await _settleInput(tester);
    await _unmount(tester);
  });

  testWidgets('lower controls scroll with runs while graph stays fixed', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final fixture = await _Fixture.create(runCount: 8);
    addTearDown(fixture.dispose);
    await fixture.open(tester);
    final graph = tester.getRect(find.byType(CompareGraph).first);
    final tabs = tester.getTopLeft(find.byType(TabBar));
    final panel = find.byType(NestedScrollView);
    await tester.drag(panel, const Offset(0, -220));
    await _settleInput(tester);
    expect(find.byType(TabBar), findsNothing);
    expect(tester.getRect(find.byType(CompareGraph).first), graph);
    await tester.drag(panel, const Offset(0, 500));
    await _settleInput(tester);
    expect(tester.getTopLeft(find.byType(TabBar)).dy, closeTo(tabs.dy, 1));
    await tester.tap(find.widgetWithText(Tab, 'Fartskillnad'));
    await _settleInput(tester);
    expect(_viewModel(tester).activeAnalysisPage, AnalysisPage.speedDifference);
    expect(tester.takeException(), isNull);
    await _unmount(tester);
  });

  testWidgets('volume only opens new run from the current unobstructed test', (
    tester,
  ) async {
    final fixture = await _Fixture.create(runCount: 1);
    addTearDown(fixture.dispose);
    await fixture.open(tester);
    final routeContext = tester.element(find.byType(AnalysisWorkspace));
    fixture.volume.emitShort(VolumeButton.down);
    fixture.volume.emitLong(VolumeButton.up);
    await tester.pump(const Duration(milliseconds: 300));
    expect(fixture.location.checkCount, 0);

    await tester.tap(find.byTooltip('Filtrera'));
    await _settleInput(tester);
    fixture.volume.emitLong(VolumeButton.down);
    await tester.pump(const Duration(milliseconds: 300));
    expect(fixture.location.checkCount, 0);
    Navigator.of(routeContext).pop();
    await _settleInput(tester);

    await tester.tap(find.byTooltip('Fler alternativ'));
    await _settleInput(tester);
    fixture.volume.emitLong(VolumeButton.down);
    await tester.pump(const Duration(milliseconds: 300));
    expect(fixture.location.checkCount, 0);
    await tester.tap(find.text('Radera glidtestet'));
    await _settleInput(tester);
    fixture.volume.emitLong(VolumeButton.down);
    await tester.pump(const Duration(milliseconds: 300));
    expect(fixture.location.checkCount, 0);
    await tester.tap(find.text('Avbryt'));
    await _settleInput(tester);

    unawaited(
      Navigator.of(routeContext).push<void>(
        MaterialPageRoute(
          builder: (_) => const Scaffold(body: Text('Other route')),
        ),
      ),
    );
    await _settleInput(tester);
    fixture.volume.emitLong(VolumeButton.down);
    await tester.pump(const Duration(milliseconds: 300));
    expect(fixture.location.checkCount, 0);
    Navigator.of(routeContext).pop();
    await _settleInput(tester);

    await tester.tap(find.widgetWithText(Tab, 'Testet'));
    await _settleInput(tester);
    fixture.volume.emitLong(VolumeButton.down);
    await tester.pump(const Duration(milliseconds: 300));
    await _settleInput(tester);
    expect(fixture.location.checkCount, 1);
    await _unmount(tester);
  });
}

CompareRunsViewModel _viewModel(WidgetTester tester) =>
    tester.element(find.byType(AnalysisWorkspace)).read<CompareRunsViewModel>();

Future<void> _unmount(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(milliseconds: 1));
}

class _Fixture {
  final AppDatabase database;
  final int testId;
  final _VolumeInput volume = _VolumeInput();
  final _LocationPlatform location = _LocationPlatform();
  late final GeolocatorPlatform previousLocationPlatform;

  _Fixture(this.database, this.testId) {
    previousLocationPlatform = GeolocatorPlatform.instance;
    GeolocatorPlatform.instance = location;
  }

  static Future<_Fixture> create({
    int runCount = 0,
    bool isExample = false,
    int gpsSampleCount = 7,
    bool alternateSkis = false,
    bool withAcceleration = false,
  }) async {
    final database = AppDatabase(NativeDatabase.memory());
    final testId = await database
        .into(database.storedGlideTest)
        .insert(
          StoredGlideTestCompanion.insert(
            title: 'Test',
            isExample: drift.Value(isExample),
          ),
        );
    final skiId = await database
        .into(database.storedSki)
        .insert(StoredSkiCompanion.insert(name: 'SP1'));
    final otherSkiId = alternateSkis
        ? await database
              .into(database.storedSki)
              .insert(StoredSkiCompanion.insert(name: 'SP2'))
        : skiId;
    final startedAt = DateTime.utc(2026, 1, 1);
    for (var index = 0; index < runCount; index++) {
      await TestRunRepository(database).storeTestRun(
        TestRunCandidate(
          startedAt: startedAt,
          skiId: index.isOdd ? otherSkiId : skiId,
          glideTestId: testId,
          elapsedSeconds: 5,
          gpsEvents: List.generate(
            gpsSampleCount,
            (second) => RawGpsEvent.fromPosition(
              Position(
                longitude: 18.06860 + second * .0001,
                latitude: 59.32930,
                timestamp: startedAt.add(Duration(seconds: second)),
                accuracy: 3,
                altitude: 0,
                altitudeAccuracy: 1,
                heading: 0,
                headingAccuracy: 1,
                speed: second == 0 || second == 6 ? 0 : 2,
                hasSpeed: true,
                speedAccuracy: withAcceleration ? .01 : .1,
              ),
            ),
          ),
          accelerometerEvents: withAcceleration
              ? List.generate(
                  301,
                  (sample) => RawAccelerometerEvent(
                    x: 0,
                    y: .8,
                    z: 0,
                    timestamp: startedAt.add(
                      Duration(milliseconds: sample * 20),
                    ),
                  ),
                )
              : const [],
          gyroscopeEvents: const [],
          barometerEvents: const [],
          rotationVectorEvents: const [],
          sensorMetadata: const SensorRecordingMetadata(streams: {}),
        ),
      );
    }
    return _Fixture(database, testId);
  }

  Future<void> open(WidgetTester tester, {bool pushed = false}) async {
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<GlideTestRepository>.value(
            value: GlideTestRepository(database),
          ),
          Provider<SkiRepository>.value(value: SkiRepository(database)),
          Provider<TestRunRepository>.value(value: TestRunRepository(database)),
          Provider<VolumeButtonInput>.value(value: volume),
          Provider<HandsFreeControlsFactory>(
            create: (_) => HandsFreeControlsFactory(
              platform: TargetPlatform.android,
              volumeInput: volume,
            ),
            dispose: (_, factory) => factory.dispose(),
          ),
        ],
        child: MaterialApp(
          navigatorObservers: [handsFreeRouteObserver],
          theme: AppTheme.darkTheme,
          home: pushed
              ? const Scaffold(body: Text('Testlista'))
              : GlideTestCompareScreen(glideTestId: testId),
        ),
      ),
    );
    await _settleInput(tester);
    if (pushed) {
      unawaited(
        tester
            .state<NavigatorState>(find.byType(Navigator))
            .push(
              MaterialPageRoute<void>(
                builder: (_) => GlideTestCompareScreen(glideTestId: testId),
              ),
            ),
      );
      await _settleInput(tester);
    }
  }

  Future<void> dispose() async {
    GeolocatorPlatform.instance = previousLocationPlatform;
    volume.dispose();
    await database.close();
  }
}

class _LocationPlatform extends GeolocatorPlatform {
  int checkCount = 0;

  @override
  Future<bool> isLocationServiceEnabled() async {
    checkCount++;
    return false;
  }
}

class _VolumeInput implements VolumeButtonInput {
  final _short = StreamController<VolumeButton>.broadcast(sync: true);
  final _long = StreamController<VolumeButton>.broadcast(sync: true);

  @override
  bool get supportsVolumeInput => true;
  @override
  Stream<VolumeButton> get shortPressStream => _short.stream;
  @override
  Stream<VolumeButton> get longPressStream => _long.stream;

  void emitShort(VolumeButton button) => _short.add(button);
  void emitLong(VolumeButton button) => _long.add(button);

  @override
  void dispose() {
    _short.close();
    _long.close();
  }
}

// Native input cancellation and activation finish asynchronously, outside the
// fake animation clock used by pumpAndSettle.
Future<void> _settleInput(WidgetTester tester) async {
  await tester.pumpAndSettle();
  await tester.runAsync(() => Future<void>.delayed(Duration.zero));
  await tester.pumpAndSettle();
}
