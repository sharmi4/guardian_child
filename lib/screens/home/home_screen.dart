import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/services.dart';

import 'package:sound_analysis_app/constant/app_color.dart';
import 'package:sound_analysis_app/constant/app_fonts.dart';

/// 🔹 Native GPS controller (MethodChannel)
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

  /// ================= PERMISSION + FIRST GPS FIX =================
  Future<void> getCurrentLocationAndSave() async {
    // 1️⃣ Check GPS ON
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      await Geolocator.openLocationSettings();
      return;
    }

    // 2️⃣ Permission
    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        Get.snackbar(
          "Permission Denied",
          "Location permission required",
          backgroundColor: Colors.red,
          colorText: Colors.white,
        );
        return;
      }
    }

    if (permission == LocationPermission.deniedForever) {
      await Geolocator.openAppSettings();
      return;
    }

    // 3️⃣ Get ONE location (UI only – allowed)
    Position position = await Geolocator.getCurrentPosition(
      desiredAccuracy: LocationAccuracy.high,
    );

    // 4️⃣ Save locally
    final prefs = await SharedPreferences.getInstance();
    final gpsData = {
      "latitude": position.latitude,
      "longitude": position.longitude,
      "time": DateTime.now().toIso8601String(),
    };

    await prefs.setString("saved_gps", jsonEncode(gpsData));
    await prefs.setBool('gps_on', true);

    // 5️⃣ Feedback
    Get.snackbar(
      "GPS Enabled",
      "Lat: ${position.latitude}\nLng: ${position.longitude}",
      backgroundColor: Colors.green,
      colorText: Colors.white,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        elevation: 0,
        leadingWidth: 80,
        leading: Padding(
          padding: const EdgeInsets.only(left: 16, top: 5),
          child: CircleAvatar(
            radius: 60,
            backgroundImage: AssetImage('assets/images/profile_image.png'),
          ),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              "Good Morning,",
              style: primaryFont.copyWith(
                color: Colors.white60,
                fontSize: 12,
              ),
            ),
            Text(
              "Natarajan Perumal",
              style: primaryFont.copyWith(
                color: AppColors.textWhite,
                fontWeight: FontWeight.bold,
                fontSize: 14,
              ),
            ),
          ],
        ),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Container(
          height: 80,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.bottomRight,
              end: Alignment.topLeft,
              colors: [
                Colors.white.withOpacity(0.2),
                Colors.white.withOpacity(0.0),
              ],
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              width: 1,
              color: Colors.green.withOpacity(0.3),
            ),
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
                    if (!isOn) {
                      await getCurrentLocationAndSave();
                      await NativeGpsService.start(); // ✅ native GPS
                    } else {
                      final prefs =
                          await SharedPreferences.getInstance();
                      await prefs.setBool('gps_on', false);
                      await NativeGpsService.stop();
                    }

                    setState(() {
                      isOn = !isOn;
                    });
                  },
                  child: Container(
                    height: 32,
                    width: 78,
                    decoration: BoxDecoration(
                      color: isOn
                          ? const Color(0xFF009306)
                          : Colors.grey,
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


