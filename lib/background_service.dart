import 'dart:async';
import 'dart:io';
import 'dart:convert';
import 'dart:ui';

import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:flutter_background_service_android/flutter_background_service_android.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:path_provider/path_provider.dart';

import 'Notification Service.dart';
import 'sound_monitor.dart';
import 'google_drive_service.dart';

@pragma('vm:entry-point')
class BackgroundService {
  static final _service = FlutterBackgroundService();

  /// Call this from `main()` once at startup
  @pragma('vm:entry-point')
  static Future<void> init() async {
    await _service.configure(
      androidConfiguration: AndroidConfiguration(
        onStart: _onStart,
        isForegroundMode: true,
        autoStart: false,
        notificationChannelId: 'guardian_angel_fg',
        initialNotificationTitle: 'Guardian Angel',
        initialNotificationContent: 'Monitoring location',
        foregroundServiceNotificationId: 888,
      ),
      iosConfiguration: IosConfiguration(
        autoStart: false,
        onForeground: _onStart,
        onBackground: _onIosBackground,
      ),
    );
  }

  @pragma('vm:entry-point')
  static void startGps() {
    FlutterBackgroundService().startService();
  }

  @pragma('vm:entry-point')
  static void stop() {
    FlutterBackgroundService().invoke('stopService');
  }

  @pragma('vm:entry-point')
  static void _onStart(ServiceInstance service) {
    DartPluginRegistrant.ensureInitialized();

    if (service is AndroidServiceInstance) {
      service.setAsForegroundService();
    }

    service.on('stopService').listen((_) {
      service.stopSelf();
    });

    SoundMonitor.stream.listen((event) async {
      final filePath = event['path'];
      if (filePath != null) {
        final file = File(filePath);
        await GoogleDriveService.upload(file);
        NotificationService.show('Sound Event', 'Saved & uploaded');
      }
    });

    Timer.periodic(const Duration(seconds: 1), (timer) async {
      if (!(await FlutterBackgroundService().isRunning())) {
        timer.cancel();
        return;
      }

      if (!await Geolocator.isLocationServiceEnabled()) return;

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return;
      }

      final pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );

      final gps = {
        'latitude': pos.latitude,
        'longitude': pos.longitude,
        'time': DateTime.now().toIso8601String(),
      };

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('saved_gps', jsonEncode(gps));

      try {
        final dir = await getApplicationDocumentsDirectory();
        final file = File(
            '${dir.path}/gps_${DateTime.now().millisecondsSinceEpoch}.json');
        await file.writeAsString(jsonEncode(gps));

        final resp = await GoogleDriveService.upload(file);
        if (resp == null || resp.statusCode! >= 300) {
          final q = prefs.getStringList('gps_queue') ?? [];
          q.add(jsonEncode(gps));
          await prefs.setStringList('gps_queue', q);
        } else {
          file.deleteSync();
        }
      } catch (_) {}
    });
  }

  @pragma('vm:entry-point')
  static bool _onIosBackground(ServiceInstance service) {
    DartPluginRegistrant.ensureInitialized();
    return true;
  }
}
