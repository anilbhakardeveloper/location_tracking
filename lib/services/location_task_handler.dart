import 'dart:async';
import 'dart:developer' as developer;
import 'dart:io';

import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:geolocator/geolocator.dart';

import '../database/location_model.dart';
import '../database/location_repository.dart';
import 'distance_service.dart';

/// Top-level entry point for the foreground service isolate.
///
/// Must be a top-level (or static) function annotated with
/// `@pragma('vm:entry-point')` so it survives tree-shaking and can be invoked
/// by the platform when the service (re)starts.
@pragma('vm:entry-point')
void startLocationCallback() {
  FlutterForegroundTask.setTaskHandler(LocationTaskHandler());
}

/// Runs inside the foreground service isolate.
///
/// This is what keeps tracking alive while the app is in the background,
/// the device is locked, or the app has been swiped away: the OS keeps this
/// isolate running as long as the foreground service (and its notification)
/// is active. All filtering and SQLite writes happen here so no data is lost
/// when the UI isolate is gone.
class LocationTaskHandler extends TaskHandler {
  final LocationRepository _repository = LocationRepository();
  final DistanceService _distanceService = DistanceService();

  StreamSubscription<Position>? _subscription;

  /// Platform-specific location settings.
  ///
  /// iOS requires [AppleSettings] with [allowBackgroundLocationUpdates] and
  /// Always permission to keep receiving GPS while backgrounded/locked.
  LocationSettings get _locationSettings {
    if (Platform.isIOS) {
      return AppleSettings(
        accuracy: LocationAccuracy.bestForNavigation,
        distanceFilter: 50,
        activityType: ActivityType.otherNavigation,
        pauseLocationUpdatesAutomatically: false,
        showBackgroundLocationIndicator: true,
        allowBackgroundLocationUpdates: true,
      );
    }
    return const LocationSettings(
      accuracy: LocationAccuracy.bestForNavigation,
      distanceFilter: 50,
    );
  }

  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {
    // Restore the filtering baseline and running total from the database so
    // tracking continues seamlessly after an app/service restart.
    final LocationModel? last = await _repository.getLastLocation();
    final double total = await _repository.getTotalDistance();
    _distanceService.restore(lastLocation: last, totalDistance: total);

    _subscription = Geolocator.getPositionStream(
      locationSettings: _locationSettings,
    ).listen(_onPosition, onError: _onError, cancelOnError: false);

    developer.log(
        'Tracking Started (foreground service, starter: ${starter.name})',
        name: 'LocationTaskHandler');
  }

  /// Not used: updates are driven by the position stream, not a timer.
  @override
  void onRepeatEvent(DateTime timestamp) {}

  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {
    await _subscription?.cancel();
    _subscription = null;
    developer.log('Tracking Stopped (foreground service, timeout: $isTimeout)',
        name: 'LocationTaskHandler');
  }

  /// Filters a raw position and, when valid, persists it and reports back.
  Future<void> _onPosition(Position position) async {
    developer.log(
      'Location Received: ${position.latitude}, ${position.longitude} '
      '(acc: ${position.accuracy.toStringAsFixed(1)}m)',
      name: 'LocationTaskHandler',
    );

    final LocationValidation validation = _distanceService.validate(position);
    if (!validation.isValid) return;

    final LocationModel location = LocationModel.fromPosition(
      position,
      segmentDistance: validation.segmentDistance,
    );

    final int id = await _repository.insertLocation(location);
    if (id == -1) {
      FlutterForegroundTask.sendDataToMain(<String, dynamic>{
        'error': 'Failed to save location to database.',
      });
      return;
    }

    final double total = _distanceService.totalDistance;
    developer.log('Location Saved: $location', name: 'LocationTaskHandler');

    // Keep the ongoing notification in sync with the live distance.
    FlutterForegroundTask.updateService(
      notificationTitle: 'Tracking your route',
      notificationText: 'Distance travelled: ${_formatDistance(total)}',
    );

    // Notify the UI isolate. Only delivered while the app is alive; when the
    // app was killed the UI catches up by reloading from SQLite on launch.
    FlutterForegroundTask.sendDataToMain(<String, dynamic>{
      ...location.toMap(),
      'id': id,
      'totalDistance': total,
    });
  }

  void _onError(Object error) {
    developer.log('Position stream error: $error',
        name: 'LocationTaskHandler', error: error);
    FlutterForegroundTask.sendDataToMain(<String, dynamic>{
      'error': error.toString(),
    });
  }

  String _formatDistance(double meters) => meters >= 1000
      ? '${(meters / 1000).toStringAsFixed(2)} km'
      : '${meters.toStringAsFixed(0)} m';
}
