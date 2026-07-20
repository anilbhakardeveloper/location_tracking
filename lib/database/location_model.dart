import 'package:geolocator/geolocator.dart';

/// A recorded location and its SQLite representation.
class LocationModel {
  final int? id;
  final double latitude;
  final double longitude;
  final double accuracy;

  /// Speed in meters per second.
  final double speed;
  final double heading;
  final double altitude;

  /// ISO-8601 UTC timestamp.
  final String timestamp;
  final int isSynced;

  /// Distance in meters from the previous valid location.
  final double segmentDistance;

  const LocationModel({
    this.id,
    required this.latitude,
    required this.longitude,
    required this.accuracy,
    required this.speed,
    required this.heading,
    required this.altitude,
    required this.timestamp,
    this.isSynced = 0,
    this.segmentDistance = 0,
  });

  factory LocationModel.fromPosition(
    Position position, {
    double segmentDistance = 0,
  }) {
    return LocationModel(
      latitude: position.latitude,
      longitude: position.longitude,
      accuracy: position.accuracy,
      speed: position.speed,
      heading: position.heading,
      altitude: position.altitude,
      timestamp: position.timestamp.toUtc().toIso8601String(),
      segmentDistance: segmentDistance,
    );
  }

  factory LocationModel.fromMap(Map<String, dynamic> map) {
    return LocationModel(
      id: map['id'] as int?,
      latitude: (map['latitude'] as num).toDouble(),
      longitude: (map['longitude'] as num).toDouble(),
      accuracy: (map['accuracy'] as num).toDouble(),
      speed: (map['speed'] as num).toDouble(),
      heading: (map['heading'] as num).toDouble(),
      altitude: (map['altitude'] as num).toDouble(),
      timestamp: map['timestamp'] as String,
      isSynced: map['isSynced'] as int? ?? 0,
      segmentDistance: (map['segmentDistance'] as num?)?.toDouble() ?? 0,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'latitude': latitude,
      'longitude': longitude,
      'accuracy': accuracy,
      'speed': speed,
      'heading': heading,
      'altitude': altitude,
      'timestamp': timestamp,
      'isSynced': isSynced,
      'segmentDistance': segmentDistance,
    };
  }

  DateTime get localTime => DateTime.parse(timestamp).toLocal();

  double get speedKmh => speed * 3.6;

  LocationModel copyWith({int? id, int? isSynced}) {
    return LocationModel(
      id: id ?? this.id,
      latitude: latitude,
      longitude: longitude,
      accuracy: accuracy,
      speed: speed,
      heading: heading,
      altitude: altitude,
      timestamp: timestamp,
      isSynced: isSynced ?? this.isSynced,
      segmentDistance: segmentDistance,
    );
  }

  @override
  String toString() {
    return 'LocationModel(id: $id, lat: $latitude, lng: $longitude, '
        'accuracy: $accuracy, segmentDistance: $segmentDistance, '
        'isSynced: $isSynced)';
  }
}
