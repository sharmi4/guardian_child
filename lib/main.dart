// import 'dart:async';
// import 'dart:io';
// import 'package:flutter/material.dart';
// import 'package:google_sign_in/google_sign_in.dart';
// import 'package:http/http.dart' as http;
// import 'package:http_parser/http_parser.dart';
// import 'package:path/path.dart' as p;
// import 'package:permission_handler/permission_handler.dart';
// import 'sound_monitor.dart';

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


import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:sound_analysis_app/sound_monitor.dart';
import 'package:sound_analysis_app/background_service.dart';
import 'package:sound_analysis_app/Notification Service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sound_analysis_app/screens/splash/splash_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Request basic permissions used by app
  await Permission.microphone.request();
  await Permission.locationWhenInUse.request();
  await Permission.notification.request();

  // Init services
  await NotificationService.init();
  await BackgroundService.init();
  SoundMonitor.init();

  // Auto-start GPS worker if previously enabled
  final prefs = await SharedPreferences.getInstance();
  final started = prefs.getBool('gps_on') ?? false;
  if (started) {
    BackgroundService.startGps();
  }

  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return GetMaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Guardian Angel',
      home: SplashScreen(),
    );
  }
}
