import 'dart:convert';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/services.dart';

import 'package:url_launcher/url_launcher.dart';

import 'package:sound_analysis_app/LocationDriveUploader.dart';
import 'package:sound_analysis_app/constant/app_color.dart';
import 'package:sound_analysis_app/constant/app_fonts.dart';
import 'package:sound_analysis_app/permission_service.dart';
import 'dart:io';
import '../../gps_service.dart';
import '../../google_drive_service.dart';

/// 🔹 Native GPS controller (Android Foreground Service)
class NativeGpsService {
  static const MethodChannel _channel = MethodChannel('gps_service');

  static Future<void> start() async {
    await _channel.invokeMethod('startGps');
  }

  static Future<void> stop() async {
    await _channel.invokeMethod('stopGps');
  }
}

class DashboardingScreen extends StatefulWidget {
  const DashboardingScreen({super.key});

  @override
  State<DashboardingScreen> createState() => _DashboardingScreenState();
}

class _DashboardingScreenState extends State<DashboardingScreen> {
  bool isOn = false;
  Timer? _gpsUploadTimer;
  bool _isGpsUploadInProgress = false;
  Position? _lastUploadedPosition;
  DateTime? _lastUploadedAt;

  /// 🌐 Open GPS log file in Google Drive
  Future<void> openDriveFile() async {
    final prefs = await SharedPreferences.getInstance();
    final fileId = prefs.getString('drive_file_id');
    if (fileId == null) {
      _errorSnack('No Drive file found.');
      return;
    }
    final url = 'https://drive.google.com/file/d/$fileId/view';
    try {
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (e) {
      _errorSnack('Could not open file: $e');
    }
  }

  @override
  void initState() {
    super.initState();
    _restoreGpsState();
  }

  /// Periodically collect GPS data and upload with thermal-safe frequency.
  void _startPeriodicGpsUpload() {
    _gpsUploadTimer?.cancel();

    _gpsUploadTimer = Timer.periodic(const Duration(seconds: 45), (_) async {
      if (_isGpsUploadInProgress) {
        return;
      }
      _isGpsUploadInProgress = true;
      try {
        await _collectAndUploadGps();
      } finally {
        _isGpsUploadInProgress = false;
      }
    });

    _collectAndUploadGps();
  }

  void _stopPeriodicGpsUpload() {
    _gpsUploadTimer?.cancel();
    _gpsUploadTimer = null;
  }

  Future<void> _collectAndUploadGps() async {
    try {
      final pos = await GpsService.getLocation();
      final now = DateTime.now();

      final movedEnough =
          _lastUploadedPosition == null ||
          Geolocator.distanceBetween(
                _lastUploadedPosition!.latitude,
                _lastUploadedPosition!.longitude,
                pos.latitude,
                pos.longitude,
              ) >=
              30;
      final reachedMaxGap =
          _lastUploadedAt == null ||
          now.difference(_lastUploadedAt!).inMinutes >= 3;

      if (!movedEnough && !reachedMaxGap) {
        return;
      }

      final gpsData = {
        "latitude": pos.latitude,
        "longitude": pos.longitude,
        "time": now.toIso8601String(),
      };
      final file = await _writeGpsDataToFile(gpsData);
      await GoogleDriveService.upload(file);
      _lastUploadedPosition = pos;
      _lastUploadedAt = now;
      print("GPS data uploaded to Google Drive: $gpsData");
    } catch (e) {
      print("Failed to upload GPS data: $e");
    }
  }

  Future<File> _writeGpsDataToFile(Map<String, dynamic> gpsData) async {
    final directory = Directory.systemTemp;
    final fileName = 'gps_${DateTime.now().millisecondsSinceEpoch}.json';
    final file = File('${directory.path}/$fileName');
    await file.writeAsString(jsonEncode(gpsData));
    return file;
  }

  /// 🔁 Restore toggle state after restart
  Future<void> _restoreGpsState() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getBool('gps_on') ?? false;
    setState(() {
      isOn = saved;
    });

    if (saved) {
      await GoogleDriveService.ensureTokenCached();
      await NativeGpsService.start();
      _startPeriodicGpsUpload();
    }
  }

  @override
  void dispose() {
    _stopPeriodicGpsUpload();
    super.dispose();
  }

  /// 📍 Permission + first GPS fix
  Future<void> getCurrentLocationAndSave() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      await Geolocator.openLocationSettings();
      return;
    }

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }

    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      await Geolocator.openAppSettings();
      return;
    }

    final pos = await Geolocator.getCurrentPosition(
      desiredAccuracy: LocationAccuracy.high,
    );

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      "saved_gps",
      jsonEncode({
        "latitude": pos.latitude,
        "longitude": pos.longitude,
        "time": DateTime.now().toIso8601String(),
      }),
    );

    await prefs.setBool('gps_on', true);

    Get.snackbar(
      "GPS Enabled",
      "Lat: ${pos.latitude}\nLng: ${pos.longitude}",
      backgroundColor: Colors.green,
      colorText: Colors.white,
    );
    print(
      ">>>>>>>>>>>>>>>gps location success ${pos.latitude} ${pos.longitude}",
    );
  }

  void _errorSnack(String msg) {
    Get.snackbar(
      "Error",
      msg,
      backgroundColor: Colors.red,
      colorText: Colors.white,
    );
    print(">>>>>>>>>>>>>>>gps location error $msg");
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        elevation: 0,
        leadingWidth: 80,
        leading: const Padding(
          padding: EdgeInsets.only(left: 16, top: 5),
          child: CircleAvatar(
            backgroundImage: AssetImage('assets/images/profile_image.png'),
          ),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              "Good Morning,",
              style: primaryFont.copyWith(color: Colors.white60, fontSize: 12),
            ),
            Text(
              "Natarajan Perumal",
              style: primaryFont.copyWith(
                color: AppColors.textWhite,
                fontWeight: FontWeight.bold,
                fontSize: 14,
              ),
            ),
            const SizedBox(height: 8),
            ElevatedButton(
              onPressed: openDriveFile,
              child: const Text('Open GPS File in Drive'),
            ),
          ],
        ),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Container(
          height: 80,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(width: 1, color: Colors.green.withOpacity(0.3)),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Image.asset("assets/images/ic_baseline-gps-fixed.png"),
                Text(
                  isOn
                      ? "GPS is running in background"
                      : "Your GPS is turned off,\nturn it on for services",
                  style: primaryFont.copyWith(
                    fontSize: 12,
                    color: Colors.white,
                  ),
                ),
                GestureDetector(
                  onTap: () async {
                    try {
                      if (!isOn) {
                        await PermissionService.requestAll();
                        await getCurrentLocationAndSave();

                        /// 🔑 Drive init (ONLY ONCE)
                        await LocationDriveUploader.initDrive();

                        /// Cache Drive token for native background video upload
                        await GoogleDriveService.ensureTokenCached();

                        /// Start native monitor (records + uploads in background)
                        await NativeGpsService.start();
                        _startPeriodicGpsUpload();
                      } else {
                        await NativeGpsService.stop();
                        final prefs = await SharedPreferences.getInstance();
                        await prefs.setBool('gps_on', false);
                        _stopPeriodicGpsUpload();
                      }

                      setState(() => isOn = !isOn);
                    } catch (e) {
                      _errorSnack(e.toString());
                    }
                  },
                  child: Container(
                    height: 32,
                    width: 78,
                    decoration: BoxDecoration(
                      color: isOn ? const Color(0xFF009306) : Colors.grey,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Center(
                      child: Text(
                        isOn ? "Turn Off" : "Turn On",
                        style: primaryFont.copyWith(
                          fontSize: 12,
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
