import 'dart:io';
import 'package:get/get.dart';
import 'package:dio/dio.dart' as dio;
import 'package:sound_analysis_app/network/service/thread/thread_api_service.dart';
import 'package:sound_analysis_app/network/service/thread/video_api_service.dart';

class ThreadController extends GetxController {
  final AudioThreadApiService audioApi = AudioThreadApiService();
  final VideoThreadApiService videoApi = VideoThreadApiService();

  Future<void> uploadThread({
    required File file,
    required String type, // 'voice' | 'video'
  }) async {
    print("🔥 THREAD CONTROLLER START: $type");
    print("📂 File: ${file.path}");
    print("📦 Size: ${file.lengthSync()}");

    dio.Response? response;

    try {
      if (type == 'voice') {
        response = await audioApi.uploadAudio(file);
      } else if (type == 'video') {
        response = await videoApi.uploadVideo(file);
      } else {
        print("❌ INVALID THREAD TYPE");
        return;
      }
    } catch (e) {
      print("❌ THREAD CONTROLLER ERROR: $e");
      return;
    }

    if (response == null) {
      print("❌ API RESPONSE IS NULL");
      return;
    }

    print("📡 API STATUS CODE: ${response.statusCode}");
    print("📡 API RESPONSE BODY: ${response.data}");
    print("━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━");
  }
}
