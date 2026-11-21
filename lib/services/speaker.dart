import 'dart:convert';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:saved_speech/saved_speech.dart';

class Speaker {
  final AudioPlayer player = AudioPlayer();
  var _token = 0;

  Future<void> stop() async {
    _token += 1;
    await player.stop();
    await SavedSpeech.stop();
  }

  /// Speaks [text] with Eve when [key] is set. Saved-chat replay must call [SavedSpeech] directly.
  Future<void> speakChosen(String text, {required String? key, required double rate}) async {
    final token = ++_token;
    if (key == null) {
      await SavedSpeech.speak(text, rate: rate);
      return;
    }
    final client = HttpClient();
    try {
      final request = await client.postUrl(Uri.parse('https://api.x.ai/v1/tts'));
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $key');
      request.headers.set(HttpHeaders.contentTypeHeader, 'application/json');
      request.add(utf8.encode(jsonEncode({'text': text.length > 700 ? text.substring(0, 700) : text, 'voice_id': 'eve', 'language': 'en'})));
      final response = await request.close().timeout(const Duration(seconds: 20));
      if (response.statusCode != 200 || token != _token) {
        if (token == _token) await SavedSpeech.speak(text, rate: rate);
        return;
      }
      final builder = BytesBuilder(copy: false);
      await for (final chunk in response) {
        builder.add(chunk);
      }
      if (token != _token) return;
      await player.setPlaybackRate(rate.clamp(0.7, 1.5).toDouble());
      await player.play(BytesSource(builder.takeBytes()));
      await player.onPlayerComplete.first;
    } catch (_) {
      if (token == _token) await SavedSpeech.speak(text, rate: rate);
    } finally {
      client.close(force: true);
    }
  }
}
