import 'dart:developer' as developer;

import 'package:geolocator/geolocator.dart';

import '../database/location_model.dart';

/// Result of validating a new GPS point against the previous one.
class LocationValidation {
  final bool isValid;

  /// Distance in meters from the previous valid point (0 for the first point).
  final double segmentDistance;

  /// Why the point was rejected (null when valid).
  final String? rejectReason;

  const LocationValidation.valid(this.segmentDistance)
      : isValid = true,
        rejectReason = null;

  const LocationValidation.invalid(this.rejectReason)
      : isValid = false,
        segmentDistance = 0;
}

/// Filters noisy GPS points and maintains the total travelled distance.
///
/// Keeps track of the previous accepted point so every new position can be
/// compared against it. Stateless with respect to storage: persistence is
/// the repository's job.
class DistanceService {
  /// Reject points with worse accuracy than this (meters).
  static const double maxAccuracyMeters = 30;

  /// Reject points closer than this to the previous point (meters).
  static const double minSegmentMeters = 20;

  /// Reject points reporting or implying a speed above this (km/h).
  static const double maxSpeedKmh = 150;

  static const double _maxSpeedMs = maxSpeedKmh / 3.6;

  LocationModel? _previous;
  double _totalDistance = 0;

  /// Total travelled distance in meters.
  double get totalDistance => _totalDistance;

  /// Last accepted point, if any.
  LocationModel? get previousLocation => _previous;

  /// Restores state (e.g. from the database after an app restart) so
  /// filtering and the running total continue where they left off.
  void restore({LocationModel? lastLocation, double totalDistance = 0}) {
    _previous = lastLocation;
    _totalDistance = totalDistance;
  }

  /// Clears the previous point and the running total.
  void reset() {
    _previous = null;
    _totalDistance = 0;
  }

  /// Validates [position] against the filter rules. When the point is valid
  /// its segment distance is added to [totalDistance] and it becomes the new
  /// baseline for the next comparison.
  LocationValidation validate(Position position) {
    // Rule: latitude or longitude of exactly 0 is a bogus fix.
    if (position.latitude == 0 || position.longitude == 0) {
      return _reject('latitude/longitude is 0');
    }

    // Rule: poor accuracy.
    if (position.accuracy > maxAccuracyMeters) {
      return _reject(
          'accuracy ${position.accuracy.toStringAsFixed(1)}m > ${maxAccuracyMeters}m');
    }

    // Rule: unrealistic reported speed. Negative speed means "unknown" on
    // some devices, which we also treat as invalid.
    if (position.speed < 0 || position.speed > _maxSpeedMs) {
      return _reject(
          'invalid speed ${(position.speed * 3.6).toStringAsFixed(1)} km/h');
    }

    final LocationModel? previous = _previous;

    // First point: accept with a zero-length segment.
    if (previous == null) {
      return _accept(position, 0);
    }

    // Rule: identical coordinates as the previous point.
    if (position.latitude == previous.latitude &&
        position.longitude == previous.longitude) {
      return _reject('same coordinates as previous point');
    }

    final double distance = Geolocator.distanceBetween(
      previous.latitude,
      previous.longitude,
      position.latitude,
      position.longitude,
    );

    // Rule: movement below the minimum segment length.
    if (distance < minSegmentMeters) {
      return _reject(
          'distance ${distance.toStringAsFixed(1)}m < ${minSegmentMeters}m');
    }

    // Rule: GPS jump. If covering this distance since the previous point
    // would require a speed above the realistic maximum, it is a jump.
    final double elapsedSeconds = position.timestamp
            .difference(DateTime.parse(previous.timestamp))
            .inMilliseconds /
        1000;
    if (elapsedSeconds > 0 && distance / elapsedSeconds > _maxSpeedMs) {
      final double impliedKmh = distance / elapsedSeconds * 3.6;
      return _reject(
          'GPS jump detected (${distance.toStringAsFixed(0)}m in '
          '${elapsedSeconds.toStringAsFixed(1)}s = '
          '${impliedKmh.toStringAsFixed(0)} km/h)');
    }

    return _accept(position, distance);
  }

  LocationValidation _accept(Position position, double segmentDistance) {
    _totalDistance += segmentDistance;
    _previous =
        LocationModel.fromPosition(position, segmentDistance: segmentDistance);
    if (segmentDistance > 0) {
      developer.log(
        'Distance Added: ${segmentDistance.toStringAsFixed(1)}m '
        '(total: ${_totalDistance.toStringAsFixed(1)}m)',
        name: 'DistanceService',
      );
    }
    return LocationValidation.valid(segmentDistance);
  }

  LocationValidation _reject(String reason) {
    developer.log('Location Ignored: $reason', name: 'DistanceService');
    return LocationValidation.invalid(reason);
  }
}
