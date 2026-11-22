import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';

const eveUnavailable = "Eve could not speak. The words stay on the screen. This app never uses the phone's voice.";

class Speaker {
  final AudioPlayer player = AudioPlayer();
  var _token = 0;

  Future<void> stop() async {
    _token += 1;
    await player.stop();
  }

  /// Speaks [text] with Eve only. Returns `done`, `stopped`, or `unavailable`.
  /// Never falls back to the phone voice.
  Future<String> speakChosen(String text, {required String? key, required double rate}) async {
    final token = ++_token;
    if (key == null || key.isEmpty) return 'unavailable';
    final client = HttpClient();
    try {
      final request = await client.postUrl(Uri.parse('https://api.x.ai/v1/tts'));
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $key');
      request.headers.set(HttpHeaders.contentTypeHeader, 'application/json');
      final clipped = text.length > 700 ? text.substring(0, 700) : text;
      request.add(utf8.encode(jsonEncode({'text': clipped, 'voice_id': 'eve', 'language': 'en'})));
      final response = await request.close().timeout(const Duration(seconds: 20));
      if (token != _token) return 'stopped';
      if (response.statusCode != 200) {
        await response.drain<void>();
        return 'unavailable';
      }
      final builder = BytesBuilder(copy: false);
      await for (final chunk in response) {
        if (token != _token) return 'stopped';
        builder.add(chunk);
      }
      if (token != _token) return 'stopped';
      final bytes = builder.takeBytes();
      if (bytes.isEmpty) return 'unavailable';
      await player.setPlaybackRate(rate.clamp(0.7, 1.5).toDouble());
      await player.play(BytesSource(bytes));
      final finished = Completer<String>();
      final sub = player.onPlayerComplete.listen((_) {
        if (!finished.isCompleted) finished.complete(token == _token ? 'done' : 'stopped');
      });
      unawaited(() async {
        while (!finished.isCompleted) {
          if (token != _token) {
            finished.complete('stopped');
            return;
          }
          await Future<void>.delayed(const Duration(milliseconds: 40));
        }
      }());
      final status = await finished.future.timeout(const Duration(seconds: 45), onTimeout: () => token == _token ? 'done' : 'stopped');
      await sub.cancel();
      return status;
    } catch (_) {
      if (token != _token) return 'stopped';
      return 'unavailable';
    } finally {
      client.close(force: true);
    }
  }
}
