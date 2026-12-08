import 'dart:developer';
import 'dart:math' as math;

import 'package:geolocator/geolocator.dart';
import 'package:skidpark/features/glide_testing/compare/services/speed_kalman_filter.dart';

import '../../test_runs/models/raw_accelerometer_event.dart';
import '../models/calculated_position.dart';
import 'low_pass_filter.dart';

class RunDataProcessor {
  static const double _finishSpeedMs = 0.15;

  // Constants for trimming
  static const double _triggerSpeedMs = 0.8; // ~3 km/h
  static const double _staticSpeedThresholdMs = 0.1; // Almost standing still

  /// Main entry point. Takes raw GPS positions and performs all processing steps:
  /// 1. Calculate raw cumulative distance.
  /// 2. Auto-trim the start and reset distance to 0.
  /// 3. Resample to fixed distance intervals.
  static List<CalculatedPosition> processRun({
    required List<Position> rawPositions,
    List<RawAccelerometerEvent>? accelerometerReadings,
    double resampleIntervalMeters = 2.0,
    bool useSensorFusion = false,
    Set<Position>? usableSpeedFixes,
  }) {
    return resampleByDistance(
      calculateTimedPositions(
        rawPositions: rawPositions,
        accelerometerReadings: accelerometerReadings,
        useSensorFusion: useSensorFusion,
        usableSpeedFixes: usableSpeedFixes,
      ),
      resampleIntervalMeters,
    );
  }

  /// Original measurement times on the same integrated-distance axis as the graph.
  static List<CalculatedPosition> calculateTimedPositions({
    required List<Position> rawPositions,
    List<RawAccelerometerEvent>? accelerometerReadings,
    bool useSensorFusion = false,
    Set<Position>? usableSpeedFixes,
  }) {
    if (rawPositions.length < 2) return [];

    final startAndStop = _findStartAndStopIndices(rawPositions);
    if (startAndStop == null) {
      log("No valid run detected in raw data.");
      return [];
    }

    bool hasUsableSpeed(Position fix) =>
        usableSpeedFixes?.contains(fix) ??
        (fix.hasSpeed && fix.speed.isFinite && fix.speed >= 0);
    if (useSensorFusion &&
        accelerometerReadings != null &&
        accelerometerReadings.isNotEmpty) {
      // Inspect the complete finish: a later moving fix can disprove a stop.
      final gps = rawPositions.sublist(startAndStop.start)
        ..sort((a, b) => a.timestamp.compareTo(b.timestamp));
      final accel = _sliceAccelData(
        accelerometerReadings,
        gps.first.timestamp,
        gps.last.timestamp,
      );
      if (accel.isNotEmpty) {
        return _calculateRawCumulativeDistance(
          _replayFusion(gps, accel, hasUsableSpeed),
        );
      }
    }
    var endIndex = startAndStop.stop;
    if (!hasUsableSpeed(rawPositions.last)) {
      final lastMeasured = rawPositions.lastIndexWhere(hasUsableSpeed);
      if (lastMeasured < startAndStop.start) return [];
      final supportedEnd =
          _hasStationaryTail(rawPositions, lastMeasured, hasUsableSpeed)
          ? lastMeasured + 1
          : lastMeasured;
      endIndex = supportedEnd;
    } else if (rawPositions.last.speed > 0) {
      // Saving while gliding slowly can follow an earlier stationary fix.
      endIndex = rawPositions.length - 1;
    } else {
      // A gradual slowdown may continue beyond the trimming window. Keep
      // the first measured zero in the final stationary stretch.
      var firstFinalZero = rawPositions.length - 1;
      while (firstFinalZero > endIndex) {
        final previous = rawPositions[firstFinalZero - 1];
        if (!hasUsableSpeed(previous) || previous.speed != 0) break;
        firstFinalZero--;
      }
      endIndex = firstFinalZero;
    }
    return _calculateRawCumulativeDistance(
      rawPositions.sublist(startAndStop.start, endIndex + 1),
    );
  }

  static List<Position> _replayFusion(
    List<Position> gpsFixes,
    List<RawAccelerometerEvent> accelerometerSamples,
    bool Function(Position) hasUsableSpeed,
  ) {
    final lastMeasuredIndex = gpsFixes.lastIndexWhere(hasUsableSpeed);
    if (lastMeasuredIndex < 0) return [];
    final inferredStop =
        _hasStationaryTail(gpsFixes, lastMeasuredIndex, hasUsableSpeed)
        ? gpsFixes[lastMeasuredIndex + 1]
        : null;
    // A later moving fix rules out all earlier candidates, including a dip
    // between descents. Two consecutive low-speed fixes confirm the finish.
    final lastMovingIndex = gpsFixes.lastIndexWhere(
      (fix) => hasUsableSpeed(fix) && fix.speed > _finishSpeedMs,
    );
    bool followsPreviousFix(int secondFixIndex) {
      final elapsed = gpsFixes[secondFixIndex].timestamp.difference(
        gpsFixes[secondFixIndex - 1].timestamp,
      );
      return elapsed > Duration.zero && elapsed <= const Duration(seconds: 2);
    }

    for (
      var secondFixIndex = lastMovingIndex + 2;
      secondFixIndex <= lastMeasuredIndex;
      secondFixIndex++
    ) {
      if (!hasUsableSpeed(gpsFixes[secondFixIndex - 1]) ||
          !hasUsableSpeed(gpsFixes[secondFixIndex]) ||
          !followsPreviousFix(secondFixIndex)) {
        continue;
      }
      var afterStopSamples = secondFixIndex + 1;
      while (afterStopSamples <= lastMeasuredIndex &&
          hasUsableSpeed(gpsFixes[afterStopSamples]) &&
          followsPreviousFix(afterStopSamples)) {
        afterStopSamples++;
      }
      return [
        ..._fuseGpsAndAccel(
          gpsFixes.sublist(0, secondFixIndex - 1),
          accelerometerSamples,
          hasUsableSpeed,
        ),
        ...gpsFixes.getRange(secondFixIndex - 1, afterStopSamples),
        if (afterStopSamples == lastMeasuredIndex + 1 && inferredStop != null)
          inferredStop,
      ];
    }
    final lastMeasuredFix = gpsFixes[lastMeasuredIndex];
    if (lastMeasuredFix.speed == 0) {
      return [
        ..._fuseGpsAndAccel(
          gpsFixes.sublist(0, lastMeasuredIndex),
          accelerometerSamples,
          hasUsableSpeed,
        ),
        lastMeasuredFix,
      ];
    }
    final moving = _fuseGpsAndAccel(
      gpsFixes.sublist(0, lastMeasuredIndex + 1),
      accelerometerSamples,
      hasUsableSpeed,
    );
    if (inferredStop != null) {
      // Use the time of the first stationary fix. Later fixes corroborate it;
      // their handling motion must not add speed or distance.
      moving.add(inferredStop);
    }
    return moving;
  }

  /// Conservative stop estimate for recordings that lose speed at the finish.
  /// Require both a measured slowdown and several tightly clustered positions.
  static bool _hasStationaryTail(
    List<Position> fixes,
    int lastMeasured,
    bool Function(Position) hasUsableSpeed,
  ) {
    final firstStationary = lastMeasured + 1;
    if (lastMeasured < 3 || fixes.length - firstStationary < 4) return false;
    final approachStart = lastMeasured - 3;
    final entry = fixes[approachStart];
    final last = fixes[lastMeasured];
    if (last.speed > 1.5 || entry.speed - last.speed < 1) return false;

    final anchor = fixes[firstStationary];
    if (fixes.last.timestamp.difference(anchor.timestamp) <
        const Duration(seconds: 3)) {
      return false;
    }
    for (var index = approachStart; index < fixes.length; index++) {
      final fix = fixes[index];
      if (!fix.accuracy.isFinite || fix.accuracy <= 0 || fix.accuracy > 10) {
        return false;
      }
      if (index > approachStart) {
        final elapsed = fix.timestamp.difference(fixes[index - 1].timestamp);
        if (elapsed <= Duration.zero || elapsed > const Duration(seconds: 2)) {
          return false;
        }
      }
      if (index <= lastMeasured) {
        // Ignore numerical differences below one millimetre per second.
        final speedingUp =
            index > approachStart && fix.speed - fixes[index - 1].speed > 0.001;
        if (!hasUsableSpeed(fix) || speedingUp) return false;
      } else if (hasUsableSpeed(fix) || fix.speed != 0) {
        return false;
      }
      if (index >= lastMeasured) {
        final separation = Geolocator.distanceBetween(
          anchor.latitude,
          anchor.longitude,
          fix.latitude,
          fix.longitude,
        );
        if (!separation.isFinite || separation > 1.5) return false;
      }
    }
    return !_keepsAdvancing(fixes, approachStart, firstStationary);
  }

  /// A slow skier can stay inside the position tolerance while still moving
  /// steadily away from the approach. In that case leave the finish open.
  static bool _keepsAdvancing(
    List<Position> fixes,
    int approachStart,
    int tailStart,
  ) {
    final approach = fixes[approachStart];
    double distanceFromApproach(Position fix) => Geolocator.distanceBetween(
      approach.latitude,
      approach.longitude,
      fix.latitude,
      fix.longitude,
    );
    final initialDistance = distanceFromApproach(fixes[tailStart]);
    var previousDistance = initialDistance;
    for (final fix in fixes.skip(tailStart + 1)) {
      final distance = distanceFromApproach(fix);
      if (distance < previousDistance) return false;
      previousDistance = distance;
    }
    return previousDistance - initialDistance >= 0.5;
  }

  static ({int start, int stop})? _findStartAndStopIndices(
    List<Position> positions,
  ) {
    final startTriggerIndex = positions.indexWhere(
      (p) => p.speed > _triggerSpeedMs,
    );
    if (startTriggerIndex == -1) return null;

    int startIndex = 0;
    for (int i = startTriggerIndex; i >= 0; i--) {
      if (positions[i].speed < _staticSpeedThresholdMs) {
        startIndex = math.max(0, i - 3);
        break;
      }
    }

    final stopTriggerIndex = positions.lastIndexWhere(
      (p) => p.speed > _triggerSpeedMs,
    );
    if (stopTriggerIndex == -1 || stopTriggerIndex < startIndex) return null;

    int stopIndex = positions.length - 1;
    for (int i = stopTriggerIndex; i < positions.length; i++) {
      if (positions[i].speed < _staticSpeedThresholdMs) {
        // We found a stop, but to try to include the actual zeros, we add some more points.
        stopIndex = math.min(positions.length - 1, i + 3);
        break;
      }
    }

    return (start: startIndex, stop: stopIndex);
  }

  static List<RawAccelerometerEvent> _sliceAccelData(
    List<RawAccelerometerEvent> allEvents,
    DateTime start,
    DateTime end,
  ) {
    // minor buffer to make sure we don't differ by a micro sec.
    final safeStart = start.subtract(const Duration(seconds: 1));
    final safeEnd = end.add(const Duration(seconds: 1));

    return allEvents.where((e) {
      return e.timestamp.isAfter(safeStart) && e.timestamp.isBefore(safeEnd);
    }).toList();
  }

  static double calculateAverageSpeed(List<CalculatedPosition> positions) {
    if (positions.isEmpty) return 0.0;
    final totalSpeed = positions.fold(0.0, (sum, pos) => sum + pos.speed);
    return totalSpeed / positions.length;
  }

  static double calculateMaxSpeed(List<Position> positions) {
    if (positions.isEmpty) return 0.0;
    return (positions.map((pos) => pos.speed).reduce((a, b) => a > b ? a : b));
  }

  /// This method "replays" the run chronologically to combine GPS and Accelerometer data.
  /// It uses a Kalman Filter to smooth out the speed curve, but ignores accelerometer
  /// data until GPS reaches the start threshold. The caller handles the finish.
  static List<Position> _fuseGpsAndAccel(
    List<Position> gpsPositions,
    List<RawAccelerometerEvent> accelReadings,
    bool Function(Position) hasUsableSpeed,
  ) {
    // GPS is already in chronological order.
    accelReadings.sort((a, b) => a.timestamp.compareTo(b.timestamp));

    List<Position> fusedGpsPoints = [];
    int accelIndex = 0;

    // We keep the filter nullable so we can initialize it only when the run actually starts
    SpeedKalmanFilter? kalmanFilter;
    final accelSmoother = LowPassFilter(alpha: 0.1);
    // 2. Iterate through every GPS point (The "Main" timeline)
    for (int i = 0; i < gpsPositions.length; i++) {
      final currentGpsPoint = gpsPositions[i];

      // --- GATEKEEPER LOGIC ---
      // If we haven't reached the trigger speed yet, we assume the user is still
      // handling the phone or standing still. We trust ONLY the GPS here to avoid
      // massive acceleration spikes from moving the phone into position.
      // Once we have started moving, we should not ignore the accelerometer,
      // hence the kalmanFilter = null check. For example if the GPS drops to 0 mid run,
      // we can still use the accel data to show a better line.
      if (kalmanFilter == null && currentGpsPoint.speed < _triggerSpeedMs) {
        // Add the raw GPS point without filtering
        fusedGpsPoints.add(currentGpsPoint);

        // Discard all accelerometer events that happened up to this point
        // since they are likely just noise/handling artifacts.
        while (accelIndex < accelReadings.length &&
            accelReadings[accelIndex].timestamp.isBefore(
              currentGpsPoint.timestamp,
            )) {
          accelIndex++;
        }
        accelSmoother.reset();
        // Move to the next GPS point
        continue;
      }

      // --- ACTIVE RUN LOGIC ---

      // If this is the first point above the threshold, initialize the filter now.
      kalmanFilter ??= SpeedKalmanFilter(initialSpeed: currentGpsPoint.speed);

      final firstAccelIndex = accelIndex;
      // 3. "Catch up" with all accelerometer events that happened BEFORE this GPS point
      while (accelIndex < accelReadings.length &&
          accelReadings[accelIndex].timestamp.isBefore(
            currentGpsPoint.timestamp,
          )) {
        final currentAccelEvent = accelReadings[accelIndex];

        // Calculate time passed since the previous accelerometer event (dt)
        // Default to a small value (e.g., 0.02s for 50Hz) if it's the first point
        double timeDeltaSeconds = 0.02;

        if (accelIndex > 0) {
          final previousAccelTime = accelReadings[accelIndex - 1].timestamp;
          // Convert microseconds to seconds
          timeDeltaSeconds =
              currentAccelEvent.timestamp
                  .difference(previousAccelTime)
                  .inMicroseconds /
              1000000.0;
        }

        // Use Pythagoras to capture force independent of phone orientation
        double magnitude = math.sqrt(
          math.pow(currentAccelEvent.x, 2) +
              math.pow(currentAccelEvent.y, 2) +
              math.pow(currentAccelEvent.z, 2),
        );

        double sign = currentAccelEvent.y < 0 ? -1.0 : 1.0;
        double rawForce = magnitude * sign;

        double smoothedForce = accelSmoother.filter(rawForce);

        kalmanFilter.predict(
          accelerationY: smoothedForce,
          secondsSinceLastUpdate: timeDeltaSeconds,
        );

        accelIndex++;
      }

      // Without a prediction the filter can stay locked at its previous stop.
      // Resume from the measured GPS speed when no motion samples arrived.
      if (i > 0 &&
          accelIndex == firstAccelIndex &&
          hasUsableSpeed(currentGpsPoint)) {
        kalmanFilter = SpeedKalmanFilter(initialSpeed: currentGpsPoint.speed);
        accelSmoother.reset();
      }
      // 4. UPDATE: Now that we have caught up to the current time,
      // correct the prediction using the actual GPS speed.
      if (hasUsableSpeed(currentGpsPoint)) {
        kalmanFilter.update(
          currentGpsPoint.speed,
          currentGpsPoint.speedAccuracy,
        );
      }

      // 5. Store the result
      // We create a new Position object that is identical to the GPS point,
      // BUT we replace the 'speed' with our new filtered speed.
      fusedGpsPoints.add(
        Position(
          longitude: currentGpsPoint.longitude,
          latitude: currentGpsPoint.latitude,
          timestamp: currentGpsPoint.timestamp,
          accuracy: currentGpsPoint.accuracy,
          altitude: currentGpsPoint.altitude,
          altitudeAccuracy: currentGpsPoint.altitudeAccuracy,
          heading: currentGpsPoint.heading,
          headingAccuracy: currentGpsPoint.headingAccuracy,
          speed: kalmanFilter.speed,
          speedAccuracy: currentGpsPoint.speedAccuracy,
        ),
      );
    }

    return fusedGpsPoints;
  }

  /// Converts raw Position objects into CalculatedPosition objects,
  /// calculating the initial cumulative distance.
  static List<CalculatedPosition> _calculateRawCumulativeDistance(
    List<Position> rawPositions,
  ) {
    if (rawPositions.isEmpty) return [];

    List<CalculatedPosition> result = [];
    var totalDistance = 0.0;

    // Add the first point manually (distance 0)
    result.add(
      CalculatedPosition(rawPositions[0].speed, rawPositions[0].timestamp, 0.0),
    );

    for (int i = 1; i < rawPositions.length; i++) {
      final prev = rawPositions[i - 1];
      final curr = rawPositions[i];

      final double positionsTimeDiff =
          curr.timestamp.difference(prev.timestamp).inMicroseconds / 1000000.0;
      // max to make sure we don't get -1 which can happen in cases of gps loss.
      final double avgSpeed =
          (math.max(0.0, prev.speed) + math.max(0.0, curr.speed)) / 2.0;

      // final distanceDelta = Geolocator.distanceBetween(
      //   prev.latitude,
      //   prev.longitude,
      //   curr.latitude,
      //   curr.longitude,
      // );

      final double distanceDelta = avgSpeed * positionsTimeDiff;

      totalDistance += distanceDelta;

      result.add(CalculatedPosition(curr.speed, curr.timestamp, totalDistance));
    }
    return result;
  }

  // Create points at specific distances, so that all runs will have the same points.
  static List<CalculatedPosition> resampleByDistance(
    List<CalculatedPosition> input,
    double interval,
  ) {
    if (input.isEmpty) return [];

    List<CalculatedPosition> output = [];
    final maxDistance = input.last.distanceTraveled;

    for (
      double targetDist = 0;
      targetDist <= maxDistance;
      targetDist += interval
    ) {
      final interpolatedPoint = _createPointAtDistance(input, targetDist);
      if (interpolatedPoint != null) {
        output.add(interpolatedPoint);
      }
    }

    // if run ended just after the interpolated distance - add the next point.
    if (output.isNotEmpty &&
        (output.last.distanceTraveled - maxDistance).abs() > 0.001) {
      output.add(input.last);
    } else if (output.isEmpty) {
      output.add(input.last);
    } else {
      output[output.length - 1] = input.last;
    }

    return output;
  }

  static CalculatedPosition? _createPointAtDistance(
    List<CalculatedPosition> input,
    double targetDist,
  ) {
    final afterIndex = input.indexWhere(
      (p) => p.distanceTraveled >= targetDist,
    );

    if (afterIndex == -1) return null;
    if (afterIndex == 0) return input.first;

    final pBefore = input[afterIndex - 1];
    final pAfter = input[afterIndex];

    return interpolateBetween(pBefore, pAfter, targetDist);
  }

  static CalculatedPosition interpolateBetween(
    CalculatedPosition pBefore,
    CalculatedPosition pAfter,
    double targetDist,
  ) {
    final segmentLength = pAfter.distanceTraveled - pBefore.distanceTraveled;

    if (segmentLength <= 0.0001) {
      return pAfter;
    }

    final fraction = (targetDist - pBefore.distanceTraveled) / segmentLength;
    final startSpeed = math.max(0.0, pBefore.speed);
    final endSpeed = math.max(0.0, pAfter.speed);

    // Trapezoidal distance integration assumes constant acceleration between
    // samples. Under that assumption, squared speed is linear in distance.
    // Use the same nonnegative speeds as the distance calculation (m/s).
    final interpolatedSpeed = math.sqrt(
      (1 - fraction) * startSpeed * startSpeed + fraction * endSpeed * endSpeed,
    );
    // Distance = average speed * time. This form also works at constant speed
    // and when accelerating from rest, without dividing by acceleration.
    final speedSum = startSpeed + interpolatedSpeed;
    final timeFraction = speedSum > 0
        ? fraction * (startSpeed + endSpeed) / speedSum
        : fraction;
    final timeDiffMicroseconds = pAfter.timestamp
        .difference(pBefore.timestamp)
        .inMicroseconds;
    final interpolatedTime = pBefore.timestamp.add(
      Duration(microseconds: (timeDiffMicroseconds * timeFraction).round()),
    );

    return CalculatedPosition(interpolatedSpeed, interpolatedTime, targetDist);
  }
}
