import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sound_analysis_app/services/camera_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('background_video');
  final calls = <MethodCall>[];

  setUp(() {
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('startCamera uses the native background video channel on Android', () async {
    final service = CameraService(platformIsAndroid: true);

    await service.startCamera();

    expect(calls, hasLength(1));
    expect(calls.single.method, 'startBackgroundVideo');
    expect(service.isRecording, isTrue);
  });

  test('stopCamera uses the native background video channel on Android', () async {
    final service = CameraService(platformIsAndroid: true);

    await service.startCamera();
    await service.stopCamera();

    expect(calls, hasLength(2));
    expect(calls[0].method, 'startBackgroundVideo');
    expect(calls[1].method, 'stopBackgroundVideo');
    expect(service.isRecording, isFalse);
  });
}
