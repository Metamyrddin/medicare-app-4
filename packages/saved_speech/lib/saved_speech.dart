import 'package:flutter_tts/flutter_tts.dart';

/// Phone speech engine for saved-chat replay. Live Voice uses Eve instead.
class SavedSpeech {
  SavedSpeech._();

  static final FlutterTts _tts = FlutterTts();

  static Future<void> speak(String text, {double rate = 1}) async {
    await _tts.awaitSpeakCompletion(true);
    await _tts.setLanguage('en-US');
    await _tts.setSpeechRate((rate / 1.5).clamp(0.35, 1.0).toDouble());
    await _tts.speak(text);
  }

  static Future<void> stop() => _tts.stop();
}
