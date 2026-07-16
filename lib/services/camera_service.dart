import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class CameraService {
  static final CameraService instance = CameraService._internal();

  CameraService._internal()
      : _platformIsAndroid = Platform.isAndroid;

  CameraService({bool? platformIsAndroid}) : _platformIsAndroid = platformIsAndroid ?? Platform.isAndroid;

  static const MethodChannel _channel = MethodChannel('background_video');

  final bool _platformIsAndroid;
  bool isRecording = false;

  Future<void> startCamera() async {
    if (isRecording) return;

    try {
      if (_platformIsAndroid) {
        await _channel.invokeMethod('startBackgroundVideo');
      } else {
        throw UnsupportedError('Video recording is only supported on Android');
      }

      isRecording = true;
      debugPrint('Camera Started');
    } catch (e) {
      isRecording = false;
      debugPrint('Camera start error: $e');
    }
  }

  Future<void> stopCamera() async {
    if (!isRecording) return;

    try {
      if (_platformIsAndroid) {
        await _channel.invokeMethod('stopBackgroundVideo');
      }

      isRecording = false;
      debugPrint('Camera Stopped');
    } catch (e) {
      debugPrint('Camera stop error: $e');
    }
  }
}
