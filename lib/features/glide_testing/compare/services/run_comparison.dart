import 'dart:math' as math;

import '../models/calculated_position.dart';
import '../models/enriched_test_run.dart';
import 'run_data_processor.dart';

typedef DistanceWindow = ({int start, int end});

enum ProfileQuestion { earlyChange, timeAbove, lateLoss }

/// Continuous stretches with measured speed. Distances retain the overview origin.
class ComparisonTrace {
  final List<List<CalculatedPosition>> segments;
  final bool partial;
  ComparisonTrace._(this.segments, this.partial);

  factory ComparisonTrace(
    List<CalculatedPosition> points,
    Set<DateTime> validTimes, {
    bool missingFinish = false,
  }) {
    final segments = <List<CalculatedPosition>>[];
    List<CalculatedPosition>? current;
    bool partial = missingFinish;
    for (final sample in points) {
      if (!validTimes.contains(sample.timestamp) ||
          !sample.speed.isFinite ||
          sample.speed < 0 ||
          !sample.distanceTraveled.isFinite) {
        partial = true;
        current = null;
        continue;
      }
      if (current != null) {
        final elapsedMicros = sample.timestamp
            .difference(current.last.timestamp)
            .inMicroseconds;
        if (elapsedMicros <= 0 ||
            elapsedMicros > 2000000 ||
            sample.distanceTraveled < current.last.distanceTraveled) {
          current = null;
          partial = true;
        }
      }
      if (current == null) {
        current = [];
        segments.add(current);
      }
      current.add(sample);
    }
    // A lone fix cannot establish a duration or support interpolation.
    segments.removeWhere((segment) => segment.length < 2);
    return ComparisonTrace._(segments, partial);
  }

  double get reach => segments.fold(
    0.0,
    (furthestMeters, segment) =>
        math.max(furthestMeters, segment.last.distanceTraveled),
  );

  List<CalculatedPosition>? covering(double from, double to) {
    for (final segment in segments) {
      if (segment.first.distanceTraveled <= from &&
          segment.last.distanceTraveled >= to) {
        return segment;
      }
    }
    return null;
  }

  static CalculatedPosition passage(
    List<CalculatedPosition> segment,
    double distanceMeters,
  ) {
    var lowerIndex = 0, upperIndex = segment.length - 1;
    while (lowerIndex < upperIndex) {
      final middleIndex = (lowerIndex + upperIndex) ~/ 2;
      if (segment[middleIndex].distanceTraveled < distanceMeters) {
        lowerIndex = middleIndex + 1;
      } else {
        upperIndex = middleIndex;
      }
    }
    if (segment[lowerIndex].distanceTraveled == distanceMeters ||
        lowerIndex == 0) {
      return segment[lowerIndex];
    }
    return RunDataProcessor.interpolateBetween(
      segment[lowerIndex - 1],
      segment[lowerIndex],
      distanceMeters,
    );
  }

  double? speedAt(double distanceMeters) {
    final segment = covering(distanceMeters, distanceMeters);
    return segment == null
        ? null
        : passage(segment, distanceMeters).speed * 3.6;
  }

  double? measure(
    ProfileQuestion question,
    ComparisonWindows windows,
    double thresholdKmh,
  ) {
    if (question == ProfileQuestion.timeAbove) {
      return _secondsAboveSpeed(thresholdKmh);
    }
    final window = windows.forQuestion(question);
    if (window == null) return null;
    final startMeter = window.start.toDouble();
    final endMeter = window.end.toDouble();
    final segment = covering(startMeter, endMeter);
    if (segment == null) return null;

    final entry = passage(segment, startMeter);
    final exit = passage(segment, endMeter);
    final speedGainKmh = (exit.speed - entry.speed) * 3.6;
    if (question == ProfileQuestion.lateLoss) return -speedGainKmh;
    final elapsedSeconds =
        exit.timestamp.difference(entry.timestamp).inMicroseconds / 1e6;
    return elapsedSeconds > 0 ? speedGainKmh / elapsedSeconds : null;
  }

  double? _secondsAboveSpeed(double thresholdKmh) {
    // Every retained segment has at least two samples.
    if (segments.isEmpty) return null;
    double secondsAboveThreshold = 0;
    for (final segment in segments) {
      for (var index = 1; index < segment.length; index++) {
        final previous = segment[index - 1];
        final current = segment[index];
        final lowerSpeedKmh = math.min(previous.speed, current.speed) * 3.6;
        final higherSpeedKmh = math.max(previous.speed, current.speed) * 3.6;
        if (higherSpeedKmh <= thresholdKmh) continue;
        final fractionAbove = lowerSpeedKmh > thresholdKmh
            ? 1.0
            : (higherSpeedKmh - thresholdKmh) /
                  (higherSpeedKmh - lowerSpeedKmh);
        final elapsedMicros = current.timestamp
            .difference(previous.timestamp)
            .inMicroseconds;
        secondsAboveThreshold += fractionAbove * elapsedMicros / 1e6;
      }
    }
    return secondsAboveThreshold;
  }
}

class ComparisonWindows {
  final DistanceWindow? early, late;
  const ComparisonWindows(this.early, this.late);

  DistanceWindow? forQuestion(ProfileQuestion question) => switch (question) {
    ProfileQuestion.earlyChange => early,
    ProfileQuestion.lateLoss => late,
    ProfileQuestion.timeAbove => null,
  };

  factory ComparisonWindows.forTest(Iterable<ComparisonTrace> traces) {
    final eligibleTraces = traces.where((trace) => trace.reach >= 10).toList()
      ..sort(
        (firstTrace, secondTrace) =>
            firstTrace.reach.compareTo(secondTrace.reach),
      );
    if (eligibleTraces.isEmpty) return const ComparisonWindows(null, null);
    final medianReachMeters =
        (eligibleTraces[(eligibleTraces.length - 1) ~/ 2].reach +
            eligibleTraces[eligibleTraces.length ~/ 2].reach) /
        2;
    final referenceMeters = (medianReachMeters / 10).floor() * 10;
    int roundToFiveMeters(double meters) => (meters / 5).round() * 5;
    final early = (
      start: roundToFiveMeters(referenceMeters / 8),
      end: roundToFiveMeters(referenceMeters / 4),
    );
    // Try the furthest recorded ends first, rounded down to whole tens of metres.
    final candidateEndMeters = {
      referenceMeters,
      for (final trace in eligibleTraces)
        for (final segment in trace.segments)
          math.min(
            referenceMeters,
            (segment.last.distanceTraveled / 10).floor() * 10,
          ),
    }.toList()..sort((firstEnd, secondEnd) => secondEnd.compareTo(firstEnd));
    DistanceWindow? late;
    for (final end in candidateEndMeters) {
      final start = roundToFiveMeters(end * 0.75);
      if (end - start < 10) continue;
      final coveredTraceCount = eligibleTraces
          .where(
            (trace) => trace.covering(start.toDouble(), end.toDouble()) != null,
          )
          .length;
      if (coveredTraceCount / eligibleTraces.length >= 0.8) {
        late = (start: start, end: end);
        break;
      }
    }
    return ComparisonWindows(
      early.end - early.start >= 10 ? early : null,
      late,
    );
  }
}

class ComparisonGroup {
  final EnrichedTestRun display;
  final List<EnrichedTestRun> members;
  final Map<int, ComparisonTrace> traces;

  ComparisonGroup(this.display, this.members, this.traces);

  Iterable<double> get boundaries sync* {
    for (final run in members) {
      final trace = traces[run.id];
      if (trace == null) continue;
      for (final segment in trace.segments) {
        yield segment.first.distanceTraveled;
        yield segment.last.distanceTraveled;
      }
    }
  }

  bool covers(double from, double to) =>
      members.isNotEmpty &&
      members.every((run) => traces[run.id]?.covering(from, to) != null);

  double? speedAt(double distance) {
    double sum = 0;
    for (final run in members) {
      final speed = traces[run.id]?.speedAt(distance);
      if (speed == null) return null;
      sum += speed;
    }
    return members.isEmpty ? null : sum / members.length;
  }

  double get reach => members.isEmpty
      ? 0
      : members.map((run) => traces[run.id]?.reach ?? 0.0).reduce(math.min);
}

typedef DifferencePoint = ({double meter, double delta});
typedef DistanceShare = ({double meters, int faster, int even, int slower});

class DifferenceCurve {
  final List<List<DifferencePoint>> segments;
  DifferenceCurve(this.segments);

  factory DifferenceCurve.between(
    ComparisonGroup group,
    ComparisonGroup reference,
  ) {
    final sharedEndMeter = math.min(group.reach, reference.reach);
    if (sharedEndMeter <= 0) return DifferenceCurve([]);
    final sampleSpacingMeters = math.max(2, (sharedEndMeter / 350).ceil());
    final distances = {
      0.0,
      sharedEndMeter,
      for (
        var distanceMeters = sampleSpacingMeters;
        distanceMeters < sharedEndMeter;
        distanceMeters += sampleSpacingMeters
      )
        distanceMeters.toDouble(),
      for (final distanceMeters in [
        ...group.boundaries,
        ...reference.boundaries,
      ])
        if (distanceMeters >= 0 && distanceMeters <= sharedEndMeter)
          distanceMeters,
    }.toList()..sort();
    final segments = <List<DifferencePoint>>[];
    List<DifferencePoint>? segment;
    for (final distanceMeters in distances) {
      final groupSpeedKmh = group.speedAt(distanceMeters);
      final referenceSpeedKmh = reference.speedAt(distanceMeters);
      if (groupSpeedKmh == null || referenceSpeedKmh == null) {
        segment = null;
        continue;
      }
      if (segment == null ||
          !group.covers(segment.last.meter, distanceMeters) ||
          !reference.covers(segment.last.meter, distanceMeters)) {
        segment = [];
        segments.add(segment);
      }
      segment.add((
        meter: distanceMeters,
        delta: groupSpeedKmh - referenceSpeedKmh,
      ));
    }
    return DifferenceCurve(segments);
  }

  late final DistanceShare? share = _distanceShare();

  DistanceShare? _distanceShare() {
    // Match the chart readout's one decimal place in km/h.
    const threshold = 0.05;
    double fractionAboveThreshold(
      double startDifferenceKmh,
      double endDifferenceKmh,
    ) {
      final lowerDifference = math.min(startDifferenceKmh, endDifferenceKmh);
      final higherDifference = math.max(startDifferenceKmh, endDifferenceKmh);
      if (lowerDifference >= threshold) return 1;
      if (higherDifference <= threshold) return 0;
      return (higherDifference - threshold) /
          (higherDifference - lowerDifference);
    }

    double comparedMeters = 0, fasterMeters = 0, slowerMeters = 0;
    for (final segment in segments) {
      for (var i = 1; i < segment.length; i++) {
        final previous = segment[i - 1], current = segment[i];
        final segmentMeters = current.meter - previous.meter;
        comparedMeters += segmentMeters;
        fasterMeters +=
            segmentMeters *
            fractionAboveThreshold(previous.delta, current.delta);
        slowerMeters +=
            segmentMeters *
            fractionAboveThreshold(-previous.delta, -current.delta);
      }
    }
    if (comparedMeters == 0) return null;
    // Round cumulative shares so the three displayed values add to 100.
    final fastPercent = (100 * fasterMeters / comparedMeters).round();
    final fasterOrEvenPercent = (100 * (1 - slowerMeters / comparedMeters))
        .round();
    return (
      meters: comparedMeters,
      faster: fastPercent,
      even: fasterOrEvenPercent - fastPercent,
      slower: 100 - fasterOrEvenPercent,
    );
  }
}
