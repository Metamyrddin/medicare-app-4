import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../answer/agent.dart';
import '../answer/models.dart';

/// Client for the Windows demo's local Medicare files service.
/// It runs on this PC only (127.0.0.1), next to Ollama and medicare-qwen1.5b-lora-v4.
/// Returns null when the service is down, slow, or did not find a grounded answer,
/// so the app keeps its sample-file sentence and never pretends a local answer happened.
class LocalServiceClient {
  LocalServiceClient({Uri? base, this.timeout = const Duration(seconds: 40)}) : base = base ?? Uri.parse('http://127.0.0.1:8765');

  final Uri base;
  final Duration timeout;

  Future<LocalNote?> lookup(LocalQuery query) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 2);
    try {
      final request = await client.postUrl(base.resolve('/ask'));
      final bytes = utf8.encode(jsonEncode({
        'question': query.question,
        'lane': query.lane,
        'zip': query.zip,
        'history': [for (final turn in query.history) {'role': turn.role, 'text': turn.text}],
      }));
      request.headers.set(HttpHeaders.contentTypeHeader, 'application/json; charset=utf-8');
      request.contentLength = bytes.length;
      request.add(bytes);
      final response = await request.close().timeout(timeout);
      final body = await response.transform(utf8.decoder).join().timeout(timeout);
      if (response.statusCode != 200) return null;
      final decoded = jsonDecode(body);
      if (decoded is! Map<String, dynamic>) return null;
      return parseLocalNote(decoded);
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }
}

/// Only a found and grounded reply becomes a note. Cards are read from the service's row cards.
LocalNote? parseLocalNote(Map<String, dynamic> json) {
  if (json['found'] != true || json['grounded'] != true) return null;
  final text = (json['text'] as String? ?? '').trim();
  if (text.isEmpty) return null;
  final cards = <FactCard>[];
  final raw = json['cards'];
  if (raw is List) {
    for (final item in raw.take(12)) {
      if (item is! Map) continue;
      final card = Map<String, dynamic>.from(item);
      final type = card['type'] as String? ?? 'plan';
      final name = (card['name'] as String? ?? '').trim();
      if (name.isEmpty) continue;
      if (type == 'clinician') {
        cards.add(FactCard.clinician(
          id: card['id'] as String? ?? name,
          name: name,
          specialty: card['specialty'] as String?,
          clinic: card['clinic'] as String?,
          address: card['address'] as String?,
          city: card['city'] as String?,
        ));
      } else {
        cards.add(FactCard.plan(name: name, kind: card['kind'] as String?, detail: card['detail'] as String?));
      }
    }
  }
  return LocalNote(
    text: text,
    spoken: (json['spoken'] as String? ?? '').trim(),
    source: (json['source'] as String? ?? 'Local Medicare files').trim(),
    detail: (json['detail'] as String? ?? '').trim(),
    cards: cards,
  );
}
