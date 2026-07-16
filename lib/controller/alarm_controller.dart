import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:pedometer/pedometer.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:sound_analysis_app/sound_monitor.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum MotionState { idle, running, panic }

class AlarmController with ChangeNotifier {
  // Sensor streams
  StreamSubscription<AccelerometerEvent>? _accelSub;
  StreamSubscription<GyroscopeEvent>? _gyroSub;
  StreamSubscription<StepCount>? _stepSub;
  StreamSubscription<Map<String, dynamic>>? _noiseSub;

  // Notification
  final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();

  // State
  bool isRunning = false;
  bool isLoud = false;
  bool alarmRaised = false;
  bool isPanicMotion = false;
  bool isRunningMotion = false;
  double accelMagnitude = 0.0;
  double gyroMagnitude = 0.0;
  MotionState motionState = MotionState.idle;
  double decibel = 0.0;
  int stepCount = 0;

  // Thresholds
  static const double runningAccelThreshold = 15.0; // m/s^2 high movement
  static const double runningGyroThreshold = 2.0; // moderate rotation
  static const double panicAccelThreshold = 22.0; // very high spikes
  static const double panicGyroThreshold = 5.0; // rapid rotation
  static const double panicAccelSpikeDelta = 8.0; // sudden spike magnitude
  static const double loudDecibelThreshold = 85.0; // dB
  static const int runningStepFrequency = 2; // steps/sec

  DateTime? _lastStepTime;
  double _lastAccelMagnitude = 0.0;
  bool _highAccel = false;
  bool _panicAccel = false;
  SharedPreferences? _prefs;
  DateTime _lastAccelHandledAt = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastGyroHandledAt = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastRunningPersistAt = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastPanicPersistAt = DateTime.fromMillisecondsSinceEpoch(0);

  static const int sensorHandleIntervalMs = 250;
  static const Duration statePersistInterval = Duration(seconds: 5);

  Future<void> init() async {
    await _requestPermissions();
    await _initNotifications();
    _prefs = await SharedPreferences.getInstance();
    _listenSensors();
    _listenPedometer();
    _listenNoise();
  }

  Future<void> _requestPermissions() async {
    await Permission.activityRecognition.request();
    await Permission.microphone.request();
  }

  Future<void> _initNotifications() async {
    const AndroidInitializationSettings androidSettings =
        AndroidInitializationSettings('@mipmap/ic_launcher');
    const InitializationSettings initSettings = InitializationSettings(
      android: androidSettings,
    );
    await _notifications.initialize(initSettings);
  }

  void _listenSensors() {
    _accelSub = accelerometerEvents.listen((event) {
      final now = DateTime.now();
      if (now.difference(_lastAccelHandledAt).inMilliseconds <
          sensorHandleIntervalMs) {
        return;
      }
      _lastAccelHandledAt = now;

      accelMagnitude = sqrt(
        event.x * event.x + event.y * event.y + event.z * event.z,
      );
      final double accelDelta = (accelMagnitude - _lastAccelMagnitude).abs();
      _lastAccelMagnitude = accelMagnitude;
      _highAccel = accelMagnitude > runningAccelThreshold;
      _panicAccel =
          accelMagnitude >= panicAccelThreshold ||
          accelDelta >= panicAccelSpikeDelta;
      _updateMotionState();
      _checkAlarm();
      notifyListeners();
    });

    _gyroSub = gyroscopeEvents.listen((event) {
      final now = DateTime.now();
      if (now.difference(_lastGyroHandledAt).inMilliseconds <
          sensorHandleIntervalMs) {
        return;
      }
      _lastGyroHandledAt = now;

      gyroMagnitude = sqrt(
        event.x * event.x + event.y * event.y + event.z * event.z,
      );
      _updateMotionState();
      _checkAlarm();
      notifyListeners();
    });
  }

  void _listenPedometer() {
    _stepSub = Pedometer.stepCountStream.listen((StepCount event) {
      final now = DateTime.now();
      if (_lastStepTime != null) {
        final diff = now.difference(_lastStepTime!).inMilliseconds;
        if (diff > 0 && diff < 1000) {
          // Step frequency > 1 Hz
          isRunning = true;
        }
      }
      _lastStepTime = now;
      stepCount = event.steps;
      _checkAlarm();
      notifyListeners();
    });
  }

  void _listenNoise() {
    _noiseSub = SoundMonitor.stream.listen((event) {
      if (event['event'] == 'onSoundDetected' && event['db'] != null) {
        decibel = (event['db'] as num).toDouble();
        isLoud = decibel > loudDecibelThreshold;
        _checkAlarm();
        notifyListeners();
      }
    });
  }

  void _updateMotionState() {
    final bool runningMotion =
        _highAccel && gyroMagnitude >= runningGyroThreshold;
    final bool panicMotion = _panicAccel && gyroMagnitude >= panicGyroThreshold;

    if (panicMotion) {
      motionState = MotionState.panic;
    } else if (runningMotion) {
      motionState = MotionState.running;
    } else {
      motionState = MotionState.idle;
    }

    isRunning = motionState == MotionState.running;
    isRunningMotion = motionState == MotionState.running;
    isPanicMotion = motionState == MotionState.panic;
  }

  String get motionStateLabel {
    switch (motionState) {
      case MotionState.running:
        return 'Running';
      case MotionState.panic:
        return 'Panic / Struggle';
      case MotionState.idle:
        return 'Idle';
    }
  }

  void _checkAlarm() {
    // Persist recent running/panic timestamps so native monitor can
    // associate recorded video segments with Flutter-detected motion.
    final now = DateTime.now();

    if (isPanicMotion && isLoud) {
      if (now.difference(_lastPanicPersistAt) >= statePersistInterval) {
        final ts = now.millisecondsSinceEpoch.toString();
        _prefs?.setString('flutter.last_panic_ms', ts);
        _lastPanicPersistAt = now;
        print('🔔 Wrote flutter.last_panic_ms=$ts');
      }
    }

    if (isRunning && isLoud) {
      if (now.difference(_lastRunningPersistAt) >= statePersistInterval) {
        final ts = now.millisecondsSinceEpoch.toString();
        _prefs?.setString('flutter.last_running_ms', ts);
        _lastRunningPersistAt = now;
        print('🔔 Wrote flutter.last_running_ms=$ts');
      }
    }

    if (!alarmRaised && ((isRunning && isLoud) || (isPanicMotion && isLoud))) {
      _raiseAlarm();
    }
  }

  Future<void> _raiseAlarm() async {
    alarmRaised = true;
    const AndroidNotificationDetails androidDetails =
        AndroidNotificationDetails(
          'alarm_channel',
          'Alarm',
          importance: Importance.max,
          priority: Priority.high,
          playSound: true,
        );
    const NotificationDetails notificationDetails = NotificationDetails(
      android: androidDetails,
    );
    await _notifications.show(
      0,
      'Critical Situation Detected',
      'Motion and loud noise detected!',
      notificationDetails,
    );
  }

  @override
  void dispose() {
    _accelSub?.cancel();
    _gyroSub?.cancel();
    _stepSub?.cancel();
    _noiseSub?.cancel();
    super.dispose();
  }
}
