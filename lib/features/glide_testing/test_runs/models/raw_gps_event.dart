import 'package:geolocator/geolocator.dart';

class RawGpsEvent {
  static const receivedElapsedMicrosecondsKey = 'receivedElapsedMicroseconds';

  final Position position;
  // Older exports have numeric speeds but no availability flag.
  final bool legacySpeed;
  bool get usableSpeed =>
      position.speed.isFinite &&
      position.speed >= 0 &&
      (legacySpeed ? position.speed > 0 : position.hasSpeed);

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
    if (legacySpeed) fields.remove('has_speed');
    return {
      ...fields,
      if (receivedElapsedMicroseconds != null)
        receivedElapsedMicrosecondsKey: receivedElapsedMicroseconds,
    };
  }
}
