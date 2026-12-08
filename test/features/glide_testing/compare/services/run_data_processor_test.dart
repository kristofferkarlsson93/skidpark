import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:skidpark/features/glide_testing/compare/services/run_data_processor.dart';
import 'package:skidpark/features/glide_testing/test_runs/models/raw_accelerometer_event.dart';

void main() {
  test('fusion only gates a confirmed finish and omits unavailable trailing speeds', () {
    final start = DateTime.utc(2026);
    final accel = [
      for (int i = 0; i < 200; i++)
        RawAccelerometerEvent(
          x: 0,
          y: 1,
          z: 0,
          timestamp: start.add(Duration(milliseconds: i * 50)),
        ),
    ];
    replay(List<double?> readings, {List<int>? seconds}) =>
        RunDataProcessor.calculateTimedPositions(
          useSensorFusion: true,
          accelerometerReadings: accel,
          rawPositions: [
            for (var i = 0; i < readings.length; i++)
              _position(
                start.add(Duration(seconds: seconds?[i] ?? i)),
                longitude: 18,
                speed: readings[i] ?? 0,
                hasSpeed: readings[i] != null,
              ),
          ],
        );
    final moving = replay([2, 4, 3]);
    final missing = replay([2, 4, 3, null, null]);
    expect(missing.map((p) => p.speed), moving.map((p) => p.speed));
    expect(missing.last.distanceTraveled, moving.last.distanceTraveled);
    expect(moving.last.speed, greaterThan(0));
    final stopped = replay([2, 4, 3, .14, 0, null]);
    expect(stopped.skip(3).map((p) => p.speed), [.14, 0]);
    expect(stopped.take(3).map((p) => p.speed), moving.map((p) => p.speed));
    final intermittent = replay([2, 4, 3, .14, .12, null, .13]);
    expect(intermittent.skip(3).map((p) => p.speed), [.14, .12]);
    for (final lastSecond in [3, 12]) {
      final separated = replay(
        [2, 4, 3, .14, .12],
        seconds: [0, 1, 2, 3, lastSecond],
      );
      expect(separated[3].speed, greaterThan(.14));
    }
    final dropout = replay([2, 4, null, 3]);
    expect(dropout[2].speed, greaterThan(0));
    final resumed = replay([2, 4, 3, .14, 0, 2]);
    expect(resumed[3].speed, greaterThan(.14));
    expect(resumed.last.timestamp, start.add(const Duration(seconds: 5)));
    expect(replay([2, 4, 3, .14, null]).last.speed, greaterThan(.14));
  });

  test(
    'plotted finish uses the slowdown and stationary positions together',
    () {
      final start = DateTime.utc(2026);
      final accel = [RawAccelerometerEvent(x: 0, y: 1, z: 0, timestamp: start)];
      for (final fusion in [false, true]) {
        double plottedFinish(
          List<double> speeds, {
          int missing = 4,
          double drift = 0,
          double accuracy = 4,
          int gap = 0,
        }) {
          final points = [
            for (var index = 0; index < speeds.length + missing; index++)
              _position(
                start.add(
                  Duration(seconds: index + (index >= speeds.length ? gap : 0)),
                ),
                longitude:
                    18 +
                    drift *
                        (index >= speeds.length ? index - speeds.length : 0),
                speed: index < speeds.length ? speeds[index] : 0,
                hasSpeed: index < speeds.length,
                accuracy: accuracy,
              ),
          ];
          return RunDataProcessor.processRun(
            rawPositions: points,
            accelerometerReadings: accel,
            useSensorFusion: fusion,
          ).last.speed;
        }

        const slowing = [3.0, 2.4, 1.8, 1.0];
        expect(plottedFinish(slowing), 0);
        expect(plottedFinish([3.0, 1.94, 1.9400000000000002, .85]), 0);
        expect(plottedFinish(slowing, missing: 0), greaterThan(0));
        expect(plottedFinish(slowing, missing: 2), greaterThan(0));
        expect(plottedFinish(slowing, drift: 0.00005), greaterThan(0));
        // Roughly 1.2 m of continuous forward movement within the 1.5 m radius.
        expect(plottedFinish(slowing, drift: .000007), greaterThan(0));
        expect(plottedFinish([3.0, 1.8, .14, .12]), 0);
        // A brief loss of speed followed by a slow glide to the save marker.
        expect(
          plottedFinish([3, 0, .4, .4, .4, .5], missing: 0),
          greaterThanOrEqualTo(.49),
        );
        expect(plottedFinish(slowing, accuracy: 30), greaterThan(0));
        expect(plottedFinish(slowing, gap: 5), greaterThan(0));
        expect(plottedFinish([3.0, 3.0, 3.0, 3.0]), greaterThan(0));
        expect(plottedFinish([1.0, 1.0, 1.0, 1.0]), greaterThan(0));
        expect(plottedFinish([3.0, 2.0, 1.0, 0.0], missing: 0), 0);
      }
    },
  );

  group(
    'distance resampling with constant acceleration between GPS samples',
    () {
      final startedAt = DateTime.utc(2026, 1, 1, 10);

      void checkSegment({
        required double startSpeed,
        required double endSpeed,
        required int seconds,
        required double midpointSpeed,
        required int midpointMicroseconds,
      }) {
        final endedAt = startedAt.add(Duration(seconds: seconds));
        final result = RunDataProcessor.processRun(
          rawPositions: [
            _position(startedAt, longitude: 18, speed: startSpeed),
            _position(endedAt, longitude: 18, speed: endSpeed),
          ],
          resampleIntervalMeters: 3,
        );

        expect(result.map((point) => point.distanceTraveled), [0, 3, 6]);
        expect(result.first.speed, startSpeed);
        expect(result.first.timestamp, startedAt);
        expect(result[1].speed, closeTo(midpointSpeed, 1e-9));
        expect(
          result[1].timestamp.difference(startedAt).inMicroseconds,
          midpointMicroseconds,
        );
        expect(result.last.speed, endSpeed);
        expect(result.last.timestamp, endedAt);
      }

      test('constant speed gives evenly spaced timestamps', () {
        checkSegment(
          startSpeed: 3,
          endSpeed: 3,
          seconds: 2,
          midpointSpeed: 3,
          midpointMicroseconds: 1000000,
        );
      });

      test('acceleration uses squared speed linear in distance', () {
        checkSegment(
          startSpeed: 2,
          endSpeed: 4,
          seconds: 2,
          midpointSpeed: 3.1622776601683795,
          midpointMicroseconds: 1162278,
        );
      });

      test('acceleration from rest has finite speed and time', () {
        checkSegment(
          startSpeed: 0,
          endSpeed: 4,
          seconds: 3,
          midpointSpeed: 2.8284271247461903,
          midpointMicroseconds: 2121320,
        );
      });

      test('deceleration preserves the final stop', () {
        checkSegment(
          startSpeed: 4,
          endSpeed: 0,
          seconds: 3,
          midpointSpeed: 2.8284271247461903,
          midpointMicroseconds: 878680,
        );
      });
    },
  );

  test('turns a stationary-moving-stationary GPS trace into a graph line', () {
    final startedAt = DateTime.utc(2026, 1, 1, 10);
    final positions = <Position>[
      _position(startedAt, longitude: 18.06860, speed: 0),
      _position(
        startedAt.add(const Duration(seconds: 1)),
        longitude: 18.06860,
        speed: 0,
      ),
      _position(
        startedAt.add(const Duration(seconds: 2)),
        longitude: 18.06865,
        speed: 2,
      ),
      _position(
        startedAt.add(const Duration(seconds: 3)),
        longitude: 18.06875,
        speed: 4,
      ),
      _position(
        startedAt.add(const Duration(seconds: 4)),
        longitude: 18.06885,
        speed: 3,
      ),
      _position(
        startedAt.add(const Duration(seconds: 5)),
        longitude: 18.06890,
        speed: 0,
      ),
      _position(
        startedAt.add(const Duration(seconds: 6)),
        longitude: 18.06890,
        speed: 0,
      ),
    ];

    final result = RunDataProcessor.processRun(rawPositions: positions);

    expect(result, isNotEmpty);
    expect(result.first.distanceTraveled, 0);
    expect(result.last.distanceTraveled, greaterThanOrEqualTo(8));
    expect(
      result.map((point) => point.speed).reduce((a, b) => a > b ? a : b),
      4,
    );
  });
}

Position _position(
  DateTime timestamp, {
  required double longitude,
  required double speed,
  bool hasSpeed = true,
  double accuracy = 3,
}) {
  return Position(
    longitude: longitude,
    latitude: 59.32930,
    timestamp: timestamp,
    accuracy: accuracy,
    altitude: 0,
    altitudeAccuracy: 1,
    heading: 0,
    headingAccuracy: 1,
    speed: speed,
    hasSpeed: hasSpeed,
    speedAccuracy: 0.1,
  );
}
