import 'context.dart';
import 'engine.dart';
import 'guards.dart';
import 'models.dart';
import 'network.dart';

export 'context.dart';
export 'guards.dart';
export 'network.dart';

class GapNote {
  const GapNote({required this.text, required this.source, this.url = ''});
  final String text;

  /// Site name shown and spoken, for example `medicare.gov`.
  final String source;

  /// The cited page. Shown on screen, never spoken.
  final String url;
}

typedef GapLookup = Future<GapNote?> Function(String question);

/// One earlier turn from the same lane (Chat or Voice), oldest first.
class LocalTurn {
  const LocalTurn({required this.role, required this.text, this.cards = const []});
  final String role;
  final String text;

  /// The answer's cards (assistant turns), so a follow-up can point back at one of them.
  /// Never sent to the local service.
  final List<FactCard> cards;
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
  const LocalNote({required this.text, required this.spoken, this.source = 'Local Medicare files', this.detail = '', this.cards = const [], this.clarify = false});

  /// The files found several matches and ask which one ("Which plan do you mean: ...?"); [cards] are the options.
  final bool clarify;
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

/// File answer first, then the local Medicare files, then the public web last.
/// The web is asked only when the files have no fact. A crisis, a repeat, a private
/// account question, and a person or doctor lookup never go to the web.
/// Owner change 2026-11-30: a price, premium, deductible, or copay miss may go to the web,
/// and the web sentence names its source.
bool shouldLookUp(String raw, Answer local) {
  if (local.crisis != null || local.repeatLast) return false;
  final kind = local.topic.kind;
  if (kind != 'none') return false;
  if (privateAccount(raw)) return false;
  // A provider or facility network question: networks depend on the exact plan and are not on the public web.
  if (networkWebBlock(raw)) return false;
  // A doctor or person lookup, including a sample clinician miss (topic.specialty is set).
  if (local.topic.specialty != null) return false;
  if (personLookup(raw)) return false;
  return true;
}

/// The engine's line when a sample-list drug has a tier but no sample price.
const noSamplePriceLine = 'I do not have a sample price for it, only the tier.';

/// Owner change 2026-11-30 (2): a drug on the sample list with no sample price keeps its
/// sample answer (tier, card) and may add a sourced web price after it. Only when the
/// question asks about price; the sample facts stay authoritative.
bool samplePriceMissing(String raw, Answer local) => partialMiss(raw, local) == 'price';

/// Said before the web sentence. The lookup already happened when this is shown.
const lookedUpLine = 'My Medicare files do not have that, so I looked it up on the public web.';
const priceLookedUpLine = 'My Medicare files do not have a price for that, so I looked it up on the public web.';
const noWebResultLine = 'I looked on the public web too, but I could not find a reliable answer. For a reliable answer, check Medicare.gov or call 1-800-MEDICARE.';
const privateAccountLine = 'I cannot look up your own Medicare account, bills, or claims, and I will not search the web for them. Log in at Medicare.gov or call 1-800-MEDICARE.';
const noWebLookupLine = 'I could not look this up on the web right now. For a reliable answer, check Medicare.gov or call 1-800-MEDICARE.';

Answer attachGap(Answer local, GapNote note, {String lead = lookedUpLine, String question = ''}) {
  final summary = _clip(dropAffirmations(_plainWeb(note.text), question: question), 420);
  final source = note.source.trim().isEmpty ? 'a public web page' : note.source.trim();
  final url = note.url.trim();
  final extra = 'From the web ($source): $summary${url.isEmpty ? '' : '\nSource: $source, $url'}';
  final spokenExtra = 'I looked it up on the public web. From the web, $source. ${_clip(_unlinked(summary), 220)}';
  return Answer(
    text: '${local.text}\n\n$lead\n\n$extra',
    spoken: '${local.spoken} $spokenExtra',
    cards: local.cards,
    sourceLabel: '${local.sourceLabel}, then the web',
    confident: false,
    topic: local.topic,
    crisis: local.crisis,
  );
}

/// The web was allowed but gave nothing usable. [tried] is false when there was no key,
/// so the app never says it searched when it did not.
Answer attachNoWeb(Answer local, {required bool tried}) {
  final line = tried ? noWebResultLine : noWebLookupLine;
  return Answer(
    text: '${local.text}\n\n$line',
    spoken: '${local.spoken} $line',
    cards: local.cards,
    sourceLabel: local.sourceLabel,
    confident: local.confident,
    topic: local.topic,
    crisis: local.crisis,
  );
}

/// A private account question is declined. It never goes to the local model or the web.
Answer attachPrivate(Answer local) => Answer(
      text: '${local.text}\n\n$privateAccountLine',
      spoken: '${local.spoken} $privateAccountLine',
      cards: local.cards,
      sourceLabel: local.sourceLabel,
      confident: true,
      topic: local.topic,
      crisis: local.crisis,
    );

/// Markdown links become their words. Bare citation markers are dropped.
String _plainWeb(String text) => text
    .replaceAll(RegExp(r'\[\[\d+\]\]\([^)]*\)'), '')
    .replaceAllMapped(RegExp(r'\[([^\]]+)\]\((https?://[^)]+)\)'), (m) => m.group(1)!)
    .replaceAll(RegExp(r'\*\*|__'), '')
    .trim();

/// Eve never reads a web address.
String _unlinked(String text) => text.replaceAll(RegExp(r'\(?https?://\S+\)?'), '').replaceAll(RegExp(r'\s+'), ' ').trim();

/// Keeps a leading "Yes." only when it answers a yes or no question.
String dropLeadingYesUnless(String text, String question) => question.isNotEmpty && yesNoQuestion(question) ? text.trim() : dropLeadingYes(text);

/// A bare "Yes." (or "Sure.") at the start of a local reply reads oddly after the file sentence.
String dropLeadingYes(String text) {
  final trimmed = text.trimLeft();
  final cut = trimmed.replaceFirst(RegExp(r'^(?:yes|yeah|yep|sure|absolutely|certainly)\s*[.,!:;-]+\s*', caseSensitive: false), '');
  if (cut.trim().isEmpty) return text.trim();
  return cut == trimmed ? trimmed.trimRight() : '${cut[0].toUpperCase()}${cut.substring(1)}'.trimRight();
}

final _phone = RegExp(r'(?:[,;]?\s*\b(?:phone|tel|telephone|call|fax)\b:?\s*)?(?:\+?1[\s.-]?)?\(?\b\d{3}\)?[\s.-]?\d{3}[\s.-]\d{4}\b', caseSensitive: false);
final _url = RegExp(r'\(?\b(?:https?://|www\.)\S+\)?', caseSensitive: false);
final _street = RegExp(
    r"(?:,?\s*\bat\b)?\s*\b\d{1,6}(?:\s+[NSEW]\.?)?(?:\s+[A-Z0-9][A-Za-z0-9'.-]*){0,4}?\s+(?:St|Street|Ave|Avenue|Rd|Road|Blvd|Boulevard|Dr|Drive|Way|Ln|Lane|Pkwy|Parkway|Ct|Court|Pl|Place|Hwy|Highway|Cir|Circle|Ter|Terrace)\b(?:,?\s*(?:Suite|Ste|Unit|#)\s*[\w-]+)?");

/// What Eve may say from a local reply: no phone numbers, street addresses, or web addresses.
/// They stay in the displayed text and the cards; speech says they are on screen.
/// [shown] is the displayed text; when it has phones or addresses the service already left out
/// of [spoken], Eve still says they are on screen.
String speakableLocal(String spoken, {int limit = 260, String shown = ''}) {
  var out = spoken.trim();
  final hadPhone = _phone.hasMatch(out) || _phone.hasMatch(shown);
  final hadStreet = _street.hasMatch(out) || _street.hasMatch(shown);
  final hadUrl = _url.hasMatch(out) || _url.hasMatch(shown);
  out = out.replaceAll(_url, '').replaceAll(_street, '').replaceAll(_phone, '');
  out = out
      .replaceAll(RegExp(r'\s*\(\s*\)'), '')
      .replaceAllMapped(RegExp(r'\s+([,;:.])'), (m) => m.group(1)!)
      .replaceAllMapped(RegExp(r'([,;:])(?:\s*[,;:])+'), (m) => m.group(1)!)
      .replaceAllMapped(RegExp(r'[,;:]\s*([.!?])'), (m) => m.group(1)!)
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  // "For example: A; B." reads better as "For example, A and B."
  out = out.replaceAllMapped(RegExp(r'For example:\s*([^;.]+);\s*([^;.]+)\.'), (m) => 'For example, ${m.group(1)!.trim()} and ${m.group(2)!.trim()}.');
  out = out.replaceAll(RegExp(r'For example:\s*'), 'For example, ');
  out = _clip(out, limit);
  if (hadPhone || hadStreet || hadUrl) {
    final what = hadPhone && hadStreet
        ? 'Their phone numbers and addresses are on screen.'
        : hadPhone
            ? 'Their phone numbers are on screen.'
            : hadStreet
                ? 'Their addresses are on screen.'
                : 'The link is on screen.';
    out = out.isEmpty ? what : '$out $what';
  }
  return out;
}

/// Keeps the sample-file sentence and adds one labeled local sentence plus the row cards.
Answer attachLocal(Answer local, LocalNote note, {String question = ''}) {
  final source = note.source.trim().isEmpty ? 'Local Medicare files' : note.source.trim();
  final detail = note.detail.trim();
  final summary = _clip(dropAffirmations(dropLeadingYesUnless(note.text.trim(), question), question: question), 900);
  final spoken = speakableLocal(dropLeadingYesUnless(note.spoken.trim().isEmpty ? summary : note.spoken.trim(), question), shown: summary);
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

/// The single ask path's answer step: file answer (with scope guards), then the local Medicare
/// files, then the public web, then one spoken-text clean-up for every source.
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
  Duration webTimeout = const Duration(seconds: 40),
}) async {
  final answer = await _answerWithLookup(raw, profile, facts,
      last: last, lookup: lookup, localFiles: localFiles, history: history, lane: lane, localTimeout: localTimeout, webTimeout: webTimeout);
  return finalizeAnswer(answer, raw);
}

Future<Answer> _answerWithLookup(
  String raw,
  ProfileFacts profile,
  Facts facts, {
  Topic? last,
  GapLookup? lookup,
  LocalLookup? localFiles,
  required List<LocalTurn> history,
  required String lane,
  required Duration localTimeout,
  required Duration webTimeout,
}) async {
  // One referent resolver for every path: a follow-up that points back ("is it on my plan?",
  // "is she accepting new patients?", "what about in Denver?") becomes a self-contained question
  // about the right entity, and the sample files, the local files, and the web all get that question.
  // A crisis turn is never rewritten or held for a clarifying question.
  final urgent = crisisKind(raw) != null || answerQuestion(raw, profile, facts, last).crisis != null;
  // A reply naming the doctor after "Which doctor do you mean?" carries into the pending network question.
  final picked = urgent ? null : doctorReply(raw, history, facts, profile: profile);
  final resolved = urgent
      ? Resolution(raw)
      : picked ?? resolveFollowUp(raw, facts, history: history, last: last, profile: profile);
  if (resolved.clarify != null) return clarifyAnswer(resolved.clarify!, last);
  final q = resolved.question;
  // A network question about a provider or facility: the honest network line, the local facts about that
  // place or person, and never the web. "Is my doctor on my plan?" with no doctor named asks which doctor.
  final net = urgent ? null : networkAsk(q, facts);
  if (net != null) {
    var ask = net;
    if (ask.type == 'doctor' && ask.name == null) {
      final who = picked ?? namedReferent('doctor', history, facts, last: last, profile: profile);
      if (who.clarify != null) return clarifyAnswer(who.clarify!, last);
      ask = NetworkAsk('doctor', who.used!.name);
    }
    final answer = networkAnswer(ask, facts);
    if (localFiles == null) return answer;
    final localQ = ask.type == 'doctor' && ask.name != null ? 'Is ${doctorQueryName(ask.name!)} in my network?' : q;
    try {
      final note = await localFiles(LocalQuery(question: localQ, history: history, zip: profile.zip, lane: lane)).timeout(localTimeout);
      final shown = note?.cards.where(providerCard).toList() ?? const <FactCard>[];
      if (note != null && shown.isNotEmpty && !note.clarify) {
        return attachLocal(answer, LocalNote(text: note.text, spoken: note.spoken, source: note.source, detail: note.detail, cards: shown), question: raw);
      }
    } catch (_) {}
    return answer;
  }
  final local = entityGuard(q, scopeGuard(q, answerQuestion(q, profile, facts, last), profile, facts), facts, used: resolved.used);
  if (local.crisis != null) return local;
  final miss = shouldAskLocal(local);
  if (miss && (privateAccount(q) || privateAccount(raw))) return attachPrivate(local);
  // A general sample answer (an FAQ, or the sample plan) to a question that asks for real places, plans, or
  // entities keeps its text and gets the local files' answer and cards below it. A specific sample answer stays final.
  if (!miss && localFiles != null && genericSampleAnswer(q, local, facts)) {
    try {
      final note = await localFiles(LocalQuery(question: q, history: history, zip: profile.zip, lane: lane)).timeout(localTimeout);
      if (note != null && note.text.trim().isNotEmpty) return note.clarify ? clarifyFromLocal(note, last) : attachLocal(local, note, question: raw);
    } catch (_) {}
    return local;
  }
  // A final sample answer that lacks the asked-for fact (no sample price, no amount, other year).
  final partial = partialMiss(q, local);
  // A missing drug price goes straight to the web (the local files hold coverage, not retail prices).
  if (localFiles != null && (miss || (partial != null && partial != 'price'))) {
    try {
      final note = await localFiles(LocalQuery(question: q, history: history, zip: profile.zip, lane: lane)).timeout(localTimeout);
      if (note != null && note.text.trim().isNotEmpty) return note.clarify ? clarifyFromLocal(note, last) : attachLocal(local, note, question: raw);
    } catch (_) {
      // Service or Ollama down, or too slow: keep the file sentence and move on.
    }
  }
  // The web gate reads both the user's words and the resolved question; either one can keep it closed.
  if (partial == null && !(shouldLookUp(q, local) && shouldLookUp(raw, local))) return local;
  if (lookup == null) return attachNoWeb(local, tried: false);
  try {
    final drug = local.topic.drugName;
    final query = partial == 'price' && drug != null && !norm(q).contains(norm(drug)) ? '$q (the medicine is $drug)' : q;
    final note = await lookup(query).timeout(webTimeout);
    if (note == null || note.text.trim().isEmpty) return attachNoWeb(local, tried: true);
    return attachGap(local, note, lead: partial != null ? partialLookedUpLine(partial) : lookedUpLine, question: raw);
  } catch (_) {
    return attachNoWeb(local, tried: true);
  }
}

/// The entity a question is about (the resolved referent, or one it names) must be what the sample
/// answer is about. When the sample files do not hold that medicine, doctor, hospital, or pharmacy,
/// the answer is an honest miss naming it, never a generic plan, FAQ, or list answer in its place.
/// A doctor miss keeps topic.specialty, so it never goes to the web.
Answer entityGuard(String q, Answer answer, Facts facts, {Mention? used}) {
  if (answer.crisis != null || answer.repeatLast || answer.topic.kind == 'social' || answer.topic.kind == 'clarify') return answer;
  final missed = answer.topic.kind == 'none';
  final named = mentionsIn(q, facts);
  final entities = [if (used != null) used, ...named.where((m) => m.type != used?.type)];
  bool sampleDrug(String name) => facts.drugs.any((d) => [d.name, ...d.aliases].any((x) => x.toLowerCase() == name.toLowerCase()));
  bool sampleDoctor(String name) => facts.clinicians.any((c) => name.toLowerCase().contains(c.name.toLowerCase()) || c.name.toLowerCase().contains(name.toLowerCase().replaceFirst('dr. ', '')));
  for (final e in entities) {
    final off = switch (e.type) {
      'drug' => !sampleDrug(e.name) && (answer.topic.drugName == null || answer.topic.drugName!.toLowerCase() != e.name.toLowerCase()),
      'doctor' => !sampleDoctor(e.name),
      'hospital' || 'pharmacy' => true,
      _ => false,
    };
    if (!off) continue;
    final line = 'I do not have ${e.name} in the sample files, so I will not guess.';
    if (missed) {
      // Already a miss. A question the user typed in full keeps the file sentence; a follow-up whose
      // entity came from the conversation names it, so "the second one" never reads as "that".
      if (!identical(e, used)) return answer;
      final t = answer.topic;
      return Answer(
        text: line,
        spoken: line,
        cards: answer.cards,
        sourceLabel: answer.sourceLabel,
        confident: answer.confident,
        topic: e.type == 'doctor' && t.specialty == null ? Topic(kind: 'none', faqId: t.faqId, drugName: t.drugName, specialty: 'doctor', place: t.place) : t,
      );
    }
    return Answer(
      text: line,
      spoken: line,
      cards: const [],
      sourceLabel: 'Sample files',
      confident: false,
      topic: Topic(kind: 'none', specialty: e.type == 'doctor' ? 'doctor' : null),
    );
  }
  return answer;
}

/// The user's reply to our "Which doctor do you mean?" after a network question about "my doctor":
/// the pending question, with the doctor they named. Null for anything else.
Resolution? doctorReply(String raw, List<LocalTurn> history, Facts facts, {ProfileFacts? profile}) {
  if (history.length < 2) return null;
  final asked = history.last;
  if (asked.role != 'assistant' || !asked.text.startsWith('Which doctor')) return null;
  final pending = history.sublist(0, history.length - 1).lastWhere((t) => t.role == 'user', orElse: () => const LocalTurn(role: 'user', text: ''));
  final net = networkAsk(pending.text, facts);
  if (net == null || net.type != 'doctor' || net.name != null) return null;
  final sample = mentionsIn(raw, facts, profile: profile).where((m) => m.type == 'doctor').toList();
  if (sample.isNotEmpty) return Resolution(pending.text, used: sample.first, changed: true);
  final bare = raw.trim().replaceFirst(RegExp(r'[.?!]+$'), '')
      .replaceFirst(RegExp(r"^(?:it'?s|it is|that'?s|my doctor is|my doctor'?s|her name is|his name is|the doctor is|i see|i mean)\s+", caseSensitive: false), '')
      .replaceFirst(RegExp(r'^(?:dr\.?|doctor)\s+', caseSensitive: false), '');
  if (!RegExp(r"^[A-Za-z][A-Za-z'.-]*(?:\s+[A-Za-z][A-Za-z'.-]*){0,3}$").hasMatch(bare)) return null;
  const notNames = {'yes', 'no', 'nope', 'never', 'nevermind', 'ok', 'okay', 'what', 'why', 'how', 'i', 'not', 'none', 'skip', 'cancel', 'forget', 'thanks', 'thank', 'stop', 'help', 'dunno', 'unsure', 'idk'};
  if (notNames.contains(bare.split(RegExp(r'\s+')).first.toLowerCase())) return null;
  final name = bare.split(RegExp(r'\s+')).map((w) => '${w[0].toUpperCase()}${w.substring(1)}').join(' ');
  return Resolution(pending.text, used: Mention('doctor', 'Dr. $name'), changed: true);
}

/// The sample answer is general (an FAQ, or the sample plan with no other entity) while the question asks for
/// real entities: a kind of place or plan together with a place or a plan filter ("Part D plans in WA",
/// "wheelchair suppliers in Denver", "$0 premium plans in 98101"), or a named plan, hospital, or pharmacy
/// the sample files do not hold. Defined by what the answer and question contain, not by phrases.
bool genericSampleAnswer(String q, Answer a, Facts facts) {
  if (a.crisis != null || a.repeatLast) return false;
  if (a.topic.kind != 'faq' && a.topic.kind != 'plan') return false;
  final samplePlans = facts.plans.map((p) => p.name.toLowerCase()).toSet();
  // Any card other than the sample plan means the sample files answered about a real entity.
  if (a.cards.any((c) => !(c.type == 'plan' && samplePlans.contains(c.name.toLowerCase())))) return false;
  final mentions = mentionsIn(q, facts);
  final otherEntity = mentions.any((m) =>
      (m.type == 'plan' && !samplePlans.contains(m.name.toLowerCase())) || m.type == 'hospital' || m.type == 'pharmacy');
  if (otherEntity) return true;
  final n = norm(q);
  if (!_listNoun.hasMatch(n)) return false;
  final place = mentions.any((m) => m.type == 'place') || RegExp(r'\b(near me|nearby|in my area|around here|close to me)\b').hasMatch(n) || _stateIn.hasMatch(q);
  return place || _planFilter.hasMatch(q.toLowerCase());
}

final _listNoun = RegExp(r"\b(plans|plan options|drug plans?|part d plans?|advantage plans?|medigap plans?|hospitals?|pharmac(?:y|ies)|suppliers?|"
    r"nursing homes?|skilled nursing|dialysis (?:centers?|clinics?|facilit(?:y|ies))|home health|hospices?|rehab|facilit(?:y|ies)|clinics?|urgent care|"
    r"doctors?|specialists?|providers?|[a-z]+ologists?|[a-z]+iatrists?|surgeons?|dentists?)\b");
final _planFilter = RegExp(r"(\$\s?\d|\bzero[- ]premium|\bno (?:monthly )?premium|\bpremium[- ]free|\bcheapest|\blowest|\bleast expensive|\bunder\b|\bless than\b|"
    r"\b\d(?:\.\d)?\s*\+?\s*-?stars?|\bstars? or (?:more|higher|better)|\b(?:best|top|highest)[- ]rated|\bout[- ]of[- ]pocket max)");
final _stateIn = RegExp(r"\b(?:in|for|across)\s+(?:[A-Z]{2}\b|Alabama|Alaska|Arizona|Arkansas|California|Colorado|Connecticut|Delaware|Florida|Georgia|Hawaii|Idaho|Illinois|"
    r"Indiana|Iowa|Kansas|Kentucky|Louisiana|Maine|Maryland|Massachusetts|Michigan|Minnesota|Mississippi|Missouri|Montana|Nebraska|Nevada|New Hampshire|New Jersey|"
    r"New Mexico|New York|North Carolina|North Dakota|Ohio|Oklahoma|Oregon|Pennsylvania|Rhode Island|South Carolina|South Dakota|Tennessee|Texas|Utah|Vermont|"
    r"Virginia|Washington|West Virginia|Wisconsin|Wyoming)\b");

/// The local files ask which one they mean (several plans match a name). The options are the cards,
/// so the reply ("the second one", or a name) resolves against them.
Answer clarifyFromLocal(LocalNote note, Topic? last) {
  final spoken = speakableLocal(note.spoken.trim().isEmpty ? note.text : note.spoken, shown: note.text);
  return Answer(
    text: note.text.trim(),
    spoken: spoken,
    cards: note.cards,
    sourceLabel: 'Local Medicare files',
    confident: true,
    topic: Topic(kind: 'clarify', faqId: last?.faqId, drugName: last?.drugName, specialty: last?.specialty, place: last?.place),
  );
}

/// A short clarifying question instead of a guess. The lane keeps its earlier topic.
Answer clarifyAnswer(String question, Topic? last) => Answer(
      text: question,
      spoken: question,
      cards: const [],
      sourceLabel: 'Companion',
      confident: true,
      topic: Topic(kind: 'clarify', faqId: last?.faqId, drugName: last?.drugName, specialty: last?.specialty, place: last?.place),
    );

String _clip(String text, int max) {
  final clean = text.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (clean.length <= max) return clean;
  final cut = clean.substring(0, max);
  final stop = cut.lastIndexOf('. ');
  if (stop > 80) return cut.substring(0, stop + 1);
  return cut.trim();
}
