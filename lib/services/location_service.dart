import 'dart:developer' as developer;
import 'dart:io';

import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:geolocator/geolocator.dart';

import 'location_task_handler.dart';

/// Thrown when tracking cannot start (service disabled / permission denied).
class LocationServiceException implements Exception {
  final String message;
  const LocationServiceException(this.message);

  @override
  String toString() => message;
}

/// Controls the background location foreground-service.
///
/// The actual position stream runs inside the service isolate (see
/// [LocationTaskHandler]); this class only configures the service, handles
/// permissions and starts/stops it.
///
/// Android: continues with "While using the app" via a location-type
/// foreground service.
/// iOS: requires "Always" location permission plus UIBackgroundModes=location
/// to keep receiving GPS while backgrounded/locked.
///
/// Reliability features:
/// - `autoRunOnBoot`: resumes tracking after a device reboot (Android).
/// - `allowAutoRestart`: relaunches the service if the OS kills it.
/// - a persisted "intended" flag + [ensureTrackingIfIntended] act as a
///   watchdog that restarts tracking whenever the app is opened and the
///   service is unexpectedly not running.
class LocationService {
  static const int _serviceId = 256;
  static const String _channelId = 'location_tracking_service';

  /// Persisted flag recording whether the user wants tracking to be active.
  /// Survives process death so the watchdog can restart after an OS kill.
  static const String _intendedKey = 'is_tracking_intended';

  /// True while the foreground service is running.
  Future<bool> get isTracking => FlutterForegroundTask.isRunningService;

  /// Whether the user last asked for tracking to be on.
  Future<bool> get isTrackingIntended async =>
      await FlutterForegroundTask.getData<bool>(key: _intendedKey) ?? false;

  /// Configures the foreground service. Call once during app startup, before
  /// [startTracking].
  void init() {
    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: _channelId,
        channelName: 'Location Tracking',
        channelDescription:
            'Keeps recording your route while the app is in the background.',
        onlyAlertOnce: true,
      ),
      // Visible on iOS so the user can see tracking is active.
      iosNotificationOptions: const IOSNotificationOptions(
        showNotification: true,
        playSound: false,
      ),
      foregroundTaskOptions: ForegroundTaskOptions(
        // Updates are driven by the location stream, so no repeat timer.
        eventAction: ForegroundTaskEventAction.nothing(),
        // Resume tracking automatically after a device reboot (Android).
        autoRunOnBoot: true,
        autoRunOnMyPackageReplaced: true,
        // Relaunch the service if the system kills it.
        allowAutoRestart: true,
        allowWakeLock: true,
        allowWifiLock: true,
      ),
    );
  }

  /// Verifies location services, location permission and notification
  /// permission. Throws [LocationServiceException] when tracking is not
  /// possible.
  Future<void> _ensurePermissions() async {
    final bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      throw const LocationServiceException(
          'Location services (GPS) are disabled. Please enable them.');
    }

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        throw const LocationServiceException('Location permission denied.');
      }
    }
    if (permission == LocationPermission.deniedForever) {
      throw const LocationServiceException(
          'Location permission permanently denied. Enable it in app settings.');
    }

    // iOS: continuous background GPS requires Always. After When In Use is
    // granted, a second requestPermission() shows the Always upgrade prompt.
    if (Platform.isIOS && permission == LocationPermission.whileInUse) {
      permission = await Geolocator.requestPermission();
    }
    if (Platform.isIOS && permission != LocationPermission.always) {
      throw const LocationServiceException(
          'iOS requires "Always" location permission for background tracking. '
          'Open Settings > Location Tracking > Location > Always.');
    }

    // Android 13+ / iOS need notification permission for the ongoing
    // tracking notification.
    final NotificationPermission notif =
        await FlutterForegroundTask.checkNotificationPermission();
    if (notif != NotificationPermission.granted) {
      await FlutterForegroundTask.requestNotificationPermission();
    }

    // Helps the OS keep the service alive on aggressive battery managers.
    if (Platform.isAndroid &&
        !await FlutterForegroundTask.isIgnoringBatteryOptimizations) {
      await FlutterForegroundTask.requestIgnoreBatteryOptimization();
    }
  }

  /// Starts the background location foreground-service. Does nothing when it
  /// is already running.
  Future<void> startTracking() async {
    if (await isTracking) {
      developer.log('startTracking ignored: service already running',
          name: 'LocationService');
      return;
    }

    await _ensurePermissions();
    await FlutterForegroundTask.saveData(key: _intendedKey, value: true);
    await _startService();
    developer.log('Tracking Started', name: 'LocationService');
  }

  /// Stops the foreground service. Safe to call when not running.
  Future<void> stopTracking() async {
    await FlutterForegroundTask.saveData(key: _intendedKey, value: false);
    if (!await isTracking) return;
    await FlutterForegroundTask.stopService();
    developer.log('Tracking Stopped', name: 'LocationService');
  }

  /// Watchdog: if the user wants tracking on but the service is not running
  /// (e.g. the OS killed it), silently restart it — but only when permissions
  /// are already granted, so the user is never surprised by a prompt.
  Future<void> ensureTrackingIfIntended() async {
    if (!await isTrackingIntended) return;
    if (await isTracking) return;

    if (!await Geolocator.isLocationServiceEnabled()) return;
    final LocationPermission permission = await Geolocator.checkPermission();

    // iOS needs Always; Android accepts While In Use (foreground service).
    if (Platform.isIOS) {
      if (permission != LocationPermission.always) return;
    } else if (permission != LocationPermission.always &&
        permission != LocationPermission.whileInUse) {
      return;
    }

    developer.log('Watchdog: restarting stopped tracking service',
        name: 'LocationService');
    await _startService();
  }

  /// Starts (or restarts) the underlying foreground service.
  Future<void> _startService() async {
    final ServiceRequestResult result =
        await FlutterForegroundTask.startService(
      serviceId: _serviceId,
      serviceTypes: const [ForegroundServiceTypes.location],
      notificationTitle: 'Tracking your route',
      notificationText: 'Location tracking is active.',
      callback: startLocationCallback,
    );

    if (result is ServiceRequestFailure) {
      throw LocationServiceException(
          'Failed to start tracking service: ${result.error}');
    }
  }
}
