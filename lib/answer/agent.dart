import 'engine.dart';
import 'models.dart';

class GapNote {
  const GapNote({required this.text, required this.source});
  final String text;
  final String source;
}

typedef GapLookup = Future<GapNote?> Function(String question);

/// One earlier turn from the same lane (Chat or Voice), oldest first.
class LocalTurn {
  const LocalTurn({required this.role, required this.text});
  final String role;
  final String text;
}

/// What the app sends to the local Medicare files service on 127.0.0.1.
class LocalQuery {
  const LocalQuery({required this.question, this.history = const [], this.zip, this.lane = 'chat'});
  final String question;
  final List<LocalTurn> history;
  final String? zip;
  final String lane;
}

/// A grounded answer from the local Medicare files (retrieval plus the v4 model).
/// [cards] come from database rows on the service side, never from model prose.
class LocalNote {
  const LocalNote({required this.text, required this.spoken, this.source = 'Local Medicare files', this.detail = '', this.cards = const []});
  final String text;
  final String spoken;
  final String source;
  final String detail;
  final List<FactCard> cards;
}

typedef LocalLookup = Future<LocalNote?> Function(LocalQuery query);

/// The local Medicare files are asked only when the sample files have no fact.
/// A crisis, a repeat, or any file answer (topic.kind other than none) never goes there.
bool shouldAskLocal(Answer local) => local.crisis == null && !local.repeatLast && local.topic.kind == 'none';

/// File answer first. A web note is added only when the files have no fact
/// and the question is not a price, a premium, a deductible, or a person.
bool shouldLookUp(String raw, Answer local) {
  if (local.crisis != null || local.repeatLast) return false;
  final kind = local.topic.kind;
  if (kind != 'none') return false;
  final q = norm(raw);
  if (RegExp(r'\b(how much|price|prices|cost|costs|copay|co-pay|premium|deductible|tier)\b').hasMatch(q)) return false;
  if (RegExp(r"\b(who is|who's|dr |doctor|doctors|physician|find a|near me)\b").hasMatch(q)) return false;
  return true;
}

Answer attachGap(Answer local, GapNote note) {
  final summary = _clip(note.text.trim(), 420);
  final source = note.source.trim().isEmpty ? 'a public web page' : note.source.trim();
  final extra = 'From the web ($source): $summary';
  final spokenExtra = 'From the web, $source. ${_clip(summary, 220)}';
  return Answer(
    text: '${local.text}\n\n$extra',
    spoken: '${local.spoken} $spokenExtra',
    cards: local.cards,
    sourceLabel: 'Sample files, then the web',
    confident: false,
    topic: local.topic,
    crisis: local.crisis,
  );
}

/// Keeps the sample-file sentence and adds one labeled local sentence plus the row cards.
Answer attachLocal(Answer local, LocalNote note) {
  final source = note.source.trim().isEmpty ? 'Local Medicare files' : note.source.trim();
  final detail = note.detail.trim();
  final summary = _clip(note.text.trim(), 900);
  final spoken = _clip(note.spoken.trim().isEmpty ? summary : note.spoken.trim(), 260);
  final label = detail.isEmpty ? source : '$source, $detail';
  return Answer(
    text: '${local.text}\n\nFrom the ${label[0].toLowerCase()}${label.substring(1)}: $summary',
    spoken: '${local.spoken} From the local Medicare files. $spoken',
    cards: [...local.cards, ...note.cards],
    sourceLabel: 'Sample files, then $source',
    confident: true,
    topic: local.topic,
    crisis: local.crisis,
  );
}

Future<Answer> answerWithLookup(
  String raw,
  ProfileFacts profile,
  Facts facts, {
  Topic? last,
  GapLookup? lookup,
  LocalLookup? localFiles,
  List<LocalTurn> history = const [],
  String lane = 'chat',
  Duration localTimeout = const Duration(seconds: 45),
}) async {
  final local = answerQuestion(raw, profile, facts, last);
  if (localFiles != null && shouldAskLocal(local)) {
    try {
      final note = await localFiles(LocalQuery(question: raw, history: history, zip: profile.zip, lane: lane)).timeout(localTimeout);
      if (note != null && note.text.trim().isNotEmpty) return attachLocal(local, note);
    } catch (_) {
      // Service or Ollama down, or too slow: keep the file sentence and move on.
    }
  }
  if (!shouldLookUp(raw, local) || lookup == null) return local;
  try {
    final note = await lookup(raw);
    if (note == null || note.text.trim().isEmpty) return local;
    return attachGap(local, note);
  } catch (_) {
    return local;
  }
}

String _clip(String text, int max) {
  final clean = text.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (clean.length <= max) return clean;
  final cut = clean.substring(0, max);
  final stop = cut.lastIndexOf('. ');
  if (stop > 80) return cut.substring(0, stop + 1);
  return cut.trim();
}
