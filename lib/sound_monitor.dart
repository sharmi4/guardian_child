import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

/// Android-only bridge to [SoundForegroundService].
class SoundMonitor {
  static const MethodChannel _channel = MethodChannel('sound_monitor');

  static final _controller =
      StreamController<Map<String, dynamic>>.broadcast();

  static Stream<Map<String, dynamic>> get stream => _controller.stream;

  static void init() {
    if (!Platform.isAndroid) return;
    _channel.setMethodCallHandler((call) async {
      _controller.add(
        Map<String, dynamic>.from(call.arguments)
          ..['event'] = call.method,
      );
    });
  }

  static Future<void> start() async {
    if (!Platform.isAndroid) return;
    await _channel.invokeMethod('startSoundService');
  }

  static Future<void> stop() async {
    if (!Platform.isAndroid) return;
    await _channel.invokeMethod('stopSoundService');
  }
}
