import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

class DriveUploadService {
  static Future<bool> upload({
    required File file,
    required String token,
    required String mime,
  }) async {
    try {
      print('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━');
      print('☁️ DRIVE UPLOAD START');
      print('📂 File: ${file.path}');
      print('📦 Size: ${file.lengthSync()}');
      print('🎧 MIME: $mime');

      final boundary = 'drive_${DateTime.now().millisecondsSinceEpoch}';
      final bytes = await file.readAsBytes();

      final metadata = jsonEncode({
        'name': p.basename(file.path),
        'mimeType': mime,
        'parents': ['root'],
      });

      final body = <int>[
        ...utf8.encode('--$boundary\r\n'),
        ...utf8.encode(
            'Content-Type: application/json; charset=UTF-8\r\n\r\n'),
        ...utf8.encode('$metadata\r\n'),
        ...utf8.encode('--$boundary\r\n'),
        ...utf8.encode('Content-Type: $mime\r\n\r\n'),
        ...bytes,
        ...utf8.encode('\r\n--$boundary--'),
      ];

      final response = await http.post(
        Uri.parse(
          'https://www.googleapis.com/upload/drive/v3/files?uploadType=multipart',
        ),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'multipart/related; boundary=$boundary',
        },
        body: body,
      );

      print('📡 DRIVE STATUS: ${response.statusCode}');
      print('📡 DRIVE BODY: ${response.body}');

      final success =
          response.statusCode == 200 || response.statusCode == 201;

      print(success
          ? '✅ DRIVE UPLOAD SUCCESS'
          : '❌ DRIVE UPLOAD FAILED');
      print('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━');

      return success;
    } catch (e) {
      print('❌ DRIVE EXCEPTION: $e');
      print('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━');
      return false;
    }
  }
}
