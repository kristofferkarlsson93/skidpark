import 'package:flutter_test/flutter_test.dart';
import 'package:skidpark/features/glide_testing/compare/services/average_per_ski_calculator.dart';
import 'package:skidpark/features/glide_testing/compare/services/profile_ranking.dart';
import 'package:skidpark/features/glide_testing/compare/models/calculated_position.dart';
import 'package:skidpark/features/glide_testing/compare/services/run_comparison.dart';
import 'package:skidpark/features/glide_testing/compare/models/enriched_test_run.dart';
import 'package:skidpark/features/glide_testing/test_runs/models/raw_gps_event.dart';

void main() {
  final start = DateTime.utc(2026);
  CalculatedPosition point(int second, double speed, double distance) =>
      CalculatedPosition(speed, start.add(Duration(seconds: second)), distance);
  const windows = ComparisonWindows((start: 0, end: 10), (start: 0, end: 10));

  test('overview averages skip missing speed and preserve the mean finish distance', () {
    EnrichedTestRun moving(int number, double distance) {
      final points = [point(0, 3, 0), point(1, 3, distance)];
      return EnrichedTestRun(
        number,
        start,
        1,
        1,
        1,
        distance,
        10.8,
        10.8,
        'Ski',
        points,
        number,
      );
    }

    final empty = EnrichedTestRun(1, start, 1, 1, 1, 0, 0, 0, 'Ski', [], 1);
    expect(
      AveragePerSkiCalculator.calculateAveragedRuns([empty])
          .single
          .positionData,
      isEmpty,
    );
    final mean = AveragePerSkiCalculator.calculateAveragedRuns([
      empty,
      moving(2, 1),
      moving(3, 8),
    ]).single;
    expect(
      mean.positionData.map((point) => point.speed),
      everyElement(closeTo(3, 0.00001)),
    );
    expect(mean.traveledDistance, 4.5);
    expect(mean.positionData.map((point) => point.distanceTraveled), [
      0,
      2,
      4,
      4.5,
    ]);
  });

  test('a shared finish between grid points preserves moving and stopped ski endpoints', () {
    EnrichedTestRun run(int id, double endSpeed) {
      final points = [point(0, 3, 0), point(1, 2, 2), point(2, endSpeed, 3)];
      return EnrichedTestRun(id, start, 1, 1, 2, 3, 0, 0, 'Ski', points, id);
    }

    final moving = run(1, 0.4);
    final stopped = run(2, 0);
    for (final (runs, speed) in [
      ([moving], 0.4),
      ([moving, stopped], 0.2),
      ([stopped], 0.0),
    ]) {
      final average = AveragePerSkiCalculator.calculateAveragedRuns(runs)
          .single;
      expect(average.traveledDistance, 3);
      expect(average.positionData.last.speed, speed);
    }
  });

  test(
    'profile ranks displayed ties by run number and missing measurements last',
    () {
      ComparisonGroup group(
        int runNumber,
        double endSpeed, {
        bool missing = false,
      }) {
        final points = [point(0, 3, 0), point(1, endSpeed, 10)];
        final run = EnrichedTestRun(
          runNumber,
          start,
          1,
          1,
          1,
          10,
          0,
          0,
          'Ski',
          points,
          runNumber,
        );
        final trace = ComparisonTrace(
          points,
          points.map((point) => point.timestamp).toSet(),
        );
        return ComparisonGroup(run, [run], {if (!missing) runNumber: trace});
      }

      final groups = [
        group(4, 3, missing: true),
        group(3, 2),
        group(2, 1.999),
        group(1, 3),
      ];
      for (final question in [
        ProfileQuestion.earlyChange,
        ProfileQuestion.lateLoss,
      ]) {
        final results = rankProfileResults(groups, question, windows, 20);
        expect(results.map((result) => result.group.display.runNumber), [
          1,
          2,
          3,
          4,
        ]);
        expect(results.first.value, 0);
        expect(results.last.value, isNull);
      }
      final durations = rankProfileResults(
        groups,
        ProfileQuestion.timeAbove,
        windows,
        8,
      );
      expect(durations.map((result) => result.group.display.runNumber), [
        1,
        2,
        3,
        4,
      ]);
    },
  );

  test(
    'distance shares split crossings and exclude gaps and single points',
    () {
      final curve = DifferenceCurve([
        [(meter: 0, delta: -0.5), (meter: 10, delta: 0.5)],
        [(meter: 30, delta: 1), (meter: 40, delta: 1)],
        [(meter: 50, delta: 2)],
      ]);
      expect(curve.share, (meters: 20.0, faster: 73, even: 5, slower: 22));
      expect(
        DifferenceCurve([
          [(meter: 0, delta: 1)],
        ]).share,
        isNull,
      );
    },
  );

  test('ski comparison uses shared coverage including sub-grid endpoints', () {
    EnrichedTestRun run(int id, double speed, double end) {
      final points = [point(0, speed, 0), point(1, speed, end)];
      return EnrichedTestRun(id, start, id, 1, 1, end, 0, 0, 'Ski', points, id);
    }

    final a = run(1, 2, 9.5), b = run(2, 4, 6.5), ref = run(3, 3, 12);
    final traces = {
      for (final r in [a, b, ref])
        r.id: ComparisonTrace(
          r.positionData,
          r.positionData.map((p) => p.timestamp).toSet(),
        ),
    };
    final skis = ComparisonGroup(a, [a, b], traces);
    final reference = ComparisonGroup(ref, [ref], traces);
    expect(DifferenceCurve.between(skis, reference).share, (
      meters: 6.5,
      faster: 0,
      even: 100,
      slower: 0,
    ));
    expect(DifferenceCurve.between(reference, skis).share, (
      meters: 6.5,
      faster: 0,
      even: 100,
      slower: 0,
    ));
  });

  test(
    'uses measured crossing time, handles genuine zero and missing time',
    () {
      final points = [point(0, 0, 0), point(1, 10, 5), point(2, 0, 10)];
      final complete = ComparisonTrace(
        points,
        points.map((p) => p.timestamp).toSet(),
      );
      expect(complete.measure(ProfileQuestion.timeAbove, windows, 18), 1);
      expect(complete.measure(ProfileQuestion.timeAbove, windows, 40), 0);
      expect(complete.speedAt(2.5), closeTo(3.6 * 7.0710678, 0.00001));
      final missing = ComparisonTrace(points, {
        points.first.timestamp,
        points.last.timestamp,
      });
      expect(missing.partial, isTrue);
      expect(missing.measure(ProfileQuestion.timeAbove, windows, 18), isNull);
      expect(missing.measure(ProfileQuestion.lateLoss, windows, 18), isNull);
      expect(missing.speedAt(2.5), isNull);
    },
  );

  test('an isolated trailing fix cannot extend graph or profile coverage', () {
    final points = [point(0, 3, 0), point(1, 3, 3), point(12, 3, 36)];
    final trace = ComparisonTrace(
      points,
      points.map((p) => p.timestamp).toSet(),
    );
    expect(trace.reach, 3);
    expect(trace.speedAt(36), isNull);
    expect(ComparisonWindows.forTest([trace]).early, isNull);
    expect(trace.partial, isTrue);
  });

  test(
    'session late window reaches the required majority without extrapolation',
    () {
      final traces = [84, 91, 85, 91, 92].map((reach) {
        final points = [
          for (var m = 0; m <= reach; m++) point(m, 1, m.toDouble()),
        ];
        return ComparisonTrace(points, points.map((p) => p.timestamp).toSet());
      });
      final result = ComparisonWindows.forTest(traces);
      expect(result.early, (start: 10, end: 25));
      expect(result.late, (start: 60, end: 80));
    },
  );

  test(
    'legacy zero with reported speed uncertainty survives a round trip',
    () {
      final json = <String, dynamic>{
        'latitude': 0.0,
        'longitude': 0.0,
        'speed': 0.0,
        'timestamp': 0,
      };
      final recordedStop = {...json, 'speed_accuracy': 0.072};
      for (final (fields, expected) in [
        (recordedStop, true),
        ({...recordedStop, 'has_speed': false}, false),
        ({...recordedStop, 'has_speed_accuracy': false}, false),
        ({...recordedStop}..remove('speed'), false),
        ({...json, 'speed_accuracy': 0.0}, false),
      ]) {
        final recorded = RawGpsEvent.fromJson(fields);
        expect(recorded.usableSpeed, expected);
        expect(RawGpsEvent.fromJson(recorded.toJson()).usableSpeed, expected);
      }
      final legacy = RawGpsEvent.fromJson(json);
      expect(legacy.usableSpeed, isFalse);
      expect(legacy.toJson().containsKey('has_speed'), isFalse);
      expect(
        RawGpsEvent.fromJson({...json, 'has_speed': true}).usableSpeed,
        isTrue,
      );
      expect(RawGpsEvent.fromJson({...json, 'speed': 2.0}).usableSpeed, isTrue);
      expect(
        RawGpsEvent.fromJson({...json, 'speed': 2.0, 'has_speed': false})
            .usableSpeed,
        isFalse,
      );
    },
  );
}
