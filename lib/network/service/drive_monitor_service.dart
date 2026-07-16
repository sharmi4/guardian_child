import 'dart:async';
import 'dart:io';

import 'package:get/get.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:sound_analysis_app/controller/thread/thread_controller.dart';
import 'package:sound_analysis_app/google_drive_service.dart';
import 'package:sound_analysis_app/network/service/native_gps_service.dart';
import 'package:sound_analysis_app/sound_monitor.dart';

class DriveMonitorService {
  static final DriveMonitorService _instance = DriveMonitorService._internal();

  factory DriveMonitorService() => _instance;

  DriveMonitorService._internal();

  GoogleSignInAccount? _account;

  StreamSubscription<Map<String, dynamic>>? _sub;
  Timer? _pendingVideoRetryTimer;
  bool _isPendingSweepRunning = false;

  // =========================================================
  // THRESHOLDS
  // =========================================================

  static const double voiceThreshold = 75.0;

  static const double speedThreshold = 2.5;

  // =========================================================
  // SET ACCOUNT
  // =========================================================

  void setAccount(GoogleSignInAccount account) {
    _account = account;
  }

  // =========================================================
  // START
  // =========================================================

  Future<void> start() async {
    await _silentLogin();
    await _cacheDriveTokenForNative();

    if (!Get.isRegistered<ThreadController>()) {
      Get.put(ThreadController(), permanent: true);
    }

    _sub?.cancel();

    _sub = SoundMonitor.stream.listen((event) async {
      try {
        await _handleEvent(event);
      } catch (e) {
        print("❌ EVENT ERROR: $e");
      }
    });

    SoundMonitor.start();

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('gps_on', true);
      await NativeGpsService.start();
      print("✅ Native background monitor start requested");
    } catch (e) {
      print("❌ Failed to request native background monitor start: $e");
    }

    print("✅ DriveMonitorService STARTED");

    await processPendingQueuedVideos();
    await _processNativeVideoDirectory();
    _startPendingVideoRetry();

    await retryFailedUploads();
  }

  Future<void> _cacheDriveTokenForNative() async {
    try {
      final account = _account;
      if (account == null) {
        print("⚠️ No Google account signed in");
        return;
      }

      final auth = await account.authentication;
      final token = auth.accessToken;

      if (token == null || token.isEmpty) {
        print(
          "⚠️ No Drive access token available to cache for native uploader",
        );
        return;
      }

      final prefs = await SharedPreferences.getInstance();
      // Save with both prefixes for compatibility
      await prefs.setString('drive_token', token);
      await prefs.setString('flutter.drive_token', token);

      print("✅ Cached Drive token for native background uploader");
      print("🔑 Token length: ${token.length} chars");
    } catch (e) {
      print("❌ Failed to cache Drive token for native uploader: $e");
    }
  }

  // =========================================================
  // STOP
  // =========================================================

  void stop() {
    _sub?.cancel();
    _pendingVideoRetryTimer?.cancel();
    _pendingVideoRetryTimer = null;

    SoundMonitor.stop();

    print("🛑 DriveMonitorService STOPPED");
  }

  void _startPendingVideoRetry() {
    _pendingVideoRetryTimer?.cancel();
    _pendingVideoRetryTimer = Timer.periodic(const Duration(seconds: 30), (
      _,
    ) async {
      await processPendingQueuedVideos();
      await _processNativeVideoDirectory();
    });
  }

  Future<void> _processNativeVideoDirectory() async {
    if (_isPendingSweepRunning) return;
    _isPendingSweepRunning = true;
    try {
      final baseDir = await getExternalStorageDirectory();
      if (baseDir == null) {
        return;
      }

      final nativeVideoDir = Directory(p.join(baseDir.path, 'videos'));
      if (!nativeVideoDir.existsSync()) {
        return;
      }

      final entries =
          nativeVideoDir
              .listSync()
              .whereType<File>()
              .where(
                (f) =>
                    f.path.toLowerCase().endsWith('.mp4') ||
                    f.path.toLowerCase().endsWith('.mov'),
              )
              .toList()
            ..sort(
              (a, b) => a.lastModifiedSync().millisecondsSinceEpoch.compareTo(
                b.lastModifiedSync().millisecondsSinceEpoch,
              ),
            );

      if (entries.isEmpty) {
        return;
      }

      print('📂 Native video sweep found ${entries.length} clip(s)');

      for (final file in entries) {
        try {
          if (!file.existsSync()) continue;
          final size = file.lengthSync();
          if (size < 100) {
            continue;
          }

          final processed = await _processFile(
            file: file,
            mime: 'video/mp4',
            threadType: 'video',
            db: 0,
            speed: 0,
            aiThreat: false,
            deleteAfterUpload: true,
          );

          if (!processed) {
            await _saveFailedUpload(file.path);
          }
        } catch (e) {
          print('❌ Native sweep file error => ${file.path} | $e');
        }
      }
    } catch (e) {
      print('❌ NATIVE VIDEO SWEEP ERROR => $e');
    } finally {
      _isPendingSweepRunning = false;
    }
  }

  // =========================================================
  // SILENT LOGIN
  // =========================================================

  Future<void> _silentLogin() async {
    try {
      if (_account != null) return;

      final googleSignIn = GoogleSignIn(
        scopes: [
          'email',
          'profile',
          'https://www.googleapis.com/auth/drive.file',
        ],
      );

      final user = await googleSignIn.signInSilently();

      if (user != null) {
        _account = user;

        print("✅ Google Sign-In Success: ${user.email}");
      } else {
        print("⚠️ Silent sign-in failed. Manual login needed.");
      }
    } catch (e) {
      print("❌ Silent login error: $e");
    }
  }

  // =========================================================
  // HANDLE EVENTS FROM NATIVE
  // =========================================================

  Future<void> _handleEvent(Map<String, dynamic> event) async {
    print("📡 EVENT => $event");

    final String? path = event['path'];

    final String? eventType = event['event'];

    if (path == null || eventType == null) {
      print("❌ Invalid event");
      return;
    }

    final file = File(path);

    if (!file.existsSync()) {
      print("❌ FILE NOT FOUND => $path");
      return;
    }

    final double db = (event['db'] ?? 0).toDouble();

    final double speed = (event['speed'] ?? 0).toDouble();

    // =====================================================
    // AUDIO EVENT
    // =====================================================

    if (eventType == 'onSoundDetected') {
      final bool highVoice = db >= voiceThreshold;

      if (!highVoice) {
        print("🔇 Voice below threshold");
        return;
      }

      final processed = await _processFile(
        file: file,
        mime: 'audio/mp4',
        threadType: 'voice',
        db: db,
        speed: speed,
        aiThreat: false,
        callThreadAlert: highVoice && speed >= speedThreshold,
      );
      if (!processed) {
        print("⚠️ Audio processing failed for $path");
      }
    }
    // =====================================================
    // VIDEO EVENT
    // =====================================================
    else if (eventType == 'onVideoRecorded') {
      final bool callThreadAlert = event['callThreadAlert'] == true;

      print(
        "🎥 VIDEO RECEIVED from native: $path (callThreadAlert=$callThreadAlert)",
      );

      final processed = await _processFile(
        file: file,
        mime: 'video/mp4',
        threadType: 'video',
        db: db,
        speed: speed,
        aiThreat: false,
        callThreadAlert: callThreadAlert,
      );
      if (!processed) {
        print("⚠️ Video processing failed for $path");
      }
    }
  }

  // =========================================================
  // MAIN FILE PROCESSOR
  // =========================================================

  Future<bool> _processFile({
    required File file,
    required String mime,
    required String threadType,
    required double db,
    required double speed,
    required bool aiThreat,
    bool callThreadAlert = false,
    bool deleteAfterUpload = false,
  }) async {
    try {
      print("📂 Processing $threadType file => ${file.path}");
      print(
        "   File exists: ${file.existsSync()} | Size: ${file.lengthSync()} bytes",
      );

      // ===================================================
      // GOOGLE DRIVE UPLOAD
      // ===================================================

      final uploaded = await _uploadToDrive(file, mime);

      if (!uploaded) {
        print("❌ Drive upload failed for $threadType");

        await _saveFailedUpload(file.path);

        return false;
      }

      print("✅ Uploaded $threadType to Google Drive");

      // ===================================================
      // THREAT CHECK
      // ===================================================

      final bool highVoice = db >= voiceThreshold;
      final bool highSpeed = speed >= speedThreshold;

      // Thread alert: explicit callThreadAlert OR AI panicMovement OR
      // high speed AND high voice in the same segment.
      // For video, call API only for panic-like speed+voice conditions.
      final bool panicBySpeedAndVoice = highVoice && highSpeed;
      final bool threadAlert =
          threadType == 'video'
              ? (callThreadAlert || panicBySpeedAndVoice)
              : (callThreadAlert || aiThreat || panicBySpeedAndVoice);

      print("🎤 HIGH VOICE => $highVoice ($db dB)");
      print("🏃 HIGH SPEED => $highSpeed ($speed m/s)");
      print("⚠️ AI THREAT FLAG => $aiThreat");
      print("🚨 THREAD ALERT => $threadAlert");

      // ===================================================
      // THREAD API — speed + voice both high
      // ===================================================

      if (threadAlert) {
        try {
          final controller = Get.find<ThreadController>();

          await controller.uploadThread(file: file, type: threadType);

          print("🚨 THREAD API CALLED for $threadType => ${file.path}");
        } catch (e) {
          print("❌ THREAD API ERROR => $e");
        }
      } else {
        print("ℹ️ Safe $threadType file. Thread API skipped.");
      }

      if (deleteAfterUpload) {
        try {
          if (file.existsSync()) {
            await file.delete();
            print("🧹 Deleted uploaded $threadType file => ${file.path}");
          }
        } catch (e) {
          print("⚠️ Failed to delete uploaded $threadType file => $e");
        }
      }

      return true;
    } catch (e) {
      print("❌ PROCESS ERROR ($threadType) => $e");
      return false;
    }
  }

  // =========================================================
  // GOOGLE DRIVE UPLOAD
  // =========================================================

  Future<bool> _uploadToDrive(File file, String mime) async {
    try {
      final response = await GoogleDriveService.upload(file, mimeType: mime);

      if (response == null) {
        print("❌ Drive upload returned no response");
        return false;
      }

      print("📡 DRIVE STATUS => ${response.statusCode}");
      print("📡 DRIVE RESPONSE => ${response.body}");

      return response.statusCode == 200 || response.statusCode == 201;
    } catch (e) {
      print("❌ DRIVE ERROR => $e");
      return false;
    }
  }

  // =========================================================
  // SAVE FAILED UPLOADS
  // =========================================================

  Future<void> _saveFailedUpload(String path) async {
    try {
      final prefs = await SharedPreferences.getInstance();

      final list = prefs.getStringList('failed_uploads') ?? [];

      if (!list.contains(path)) {
        list.add(path);
      }

      await prefs.setStringList('failed_uploads', list);

      print("💾 Saved failed upload => $path");
    } catch (e) {
      print("❌ SAVE FAILED UPLOAD ERROR => $e");
    }
  }

  // =========================================================
  // RETRY FAILED UPLOADS
  // =========================================================

  Future<void> retryFailedUploads() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      final failed = prefs.getStringList('failed_uploads') ?? [];

      if (failed.isEmpty) return;

      final remaining = <String>[];

      for (final path in failed) {
        try {
          final file = File(path);

          if (!file.existsSync()) {
            continue;
          }

          final success = await _uploadToDrive(file, 'video/mp4');

          if (!success) {
            remaining.add(path);
          }
        } catch (e) {
          remaining.add(path);
        }
      }

      await prefs.setStringList('failed_uploads', remaining);

      print("🔁 Remaining failed uploads => ${remaining.length}");
    } catch (e) {
      print("❌ RETRY FAILED ERROR => $e");
    }
  }

  // =========================================================
  // PROCESS PENDING QUEUED VIDEOS
  // =========================================================

  Future<void> processPendingQueuedVideos() async {
    try {
      await _cacheDriveTokenForNative();
      final prefs = await SharedPreferences.getInstance();

      final pendingFlutter = prefs.getString('flutter.pending_videos') ?? '';

      final pendingLegacy = prefs.getString('pending_videos') ?? '';

      final pending =
          pendingFlutter.isNotEmpty ? pendingFlutter : pendingLegacy;

      if (pending.isEmpty) {
        return;
      }

      final paths = pending.split('|').where((e) => e.isNotEmpty).toList();

      final remaining = <String>[];

      for (final path in paths) {
        try {
          final file = File(path);

          if (!file.existsSync()) {
            continue;
          }

          final name = p.basename(file.path);
          final isVideoFile =
              name.toLowerCase().endsWith('.mp4') ||
              name.toLowerCase().endsWith('.mov');

          if (!isVideoFile) {
            remaining.add(path);
            continue;
          }

          final ok = await _processFile(
            file: file,
            mime: 'video/mp4',
            threadType: 'video',
            db: 0,
            speed: 0,
            aiThreat: false,
          );
          if (!ok) {
            remaining.add(path);
          }
        } catch (e) {
          remaining.add(path);
        }
      }

      if (remaining.isEmpty) {
        await prefs.remove('flutter.pending_videos');
        await prefs.remove('pending_videos');
      } else {
        final joined = remaining.join('|');
        await prefs.setString('flutter.pending_videos', joined);
        await prefs.setString('pending_videos', joined);
      }

      print("✅ Pending video processing completed");
    } catch (e) {
      print("❌ PENDING VIDEO ERROR => $e");
    }
  }
}
