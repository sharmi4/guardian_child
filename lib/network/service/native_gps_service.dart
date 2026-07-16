import 'dart:io';

import 'package:flutter/services.dart';

/// Android-only [LocationForegroundService] bridge (optional; panic monitor handles GPS).
class NativeGpsService {
  static const MethodChannel _channel =
      MethodChannel('gps_service');

  static Future<void> start() async {
    if (!Platform.isAndroid) return;
    await _channel.invokeMethod('startGps');
  }

  static Future<void> stop() async {
    if (!Platform.isAndroid) return;
    await _channel.invokeMethod('stopGps'); 
  }
}
