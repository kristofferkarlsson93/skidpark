import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:skidpark/features/glide_testing/compare/services/run_data_processor.dart';

void main() {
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
}) {
  return Position(
    longitude: longitude,
    latitude: 59.32930,
    timestamp: timestamp,
    accuracy: 3,
    altitude: 0,
    altitudeAccuracy: 1,
    heading: 0,
    headingAccuracy: 1,
    speed: speed,
    speedAccuracy: 0.1,
  );
}
