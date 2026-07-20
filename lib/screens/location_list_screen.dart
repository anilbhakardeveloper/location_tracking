import 'package:flutter/material.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';

import '../controller/location_controller.dart';
import '../database/location_model.dart';
import 'reliability_setup_screen.dart';

/// Shows the total travelled distance, tracking controls and the list of
/// stored locations.
class LocationListScreen extends StatelessWidget {
  const LocationListScreen({super.key});

  static final DateFormat _timeFormat = DateFormat('dd MMM yyyy, HH:mm:ss');

  @override
  Widget build(BuildContext context) {
    final LocationController controller = Get.find<LocationController>();

    // WithForegroundTask minimizes (instead of closing) the app on back
    // press while the service is running, so tracking keeps going.
    return WithForegroundTask(
      child: Scaffold(
        appBar: AppBar(
        title: const Text('Location Tracking'),
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
        actions: [
          IconButton(
            tooltip: 'Reliability setup',
            icon: const Icon(Icons.shield_outlined),
            onPressed: () => Get.to(() => const ReliabilitySetupScreen()),
          ),
          IconButton(
            tooltip: 'Clear database',
            icon: const Icon(Icons.delete_outline),
            onPressed: () => _confirmClear(context, controller),
          ),
        ],
      ),
      body: Column(
        children: [
          _TotalDistanceHeader(controller: controller),
          _ErrorBanner(controller: controller),
          Expanded(
            child: Obx(() {
              if (controller.locations.isEmpty) {
                return const Center(
                  child: Text(
                    'No locations recorded yet.\nStart tracking to collect points.',
                    textAlign: TextAlign.center,
                  ),
                );
              }
              return ListView.builder(
                itemCount: controller.locations.length,
                itemBuilder: (context, index) =>
                    _LocationTile(location: controller.locations[index]),
              );
            }),
          ),
        ],
      ),
      floatingActionButton: Obx(
        () => FloatingActionButton.extended(
          onPressed: controller.isTracking.value
              ? controller.stopTracking
              : controller.startTracking,
          backgroundColor:
              controller.isTracking.value ? Colors.red : Colors.green,
          foregroundColor: Colors.white,
          icon: Icon(
            controller.isTracking.value ? Icons.stop : Icons.play_arrow,
          ),
          label: Text(
            controller.isTracking.value ? 'Stop Tracking' : 'Start Tracking',
          ),
        ),
      ),
      ),
    );
  }

  Future<void> _confirmClear(
    BuildContext context,
    LocationController controller,
  ) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear database?'),
        content: const Text(
            'This deletes all stored locations and resets the total distance.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await controller.clearDatabase();
    }
  }
}

/// Card at the top showing the total travelled distance and tracking status.
class _TotalDistanceHeader extends StatelessWidget {
  final LocationController controller;

  const _TotalDistanceHeader({required this.controller});

  String _formatDistance(double meters) {
    if (meters >= 1000) {
      return '${(meters / 1000).toStringAsFixed(2)} km';
    }
    return '${meters.toStringAsFixed(0)} m';
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.all(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 20),
        child: Obx(
          () => Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Total Distance',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _formatDistance(controller.totalDistance.value),
                    style: Theme.of(context)
                        .textTheme
                        .headlineMedium
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              Chip(
                avatar: Icon(
                  controller.isTracking.value
                      ? Icons.gps_fixed
                      : Icons.gps_off,
                  size: 18,
                  color:
                      controller.isTracking.value ? Colors.green : Colors.grey,
                ),
                label: Text(
                  controller.isTracking.value ? 'Tracking' : 'Idle',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Dismissible banner shown when the controller reports an error.
class _ErrorBanner extends StatelessWidget {
  final LocationController controller;

  const _ErrorBanner({required this.controller});

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      if (controller.errorMessage.value.isEmpty) {
        return const SizedBox.shrink();
      }
      return Container(
        width: double.infinity,
        margin: const EdgeInsets.symmetric(horizontal: 12),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.red.shade50,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Colors.red.shade200),
        ),
        child: Row(
          children: [
            Icon(Icons.error_outline, color: Colors.red.shade700),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                controller.errorMessage.value,
                style: TextStyle(color: Colors.red.shade700),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.close, size: 18),
              onPressed: () => controller.errorMessage.value = '',
            ),
          ],
        ),
      );
    });
  }
}

/// One stored location entry with all its recorded attributes.
class _LocationTile extends StatelessWidget {
  final LocationModel location;

  const _LocationTile({required this.location});

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '${location.latitude.toStringAsFixed(6)}, '
                  '${location.longitude.toStringAsFixed(6)}',
                  style: Theme.of(context)
                      .textTheme
                      .titleSmall
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
                Text(
                  '+${location.segmentDistance.toStringAsFixed(1)} m',
                  style: TextStyle(
                    color: Colors.green.shade700,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 16,
              runSpacing: 4,
              children: [
                _detail(Icons.my_location,
                    'Accuracy ${location.accuracy.toStringAsFixed(1)} m'),
                _detail(Icons.speed,
                    'Speed ${location.speedKmh.toStringAsFixed(1)} km/h'),
                _detail(Icons.explore,
                    'Heading ${location.heading.toStringAsFixed(0)}°'),
                _detail(Icons.terrain,
                    'Altitude ${location.altitude.toStringAsFixed(1)} m'),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              LocationListScreen._timeFormat.format(location.localTime),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }

  Widget _detail(IconData icon, String text) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: Colors.grey),
        const SizedBox(width: 4),
        Text(text, style: const TextStyle(fontSize: 12)),
      ],
    );
  }
}
