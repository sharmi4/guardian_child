import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:get/get.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:sound_analysis_app/controller/thread/thread_controller.dart';
import 'package:sound_analysis_app/sound_monitor.dart';

class DriveMonitorService {
  static final DriveMonitorService _instance = DriveMonitorService._internal();
  factory DriveMonitorService() => _instance;
  DriveMonitorService._internal();

  GoogleSignInAccount? _account;
  StreamSubscription<Map<String, dynamic>>? _sub;

  /// Set Google account
  void setAccount(GoogleSignInAccount account) {
    _account = account;
  }

  /// Start monitoring sound/video events
  void start() {
    // Try silent sign-in if we don't have an account yet
    if (_account == null) {
      try {
        final googleSignIn = GoogleSignIn(scopes: [
          'email',
          'profile',
          'https://www.googleapis.com/auth/drive.file',
        ]);

        googleSignIn.signInSilently().then((acct) {
          if (acct != null) {
            _account = acct;
            print('🔐 Silent Google sign-in succeeded: ${acct.email}');
          } else {
            print('⚠️ No Google account available silently; require interactive sign-in');
          }
        });
      } catch (e) {
        print('❌ Silent sign-in attempt failed: $e');
      }
    }

    if (!Get.isRegistered<ThreadController>()) {
      Get.put(ThreadController(), permanent: true);
    }

    _sub?.cancel();

    _sub = SoundMonitor.stream.listen((event) async {
      final String? path = event['path'];
      final String? eventType = event['event'];

      if (path == null || eventType == null) return;

      final file = File(path);
      if (!file.existsSync()) {
        print("❌ File not found: $path");
        return;
      }

      print("📂 File path: ${file.path}");
      print("📦 File size: ${file.lengthSync()} bytes");

      String mime;
      String threadType;

      if (eventType == 'onSoundDetected') {
        mime = 'audio/m4a';
        threadType = 'voice';
      } else if (eventType == 'onVideoRecorded') {
        mime = 'video/mp4';
        threadType = 'video';
      } else {
        return;
      }

      await _processFile(file: file, mime: mime, threadType: threadType);
    });

    SoundMonitor.start();
    print("✅ Drive monitoring started");

    // If any videos were queued by native code while Flutter channel was unavailable,
    // process them now. We'll attempt processing even if silent sign-in hasn't completed;
    // _processFile/_uploadToDrive will fail if no account and files will remain queued.
    processPendingQueuedVideos();
  }

  void stop() {
    _sub?.cancel();
    SoundMonitor.stop();
  }

  /// Upload + call Thread API
  Future<void> _processFile({
    required File file,
    required String mime,
    required String threadType,
  }) async {
    final uploaded = await _uploadToDrive(file, mime);
    if (!uploaded) {
      print("❌ Drive upload failed: ${file.path}");
      return;
    }

    final controller = Get.find<ThreadController>();
    await controller.uploadThread(file: file, type: threadType);
    print("✅ Thread API called for ${file.path}");
  }

  /// Read any pending video paths written by native code and process them.
  Future<void> processPendingQueuedVideos() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final pending = prefs.getString('pending_videos') ?? '';
      if (pending.isEmpty) return;
      final paths = pending.split('|').where((s) => s.isNotEmpty).toList();

      final remaining = <String>[];

      for (final pth in paths) {
        final f = File(pth);
        if (!f.existsSync()) {
          print('❌ Pending file not found: $pth');
          continue;
        }
        print('🔁 Processing queued video: $pth');

        try {
          await _processFile(file: f, mime: 'video/mp4', threadType: 'video');
        } catch (e) {
          print('❌ Error processing queued video $pth: $e');
          remaining.add(pth);
        }
      }

      // Save remaining files back to prefs
      if (remaining.isNotEmpty) {
        final updated = remaining.join('|');
        await prefs.setString('pending_videos', updated);
        print('🔁 Re-queued ${remaining.length} pending video(s)');
      } else {
        await prefs.remove('pending_videos');
      }
    } catch (e, st) {
      print('❌ processPendingQueuedVideos error: $e');
      print(st);
    }
  }

  /// Upload file to Drive
  Future<bool> _uploadToDrive(File file, String mime) async {
    if (_account == null) return false;

    try {
      final auth = await _account!.authentication;
      final token = auth.accessToken!;
      final fileName = p.basename(file.path);

      if (file.lengthSync() < 5 * 1024 * 1024) {
        // Small file: multipart
        return _multipartUpload(file, mime, fileName, token);
      } else {
        // Large file: resumable
        return _resumableUpload(file, mime, fileName, token);
      }
    } catch (e) {
      print("❌ Drive auth/upload error: $e");
      return false;
    }
  }

  /// Multipart upload (small files)
  Future<bool> _multipartUpload(
      File file, String mime, String fileName, String token) async {
    try {
      final uri = Uri.parse(
          'https://www.googleapis.com/upload/drive/v3/files?uploadType=multipart');

      // multipart/related body — build as bytes to avoid corrupting binary (MP4)
      final boundary = 'flutter-drive-boundary-${DateTime.now().millisecondsSinceEpoch}';
      final bytesBuilder = BytesBuilder();
      void writeString(String s) => bytesBuilder.add(utf8.encode(s));

      // Metadata part
      writeString('--$boundary\r\n');
      writeString('Content-Type: application/json; charset=UTF-8\r\n\r\n');
      writeString(jsonEncode({'name': fileName, 'mimeType': mime}));
      writeString('\r\n');

      // File part
      writeString('--$boundary\r\n');
      writeString('Content-Type: $mime\r\n\r\n');
      bytesBuilder.add(await file.readAsBytes());
      writeString('\r\n');

      // Closing boundary
      writeString('--$boundary--\r\n');

      final bodyBytes = bytesBuilder.toBytes();

      final response = await http.post(
        uri,
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'multipart/related; boundary=$boundary',
          'Content-Length': bodyBytes.length.toString(),
        },
        body: bodyBytes,
      );

      print("📡 Drive multipart status: ${response.statusCode}");
      print("📡 Drive body: ${response.body}");

      return response.statusCode == 200 || response.statusCode == 201;
    } catch (e) {
      print("❌ Multipart upload error: $e");
      return false;
    }
  }

  /// Resumable upload (large files like video)
  Future<bool> _resumableUpload(
      File file, String mime, String fileName, String token) async {
    try {
      // Step 1: initiate upload session
      final initUri = Uri.parse(
          'https://www.googleapis.com/upload/drive/v3/files?uploadType=resumable');

      final initResponse = await http.post(initUri,
          headers: {
            'Authorization': 'Bearer $token',
            'X-Upload-Content-Type': mime,
            'Content-Type': 'application/json; charset=UTF-8',
          },
          body: jsonEncode({'name': fileName, 'mimeType': mime}));

      if (initResponse.statusCode != 200 && initResponse.statusCode != 201) {
        print("❌ Failed to start resumable upload: ${initResponse.body}");
        return false;
      }

      final uploadUri = initResponse.headers['location'];
      if (uploadUri == null) {
        print("❌ No upload location returned");
        return false;
      }

      // Step 2: upload file
      final bytes = await file.readAsBytes();
      final uploadResponse = await http.put(Uri.parse(uploadUri),
          headers: {
            'Content-Length': bytes.length.toString(),
            'Content-Type': mime,
          },
          body: bytes);

      print("📡 Resumable status: ${uploadResponse.statusCode}");
      print("📡 Resumable body: ${uploadResponse.body}");

      return uploadResponse.statusCode == 200 || uploadResponse.statusCode == 201;
    } catch (e) {
      print("❌ Resumable upload error: $e");
      return false;
    }
  }
}
