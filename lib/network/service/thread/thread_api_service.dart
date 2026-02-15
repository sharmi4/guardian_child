import 'dart:io';
import 'package:dio/dio.dart' as dio;
import 'package:http_parser/http_parser.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sound_analysis_app/getUnsafeDio.dart';
import 'package:sound_analysis_app/network/baseurl/base_url.dart';


class AudioThreadApiService extends BaseUrl {
  Future<dio.Response?> uploadAudio(File file) async {
    try {
      if (!file.existsSync()) {
        print("❌ Audio file not found: ${file.path}");
        return null;
      }

      final fileSize = file.lengthSync();
      print("📦 Audio file size: $fileSize bytes");
      if (fileSize <= 64) {
        print("❌ Audio file too small, probably invalid: ${file.path}");
        return null;
      }

      String ext = '';
      try {
        ext = file.path.split('.').last.toLowerCase();
      } catch (_) {}

      // Map common extensions to a suitable MIME type/subtype
      String mimeSub = 'octet-stream';
      if (ext == 'mp3') {
        mimeSub = 'mpeg'; // audio/mpeg
      } else if (ext == 'wav') {
        mimeSub = 'wav'; // audio/wav
      } else if (ext == 'm4a') {
        mimeSub = 'm4a'; // use audio/m4a to match server expectations
      } else if (ext == 'ogg') {
        mimeSub = 'ogg';
      } else if (ext == '3gp') {
        mimeSub = '3gpp';
      }
      print("🔎 Detected audio extension: $ext -> mime subtype: $mimeSub");

      // Read leading bytes for basic file-type validation (helps server-side validation)
      try {
        final raf = file.openSync(mode: FileMode.read);
        final header = raf.readSync(64);
        raf.closeSync();
        final hex = header.map((b) => b.toRadixString(16).padLeft(2, '0')).join(' ');
        print('🧩 Audio header (first 64 bytes): $hex');

        // Basic signature checks
        bool signatureOk = true;
        if (ext == 'm4a' || ext == 'mp4') {
          // look for 'ftyp' in the first 16 bytes
          final str = String.fromCharCodes(header);
          if (!str.contains('ftyp')) signatureOk = false;
        } else if (ext == 'mp3') {
          // mp3 files often start with 'ID3' or a frame sync byte 0xFF followed by 0xE0..0xFF
          if (header.length >= 3) {
            final isId3 = header[0] == 0x49 && header[1] == 0x44 && header[2] == 0x33;
            final isFrameSync = header[0] == 0xFF && ((header[1] & 0xE0) == 0xE0);
            if (!isId3 && !isFrameSync) signatureOk = false;
          } else {
            signatureOk = false;
          }
        } else if (ext == 'wav') {
          // WAV starts with 'RIFF' and 'WAVE'
          final str = String.fromCharCodes(header);
          if (!(str.startsWith('RIFF') && str.contains('WAVE'))) signatureOk = false;
        } else if (ext == 'ogg') {
          final str = String.fromCharCodes(header);
          if (!str.startsWith('OggS')) signatureOk = false;
        }

        if (!signatureOk) {
          print('⚠️ Audio signature mismatch for .$ext file; continuing upload for diagnostics');
        }
      } catch (e) {
        print('⚠️ Could not read audio header: $e');
      }
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('auth_token');
      if (token == null) {
        print('❌ No auth token found in SharedPreferences');
      } else {
        final safe = token.length > 8 ? '${token.substring(0, 8)}...' : token;
        print('🔐 Auth token present: $safe');
      }

      final dioClient = getUnsafeDio();

      final filename = file.path.split('/').last;
      final contentType = MediaType('audio', mimeSub);
      print('📤 Uploading file: $filename with Content-Type: ${contentType.mimeType}');

      // Log the multipart part headers that will be sent (for debugging server validation)
      print('📎 Multipart part: name=file; filename=$filename; Content-Type=${contentType.mimeType}');

      final formData = dio.FormData.fromMap({
        'type': 'voice',
        'title': 'Auto Voice',
        'description': 'Sound detected audio',
        'file': await dio.MultipartFile.fromFile(
          file.path,
          filename: filename,
          contentType: contentType,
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

      print("📡 AUDIO STATUS: ${response.statusCode}");
      print("📡 AUDIO BODY: ${response.data}");

      return response;
    } catch (e, st) {
      print("❌ AUDIO API ERROR: $e");
      print(st);
      return null;
    }
  }
}
