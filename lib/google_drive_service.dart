import 'dart:io';
import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

class GoogleDriveService {
  static final _googleSignIn = GoogleSignIn(
    scopes: [
      'https://www.googleapis.com/auth/drive.file',
      'https://www.googleapis.com/auth/drive',
    ],
  );

  /// Cache OAuth token for native background Drive upload (stored as flutter.drive_token on Android).
  static Future<bool> ensureTokenCached({bool forceRefresh = false}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!forceRefresh) {
        final existing = prefs.getString('drive_token');
        if (existing != null && existing.isNotEmpty) {
          return true;
        }
      }

      final account =
          await _googleSignIn.signInSilently() ?? await _googleSignIn.signIn();
      if (account == null) return false;

      final auth = await account.authentication;
      final token = auth.accessToken;
      if (token == null || token.isEmpty) return false;

      await prefs.setString('drive_token', token);
      print('✅ Drive token cached for native background upload');
      return true;
    } catch (e) {
      print('❌ ensureTokenCached failed: $e');
      return false;
    }
  }

  static Future<http.Response?> upload(
    File file, {
    String mimeType = 'application/octet-stream',
  }) async {
    GoogleSignInAccount? account;
    try {
      final prefs = await SharedPreferences.getInstance();
      final cachedToken = prefs.getString('drive_token');
      if (cachedToken != null && cachedToken.isNotEmpty) {
        print('📦 Using cached Drive token for upload');
        return await _uploadWithToken(file, cachedToken, mimeType);
      }

      account = await _googleSignIn.signInSilently();
      account ??= await _googleSignIn.signIn();
      if (account == null) {
        print('⚠️ Google sign-in cancelled or failed');
        return null;
      }
      final auth = await account.authentication;
      final token = auth.accessToken;
      if (token == null || token.isEmpty) {
        print('❌ No access token available after sign-in');
        return null;
      }
      await prefs.setString('drive_token', token);
      return await _uploadWithToken(file, token, mimeType);
    } on PlatformException catch (e) {
      if (e.code == 'user_recoverable_auth') {
        print('🔑 Need user consent, prompting sign-in UI...');
        account = await _googleSignIn.signIn();
        if (account != null) {
          final auth = await account.authentication;
          final token = auth.accessToken;
          if (token != null && token.isNotEmpty) {
            return await _uploadWithToken(file, token, mimeType);
          }
        }
      }
      print('❌ Drive auth/upload error: $e');
      return null;
    } catch (e, st) {
      print('❌ Drive upload failed: $e');
      print(st);
      return null;
    }
  }

  static Future<http.Response?> _uploadWithToken(
    File file,
    String token,
    String mimeType,
  ) async {
    try {
      final filename = p.basename(file.path);
      print(
        '📤 [GoogleDriveService] Starting upload: $filename (mime=$mimeType)',
      );

      final request = http.MultipartRequest(
        'POST',
        Uri.parse(
          'https://www.googleapis.com/upload/drive/v3/files?uploadType=multipart',
        ),
      );
      request.headers['Authorization'] = 'Bearer $token';
      final metadata = jsonEncode({
        'name': filename,
        'mimeType': mimeType,
        'parents': ['root'],
      });
      request.files.add(
        http.MultipartFile.fromString(
          'metadata',
          metadata,
          filename: 'metadata.json',
          contentType: http.MediaType('application', 'json', {
            'charset': 'utf-8',
          }),
        ),
      );
      request.files.add(
        await http.MultipartFile.fromPath(
          'file',
          file.path,
          filename: filename,
          contentType: http.MediaType.parse(mimeType),
        ),
      );
      print('📤 [GoogleDriveService] Sending multipart request for $filename');
      final streamed = await request.send();
      final response = await http.Response.fromStream(streamed);
      print(
        '📡 [GoogleDriveService] DRIVE STATUS: ${response.statusCode} for $filename',
      );
      print('📡 [GoogleDriveService] DRIVE BODY: ${response.body}');
      if (response.statusCode == 401 || response.statusCode == 403) {
        print(
          '🔐 [GoogleDriveService] Drive upload unauthorized. Ensure OAuth client SHA fingerprints and scopes are configured.',
        );
      }
      return response;
    } catch (e, st) {
      print('❌ [GoogleDriveService] Drive upload failed: $e');
      print(st);
      return null;
    }
  }
}
