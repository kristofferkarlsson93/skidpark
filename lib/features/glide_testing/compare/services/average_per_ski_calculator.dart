import 'dart:math' as math;

import 'package:skidpark/common/utils/color_utils.dart';

import '../models/calculated_position.dart';
import '../models/enriched_test_run.dart';
import 'run_comparison.dart';

class AveragePerSkiCalculator {
  static List<EnrichedTestRun> calculateAveragedRuns(
    List<EnrichedTestRun> sourceRuns,
  ) {
    final runsBySki = <int, List<EnrichedTestRun>>{};
    for (final run in sourceRuns) {
      runsBySki.putIfAbsent(run.skiId, () => []).add(run);
    }
    return [for (final runs in runsBySki.values) _averageSki(runs)];
  }

  static EnrichedTestRun _averageSki(List<EnrichedTestRun> runs) {
    final template = runs.first;
    final measuredRuns = runs
        .where((run) => run.positionData.isNotEmpty)
        .toList();
    final positions = <CalculatedPosition>[];
    double finishMeters = 0;
    if (measuredRuns.isNotEmpty) {
      final longestFinish = measuredRuns
          .map((run) => run.positionData.last.distanceTraveled)
          .reduce(math.max);
      finishMeters = math.min(
        longestFinish,
        measuredRuns.fold(
              0.0,
              (total, run) => total + run.positionData.last.distanceTraveled,
            ) /
            measuredRuns.length,
      );
      // Use the Overview grid even if the first recording ends before 2 m.
      for (double meter = 0; meter < finishMeters; meter += 2) {
        positions.add(
          CalculatedPosition(
            _meanSpeedAt(measuredRuns, meter),
            template.startedAt,
            meter,
          ),
        );
      }
      final allStopped = measuredRuns.every(
        (run) => run.positionData.last.speed == 0,
      );
      final endSpeed = allStopped
          ? 0.0
          : _meanSpeedAt(measuredRuns, finishMeters);
      positions.add(
        CalculatedPosition(endSpeed, template.startedAt, finishMeters),
      );
    }
    final maxSpeed = positions.fold(
      0.0,
      (highest, point) => math.max(highest, point.speed),
    );
    final meanSpeed = positions.isEmpty
        ? 0.0
        : positions.fold(0.0, (total, point) => total + point.speed) /
              positions.length;
    final elapsedSeconds =
        runs.fold(0, (total, run) => total + run.elapsedSeconds) / runs.length;
    return EnrichedTestRun(
      -template.skiId,
      template.startedAt,
      template.skiId,
      template.glideTestId,
      elapsedSeconds.round(),
      finishMeters,
      meanSpeed * 3.6,
      maxSpeed * 3.6,
      template.skiName,
      positions,
      runs.length,
    )..setColor(getSafeAverageColor(template.skiId));
  }

  static double _meanSpeedAt(List<EnrichedTestRun> measuredRuns, double meter) {
    double speedSum = 0;
    int contributors = 0;
    for (final run in measuredRuns) {
      final points = run.positionData;
      final end = points.last;
      if (meter >= end.distanceTraveled) {
        // A stopped ski can contribute zero past its finish. A recording
        // saved in motion has no speed measurement beyond the marker.
        if (meter > end.distanceTraveled && end.speed > 0) continue;
        speedSum += end.speed;
      } else {
        speedSum += ComparisonTrace.passage(points, meter).speed;
      }
      contributors++;
    }
    // Called only up to the mean finish, so at least one run reaches here.
    return speedSum / contributors;
  }
}
