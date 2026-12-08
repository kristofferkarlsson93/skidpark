import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skidpark/common/database/database.dart';
import 'package:skidpark/common/database/repository/glide_test_repository.dart';
import 'package:skidpark/common/database/repository/ski_repository.dart';
import 'package:skidpark/common/database/repository/test_run_repository.dart';
import 'package:skidpark/features/glide_testing/compare/compare_runs_view_model.dart';
import 'package:skidpark/features/glide_testing/compare/services/run_data_processor.dart';
import 'package:skidpark/features/glide_testing/example_data/example_data_installer.dart';
import 'package:skidpark/features/glide_testing/import/glide_test_import_service.dart';

void main() {
  late AppDatabase database;
  late ExampleDataInstaller installer;
  late String exampleSource;

  setUp(() async {
    database = AppDatabase(NativeDatabase.memory());
    exampleSource = await File('assets/example_data/glide_test.json')
        .readAsString();
    installer = ExampleDataInstaller(
      database,
      GlideTestImportService(database),
      loadAsset: () async => exampleSource,
    );
  });

  tearDown(() => database.close());

  testWidgets('bundles only the public example and no local user data', (
    tester,
  ) async {
    final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
    final assets = manifest.listAssets();

    expect(assets.where((asset) => asset.startsWith('assets/example_data/')), [
      'assets/example_data/glide_test.json',
    ]);
    expect(
      assets.where(
        (asset) => asset.startsWith('user_data/') || asset.startsWith('docs/'),
      ),
      isEmpty,
    );
  });

  test(
    'installs the persisted example once through the normal data path',
    () async {
      await Future.wait([
        installer.ensureInstalled(),
        installer.ensureInstalled(),
      ]);

      final tests = await database.select(database.storedGlideTest).get();
      final skis = await database.select(database.storedSki).get();
      final runs = await database.select(database.testRun).get();
      expect(tests, hasLength(1));
      expect(tests.single.isExample, isTrue);
      expect(skis, hasLength(2));
      expect(skis.every((ski) => ski.isExample), isTrue);
      expect(runs, hasLength(4));

      final decodedRuns = await TestRunRepository(database)
          .streamByGlideTest(tests.single.id)
          .first;
      expect(decodedRuns, hasLength(4));
      expect(decodedRuns.map((run) => run.runNumber), [1, 2, 3, 4]);
      expect(decodedRuns.every((run) => run.gpsData.isNotEmpty), isTrue);
      expect(
        decodedRuns.every((run) => run.accelerometerEvents.isNotEmpty),
        isTrue,
      );
      expect(
        decodedRuns.every(
          (run) => RunDataProcessor.processRun(
            rawPositions: run.gpsData,
            accelerometerReadings: run.accelerometerEvents,
          ).isNotEmpty,
        ),
        isTrue,
      );
      expect(await SkiRepository(database).getActiveSkis(), isEmpty);
    },
  );

  test(
    'upgrading the example preserves all ski stops with fusion on and off',
    () async {
      final legacyExample = jsonDecode(exampleSource) as Map<String, dynamic>;
      for (final run in legacyExample['runs']) {
        for (final fix in run['gpsData']) {
          fix.remove('has_speed');
        }
      }
      await GlideTestImportService(database)
          .importJson(jsonEncode(legacyExample), asExample: true);
      await database
          .into(database.appSetting)
          .insert(
            AppSettingCompanion.insert(
              key: 'example_data_v3_installed',
              value: 'true',
            ),
          );
      await installer.ensureInstalled();
      final glideTest = await database
          .select(database.storedGlideTest)
          .getSingle();
      final comparison = CompareRunsViewModel(
        testRunRepository: TestRunRepository(database),
        glideTestRepository: GlideTestRepository(database),
        glideTestId: glideTest.id,
      );
      addTearDown(comparison.dispose);

      Future<void> waitFor(bool Function() ready) async {
        final changed = Completer<void>();
        void listener() {
          if (ready() && !changed.isCompleted) changed.complete();
        }

        comparison.addListener(listener);
        try {
          listener();
          await changed.future.timeout(const Duration(seconds: 5));
        } finally {
          comparison.removeListener(listener);
        }
      }

      await waitFor(
        () => comparison.testRuns.length == 4 && comparison.glideTest != null,
      );
      comparison.toggleAverageView(true);
      for (final fusion in [false, true]) {
        if (fusion) {
          comparison.setUseSensorFusion(true);
          await waitFor(() => comparison.useSensorFusion);
        }
        expect(comparison.currentDisplayRuns, hasLength(2));
        for (final ski in comparison.currentDisplayRuns) {
          expect(
            ski.positionData.last.speed,
            0,
            reason: '${ski.skiName}, fusion=$fusion',
          );
          final runs = comparison.testRuns.where(
            (run) => run.skiId == ski.skiId,
          );
          expect(runs.map((run) => run.positionData.last.speed), [0, 0]);
          expect(
            ski.positionData.last.distanceTraveled,
            closeTo(
              (runs.first.traveledDistance + runs.last.traveledDistance) / 2,
              0.000001,
            ),
          );
        }
      }
    },
  );

  test('committed example contains only synthetic identity and location', () {
    final json = jsonDecode(exampleSource) as Map<String, dynamic>;
    expect(json['deviceInfo'], isEmpty);
    final skis = json['skis'] as List<dynamic>;
    expect(skis.map((ski) => (ski as Map<String, dynamic>)['name']), [
      'Exempelskida A',
      'Exempelskida B',
    ]);
    final runs = json['runs'] as List<dynamic>;
    final positions = runs.expand(
      (run) => (run as Map<String, dynamic>)['gpsData'] as List<dynamic>,
    );
    expect(
      positions.every((value) {
        final position = value as Map<String, dynamic>;
        final latitude = position['latitude'] as num;
        final longitude = position['longitude'] as num;
        return latitude > 59.99 &&
            latitude <= 60 &&
            longitude > 14.99 &&
            longitude < 15.01 &&
            position['is_mocked'] == true;
      }),
      isTrue,
    );
  });

  test('a failed import leaves no partial example data', () async {
    final importService = GlideTestImportService(database);
    await expectLater(
      importService.importJson(
        exampleSource,
        asExample: true,
        afterInsert: (_) => throw StateError('simulated failure'),
      ),
      throwsStateError,
    );

    expect(await database.select(database.storedGlideTest).get(), isEmpty);
    expect(await database.select(database.storedSki).get(), isEmpty);
    expect(await database.select(database.testRun).get(), isEmpty);
  });

  test('deletion stays deleted until the user explicitly resets it', () async {
    await installer.ensureInstalled();
    final test = (await database.select(database.storedGlideTest).get()).single;
    await GlideTestRepository(database).deleteGlideTest(test.id);

    await installer.ensureInstalled();
    expect(await database.select(database.storedGlideTest).get(), isEmpty);
    expect(await database.select(database.storedSki).get(), isEmpty);

    await installer.reset();
    expect(await database.select(database.storedGlideTest).get(), hasLength(1));
    expect(await database.select(database.storedSki).get(), hasLength(2));
  });
}
