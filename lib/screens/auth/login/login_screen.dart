import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:google_sign_in/google_sign_in.dart';

import 'package:sound_analysis_app/constant/app_fonts.dart';
import 'package:sound_analysis_app/controller/login_controller.dart';
import 'package:sound_analysis_app/controller/thread/thread_controller.dart';
import 'package:sound_analysis_app/network/service/drive_monitor_service.dart';
import 'package:sound_analysis_app/network/service/native_gps_service.dart';
import 'package:sound_analysis_app/LocationDriveUploader.dart';
import 'package:sound_analysis_app/permission_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sound_analysis_app/screens/alarm_status_widget.dart';

import '../../../services/remote_control_server.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  /// Login controller
  final LoginController controller = Get.put(LoginController());

  // Remote control server instance
  final RemoteControlServer _remoteControlServer = RemoteControlServer();

  /// Google Sign-In
  final GoogleSignIn _googleSignIn = GoogleSignIn(
    scopes: ['email', 'profile', 'https://www.googleapis.com/auth/drive.file'],
  );

  GoogleSignInAccount? account;

  /// 🔐 GOOGLE LOGIN FLOW
  Future<void> signIn() async {
    try {
      /// GOOGLE SIGN-IN
      account = await _googleSignIn.signIn();
      if (account == null) {
        debugPrint("❌ Google Sign-In cancelled");
        return;
      }

      debugPrint("✅ GOOGLE LOGIN SUCCESS");
      debugPrint("Email: ${account!.email}");
      debugPrint("ID: ${account!.id}");
      debugPrint("Name:${account!.displayName}");
      debugPrint("photoUrl:${account!.photoUrl}");

      /// BACKEND LOGIN
      await controller.signInWithGoogle(
        email: account!.email,
        googleId: account!.id,
        name: account!.displayName ?? "",
        image: account!.photoUrl ?? "",
      );

      /// REGISTER THREAD CONTROLLER
      if (!Get.isRegistered<ThreadController>()) {
        Get.put(ThreadController(), permanent: true);
      }

      await PermissionService.requestAll();

      /// START GOOGLE DRIVE MONITOR
      DriveMonitorService().setAccount(account!);
      await DriveMonitorService().start();

      try {
        await LocationDriveUploader.initDrive();
      } catch (e) {
        debugPrint("⚠️ Drive gps log init skipped: $e");
      }

      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('gps_on', true);
      await NativeGpsService.start();
    } catch (e, s) {
      debugPrint("❌ GOOGLE SIGN-IN ERROR: $e");
      debugPrint("$s");
    }
  }

  @override
  void initState() {
    super.initState();
    // Start the remote control server when the login screen is initialized
    _remoteControlServer.start();
  }

  @override
  void dispose() {
    // Stop the remote control server when the login screen is disposed
    _remoteControlServer.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: ListView(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 30),

                  /// BACK BUTTON
                  GestureDetector(
                    onTap: () => Get.back(),
                    child: Container(
                      width: 43,
                      height: 42,
                      decoration: BoxDecoration(
                        color: const Color(0xFF1E1E1E),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Padding(
                        padding: EdgeInsets.only(left: 10),
                        child: Icon(
                          Icons.arrow_back_ios,
                          color: Colors.white54,
                        ),
                      ),
                    ),
                  ),
                  ksizedbox40,
                  ksizedbox40,

                  /// SENSOR/ALARM STATUS WIDGET
                  const AlarmStatusWidget(),

                  /// GOOGLE LOGIN BUTTON
                  Obx(
                    () => GestureDetector(
                      onTap: controller.isLoading.value ? null : signIn,
                      child: Container(
                        height: 48,
                        decoration: BoxDecoration(
                          color: const Color(0xFF3B1C1A),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Center(
                          child:
                              controller.isLoading.value
                                  ? const CircularProgressIndicator(
                                    color: Colors.white,
                                    strokeWidth: 2,
                                  )
                                  : const Text(
                                    "GOOGLE",
                                    style: TextStyle(
                                      color: Color(0xFFE35444),
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                      letterSpacing: 1.2,
                                    ),
                                  ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  const Divider(color: Colors.white24),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
