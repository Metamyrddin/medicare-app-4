import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';

/// Which voice reads the sentence the app already chose. Neither one writes the answer.
enum SpokenVoice { geminiLive, eve }

const geminiLiveModel = 'gemini-live-1';
const geminiLiveVoiceName = 'Zephyr';

const voiceUnavailable = "The chosen voice could not speak. The words stay on the screen. This app never uses the phone's voice.";

/// Kept so older call sites still compile. Same rule: never the phone voice.
const eveUnavailable = voiceUnavailable;

String voiceLabel(SpokenVoice voice) => voice == SpokenVoice.geminiLive ? 'Gemini Live 1' : 'Eve';

/// Setup for a one-turn read-aloud. The model is told to speak the words and add nothing.
Map<String, dynamic> geminiLiveSetup() => {
      'setup': {
        'model': 'models/$geminiLiveModel',
        'generationConfig': {
          'responseModalities': ['AUDIO'],
          'speechConfig': {
            'voiceConfig': {
              'prebuiltVoiceConfig': {'voiceName': geminiLiveVoiceName},
            },
          },
        },
        'systemInstruction': {
          'parts': [
            {
              'text': 'You are a reader for a Medicare app. Read the next message aloud word for word. '
                  'Do not add, drop, or change any word. Do not answer, explain, or give advice.',
            },
          ],
        },
      },
    };

/// The xAI body Eve still uses. Left in place so Eve can be selected again.
Map<String, dynamic> eveSpeechBody(String text) => {
      'text': text.length > 700 ? text.substring(0, 700) : text,
      'voice_id': 'eve',
      'language': 'en',
    };

class GeminiPcm {
  const GeminiPcm(this.bytes, this.rate);
  final List<int> bytes;
  final int rate;
}

/// Pulls one PCM chunk out of a Live server message. Text-only replies are ignored.
GeminiPcm? takeGeminiPcm(Map<String, dynamic> message) {
  final server = message['serverContent'];
  if (server is! Map) return null;
  final turn = server['modelTurn'];
  if (turn is! Map) return null;
  final parts = turn['parts'];
  if (parts is! List) return null;
  final bytes = BytesBuilder(copy: false);
  var rate = 24000;
  for (final part in parts) {
    if (part is! Map) continue;
    final inline = part['inlineData'];
    if (inline is! Map) continue;
    final data = inline['data'];
    if (data is! String || data.isEmpty) continue;
    bytes.add(base64Decode(data));
    final mime = inline['mimeType'] as String? ?? '';
    final match = RegExp(r'rate=(\d+)').firstMatch(mime);
    if (match != null) rate = int.parse(match.group(1)!);
  }
  if (bytes.length == 0) return null;
  return GeminiPcm(bytes.takeBytes(), rate);
}

bool geminiTurnComplete(Map<String, dynamic> message) {
  final server = message['serverContent'];
  return server is Map && server['turnComplete'] == true;
}

/// 16-bit little-endian mono PCM wrapped so the player can start at once.
Uint8List pcm16ToWav(List<int> pcm, int sampleRate) {
  final rate = sampleRate <= 0 ? 24000 : sampleRate;
  final data = pcm.length.isOdd ? [...pcm, 0] : pcm;
  final header = BytesBuilder(copy: false);
  void ascii(String value) => header.add(value.codeUnits);
  void u32(int value) {
    final b = ByteData(4)..setUint32(0, value, Endian.little);
    header.add(b.buffer.asUint8List());
  }
  void u16(int value) {
    final b = ByteData(2)..setUint16(0, value, Endian.little);
    header.add(b.buffer.asUint8List());
  }

  ascii('RIFF');
  u32(36 + data.length);
  ascii('WAVE');
  ascii('fmt ');
  u32(16);
  u16(1);
  u16(1);
  u32(rate);
  u32(rate * 2);
  u16(2);
  u16(16);
  ascii('data');
  u32(data.length);
  header.add(data);
  return header.takeBytes();
}

/// Opens one Gemini Live 1 turn and returns a WAV of whatever audio came back.
Future<Uint8List?> geminiLiveAudio(String text, String key) async {
  final socket = await WebSocket.connect(
    'wss://generativelanguage.googleapis.com/ws/google.ai.generativelanguage.v1beta.GenerativeService.BidiGenerateContent?key=$key',
  ).timeout(const Duration(seconds: 8));
  try {
    socket.add(jsonEncode(geminiLiveSetup()));
    final pcm = BytesBuilder(copy: false);
    var rate = 24000;
    var sent = false;
    await for (final raw in socket.timeout(const Duration(seconds: 25))) {
      if (raw is! String) continue;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) continue;
      final message = Map<String, dynamic>.from(decoded);
      if (!sent && message.containsKey('setupComplete')) {
        socket.add(jsonEncode({
          'realtimeInput': {'text': text},
        }));
        sent = true;
        continue;
      }
      final chunk = takeGeminiPcm(message);
      if (chunk != null) {
        pcm.add(chunk.bytes);
        rate = chunk.rate;
      }
      if (geminiTurnComplete(message)) break;
    }
    if (pcm.length == 0) return null;
    return pcm16ToWav(pcm.takeBytes(), rate);
  } finally {
    await socket.close();
  }
}

class Speaker {
  Speaker({this.readGemini});

  /// Test hook. Production uses [geminiLiveAudio].
  final Future<Uint8List?> Function(String text, String key)? readGemini;

  AudioPlayer? _player;
  AudioPlayer get player => _player ??= AudioPlayer();
  var _token = 0;

  Future<void> stop() async {
    _token += 1;
    await player.stop();
  }

  /// Speaks [text] with the selected voice. Returns `done`, `stopped`, or `unavailable`.
  /// Never falls back to the phone voice, and never from Gemini Live to Eve on its own.
  Future<String> speakChosen(
    String text, {
    required String? key,
    required double rate,
    SpokenVoice voice = SpokenVoice.geminiLive,
  }) async {
    final token = ++_token;
    if (key == null || key.isEmpty) return 'unavailable';
    try {
      final bytes = voice == SpokenVoice.eve ? await _eveBytes(text, key, token) : await _geminiBytes(text, key);
      if (token != _token) return 'stopped';
      if (bytes == null || bytes.isEmpty) return 'unavailable';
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
    }
  }

  Future<Uint8List?> _geminiBytes(String text, String key) {
    final clipped = text.length > 700 ? text.substring(0, 700) : text;
    final reader = readGemini ?? geminiLiveAudio;
    return reader(clipped, key);
  }

  Future<Uint8List?> _eveBytes(String text, String key, int token) async {
    final client = HttpClient();
    try {
      final request = await client.postUrl(Uri.parse('https://api.x.ai/v1/tts'));
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $key');
      request.headers.set(HttpHeaders.contentTypeHeader, 'application/json');
      request.add(utf8.encode(jsonEncode(eveSpeechBody(text))));
      final response = await request.close().timeout(const Duration(seconds: 20));
      if (token != _token) return null;
      if (response.statusCode != 200) {
        await response.drain<void>();
        return null;
      }
      final builder = BytesBuilder(copy: false);
      await for (final chunk in response) {
        if (token != _token) return null;
        builder.add(chunk);
      }
      if (token != _token) return null;
      final bytes = builder.takeBytes();
      if (bytes.isEmpty) return null;
      return bytes;
    } finally {
      client.close(force: true);
    }
  }
}
