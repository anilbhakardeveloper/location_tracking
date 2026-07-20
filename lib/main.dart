import 'package:flutter/material.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:get/get.dart';

import 'controller/location_controller.dart';
import 'screens/location_list_screen.dart';
import 'services/location_service.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  // Port used to receive data from the background service isolate.
  FlutterForegroundTask.initCommunicationPort();

  // Configure the foreground service once at startup.
  LocationService().init();

  runApp(const LocationTrackingApp());
}

class LocationTrackingApp extends StatelessWidget {
  const LocationTrackingApp({super.key});

  @override
  Widget build(BuildContext context) {
    return GetMaterialApp(
      title: 'Location Tracking',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
        useMaterial3: true,
      ),
      initialBinding: BindingsBuilder(() {
        // permanent so the controller survives route changes and keeps
        // receiving updates from the background service.
        Get.put(LocationController(), permanent: true);
      }),
      home: const LocationListScreen(),
    );
  }
}
