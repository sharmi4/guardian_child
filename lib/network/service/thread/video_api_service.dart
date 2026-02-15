import 'dart:io';
import 'package:dio/dio.dart' as dio;
import 'package:http_parser/http_parser.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sound_analysis_app/getUnsafeDio.dart';
import 'package:sound_analysis_app/network/baseurl/base_url.dart';
import 'package:path/path.dart' as p;

class VideoThreadApiService extends BaseUrl {
  Future<dio.Response?> uploadVideo(File file) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('auth_token');
      if (token == null) {
        print('❌ No auth token for video upload');
      } else {
        final safe = token.length > 8 ? '${token.substring(0, 8)}...' : token;
        print('🔐 Video auth token present: $safe');
      }

      final dioClient = getUnsafeDio();

      final formData = dio.FormData.fromMap({
        'type': 'video',
        'title': 'Auto Video',
        'description': 'Sound detected video',
        'file': await dio.MultipartFile.fromFile(
          file.path,
          filename: p.basename(file.path),
          contentType: MediaType('video', 'mp4'),
        ),
      });

      final response = await dioClient.post(
        threadURL,
        data: formData,
        options: dio.Options(
          headers: {
            'Authorization': 'Bearer $token',
            'Accept': 'application/json',
          },
          validateStatus: (_) => true,
        ),
      );

      print("📡 VIDEO STATUS: ${response.statusCode}");
      print("📡 VIDEO BODY: ${response.data}");

      return response;
    } catch (e, st) {
      print("❌ VIDEO API ERROR: $e");
      print(st);
      return null;
    }
  }
}
