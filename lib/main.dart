import 'package:flutter/services.dart';
import 'dart:async';
import 'dart:io';
import 'dart:convert';
import 'gps_service.dart';
import 'google_drive_service.dart';

// void main() async {
//   WidgetsFlutterBinding.ensureInitialized();

//   await Permission.microphone.request();
//   await Permission.notification.request();

//   SoundMonitor.init();
//   runApp(const MyApp());
// }

// class MyApp extends StatefulWidget {
//   const MyApp({super.key});
//   @override
//   State<MyApp> createState() => _MyAppState();
// }

// class _MyAppState extends State<MyApp> {
//   final GoogleSignIn googleSignIn = GoogleSignIn(
//     scopes: ['https://www.googleapis.com/auth/drive.file'],
//   );

//   GoogleSignInAccount? account;
//   StreamSubscription<Map<String, dynamic>>? sub;

//   @override
//   void initState() {
//     super.initState();

//     sub = SoundMonitor.stream.listen((event) async {
//   if (account == null) return;

//   final file = File(event['path']);
//   if (!file.existsSync()) return;

//   if (event['event'] == 'onSoundDetected') {
//     await uploadToDrive(file, 'audio/3gpp');
//     print('✅ Audio uploaded: ${file.path}');
//   }

//   if (event['event'] == 'onVideoRecorded') {
//     await uploadToDrive(file, 'video/mp4');
//     print('🎥 Video uploaded: ${file.path}');
//   }
// });

//   }

//   Future<void> signIn() async {
//     try {
//       account = await googleSignIn.signIn();
//       setState(() {});
//     } catch (e) {
//       debugPrint('❌ Google Sign-In failed: $e');
//     }
//   }

//   Future<void> uploadToDrive(File file, String mime) async {
//     final auth = await account!.authentication;
//     final fileName = p.basename(file.path);

//     final uri = Uri.parse(
//       'https://www.googleapis.com/upload/drive/v3/files?uploadType=multipart',
//     );

//     final request = http.MultipartRequest('POST', uri);
//     request.headers['Authorization'] = 'Bearer ${auth.accessToken}';

//     // Metadata
//     request.files.add(
//       http.MultipartFile.fromString(
//         'metadata',
//         '{"name":"$fileName"}',
//         contentType: MediaType('application', 'json'),
//       ),
//     );

//     // File
//     request.files.add(
//       await http.MultipartFile.fromPath(
//         'file',
//         file.path,
//         contentType: MediaType.parse(mime),
//       ),
//     );

//     final response = await request.send();

//     if (response.statusCode == 200) {
//       debugPrint('☁️ Upload success: $fileName');
//     } else {
//       debugPrint('❌ Upload failed: ${response.statusCode}');
//     }
//   }

//   @override
//   void dispose() {
//     sub?.cancel();
//     super.dispose();
//   }

//   @override
//   Widget build(BuildContext context) {
//     return MaterialApp(
//       home: Scaffold(
//         appBar: AppBar(title: const Text("Sound Monitor")),
//         body: Padding(
//           padding: const EdgeInsets.all(20),
//           child: Column(
//             crossAxisAlignment: CrossAxisAlignment.stretch,
//             children: [
//               ElevatedButton(
//                 onPressed: signIn,
//                 child: Text(
//                   account == null
//                       ? "Google Sign In"
//                       : "Signed in: ${account!.email}",
//                 ),
//               ),
//               const SizedBox(height: 20),
//               ElevatedButton(
//                 onPressed: SoundMonitor.start,
//                 child: const Text("Start Monitoring"),
//               ),
//               const SizedBox(height: 10),
//               ElevatedButton(
//                 onPressed: SoundMonitor.stop,
//                 child: const Text("Stop Monitoring"),
//               ),
//             ],
//           ),
//         ),
//       ),
//     );
//   }
// }

import 'dart:io';

import 'package:battery_plus/battery_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:sound_analysis_app/sound_monitor.dart';
import 'package:sound_analysis_app/background_service.dart';
import 'package:sound_analysis_app/Notification Service.dart';
import 'package:sound_analysis_app/screens/splash/splash_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // This app targets Android only (native panic monitor, foreground services).
  if (!Platform.isAndroid) {
    debugPrint('Guardian Angel Child supports Android only.');
    runApp(const MyApp());
    return;
  }

  await Permission.microphone.request();
  await Permission.camera.request();
  await Permission.storage.request();
  await Permission.notification.request();
  await Permission.locationWhenInUse.request();
  await Permission.locationAlways.request();
  await Permission.ignoreBatteryOptimizations.request();

  await NotificationService.init();
  await BackgroundService.init();
  SoundMonitor.init();

  // GPS / panic monitor starts only from Home screen toggle (avoids crash on cold launch)

  runApp(const MyApp());
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  // Platform channel for background video recording (Android native integration required)
  static const MethodChannel _videoChannel = MethodChannel('background_video');

  Future<void> startBackgroundVideo() async {
    try {
      await _videoChannel.invokeMethod('startBackgroundVideo');
    } catch (e) {
      debugPrint('Failed to start background video: $e');
    }
  }

  Future<void> stopBackgroundVideo() async {
    try {
      await _videoChannel.invokeMethod('stopBackgroundVideo');
    } catch (e) {
      debugPrint('Failed to stop background video: $e');
    }
  }

  // Manual recording logic is kept for future use, but not exposed in the UI.
  void _showStatusPopup(String status) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(status)));
  }

  Future<void> startManualRecording() async {
    await SoundMonitor.start();
    setState(() => _isRecording = true);
    _showStatusPopup('Audio recording started in background');
  }

  Future<void> stopManualRecording() async {
    await SoundMonitor.stop();
    setState(() => _isRecording = false);
    _showStatusPopup('Audio recording stopped');
  }

  bool _isRecording = false;
  final Battery _battery = Battery();
  bool _gpsUploadActive = false;
  @override
  void initState() {
    super.initState();
    _monitorBattery();
    _startPeriodicGpsUpload();
  }

  Future<void> _monitorBattery() async {
    final level = await _battery.batteryLevel;
    print('Current battery level: $level%');
    if (level < 60) {
      _showBatteryAlert();
      NotificationService.show('Battery Low', 'Battery level is below 60%');
    }
  }

  void _showBatteryAlert() {
    showDialog(
      context: context,
      builder:
          (context) => AlertDialog(
            title: const Text('Battery Low'),
            content: Text(
              'Battery level is below 60%. Please charge your device.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('OK'),
              ),
            ],
          ),
    );
  }

  void _startPeriodicGpsUpload() {
    if (_gpsUploadActive) return;
    _gpsUploadActive = true;
    Future.doWhile(() async {
      await Future.delayed(const Duration(seconds: 10));
      try {
        final position = await GpsService.getLocation();
        final now = DateTime.now();
        final gpsData = {
          'timestamp': now.toIso8601String(),
          'latitude': position.latitude,
          'longitude': position.longitude,
          'accuracy': position.accuracy,
          'altitude': position.altitude,
        };
        final file = await _writeGpsDataToFile(gpsData);
        await GoogleDriveService.upload(file);
        print('✅ GPS data uploaded: ${file.path}');
      } catch (e) {
        print('❌ GPS upload error: $e');
      }
      return _gpsUploadActive;
    });
  }

  Future<File> _writeGpsDataToFile(Map<String, dynamic> data) async {
    final dir = Directory.systemTemp;
    final file = File(
      '${dir.path}/gps_data_${DateTime.now().millisecondsSinceEpoch}.json',
    );
    await file.writeAsString(jsonEncode(data));
    return file;
  }

  @override
  Widget build(BuildContext context) {
    return GetMaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Guardian Angel',
      home: SplashScreen(),
    );
  }
}
