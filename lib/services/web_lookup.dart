import 'dart:convert';
import 'dart:io';

import '../answer/agent.dart';

/// One public-web lookup for a question the sample files do not cover.
/// Returns null when there is no key, no page, or the call fails.
Future<GapNote?> lookupPublicGap(String question, String? key) async {
  final token = (key ?? '').trim();
  if (token.isEmpty || token.startsWith('PASTE_')) return null;
  final client = HttpClient();
  try {
    final request = await client.postUrl(Uri.parse('https://api.x.ai/v1/responses'));
    request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    request.headers.set(HttpHeaders.contentTypeHeader, 'application/json');
    request.add(utf8.encode(jsonEncode({
      'model': 'grok-4.7',
      'input': [
        {
          'role': 'user',
          'content': 'The sample Medicare files do not contain this fact. Answer an adult age 65 or older in two or three short plain sentences. Do not state a price, a premium, a deductible, a copay, or a doctor name. Say which public site the sentence comes from. If you cannot find a public page, say you could not find a source. Question: $question',
        }
      ],
      'tools': [
        {'type': 'web_search'},
      ],
    })));
    final response = await request.close().timeout(const Duration(seconds: 25));
    final body = await response.transform(utf8.decoder).join();
    if (response.statusCode < 200 || response.statusCode >= 300) return null;
    final decoded = jsonDecode(body);
    if (decoded is! Map<String, dynamic>) return null;
    final text = _text(decoded);
    if (text == null || text.trim().isEmpty) return null;
    return GapNote(text: text.trim(), source: _source(decoded));
  } catch (_) {
    return null;
  } finally {
    client.close(force: true);
  }
}

String? _text(Map<String, dynamic> json) {
  final direct = json['output_text'];
  if (direct is String && direct.trim().isNotEmpty) return direct;
  final output = json['output'];
  if (output is! List) return null;
  final parts = <String>[];
  for (final item in output) {
    if (item is! Map) continue;
    final content = item['content'];
    if (content is! List) continue;
    for (final block in content) {
      if (block is! Map) continue;
      final text = block['text'];
      if (text is String && text.trim().isNotEmpty) parts.add(text.trim());
    }
  }
  if (parts.isEmpty) return null;
  return parts.join(' ');
}

String _source(Map<String, dynamic> json) {
  final citations = json['citations'];
  if (citations is List) {
    for (final item in citations) {
      if (item is! String) continue;
      final host = Uri.tryParse(item)?.host;
      if (host != null && host.isNotEmpty) return host;
    }
  }
  return 'a public web page';
}
