import 'package:permission_handler/permission_handler.dart';

class PermissionService {
  static Future<void> requestAll() async {
    await [
      Permission.camera,
      Permission.microphone,
      Permission.storage,
      Permission.notification,
      Permission.locationWhenInUse,
      Permission.locationAlways,
      Permission.activityRecognition,
      Permission.ignoreBatteryOptimizations,
    ].request();
  }
}
