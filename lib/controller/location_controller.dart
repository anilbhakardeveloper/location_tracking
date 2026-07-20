import 'dart:developer' as developer;

import 'package:flutter/widgets.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:get/get.dart';

import '../database/location_model.dart';
import '../database/location_repository.dart';
import '../services/location_service.dart';

/// GetX controller exposing reactive tracking state to the UI.
///
/// Filtering and persistence happen in the background service isolate
/// ([LocationTaskHandler]); this controller only starts/stops that service
/// and mirrors its results:
/// - live, via data pushed from the service isolate while the app is alive;
/// - after a background/kill gap, by reloading from SQLite on resume/launch.
class LocationController extends GetxController with WidgetsBindingObserver {
  final LocationService _locationService;
  final LocationRepository _repository;

  LocationController({
    LocationService? locationService,
    LocationRepository? repository,
  })  : _locationService = locationService ?? LocationService(),
        _repository = repository ?? LocationRepository();

  /// Stored locations, newest first.
  final RxList<LocationModel> locations = <LocationModel>[].obs;

  /// Total travelled distance in meters.
  final RxDouble totalDistance = 0.0.obs;

  /// Whether the foreground service is currently running.
  final RxBool isTracking = false.obs;

  /// User-facing error message; empty when everything is fine.
  final RxString errorMessage = ''.obs;

  @override
  void onInit() {
    super.onInit();
    WidgetsBinding.instance.addObserver(this);
    FlutterForegroundTask.addTaskDataCallback(_onReceiveTaskData);
    _syncState();
  }

  @override
  void onClose() {
    FlutterForegroundTask.removeTaskDataCallback(_onReceiveTaskData);
    WidgetsBinding.instance.removeObserver(this);
    super.onClose();
  }

  /// When the app returns to the foreground: restart tracking if the OS had
  /// killed it (watchdog), then reload so the list reflects everything
  /// recorded while it was backgrounded.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _syncState();
    }
  }

  /// Runs the watchdog, then refreshes the list, total distance and tracking
  /// flag from disk/service.
  Future<void> _syncState() async {
    await _locationService.ensureTrackingIfIntended();
    await loadLocations();
    isTracking.value = await _locationService.isTracking;
  }

  /// Starts background location tracking.
  Future<void> startTracking() async {
    if (isTracking.value) return;
    errorMessage.value = '';

    try {
      await _locationService.startTracking();
      isTracking.value = true;
      developer.log('Tracking Started', name: 'LocationController');
    } on LocationServiceException catch (e) {
      errorMessage.value = e.message;
      developer.log('Cannot start tracking: ${e.message}',
          name: 'LocationController');
    } catch (e) {
      errorMessage.value = 'Failed to start tracking: $e';
      developer.log('Unexpected error starting tracking: $e',
          name: 'LocationController', error: e);
    }
  }

  /// Stops background location tracking.
  Future<void> stopTracking() async {
    await _locationService.stopTracking();
    isTracking.value = false;
    developer.log('Tracking Stopped', name: 'LocationController');
  }

  /// Reloads the stored locations and total distance from SQLite.
  Future<void> loadLocations() async {
    locations.assignAll(await _repository.getAllLocations());
    totalDistance.value = await _repository.getTotalDistance();
  }

  /// Stops tracking, deletes all stored locations and resets state.
  Future<void> clearDatabase() async {
    await stopTracking();
    await _repository.deleteAllLocations();
    locations.clear();
    totalDistance.value = 0;
    developer.log('Database cleared', name: 'LocationController');
  }

  /// Receives data pushed from the background service isolate.
  void _onReceiveTaskData(Object data) {
    if (data is! Map) return;
    final Map<String, dynamic> map = Map<String, dynamic>.from(data);

    final Object? error = map['error'];
    if (error != null) {
      errorMessage.value = error.toString();
      return;
    }

    final LocationModel location = LocationModel.fromMap(map);
    locations.insert(0, location);
    totalDistance.value = (map['totalDistance'] as num?)?.toDouble() ??
        totalDistance.value + location.segmentDistance;
    developer.log('Location Saved (received in UI): $location',
        name: 'LocationController');
  }
}
