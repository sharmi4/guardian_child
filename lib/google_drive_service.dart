import 'dart:io';
import 'dart:convert';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:path/path.dart' as p;

class GoogleDriveService {
  static final _googleSignIn = GoogleSignIn(
    scopes: [
      'https://www.googleapis.com/auth/drive.file',
      'https://www.googleapis.com/auth/drive',
    ],
  );

  static Future<http.Response?> upload(File file) async {
    // Try silent sign-in first to avoid showing UI when possible
    var account = await _googleSignIn.signInSilently();
    if (account == null) {
      account = await _googleSignIn.signIn();
    }

    if (account == null) {
      print('⚠️ Google sign-in cancelled or failed');
      return null;
    }

    final auth = await account.authentication;
    final token = auth.accessToken;
    if (token == null) {
      print('❌ No access token available after sign-in');
      return null;
    }

    final filename = p.basename(file.path);

    final request = http.MultipartRequest(
      'POST',
      Uri.parse('https://www.googleapis.com/upload/drive/v3/files?uploadType=multipart'),
    );

    request.headers['Authorization'] = 'Bearer $token';

    // Add metadata as a JSON part (ensure it's sent with application/json content-type)
    final metadata = jsonEncode({
      'name': filename,
    });

    request.files.add(http.MultipartFile.fromString(
      'metadata',
      metadata,
      filename: 'metadata.json',
      contentType: MediaType('application', 'json', {'charset': 'utf-8'}),
    ));

    // Add the file content
    request.files.add(await http.MultipartFile.fromPath(
      'file',
      file.path,
      filename: filename,
    ));

    try {
      print('📤 Uploading $filename to Google Drive (multipart)');

      final streamed = await request.send();
      final response = await http.Response.fromStream(streamed);

      print('📡 DRIVE STATUS: ${response.statusCode}');
      print('📡 DRIVE BODY: ${response.body}');

      if (response.statusCode == 401 || response.statusCode == 403) {
        print('🔐 Drive upload unauthorized. Ensure OAuth client SHA fingerprints and scopes are configured.');
      }

      return response;
    } catch (e, st) {
      print('❌ Drive upload failed: $e');
      print(st);
      return null;
    }
  }
}
