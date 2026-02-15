import 'dart:async';
import 'package:flutter/services.dart';

class SoundMonitor {
  static const MethodChannel _channel = MethodChannel('sound_monitor');

  static final _controller =
      StreamController<Map<String, dynamic>>.broadcast();

  static Stream<Map<String, dynamic>> get stream => _controller.stream;

  static void init() {
    _channel.setMethodCallHandler((call) async {
      _controller.add(
        Map<String, dynamic>.from(call.arguments)
          ..['event'] = call.method,
      );
    });
  }

  static Future<void> start() => _channel.invokeMethod('startSoundService');

  static Future<void> stop() => _channel.invokeMethod('stopSoundService');
}
