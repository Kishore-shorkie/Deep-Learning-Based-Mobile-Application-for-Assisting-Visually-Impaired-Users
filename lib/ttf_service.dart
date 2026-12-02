import 'package:flutter_tts/flutter_tts.dart';

class TtsService {
  final FlutterTts tts = FlutterTts();
  bool _isInitialized = false;

  Future<void> _ensureInitialized() async {
    if (_isInitialized) return;

    await tts.setLanguage('en-US');
    await tts.setSpeechRate(0.45);
    await tts.setVolume(1.0);
    await tts.setPitch(1.0);
    _isInitialized = true;
  }

  Future<void> speak(String message) async {
    await _ensureInitialized();
    await tts.stop();
    await tts.speak(message);
  }

  Future<void> stop() async {
    await tts.stop();
  }

  Future<void> dispose() async {
    await tts.stop();
  }
}
