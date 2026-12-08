import 'package:geolocator/geolocator.dart';

class RawGpsEvent {
  static const receivedElapsedMicrosecondsKey = 'receivedElapsedMicroseconds';

  final Position position;
  // Older exports have numeric speeds but no availability flag.
  final bool legacySpeed;
  bool get usableSpeed {
    if (!position.hasSpeed || !position.speed.isFinite || position.speed < 0) {
      return false;
    }
    if (!legacySpeed || position.speed > 0) return true;
    // Older files could also store zero for a missing speed. A reported
    // uncertainty alongside the zero is evidence of a speed measurement.
    return position.hasSpeedAccuracy &&
        position.speedAccuracy.isFinite &&
        position.speedAccuracy > 0;
  }

  /// Monotonic app time when the GPS event reached Dart. The provider's
  /// [Position.timestamp] remains the time when the position was measured.
  final int? receivedElapsedMicroseconds;

  const RawGpsEvent({
    required this.position,
    this.legacySpeed = false,
    required this.receivedElapsedMicroseconds,
  });

  factory RawGpsEvent.fromPosition(
    Position position, {
    int? receivedElapsedMicroseconds,
  }) {
    return RawGpsEvent(
      position: position,
      receivedElapsedMicroseconds: receivedElapsedMicroseconds,
    );
  }

  factory RawGpsEvent.fromJson(Map<String, dynamic> json) {
    final positionJson = Map<String, dynamic>.from(json)
      ..remove(receivedElapsedMicrosecondsKey);
    return RawGpsEvent(
      position: Position.fromMap(positionJson),
      legacySpeed: !json.containsKey('has_speed'),
      receivedElapsedMicroseconds:
          (json[receivedElapsedMicrosecondsKey] as num?)?.toInt(),
    );
  }

  Map<String, dynamic> toJson() {
    final fields = position.toJson();
    if (legacySpeed) {
      fields.remove('has_speed');
      if (!position.hasSpeed) fields.remove('speed');
    }
    return {
      ...fields,
      if (receivedElapsedMicroseconds != null)
        receivedElapsedMicrosecondsKey: receivedElapsedMicroseconds,
    };
  }
}
