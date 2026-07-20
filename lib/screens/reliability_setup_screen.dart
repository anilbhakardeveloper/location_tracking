import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:geolocator/geolocator.dart';

/// Guides the user through the device settings required for reliable
/// background tracking.
///
/// The single most common reason tracking "stops even with permissions" is
/// aggressive battery management on Xiaomi/Oppo/Vivo/Huawei/Samsung devices.
/// This screen surfaces the exact toggles that keep the foreground service
/// alive and offers one-tap access to the settings the OS lets us open.
class ReliabilitySetupScreen extends StatefulWidget {
  const ReliabilitySetupScreen({super.key});

  @override
  State<ReliabilitySetupScreen> createState() => _ReliabilitySetupScreenState();
}

class _ReliabilitySetupScreenState extends State<ReliabilitySetupScreen> {
  bool _loading = true;

  bool _batteryUnrestricted = false;
  NotificationPermission _notification = NotificationPermission.denied;
  LocationPermission _locationPermission = LocationPermission.denied;
  bool _locationServiceEnabled = false;
  String _manufacturer = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);

    final bool battery = Platform.isAndroid
        ? await FlutterForegroundTask.isIgnoringBatteryOptimizations
        : true;
    final NotificationPermission notif =
        await FlutterForegroundTask.checkNotificationPermission();
    final LocationPermission locPerm = await Geolocator.checkPermission();
    final bool serviceEnabled = await Geolocator.isLocationServiceEnabled();

    String manufacturer = '';
    if (Platform.isAndroid) {
      final AndroidDeviceInfo info = await DeviceInfoPlugin().androidInfo;
      manufacturer = info.manufacturer.toLowerCase();
    }

    if (!mounted) return;
    setState(() {
      _batteryUnrestricted = battery;
      _notification = notif;
      _locationPermission = locPerm;
      _locationServiceEnabled = serviceEnabled;
      _manufacturer = manufacturer;
      _loading = false;
    });
  }

  bool get _locationGranted {
    if (Platform.isIOS) {
      // Continuous background GPS on iOS requires Always.
      return _locationPermission == LocationPermission.always;
    }
    return _locationPermission == LocationPermission.always ||
        _locationPermission == LocationPermission.whileInUse;
  }

  String get _locationOkText {
    if (_locationPermission == LocationPermission.always) {
      return 'Granted: Always';
    }
    return 'Granted: While using the app';
  }

  String get _locationProblemText {
    if (Platform.isIOS) {
      return 'iOS requires "Always" location permission for background tracking. '
          'Open Settings and set Location to Always.';
    }
    return 'Location permission is required. "While using the app" is enough '
        'on Android because tracking runs as a foreground service.';
  }

  Future<void> _requestBattery() async {
    await FlutterForegroundTask.requestIgnoreBatteryOptimization();
    await _load();
  }

  Future<void> _requestNotification() async {
    await FlutterForegroundTask.requestNotificationPermission();
    await _load();
  }

  Future<void> _openLocationSettings() async {
    await Geolocator.openAppSettings();
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Tracking Reliability Setup'),
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
        actions: [
          IconButton(
            tooltip: 'Re-check',
            icon: const Icon(Icons.refresh),
            onPressed: _load,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(12),
              children: [
                const _IntroCard(),
                _StatusCard(
                  title: 'Location permission',
                  ok: _locationGranted,
                  okText: _locationOkText,
                  problemText: _locationProblemText,
                  actionLabel: 'Open app settings',
                  onAction: _openLocationSettings,
                ),
                _StatusCard(
                  title: 'GPS / Location services',
                  ok: _locationServiceEnabled,
                  okText: 'Location services are on.',
                  problemText: 'Turn on device location (GPS).',
                  actionLabel: 'Open location settings',
                  onAction: () async {
                    await Geolocator.openLocationSettings();
                    await _load();
                  },
                ),
                _StatusCard(
                  title: 'Notifications',
                  ok: _notification == NotificationPermission.granted,
                  okText: 'Notifications allowed (needed for the '
                      'tracking notification).',
                  problemText:
                      'Allow notifications so the ongoing tracking notification '
                      'can be shown.',
                  actionLabel: 'Allow notifications',
                  onAction: _requestNotification,
                ),
                if (Platform.isAndroid)
                  _StatusCard(
                    title: 'Battery optimization',
                    ok: _batteryUnrestricted,
                    okText: 'App is exempt from battery optimization.',
                    problemText:
                        'Disable battery optimization so Android does not stop '
                        'tracking in the background.',
                    actionLabel: 'Disable battery optimization',
                    onAction: _requestBattery,
                  ),
                if (Platform.isAndroid)
                  _AutostartCard(steps: _autostartSteps()),
                if (Platform.isIOS) const _IosBackgroundCard(),
              ],
            ),
    );
  }

  /// Manufacturer-specific autostart / background-activity guidance. These
  /// toggles live in each OEM's own settings and cannot be changed
  /// programmatically, so we show precise steps instead.
  List<String> _autostartSteps() {
    final String m = _manufacturer;
    if (m.contains('xiaomi') || m.contains('redmi') || m.contains('poco')) {
      return const [
        'Open Settings > Apps > Manage apps > Location Tracking.',
        'Enable "Autostart".',
        'Open "Battery saver" for this app and set it to "No restrictions".',
        'In Recent apps, tap the app menu and "Lock" it so it is not cleared.',
      ];
    }
    if (m.contains('oppo') || m.contains('realme') || m.contains('oneplus')) {
      return const [
        'Open Settings > Battery > App battery management (or "App launch").',
        'Find Location Tracking and disable automatic management.',
        'Enable "Allow auto launch" and "Allow background activity".',
      ];
    }
    if (m.contains('vivo') || m.contains('iqoo')) {
      return const [
        'Open Settings > Battery > Background power consumption management.',
        'Allow high background power consumption for Location Tracking.',
        'Enable "Auto-start" for the app.',
      ];
    }
    if (m.contains('huawei') || m.contains('honor')) {
      return const [
        'Open Settings > Apps > Location Tracking > Power usage details.',
        'Set "Manage manually" and enable Auto-launch, Secondary launch, and '
            'Run in background.',
      ];
    }
    if (m.contains('samsung')) {
      return const [
        'Open Settings > Apps > Location Tracking > Battery.',
        'Set to "Unrestricted".',
        'In Settings > Battery > Background usage limits, make sure the app is '
            'NOT in "Sleeping"/"Deep sleeping" apps.',
      ];
    }
    return const [
      'Open Settings > Apps > Location Tracking.',
      'Allow background activity and disable any battery restrictions.',
      'If your phone has an "Auto-start" or "Auto-launch" setting, enable it.',
    ];
  }
}

class _IntroCard extends StatelessWidget {
  const _IntroCard();

  @override
  Widget build(BuildContext context) {
    final String message = Platform.isIOS
        ? 'For tracking to keep running in the background on iOS, set Location '
            'to "Always" and allow notifications. A blue status-bar indicator '
            'may appear while background location is active.'
        : 'For tracking to keep running in the background, please complete the '
            'steps below. On many phones, disabling battery optimization and '
            'enabling Auto-start are required — otherwise the system will stop '
            'tracking even after permissions are granted.';

    return Card(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Text(message),
      ),
    );
  }
}

class _StatusCard extends StatelessWidget {
  final String title;
  final bool ok;
  final String okText;
  final String problemText;
  final String actionLabel;
  final Future<void> Function() onAction;

  const _StatusCard({
    required this.title,
    required this.ok,
    required this.okText,
    required this.problemText,
    required this.actionLabel,
    required this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  ok ? Icons.check_circle : Icons.error,
                  color: ok ? Colors.green : Colors.orange,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(ok ? okText : problemText),
            if (!ok) ...[
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton(
                  onPressed: onAction,
                  child: Text(actionLabel),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _AutostartCard extends StatelessWidget {
  final List<String> steps;

  const _AutostartCard({required this.steps});

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.settings_suggest, color: Colors.blue),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Auto-start / background activity',
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              'These settings are controlled by your phone manufacturer and '
              'must be enabled manually:',
            ),
            const SizedBox(height: 12),
            for (int i = 0; i < steps.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text('${i + 1}. ${steps[i]}'),
              ),
          ],
        ),
      ),
    );
  }
}

/// iOS-specific guidance for Always permission and background location.
class _IosBackgroundCard extends StatelessWidget {
  const _IosBackgroundCard();

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.apple, color: Colors.blue),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'iOS background location',
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              'Unlike Android, iOS needs "Always" location permission for '
              'continuous field tracking:',
            ),
            const SizedBox(height: 12),
            const Text('1. Start Tracking once and choose "Allow While Using App".'),
            const SizedBox(height: 6),
            const Text(
                '2. When prompted again, choose "Change to Always Allow".'),
            const SizedBox(height: 6),
            const Text(
                '3. Or open Settings > Location Tracking > Location > Always.'),
            const SizedBox(height: 6),
            const Text(
                '4. Keep Precise Location turned on for accurate distance.'),
            const SizedBox(height: 12),
            Text(
              'Note: if the user force-closes the app from the app switcher, '
              'iOS may stop tracking until the app is opened again. '
              'Background + lock screen tracking still works with Always.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
