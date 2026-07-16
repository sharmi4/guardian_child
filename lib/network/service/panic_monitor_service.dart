import 'dart:io';

import 'package:flutter/services.dart';

/// Android-only native foreground service: GPS → 1s video clips → panic → Drive queue.
class PanicMonitorService {
  static const MethodChannel _channel = MethodChannel('panic_monitor');

  static Future<void> start() async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod('startPanicMonitor');
    } catch (e) {
      // ignore: avoid_print
      print('PanicMonitorService.start failed: $e');
    }
  }

  static Future<void> stop() async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod('stopPanicMonitor');
    } catch (e) {
      // ignore: avoid_print
      print('PanicMonitorService.stop failed: $e');
    }
  }
}
