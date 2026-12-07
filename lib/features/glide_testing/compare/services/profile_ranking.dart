import 'run_comparison.dart';

typedef RunProfileMeasurement = ({
  int runNumber,
  double? value,
  bool hasPartialTime,
});

class ProfileResult {
  final ComparisonGroup group;
  final List<RunProfileMeasurement> measurements;
  final int measuredRunCount;
  final double? value;
  final bool hasPartialTime;

  const ProfileResult._(
    this.group,
    this.measurements,
    this.measuredRunCount,
    this.value,
    this.hasPartialTime,
  );

  factory ProfileResult.forGroup(
    ComparisonGroup group,
    ProfileQuestion question,
    ComparisonWindows windows,
    double speedThresholdKmh,
  ) {
    final measurements = <RunProfileMeasurement>[];
    for (final run in group.members) {
      final trace = group.traces[run.id];
      measurements.add((
        runNumber: run.runNumber,
        value: trace?.measure(question, windows, speedThresholdKmh),
        hasPartialTime:
            question == ProfileQuestion.timeAbove && (trace?.partial ?? false),
      ));
    }
    final measuredValues = measurements
        .map((measurement) => measurement.value)
        .nonNulls
        .toList();
    final mean = measuredValues.isEmpty
        ? null
        : measuredValues.reduce((total, value) => total + value) /
              measuredValues.length;
    return ProfileResult._(
      group,
      measurements,
      measuredValues.length,
      mean,
      measurements.any((measurement) => measurement.hasPartialTime),
    );
  }
}

List<ProfileResult> rankProfileResults(
  List<ComparisonGroup> groups,
  ProfileQuestion question,
  ComparisonWindows windows,
  double speedThresholdKmh,
) {
  final results = [
    for (final group in groups)
      ProfileResult.forGroup(group, question, windows, speedThresholdKmh),
  ];
  results.sort((first, second) {
    final firstValue = first.value;
    final secondValue = second.value;
    // Unmeasured results follow every measured value, including zero.
    if (firstValue == null && secondValue == null) return 0;
    if (firstValue == null) return 1;
    if (secondValue == null) return -1;

    final firstTenths = (firstValue * 10).round();
    final secondTenths = (secondValue * 10).round();
    if (firstTenths == secondTenths) {
      return first.group.display.runNumber.compareTo(
        second.group.display.runNumber,
      );
    }
    if (question == ProfileQuestion.lateLoss) {
      return firstTenths.compareTo(secondTenths);
    }
    return secondTenths.compareTo(firstTenths);
  });
  return results;
}
