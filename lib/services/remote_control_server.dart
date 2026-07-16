import 'dart:io';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import '../sound_monitor.dart';

import 'camera_service.dart';

class RemoteControlServer {
  HttpServer? _server;

  Future<void> start({int port = 8080}) async {
    _server = await HttpServer.bind(InternetAddress.anyIPv4, port);
    debugPrint('RemoteControlServer listening on port: $port');
    _server!.listen(_handleRequest);
  }

  void _handleRequest(HttpRequest request) async {
    final path = request.uri.path;
    if (request.method == 'POST') {
      final body = await utf8.decoder.bind(request).join();
      final data = jsonDecode(body);
      if (path == '/audio') {
        _handleAudioCommand(data['command']);
        request.response.write('Audio command received');
      } else if (path == '/video') {
        _handleVideoCommand(data['command']);
        request.response.write('Video command received');
      } else {
        request.response.statusCode = HttpStatus.notFound;
        request.response.write('Unknown endpoint');
      }
    } else {
      request.response.statusCode = HttpStatus.methodNotAllowed;
      request.response.write('Only POST allowed');
    }
    await request.response.close();
  }

  void _handleAudioCommand(String command) async {
    debugPrint('Audio command: $command');
    // Example commands: 'start', 'stop'
    if (command == 'start') {
      try {
        await SoundMonitor.start();
        debugPrint('Audio monitoring started');
      } catch (e) {
        debugPrint('Failed to start audio: $e');
      }
    } else if (command == 'stop') {
      try {
        await SoundMonitor.stop();
        debugPrint('Audio monitoring stopped');
      } catch (e) {
        debugPrint('Failed to stop audio: $e');
      }
    }
  }

  void _handleVideoCommand(String command) async {
    debugPrint('Video command: $command');
    if (command == 'start') {
      await CameraService.instance.startCamera();
    } else if (command == 'stop') {
      await CameraService.instance.stopCamera();
    }
  }

  Future<void> stop() async {
    await _server?.close();
    debugPrint('RemoteControlServer stopped');
  }
}
