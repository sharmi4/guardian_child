import 'dart:convert';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class LocationDriveUploader {
  static Future<void> initDrive() async {
    final prefs = await SharedPreferences.getInstance();

    if (prefs.containsKey('drive_token') &&
        prefs.containsKey('drive_file_id')) {
      return;
    }

    final googleSignIn = GoogleSignIn(
      scopes: ['https://www.googleapis.com/auth/drive.file'],
    );

    final account = await googleSignIn.signIn();
    if (account == null) {
      throw Exception("Google Sign-In cancelled");
    }

    final auth = await account.authentication;
    final token = auth.accessToken;
    if (token == null || token.isEmpty) {
      throw Exception("Drive access token was not available");
    }

    final response = await http.post(
      Uri.parse('https://www.googleapis.com/drive/v3/files'),
      headers: {
        'Authorization': 'Bearer $token',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({'name': 'gps_log.txt', 'mimeType': 'text/plain'}),
    );

    if (response.statusCode != 200 && response.statusCode != 201) {
      throw Exception("Drive file creation failed");
    }

    final fileId = jsonDecode(response.body)['id'];

      await prefs.setString('drive_token', token);
      await prefs.setString('drive_file_id', fileId);
  }
}
