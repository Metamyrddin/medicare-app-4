// Category guards applied around the sample engine (2026-11-30, "make the fixes general").
// answerQuestion is unchanged; these run in answerWithLookup, the single ask path.
import 'engine.dart';
import 'models.dart';

// ------------------------------------------------------------------ crisis, across phrasings

final _selfHarmWide = RegExp(
    r"\b(kill myself|killing myself|end my life|end it all|take my own life|want to die|wanna die|wish i was dead|wish i were dead|better off dead|"
    r"don't want to live|dont want to live|do not want to live|no reason to live|suicidal|suicide|hurt myself|harm myself|hurting myself|self harm|cut myself)\b");

final _emergencyWide = RegExp(
    r"\b(can't breathe|cant breathe|cannot breathe|can't breath|cant breath|can not breathe|trouble breathing|hard to breathe|not breathing|stopped breathing|"
    r"having a heart attack|having a stroke|having a seizure|chest pain|chest pains|chest hurts|chest is tight|crushing chest|"
    r"face is drooping|face drooping|slurred speech|passed out|unconscious|unresponsive|won't wake up|wont wake up|"
    r"overdosed|overdosing|took too many|too many pills|bleeding badly|bleeding a lot|won't stop bleeding|choking)\b");

/// A first-person or present-tense emergency the engine's narrower detector missed.
String? crisisKind(String raw) {
  final q = norm(raw);
  if (_selfHarmWide.hasMatch(q)) return '988';
  if (_emergencyWide.hasMatch(q)) {
    // "chest pain" alone could be a coverage question about a past event; keep it urgent only with a present cue.
    final chestOnly = RegExp(r'\b(chest pain|chest pains)\b').hasMatch(q) && !RegExp(r"\b(i|i'm|im|my|me|he|she|they|having|have|has|right now|now)\b").hasMatch(q);
    if (!chestOnly) return '911';
  }
  return null;
}

const crisis911Line = 'Call 911 now.';
const crisis988Line = 'If you are thinking about hurting yourself, call or text 988 now. The 988 Suicide and Crisis Lifeline is free and open all day and night.';

Answer crisisAnswer(String kind) {
  final line = kind == '911' ? crisis911Line : crisis988Line;
  return Answer(text: line, spoken: line, cards: const [], sourceLabel: 'Crisis line', confident: true, topic: Topic(kind: 'social'), crisis: kind);
}

// ------------------------------------------------------------------ own account and other people

final _ownAccount = RegExp(
    r"\b(my medicare number|my medicare card|my medicare card number|my medicare id|my member id|my id number|my card number|my mbi|"
    r"my bill|my bills|my claim|my claims|my account|my plan account|my statement|my statements|my eob|my msn|my summary notice|my balance|"
    r"my payment|my payments|my payment history|my social security number|my ssn|my login|my log in|my password|my username|my user name|"
    r"medicare summary notice|my application|my enrollment status|my appeal status|my case number|my reference number|"
    r"do i owe|i owe|did my claim|was my claim|is my claim|have i met my deductible|how much have i paid|how much have i spent|am i enrolled|am i signed up|"
    r"is my application|did my application|when does my coverage start|what is my start date|my coverage start)\b");

/// A question about the person's own account. It is declined, never looked up.
bool privateAccount(String raw) => _ownAccount.hasMatch(norm(raw));

final _relation = RegExp(
    r"\b(my|his|her|their|our)\s+(husband|wife|spouse|partner|son|daughter|mother|mom|father|dad|brother|sister|friend|neighbor|neighbour|"
    r"grandson|granddaughter|grandmother|grandfather|grandma|grandpa|parent|parents|kid|kids|child|children|aunt|uncle|cousin|patient|client)\b");

const _notNames = {'what', 'it', 'that', 'there', 'here', 'who', 'he', 'she', 'let', 'medicare', 'today', 'everyone', 'one', 'where', 'how', 'when', 'part', 'plan', 'doctor'};

/// Someone other than the sample profile ("my husband's medicines", "James's plan").
bool otherPerson(String raw, ProfileFacts profile) {
  if (_relation.hasMatch(norm(raw))) return true;
  for (final m in RegExp(r"\b([A-Z][a-z]+)(?:'s|’s)\b").allMatches(raw)) {
    final name = m.group(1)!.toLowerCase();
    if (_notNames.contains(name) || name == profile.firstName.toLowerCase()) continue;
    return true;
  }
  for (final m in RegExp(r"\b(?:for|about|does)\s+([A-Z][a-z]+)\b").allMatches(raw)) {
    final name = m.group(1)!.toLowerCase();
    if (_notNames.contains(name) || name == profile.firstName.toLowerCase()) continue;
    if (RegExp(r'\b(medicines|medications|prescriptions|meds|drugs|conditions|diagnoses|take|takes)\b').hasMatch(norm(raw))) return true;
  }
  return false;
}

/// A doctor or person lookup in any phrasing. Never sent to the web.
bool personLookup(String raw) {
  final q = norm(raw);
  if (RegExp(r"\b(who is|who's|whos|dr|doctor|doctors|physician|physicians|find a|near me|specialist|specialists|clinician|clinicians|provider|providers|"
          r"dentist|dentists|surgeon|surgeons|internist|internists|psychiatrist|psychiatrists|therapist|therapists|chiropractor|chiropractors|nurse practitioner|"
          r"npi|\w+ologists?|\w+iatrists?|\w+icians?|office hours|accepting new patients|bedside manner)\b")
      .hasMatch(q)) {
    return true;
  }
  // "Where does Adam Alessio practice?", "Look up Jane Doe", "Adam Alessio's phone number".
  final cue = RegExp(r"\b(look up|lookup|tell me about|where does|where is|contact|reach|phone number|email|practice|office|reviews?)\b").hasMatch(q) ||
      RegExp(r"[A-Z][a-z]+(?:'s|’s) (phone|number|address|office|email|practice|clinic)").hasMatch(raw);
  final name = RegExp(r"\b[A-Z][a-z]+ [A-Z][a-z]+(?:'s)?\b").allMatches(raw).any((m) => !_notPersonPhrase.hasMatch(m.group(0)!));
  return cue && name;
}

final _notPersonPhrase = RegExp(
    r"^(Social Security|Medicare Advantage|Original Medicare|Extra Help|Part [A-D]|Super Bowl|United States|New York|Los Angeles|San Francisco|San Diego|"
    r"Las Vegas|St Louis|Salt Lake|Care Compare|Medicare Rx|Rx Preferred|Medicare Part|Medicare Savings|Savings Program|Open Enrollment|Special Enrollment|"
    r"General Enrollment|Veterans Affairs|Medicare Summary|Summary Notice|White House|North Carolina|South Carolina|North Dakota|South Dakota|West Virginia|"
    r"New Jersey|New Mexico|New Hampshire|Rhode Island|Puerto Rico|District Of|Washington State|Look Up|Tell Me|Where Is|Where Does)", caseSensitive: false);

// ------------------------------------------------------------------ wrong-scope substitution

const _fileMissText =
    'I do not have that in the sample files, so I will not guess. I can talk about Medicare parts, enrollment, Extra Help, your sample plan, medicines on the sample list, or doctors in Seattle, Denver, Miami, Dallas, and Phoenix.';
const _fileMissSpoken = 'I do not have that in the sample files, so I will not guess.';

Answer _miss(String text, String spoken, {String? specialty}) =>
    Answer(text: text, spoken: spoken, cards: const [], sourceLabel: 'Sample files', confident: true, topic: Topic(kind: 'none', specialty: specialty));

final _carrier = RegExp(
    r"\b(humana|aetna|cigna|wellcare|unitedhealthcare|united healthcare|uhc|kaiser|anthem|blue cross|blue shield|bcbs|mutual of omaha|devoted|clover|"
    r"scan health|elixir|silverscript|wellpoint|molina|highmark|regence|premera|healthspring|alignment health|zing|essence|ucare|medica|healthpartners|"
    r"bright health|oscar|caresource|lasso|longevity|sierra health|priority health|geisinger|providence|moda)\b");

/// A plan the question names that is not the sample profile's plan, or a standard Medicare
/// amount (Part A or B premium or deductible, IRMAA, Medigap) the sample plan card does not hold.
bool otherPlanNamed(String raw, String profilePlan) {
  final q = norm(raw);
  if (q.contains(norm(profilePlan))) return false;
  if (_carrier.hasMatch(q)) return true;
  if (RegExp(r'\baarp\b').hasMatch(q) && RegExp(r'\b(advantage|supplement|medigap|choice|patriot|walgreens|saver|dual)\b').hasMatch(q)) return true;
  if (RegExp(r'\bpart [abd] (premium|premiums|deductible|deductibles)\b|\b(premium|deductible) for part [abd]\b|\birmaa\b|\bmedigap\b|\bsupplement plan\b|\bplan [a-n] (premium|deductible|cost)\b').hasMatch(q)) return true;
  return false;
}

const _followFiller = {
  'how', 'much', 'is', 'it', 'that', 'this', 'the', 'price', 'prices', 'cost', 'costs', 'does', 'do', 'what', 'about', 'of', 'for', 'a', 'one', 'and', 'whats',
  "what's", 'please', 'again', 'then', 'so', 'its', "it's", 'same', 'drug', 'medicine', 'pill', 'pills', 'say', 'tell', 'me', 'cost?', 'would', 'will', 'be',
};

bool _bareFollowUp(String q) => q.split(' ').where((w) => w.isNotEmpty).every(_followFiller.contains);

bool _namesDrug(String q, Iterable<Drug> drugs) =>
    drugs.any((d) => [d.name, ...d.aliases].any((n) => RegExp('\\b${RegExp.escape(n.toLowerCase())}\\b').hasMatch(q)));

final _unknownSpecialty = RegExp(r"\b([a-z]+(?:ologist|iatrist|ician|ographer|ist)|chiropractor|nurse practitioner|physician assistant|ent|ob ?gyn|gyn)(s?)\b");
const _genericPeople = {'physician', 'clinician', 'specialist', 'list', 'exist', 'assist', 'insist', 'artist', 'dentist', 'internist', 'psychiatrist', 'optometrist', 'oncologist', 'cardiologist', 'radiologist', 'pathologist', 'endocrinologist', 'dermatologist', 'ophthalmologist'};

String? unknownSpecialtyWord(String raw) {
  for (final m in _unknownSpecialty.allMatches(norm(raw))) {
    final word = m.group(1)!;
    if (!_genericPeople.contains(word)) return word;
  }
  return null;
}

/// Turns a sample answer that quietly answers about a different entity than the one asked
/// (another drug, plan, person, specialty, or city) into an honest miss. Crisis turns asked in
/// phrasings the engine missed become the crisis line. Anything else is returned unchanged.
Answer scopeGuard(String raw, Answer answer, ProfileFacts profile, Facts facts) {
  if (answer.crisis != null || answer.repeatLast) return answer;
  final urgent = crisisKind(raw);
  if (urgent != null) return crisisAnswer(urgent);
  final q = norm(raw);
  final kind = answer.topic.kind;
  final first = profile.firstName;

  final personal = kind == 'meds' ||
      kind == 'plan' ||
      answer.text.startsWith("$first's saved conditions") ||
      answer.text.contains("on $first's saved list") ||
      RegExp(r'\b(medicines|medications|prescriptions|meds|conditions|diagnoses|diagnosis|plan|premium|deductible|bill|bills|claim|claims|medicare number|medicare card|take|takes)\b').hasMatch(q);
  if (personal && otherPerson(raw, profile)) {
    final text = "I only have $first's sample profile, so I will not answer with it for someone else. They can log in at Medicare.gov or call 1-800-MEDICARE.";
    return Answer(text: text, spoken: text, cards: const [], sourceLabel: 'Sample profile', confident: true, topic: Topic(kind: 'social'));
  }

  if (kind == 'drug') {
    final shown = facts.drugs.where((d) => answer.cards.any((c) => c.name == d.name));
    if (!_namesDrug(q, shown) && !_bareFollowUp(q)) {
      // A follow-up that names a different medicine: never answer with the previous one.
      return _miss(_fileMissText, _fileMissSpoken);
    }
  }

  if (kind == 'plan') {
    final plan = facts.planById(profile.planId)?.name ?? '';
    if (otherPlanNamed(raw, plan)) {
      final text = 'I do not have that plan or amount in the sample plan file, so I will not use ${plan.isEmpty ? 'the sample plan' : plan} in its place.';
      return _miss(text, 'I do not have that plan or amount in the sample plan file.');
    }
  }

  if (kind == 'clinician') {
    final unknown = answer.topic.specialty == null ? unknownSpecialtyWord(raw) : null;
    if (unknown != null && answer.cards.isNotEmpty) {
      final plural = unknown.endsWith('s') ? unknown : '${unknown}s';
      final text = 'I do not have any $plural in my sample clinician file, so I will not show a different kind of doctor. '
          'To find one near you, use Care Compare on Medicare.gov or call 1-800-MEDICARE.';
      return _miss(text, text, specialty: unknown);
    }
    if (answer.cards.isEmpty && answer.topic.specialty != null) {
      // Known specialty with nobody in that sample city: an honest miss the local files may answer.
      return Answer(
          text: answer.text, spoken: answer.spoken, cards: const [], sourceLabel: answer.sourceLabel, confident: true, topic: Topic(kind: 'none', specialty: answer.topic.specialty));
    }
  }
  return answer;
}

// ------------------------------------------------------------------ partial sample answers

bool _asksAmount(String q) {
  if (RegExp(r"\bhow much\b").hasMatch(q)) return true;
  if (RegExp(r"\bwhat(?: is|'s| s| are)? the (cost|costs|price|prices|amount|rate|limit|maximum|cap)\b").hasMatch(q)) return true;
  return RegExp(r"\b(premium|premiums|deductible|deductibles|copay|copays|copayment|coinsurance|out of pocket|cap|income limit|penalty amount)\b").hasMatch(q) &&
      !RegExp(r"\b(cover|covers|covered|coverage)\b").hasMatch(q);
}

/// Why a final sample answer is missing the fact the question asked for, or null.
/// `price`: a sample-list drug with no sample price. `amount`: an FAQ that has no amount for an
/// amount question. `year:<yyyy>`: a year the sample answer does not cover.
String? partialMiss(String raw, Answer answer) {
  if (answer.crisis != null || answer.repeatLast || privateAccount(raw) || personLookup(raw)) return null;
  final q = norm(raw);
  final kind = answer.topic.kind;
  if (kind == 'drug' && answer.text.contains('I do not have a sample price for it, only the tier.') &&
      RegExp(r"\b(how much|price|prices|priced|cost|costs|costing|pay|retail|cash price|list price)\b").hasMatch(q)) {
    return 'price';
  }
  if (kind == 'faq' || kind == 'drug') {
    final year = RegExp(r'\b(20\d\d)\b').firstMatch(q)?.group(1);
    if (year != null && !answer.text.contains(year)) return 'year:$year';
  }
  if (kind == 'faq' && _asksAmount(q) && !RegExp(r'\$\s?\d|\b\d+(\.\d+)?\s?(%|percent)').hasMatch(answer.text)) return 'amount';
  return null;
}

String partialLookedUpLine(String reason) {
  if (reason == 'price') return 'My Medicare files do not have a price for that, so I looked it up on the public web.';
  if (reason.startsWith('year:')) return 'My Medicare files do not have that for ${reason.substring(5)}, so I looked it up on the public web.';
  return 'My Medicare files do not have that amount, so I looked it up on the public web.';
}

// ------------------------------------------------------------------ spoken hygiene

bool yesNoQuestion(String raw) => RegExp(r"^(is|are|am|was|were|do|does|did|can|could|will|would|should|has|have|had|may|might|must|shall|isn't|aren't|doesn't|don't|won't|can't)\b").hasMatch(norm(raw));

final _fillerOpeners = RegExp(r"^(?:great question|good question|that's a great question|that is a great question|happy to help|i'd be happy to help|of course|sure thing|sure|okay|ok|alright)\s*[.,!:;-]+\s*", caseSensitive: false);
final _affirmOpeners = RegExp(r'^(?:yes|yeah|yep|certainly|absolutely|definitely)\s*[.,!:;-]+\s*', caseSensitive: false);

/// Drops a filler opener ("Great question.", "Sure.") from each sentence, and a bare
/// "Yes." / "Certainly." unless the question was a yes or no question.
String dropAffirmations(String text, {String question = ''}) {
  final keepYes = question.isNotEmpty && yesNoQuestion(question);
  final parts = text.split(RegExp(r'(?<=[.!?])\s+'));
  final out = <String>[];
  for (var part in parts) {
    var cut = part;
    for (var i = 0; i < 3; i++) {
      final before = cut;
      cut = cut.replaceFirst(_fillerOpeners, '');
      if (!keepYes) cut = cut.replaceFirst(_affirmOpeners, '');
      if (cut == before) break;
    }
    if (cut.trim().isEmpty) {
      if (part.trim().isNotEmpty && out.isEmpty && parts.length == 1) out.add(part.trim());
      continue;
    }
    if (cut != part) cut = '${cut[0].toUpperCase()}${cut.substring(1)}';
    out.add(cut.trim());
  }
  return out.join(' ');
}

final _vanity = RegExp(r'\b1-800-MEDICARE\b', caseSensitive: false);
final _phoneAny = RegExp(
    r"(?:,?\s*\b(?:which is|that is|or call|call|dial|phone|tel|telephone|fax|tty|at)\b:?\s*)?(?:\+?1[\s.-]?)?(?:\(\d{3}\)\s?|\b\d{3}[\s.-])\d{3}[\s.-]\d{4}\b|\b1?\d{10}\b",
    caseSensitive: false);
final _urlAny = RegExp(r'\(?\b(?:https?://|www\.)\S+\)?', caseSensitive: false);
final _emailAny = RegExp(r'\b[\w.+-]+@[\w-]+\.[\w.-]+\b');
final _streetAny = RegExp(
    r"(?:,?\s*\bat\b)?\s*\b\d{1,6}(?:\s+[NSEW]\.?)?(?:\s+[A-Z0-9][A-Za-z0-9'.-]*){0,4}?\s+(?:St|Street|Ave|Avenue|Rd|Road|Blvd|Boulevard|Dr|Drive|Way|Ln|Lane|Pkwy|Parkway|Ct|Court|Pl|Place|Hwy|Highway|Cir|Circle|Ter|Terrace|Sq|Square)\b(?:,?\s*(?:Suite|Ste|Unit|#)\s*[\w-]+)?|\bP\.?\s?O\.?\s?Box\s+\d+\b");
final _ids = RegExp(r"\b(?:NPI|ID|MBI|member id|claim number|policy number|case number)\b[:#]?\s*(?=[A-Z0-9-]*\d)[A-Z0-9-]{6,}\b|\b[1-9][A-Z][A-Z0-9]\d-?[A-Z][A-Z0-9]\d-?[A-Z]{2}\d{2}\b|\b[HSR]\d{4}-\d{3}(?:-\d{1,3})?\b", caseSensitive: false);

/// The one spoken-text cleaner, applied where answer.spoken is finalized. Eve never says a
/// phone number (1-800-MEDICARE, 988 and 911 stay), street address, URL, email, NPI or ID,
/// markdown, bullets, or table pipes, or a filler opener.
String sanitizeSpoken(String spoken, {String question = ''}) {
  var out = spoken.replaceAllMapped(RegExp(r'\[([^\]]+)\]\((?:https?://)?[^)]+\)'), (m) => m.group(1)!);
  out = out
      .replaceAll(RegExp(r'\[\[?\d+\]?\]'), '')
      .replaceAll(RegExp(r'^\s*\|?\s*:?-{3,}.*$', multiLine: true), '')
      .replaceAll(RegExp(r'^\s{0,3}#{1,6}\s*', multiLine: true), '')
      .replaceAll(RegExp(r'^\s*(?:[-*•‣▪]|\d{1,2}[.)])\s+', multiLine: true), '')
      .replaceAll(RegExp(r'\*\*|__|`+|(?<!\w)\*(?!\s)|(?<!\s)\*(?!\w)'), '')
      .replaceAll(RegExp(r'\s*\|\s*'), ', ')
      .replaceAll(RegExp(r'-{3,}'), '')
      .replaceAll(RegExp(r'(?:^|\s)#{1,6}\s+'), ' ')
      .replaceAll(RegExp(r'(?:^|\s)[-*•‣▪]\s+'), ', ');
  final hadPhone = _phoneAny.hasMatch(out);
  final hadStreet = _streetAny.hasMatch(out);
  final hadLink = _urlAny.hasMatch(out) || _emailAny.hasMatch(out);
  out = out.replaceAll(_urlAny, '').replaceAll(_emailAny, '').replaceAll(_ids, '').replaceAll(_streetAny, '').replaceAll(_phoneAny, '');
  out = out
      .replaceAll(RegExp(r'\s*\(\s*\)'), '')
      .replaceAll(RegExp(r'\n+'), '. ')
      .replaceAllMapped(RegExp(r'\s+([,;:.!?])'), (m) => m.group(1)!)
      .replaceAllMapped(RegExp(r'([,;:])(?:\s*[,;:])+'), (m) => m.group(1)!)
      .replaceAllMapped(RegExp(r'[,;:]\s*([.!?])'), (m) => m.group(1)!)
      .replaceAll(RegExp(r'\.(?:\s*\.)+'), '.')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  out = out.replaceAll(RegExp(r'^[,;:.]\s*'), '');
  out = out.replaceAllMapped(RegExp(r'For example:\s*([^;.]+);\s*([^;.]+)\.'), (m) => 'For example, ${m.group(1)!.trim()} and ${m.group(2)!.trim()}.');
  out = out.replaceAll(RegExp(r'For example:\s*'), 'For example, ');
  if (hadPhone || hadStreet || hadLink) {
    // A sentence left hanging by a removed number or address ("TTY users can call.") is dropped.
    out = out
        .split(RegExp(r'(?<=[.!?])\s+'))
        .where((sentence) => !RegExp(r"\b(call|dial|at|is|are|can|reach|contact|to|or|and|number|phone|visit|see|email|write|mail)[.!?]$", caseSensitive: false).hasMatch(sentence.trim()))
        .join(' ');
  }
  out = out.replaceAll(RegExp(r'^[,;:.\s]+'), '').replaceAllMapped(RegExp(r'([.!?])\s*[,;:]\s*'), (m) => '${m.group(1)!} ');
  out = dropAffirmations(out, question: question);
  if ((hadPhone || hadStreet || hadLink) && !out.contains('on screen')) {
    final what = hadPhone && hadStreet
        ? 'Their phone numbers and addresses are on screen.'
        : hadPhone
            ? (_vanity.hasMatch(out) ? '' : 'The phone number is on screen.')
            : hadStreet
                ? 'The address is on screen.'
                : 'The link is on screen.';
    if (what.isNotEmpty) out = out.isEmpty ? what : '$out $what';
  }
  return out;
}

Answer finalizeAnswer(Answer answer, String question) => Answer(
      text: answer.text,
      spoken: sanitizeSpoken(answer.spoken, question: question),
      cards: answer.cards,
      sourceLabel: answer.sourceLabel,
      confident: answer.confident,
      topic: answer.topic,
      crisis: answer.crisis,
      repeatLast: answer.repeatLast,
    );
