import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sound_analysis_app/network/baseurl/base_url.dart';

class AuthService {
  final Dio _dio = Dio();

  /// GOOGLE LOGIN API
  Future<Response> googleLogin({
    required String email,
    required String googleId,
    required String name,
    required String image,
  }) async {
    final response = await _dio.post(
      BaseUrl.googleLogin,
      data: {
        "email": email,
        "google_id": googleId,
        "name": name,
        "image": image,
      },
      options: Options(
        headers: {"Content-Type": "application/json"},
        validateStatus: (status) => status != null && status < 500,
      ),
    );

    // ✅ SAVE TOKEN ON SUCCESS
    if (response.statusCode == 200 && response.data["status"] == true) {
      final prefs = await SharedPreferences.getInstance();

      final token = response.data["token"];

      await prefs.setString("auth_token", token);

      // 🔥 DEBUG (VERY IMPORTANT)
      print("LOGIN TOKEN SAVED => $token");
    }

    return response;
  }
}
