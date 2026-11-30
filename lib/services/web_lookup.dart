import 'dart:convert';
import 'dart:io';

import '../answer/agent.dart';

/// One public-web lookup (xAI Responses API, server-side `web_search`) for a question
/// that the sample files and the local Medicare files do not answer.
/// Returns null when there is no key, no reliable page, no cited URL, or the call fails,
/// so the app says it found nothing instead of pretending.
/// [onUsage] receives the response `usage` block (tokens, tool calls, cost) when present.
Future<GapNote?> lookupPublicGap(String question, String? key, {void Function(Map<String, dynamic> usage)? onUsage}) async {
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
          'content': 'An adult age 65 or older asked a Medicare companion app this question, and the app\'s own Medicare files do not have the answer. '
              'Search the public web. Answer in two or three short, plain sentences. '
              'If you give a price or any other number, say which website it comes from and that prices can change. '
              'Prefer official or well-known sources such as medicare.gov, cms.gov, ssa.gov, the drug maker, or a major drug price site. '
              'Do not name, rate, or recommend any individual doctor or other person. Do not ask for personal account details. '
              'If you cannot find a reliable public source for this exact question, reply with only: $noReliableAnswer\n'
              'Question: $question',
        }
      ],
      'tools': [
        {'type': 'web_search'},
      ],
    })));
    final response = await request.close().timeout(const Duration(seconds: 35));
    final body = await response.transform(utf8.decoder).join();
    if (response.statusCode < 200 || response.statusCode >= 300) return null;
    final decoded = jsonDecode(body);
    if (decoded is! Map<String, dynamic>) return null;
    final usage = decoded['usage'];
    if (onUsage != null && usage is Map) onUsage(Map<String, dynamic>.from(usage));
    return parseWebNote(decoded);
  } catch (_) {
    return null;
  } finally {
    client.close(force: true);
  }
}

/// The model's "nothing reliable" answer.
const noReliableAnswer = 'NO_RELIABLE_ANSWER';

/// A web note needs text and at least one cited URL. Otherwise it is not shown.
GapNote? parseWebNote(Map<String, dynamic> json) {
  final text = _text(json);
  if (text == null || text.trim().isEmpty || text.contains(noReliableAnswer)) return null;
  final url = _firstUrl(json);
  if (url == null) return null;
  final host = Uri.parse(url).host.replaceFirst(RegExp(r'^www\.'), '');
  return GapNote(text: text.trim(), source: host.isEmpty ? 'a public web page' : host, url: url);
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

/// First cited page: inline `url_citation` annotations first, then the top-level `citations` list.
String? _firstUrl(Map<String, dynamic> json) {
  bool ok(Object? value) => value is String && (Uri.tryParse(value)?.host ?? '').isNotEmpty && value.startsWith('http');
  final output = json['output'];
  if (output is List) {
    for (final item in output) {
      if (item is! Map) continue;
      final content = item['content'];
      if (content is! List) continue;
      for (final block in content) {
        if (block is! Map) continue;
        final notes = block['annotations'];
        if (notes is! List) continue;
        for (final note in notes) {
          if (note is Map && ok(note['url'])) return note['url'] as String;
        }
      }
    }
  }
  final citations = json['citations'];
  if (citations is List) {
    for (final item in citations) {
      if (ok(item)) return item as String;
      if (item is Map && ok(item['url'])) return item['url'] as String;
    }
  }
  return null;
}
