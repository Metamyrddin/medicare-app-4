import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:medicare_companion/services/speaker.dart';

void main() {
  test('Gemini Live 1 reads the chosen words and Eve is still selectable', () async {
    final setup = geminiLiveSetup();
    final encoded = jsonEncode(setup);
    expect(setup['setup']['model'], 'models/gemini-live-1');
    expect(encoded, contains('Zephyr'));
    expect(encoded, contains('word for word'));
    expect(encoded, isNot(contains('voice_id')));
    expect(eveSpeechBody('Call 911 now.')['voice_id'], 'eve');

    final wav = pcm16ToWav(const [1, 2, 3, 4], 24000);
    expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');

    final fromLive = takeGeminiPcm({
      'serverContent': {
        'modelTurn': {
          'parts': [
            {
              'inlineData': {'mimeType': 'audio/pcm;rate=24000', 'data': base64Encode(const [9, 8, 7, 6])},
            },
          ],
        },
      },
    });
    expect(fromLive?.rate, 24000);
    expect(fromLive?.bytes, [9, 8, 7, 6]);
    expect(takeGeminiPcm({'serverContent': {'modelTurn': {'parts': [{'text': 'a different sentence'}]}}}), isNull);
    expect(geminiTurnComplete({'serverContent': {'turnComplete': true}}), isTrue);

    var geminiCalls = 0;
    final speaker = Speaker(readGemini: (text, key) async {
      geminiCalls += 1;
      expect(text, 'Call 911 now.');
      expect(key, 'gemini-test');
      return null;
    });
    expect(await speaker.speakChosen('Call 911 now.', key: null, rate: 1), 'unavailable');
    expect(geminiCalls, 0);
    expect(await speaker.speakChosen('Call 911 now.', key: 'gemini-test', rate: 1), 'unavailable');
    expect(geminiCalls, 1);
  });
}
