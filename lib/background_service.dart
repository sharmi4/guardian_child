import 'dart:async';
import 'dart:io';
import 'dart:convert';
import 'dart:ui';
import 'dart:math';

import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:flutter_background_service_android/flutter_background_service_android.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:path_provider/path_provider.dart';

import 'google_drive_service.dart';
import 'model/sound_db.dart';
import 'network/service/panic_monitor_service.dart';

/// Android-only background GPS worker (uses native panic monitor for video).
@pragma('vm:entry-point')
class BackgroundService {
  static Timer? _cleanupTimer;
  static final _service = FlutterBackgroundService();
  static StreamSubscription<AccelerometerEvent>? _accelerometerSub;

  static bool get _isAndroid => Platform.isAndroid;

  /// Call this from `main()` once at startup (Android only).
  @pragma('vm:entry-point')
  static Future<void> init() async {
    if (!_isAndroid) return;

    await _service.configure(
      androidConfiguration: AndroidConfiguration(
        onStart: _onStart,
        isForegroundMode: true,
        autoStart: false,
        notificationChannelId: 'guardian_angel_bg',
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
    if (!_isAndroid) return;
    FlutterBackgroundService().startService();
  }

  @pragma('vm:entry-point')
  static void stop() {
    if (!_isAndroid) return;
    FlutterBackgroundService().invoke('stopService');
  }

  @pragma('vm:entry-point')
  static void _onStart(ServiceInstance service) async {
    if (!_isAndroid) return;

    // Panic monitor is started once from main/home — not here (avoids duplicate native services)

    // Accelerometer-based phone-in-hand detection.
    // Process at a lower rate and only write state changes to SharedPreferences.
    final prefs = await SharedPreferences.getInstance();
    const int accelWindow = 10;
    final List<double> accelMagnitudes = [];
    bool isPhoneInHand = prefs.getBool('is_phone_in_hand') ?? false;
    DateTime lastAccelProcessAt = DateTime.fromMillisecondsSinceEpoch(0);

    _accelerometerSub?.cancel();
    _accelerometerSub = accelerometerEvents.listen((
      AccelerometerEvent event,
    ) async {
      final now = DateTime.now();
      if (now.difference(lastAccelProcessAt).inMilliseconds < 1000) {
        return;
      }
      lastAccelProcessAt = now;

      final mag = sqrt(
        event.x * event.x + event.y * event.y + event.z * event.z,
      );
      accelMagnitudes.add(mag);
      if (accelMagnitudes.length > accelWindow) accelMagnitudes.removeAt(0);

      if (accelMagnitudes.length == accelWindow) {
        final mean = accelMagnitudes.reduce((a, b) => a + b) / accelWindow;
        final variance =
            accelMagnitudes
                .map((v) => (v - mean) * (v - mean))
                .reduce((a, b) => a + b) /
            accelWindow;
        final stddev = sqrt(variance);
        final nextIsPhoneInHand = stddev > 0.2;
        if (nextIsPhoneInHand != isPhoneInHand) {
          isPhoneInHand = nextIsPhoneInHand;
          await prefs.setBool('is_phone_in_hand', isPhoneInHand);
        }
      }
    });
    DartPluginRegistrant.ensureInitialized();

    if (service is AndroidServiceInstance) {
      service.setAsForegroundService();
    }

    service.on('stopService').listen((_) async {
      await PanicMonitorService.stop();
      await _accelerometerSub?.cancel();
      _accelerometerSub = null;
      service.stopSelf();
    });

    // Removed automatic audio recording/upload. Recording will only be started manually or via remote/Firebase trigger.

    // Store previous position and time for speed calculation
    Position? prevPos;
    DateTime? prevTime;
    DateTime? lastUploadedAt;
    Position? lastUploadedPos;
    bool isGpsLoopBusy = false;

    Timer.periodic(const Duration(seconds: 15), (timer) async {
      if (!(await FlutterBackgroundService().isRunning())) {
        timer.cancel();
        return;
      }

      if (isGpsLoopBusy) {
        return;
      }
      isGpsLoopBusy = true;

      try {
        if (!await Geolocator.isLocationServiceEnabled()) return;

        LocationPermission permission = await Geolocator.checkPermission();
        if (permission == LocationPermission.denied) {
          permission = await Geolocator.requestPermission();
        }
        if (permission == LocationPermission.denied ||
            permission == LocationPermission.deniedForever) {
          return;
        }

        final isPhoneInHandNow = prefs.getBool('is_phone_in_hand') ?? false;
        final pos = await Geolocator.getCurrentPosition(
          desiredAccuracy:
              isPhoneInHandNow
                  ? LocationAccuracy.high
                  : LocationAccuracy.medium,
        );
        final now = DateTime.now();

        double speed = 0.0;
        if (prevPos != null && prevTime != null) {
          final distance = Geolocator.distanceBetween(
            prevPos!.latitude,
            prevPos!.longitude,
            pos.latitude,
            pos.longitude,
          );
          final timeDiff = now.difference(prevTime!).inMilliseconds / 1000.0;
          if (timeDiff > 0) {
            speed = distance / timeDiff; // meters per second
          }
        }
        prevPos = pos;
        prevTime = now;

        final gps = {
          'latitude': pos.latitude,
          'longitude': pos.longitude,
          'time': now.toIso8601String(),
          'speed': speed,
        };

        await prefs.setString('saved_gps', jsonEncode(gps));
        await prefs.setDouble('current_speed', speed);
        // Only set running fast if phone is in hand
        const speedThreshold = 2.5;
        await prefs.setBool(
          'is_running_fast',
          isPhoneInHandNow && speed > speedThreshold,
        );

        final bool hasMovedEnoughForUpload =
            lastUploadedPos == null ||
            Geolocator.distanceBetween(
                  lastUploadedPos!.latitude,
                  lastUploadedPos!.longitude,
                  pos.latitude,
                  pos.longitude,
                ) >=
                25;
        final bool reachedMaxUploadGap =
            lastUploadedAt == null ||
            now.difference(lastUploadedAt!).inMinutes >= 2;

        if (!hasMovedEnoughForUpload && !reachedMaxUploadGap) {
          return;
        }

        try {
          final dir = await getApplicationDocumentsDirectory();
          final file = File(
            '${dir.path}/gps_${DateTime.now().millisecondsSinceEpoch}.json',
          );
          await file.writeAsString(jsonEncode(gps));

          final resp = await GoogleDriveService.upload(file);
          if (resp == null || resp.statusCode >= 300) {
            final q = prefs.getStringList('gps_queue') ?? [];
            q.add(jsonEncode(gps));
            await prefs.setStringList('gps_queue', q);
          } else {
            file.deleteSync();
            lastUploadedAt = now;
            lastUploadedPos = pos;
          }
        } catch (_) {}
      } finally {
        isGpsLoopBusy = false;
      }
    });

    // Start periodic cleanup every 10 minutes
    _cleanupTimer?.cancel();
    _cleanupTimer = Timer.periodic(const Duration(minutes: 10), (timer) async {
      try {
        await SoundDB.instance.deleteUploadedLogsAndFiles();
      } catch (_) {}
    });
  }

  @pragma('vm:entry-point')
  static bool _onIosBackground(ServiceInstance service) {
    DartPluginRegistrant.ensureInitialized();
    return true;
  }
}
