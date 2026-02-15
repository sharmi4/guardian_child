import 'dart:async';
import 'package:flutter_sound/flutter_sound.dart';
import 'package:path_provider/path_provider.dart';

class AudioRecorder {
  final FlutterSoundRecorder _recorder = FlutterSoundRecorder();
  bool _isRecording = false;

  double currentDb = 0;
  StreamSubscription? _sub;
  String? filePath;

  Future<void> init() async {
    await _recorder.openRecorder();
    _recorder.setSubscriptionDuration(const Duration(milliseconds: 200));

    _sub = _recorder.onProgress!.listen((event) {
      if (event.decibels != null) {
        currentDb = event.decibels!;
      }
    });
  }

  Future<void> start() async {
    if (_isRecording) return;

    final dir = await getApplicationDocumentsDirectory();
    filePath = '${dir.path}/audio_${DateTime.now().millisecondsSinceEpoch}.wav';

    await _recorder.startRecorder(
      toFile: filePath,
      codec: Codec.pcm16WAV,
    );

    _isRecording = true;
  }

  Future<void> stop() async {
    if (!_isRecording) return;
    await _recorder.stopRecorder();
    _isRecording = false;
  }

  void dispose() {
    _sub?.cancel();
    _recorder.closeRecorder();
  }
}
