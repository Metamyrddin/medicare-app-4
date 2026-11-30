import 'engine.dart';
import 'models.dart';

class GapNote {
  const GapNote({required this.text, required this.source});
  final String text;
  final String source;
}

typedef GapLookup = Future<GapNote?> Function(String question);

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

Future<Answer> answerWithLookup(
  String raw,
  ProfileFacts profile,
  Facts facts, {
  Topic? last,
  GapLookup? lookup,
}) async {
  final local = answerQuestion(raw, profile, facts, last);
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
