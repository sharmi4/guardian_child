import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:sound_analysis_app/network/service/login_api_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sound_analysis_app/screens/add_bag/add_your_bag_screen.dart';

class LoginController extends GetxController {
  final AuthService _authService = AuthService();

  final RxBool isLoading = false.obs;

  final GoogleSignIn _googleSignIn = GoogleSignIn(
    scopes: ['email', 'profile'],
  );

  /// 1️⃣ GOOGLE SIGN-IN + BACKEND LOGIN
  Future<void> signInWithGoogle({dynamic email,dynamic name,dynamic image, dynamic googleId }) async {
    try {
      isLoading.value = true;

      /// 🔹 Step 1: Google Sign-In
      final GoogleSignInAccount? googleUser = await _googleSignIn.signIn();

      if (googleUser == null) {
        // User cancelled
        isLoading.value = false;
        return;
      }



      /// 🔹 Step 2: Backend API Call
      final response = await _authService.googleLogin(
        email: email,
        googleId: googleId,
        name: name,
        image: image,
      );

      debugPrint("FULL API RESPONSE => ${response.data}");

      /// 🔹 Step 3: Handle API Response
      if (response.data != null && response.data["status"] == true) {
        Get.snackbar(
          "Success",
          "Login successful",
          backgroundColor: Colors.white,
          colorText: Colors.black,
        );
        Get.to(AddyourbagScreen());

        // Save token & user data in SharedPreferences
        final token = response.data["token"];
        final child = response.data["child"];

        final prefs = await SharedPreferences.getInstance();
        await prefs.setString("token", token);
        await prefs.setString("user_email", child["email"] ?? "");
        await prefs.setString("user_name", child["name"] ?? "");
        await prefs.setString("user_image", child["image"] ?? "");
        await prefs.setInt("user_id", child["id"] ?? 0);

        debugPrint("TOKEN SAVED => $token");

        // Navigate to Home Screen
        // Get.offAllNamed("/home"); // Uncomment and replace with your route

      } else {
        // API returned failure
        Get.snackbar(
          "Error",
          response.data?["message"] ?? "Login failed",
          backgroundColor: Colors.white,
          colorText: Colors.red,
        );
      }
    }

    /// 🔹 Step 4: Handle Dio Errors
    on DioException catch (e) {
      debugPrint("DIO ERROR => ${e.response?.data}");
      Get.snackbar(
        "Error",
        e.response?.data?["message"] ?? "Server error",
        backgroundColor: Colors.white,
        colorText: Colors.red,
      );
    }

    /// 🔹 Step 5: Unknown Errors
    catch (e) {
      debugPrint("UNKNOWN ERROR => $e");
      Get.snackbar(
        "Error",
        e.toString(),
        backgroundColor: Colors.white,
        colorText: Colors.red,
      );
    }

    /// 🔹 Step 6: Stop Loader
    finally {
      isLoading.value = false;
    }
  }
}
