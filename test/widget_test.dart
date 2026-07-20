import 'package:flutter_test/flutter_test.dart';

import 'package:location_tracking/database/location_model.dart';

void main() {
  test('LocationModel toMap/fromMap round trip', () {
    const LocationModel original = LocationModel(
      latitude: 28.6139,
      longitude: 77.2090,
      accuracy: 12.5,
      speed: 4.2,
      heading: 180.0,
      altitude: 216.0,
      timestamp: '2026-07-17T10:15:00.000Z',
      segmentDistance: 55.3,
    );

    final LocationModel restored = LocationModel.fromMap(original.toMap());

    expect(restored.latitude, original.latitude);
    expect(restored.longitude, original.longitude);
    expect(restored.accuracy, original.accuracy);
    expect(restored.speed, original.speed);
    expect(restored.heading, original.heading);
    expect(restored.altitude, original.altitude);
    expect(restored.timestamp, original.timestamp);
    expect(restored.isSynced, 0);
    expect(restored.segmentDistance, original.segmentDistance);
  });
}
