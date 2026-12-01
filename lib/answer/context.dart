// 2026-11-30 follow-ups: one conversation-context / referent resolver for every follow-up.
//
// A follow-up that points back ("is it on my plan?", "is she accepting new patients?",
// "what about in Denver?", "and the other one?") is rewritten into a self-contained question
// about the right entity before anything answers it. The same rewritten question goes to the
// sample engine, the local Medicare files service, and the web gate, so every path answers
// about the same thing. Context is built only from the lane's own turns (Chat and Voice are
// separate) plus that lane's last topic. When the referent is ambiguous or missing, the app
// asks one short question instead of guessing. A newly named entity always wins (topic switch).
import 'agent.dart';
import 'engine.dart';
import 'models.dart';

/// Something the conversation mentioned. [type] is one of: drug, doctor, hospital, pharmacy,
/// plan, place, year, specialty, topic.
class Mention {
  const Mention(this.type, this.name, {this.id});
  final String type;
  final String name;
  final String? id;
  String get key => '$type:${name.toLowerCase()}';
  @override
  String toString() => '$type:$name';
}

/// One earlier user turn with what it named and what its answer listed.
class TurnContext {
  TurnContext({required this.raw, required this.question, required this.named, this.listed = const [], this.clarify = false, this.focus});
  final String raw;
  /// The question as resolved (self-contained).
  final String question;
  /// Said by the user in this turn, plus the answer's own focus (topic).
  final List<Mention> named;
  /// Shown in the answer's cards.
  List<Mention> listed;
  /// The answer was a clarifying question.
  bool clarify;
  /// The entity this turn was about (the referent used, or the first one named).
  Mention? focus;
}

class Resolution {
  const Resolution(this.question, {this.clarify, this.options = const [], this.used, this.changed = false});
  final String question;
  /// A short clarifying question to ask instead of answering.
  final String? clarify;
  final List<Mention> options;
  final Mention? used;
  final bool changed;
}

/// Every clarifying question starts "Which ..." and contains this, so the next turn can read it.
const clarifyMark = ' do you mean';

const _typeNoun = {
  'drug': 'medicine',
  'doctor': 'doctor',
  'hospital': 'hospital',
  'pharmacy': 'pharmacy',
  'plan': 'plan',
  'place': 'place',
  'year': 'year',
  'specialty': 'kind of doctor',
  'topic': 'service',
};

// ------------------------------------------------------------------------------------------ mentions

/// Common medicine names beyond the sample list (brand and generic), lower case.
const drugLexicon = {
  'mounjaro', 'ozempic', 'wegovy', 'zepbound', 'trulicity', 'rybelsus', 'victoza', 'byetta', 'jardiance', 'farxiga', 'invokana', 'steglatro',
  'januvia', 'janumet', 'tradjenta', 'glyxambi', 'synjardy', 'xigduo', 'lantus', 'basaglar', 'toujeo', 'tresiba', 'levemir', 'humalog',
  'novolog', 'admelog', 'fiasp', 'lyumjev', 'eliquis', 'xarelto', 'pradaxa', 'savaysa', 'coumadin', 'jantoven', 'entresto', 'brilinta',
  'plavix', 'repatha', 'praluent', 'leqvio', 'nexletol', 'zetia', 'crestor', 'lipitor', 'zocor', 'pravachol', 'livalo', 'vascepa',
  'synthroid', 'levoxyl', 'unithroid', 'armour thyroid', 'zoloft', 'lexapro', 'prozac', 'celexa', 'paxil', 'wellbutrin', 'cymbalta',
  'effexor', 'trintellix', 'abilify', 'seroquel', 'rexulti', 'vraylar', 'lyrica', 'neurontin', 'celebrex', 'mobic', 'humira', 'enbrel',
  'stelara', 'skyrizi', 'rinvoq', 'xeljanz', 'otezla', 'dupixent', 'prolia', 'evenity', 'fosamax', 'boniva', 'trelegy', 'breo', 'anoro',
  'spiriva', 'symbicort', 'advair', 'wixela', 'incruse', 'stiolto', 'ventolin', 'proair', 'singulair', 'flomax', 'myrbetriq', 'gemtesa',
  'vesicare', 'detrol', 'proscar', 'avodart', 'cialis', 'linzess', 'trulance', 'amitiza', 'nexium', 'prilosec', 'protonix', 'pepcid',
  'paxlovid', 'tamiflu', 'valtrex', 'shingrix', 'keytruda', 'ibrance', 'xtandi', 'imbruvica', 'revlimid', 'restasis', 'xiidra',
  'lumigan', 'xalatan', 'aricept', 'namenda', 'leqembi', 'nurtec', 'ubrelvy', 'aimovig', 'emgality', 'ajovy', 'kerendia', 'verquvo',
  'multaq', 'norvasc', 'lasix', 'coreg', 'toprol', 'lopressor', 'cozaar', 'diovan', 'benicar', 'zestril', 'prinivil', 'hydrochlorothiazide',
  'furosemide', 'metoprolol', 'carvedilol', 'losartan', 'valsartan', 'olmesartan', 'amlodipine', 'lisinopril', 'atorvastatin',
  'rosuvastatin', 'simvastatin', 'pravastatin', 'ezetimibe', 'metformin', 'glipizide', 'glimepiride', 'pioglitazone', 'sitagliptin',
  'empagliflozin', 'dapagliflozin', 'semaglutide', 'tirzepatide', 'dulaglutide', 'liraglutide', 'insulin glargine', 'insulin lispro',
  'apixaban', 'rivaroxaban', 'warfarin', 'clopidogrel', 'levothyroxine', 'sertraline', 'escitalopram', 'fluoxetine', 'citalopram',
  'bupropion', 'duloxetine', 'venlafaxine', 'trazodone', 'gabapentin', 'pregabalin', 'meloxicam', 'celecoxib', 'tramadol', 'omeprazole',
  'pantoprazole', 'famotidine', 'montelukast', 'albuterol', 'tamsulosin', 'finasteride', 'donepezil', 'memantine', 'prednisone',
  'allopurinol', 'alendronate', 'spironolactone', 'sacubitril', 'tiotropium',
};

final _drugSuffix = RegExp(r'^[a-z]{3,}(?:statin|pril|sartan|olol|formin|glutide|gliflozin|gliptin|tide|mab|nib|azepam|azole|prazole|dipine|oxacin|cycline|cillin|xaban|gatran|dronate|lukast|terol|olone|afil|lamide|thiazide|parin)$');
final _drugCue = RegExp(r"\b(how much|price|prices|cost|costs|copay|co pay|tier|generic|brand|formulary|covered|cover|covers|prescription|refill|dose|mg|pill|pills|medicine|medicines|medication|medications|drug|drugs|take|taking)\b");

/// Capitalized words that are never a medicine.
const _notDrug = {
  'medicare', 'medicaid', 'part', 'plan', 'plans', 'aarp', 'humana', 'aetna', 'cigna', 'unitedhealthcare', 'uhc', 'kaiser', 'wellcare', 'anthem',
  'blue', 'cross', 'shield', 'regence', 'premera', 'molina', 'devoted', 'clover', 'scan', 'i', 'the', 'my', 'dr', 'doctor', 'hospital',
  'pharmacy', 'cvs', 'walgreens', 'walmart', 'costco', 'rite', 'aid', 'kroger', 'safeway', 'publix', 'extra', 'help', 'original', 'advantage',
  'supplement', 'medigap', 'social', 'security', 'eve', 'what', 'how', 'is', 'does', 'do', 'can', 'and', 'about', 'tier', 'generic', 'brand',
  'monday', 'tuesday', 'wednesday', 'thursday', 'friday', 'saturday', 'sunday', 'january', 'february', 'march', 'april', 'may', 'june', 'july',
  'august', 'september', 'october', 'november', 'december', 'english', 'spanish', 'ok', 'okay', 'thanks', 'please', 'rx', 'preferred',
};

final _carrierPlan = RegExp(
    r"\b((?:AARP|Humana|Aetna|Cigna|UnitedHealthcare|UHC|Wellcare|WellCare|Kaiser(?: Permanente)?|Anthem|Blue Cross|Regence|Premera|Molina|Devoted|Clover|SCAN|Alignment|Highmark|Excellus|HealthPartners|Priority Health)(?:\s+[A-Z0-9][\w+&'-]*){0,6}(?:\s+\((?:HMO|PPO|PFFS|HMO-POS|MSA|PDP)\))?)");
final _hospitalName = RegExp(r"\b((?:[A-Z][\w'&.-]*\s+){1,6}(?:Hospital|Medical Center|Medical Ctr|Health Center|Infirmary|Regional Medical Center))\b");
final _pharmacyName = RegExp(r"\b((?:CVS|Walgreens|Rite Aid|Walmart|Costco|Kroger|Safeway|Fred Meyer|Publix|Bartell(?:'s)?|Albertsons|Target|Sam's Club)(?:\s+[Pp]harmacy)?|(?:[A-Z][\w'&-]*\s+){1,4}Pharmacy)\b");
final _doctorName = RegExp(r"\b(Dr\.?\s+[A-Z][a-zA-Z'-]+(?:\s+[A-Z][a-zA-Z'-]+)?)");
final _specialtyWord = RegExp(
    r"\b((?:[a-z]+ologists?|[a-z]+iatrists?|pediatricians?|geriatricians?|internists?|surgeons?|dentists?|optometrists?|chiropractors?|nurse practitioners?|(?:heart|skin|eye|foot|kidney|lung|bone|brain|nerve|stomach|cancer|diabetes|family|primary care|ent) doctors?|primary care))\b");
final _year = RegExp(r'\b(20[2-4]\d)\b');
final _zip = RegExp(r'\b(\d{5})\b');
final _coverSubject = RegExp(r"\b(?:cover|covers|covered|pay for|pays for)\s+(?!it\b|that\b|this\b|them\b|those\b)([a-z][a-z '-]{2,50}?)\s*(?:[?.!]|$)", caseSensitive: false);

String _cap(String s) => s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';

/// Medicines named in [raw], as the user wrote them (sample names and aliases first).
List<Mention> drugsIn(String raw, Facts facts) {
  final n = norm(raw);
  final out = <Mention>[];
  final seen = <String>{};
  void add(String name) {
    final k = name.toLowerCase();
    if (seen.add(k)) out.add(Mention('drug', name));
  }

  for (final drug in facts.drugs) {
    for (final name in [drug.name, ...drug.aliases]) {
      if (RegExp('\\b${RegExp.escape(name.toLowerCase())}\\b').hasMatch(n)) add(name == drug.name ? drug.name : _cap(name));
    }
  }
  for (final name in drugLexicon) {
    if (RegExp('\\b${RegExp.escape(name)}\\b').hasMatch(n)) add(_cap(name));
  }
  final tokens = RegExp(r"[A-Za-z][A-Za-z'-]+").allMatches(raw).toList();
  final known = out.isNotEmpty;
  for (var i = 0; i < tokens.length; i++) {
    final word = tokens[i].group(0)!;
    final low = word.toLowerCase();
    if (_notDrug.contains(low) || seen.contains(low)) continue;
    final suffix = _drugSuffix.hasMatch(low);
    // An unknown capitalized word counts only right after a medicine cue ("how much is X", "is X covered"),
    // and only when the question names no known medicine.
    final before = i > 0 ? tokens[i - 1].group(0)!.toLowerCase() : '';
    final capital = !known && i > 0 && word[0] == word[0].toUpperCase() && word[0] != word[0].toLowerCase() && _drugCue.hasMatch(n) &&
        const {'is', 'of', 'for', 'about', 'take', 'taking', 'takes', 'cover', 'covers', 'covered', 'on', 'prescribed', 'and', 'does', 'are', 'price', 'cost', 'tier'}.contains(before);
    if (!suffix && !capital) continue;
    if (capital && !suffix && (samplePlaceIn(word) != null || _stateWord(low) || cityNames.containsKey(low))) continue;
    if (capital && !suffix && _otherNameNearby(raw, word)) continue;
    add(_cap(word));
  }
  return out;
}

bool _stateWord(String low) => const {
      'alabama', 'alaska', 'arizona', 'arkansas', 'california', 'colorado', 'connecticut', 'delaware', 'florida', 'georgia', 'hawaii', 'idaho',
      'illinois', 'indiana', 'iowa', 'kansas', 'kentucky', 'louisiana', 'maine', 'maryland', 'massachusetts', 'michigan', 'minnesota',
      'mississippi', 'missouri', 'montana', 'nebraska', 'nevada', 'ohio', 'oklahoma', 'oregon', 'pennsylvania', 'tennessee', 'texas', 'utah',
      'vermont', 'virginia', 'washington', 'wisconsin', 'wyoming', 'boise', 'denver', 'seattle', 'miami', 'dallas', 'phoenix',
    }.contains(low);

/// A capitalized word that is part of a doctor, hospital, pharmacy, or plan name is not a medicine.
bool _otherNameNearby(String raw, String word) {
  for (final rx in [_doctorName, _hospitalName, _pharmacyName, _carrierPlan]) {
    for (final m in rx.allMatches(raw)) {
      if (m.group(1)!.contains(word)) return true;
    }
  }
  return false;
}

/// Everything [raw] names, in a fixed order by type.
List<Mention> mentionsIn(String raw, Facts facts, {ProfileFacts? profile}) {
  final n = norm(raw);
  final out = <Mention>[...drugsIn(raw, facts)];
  for (final c in facts.clinicians) {
    if (n.contains(c.name.toLowerCase())) out.add(Mention('doctor', c.name, id: c.id));
  }
  for (final m in _doctorName.allMatches(raw)) {
    final name = m.group(1)!.replaceFirst(RegExp(r'^Dr\.?\s+'), 'Dr. ');
    if (!out.any((x) => x.type == 'doctor' && name.toLowerCase().contains(x.name.toLowerCase().split(' ').last))) out.add(Mention('doctor', name));
  }
  for (final m in _hospitalName.allMatches(raw)) {
    out.add(Mention('hospital', m.group(1)!.trim()));
  }
  for (final m in _pharmacyName.allMatches(raw)) {
    out.add(Mention('pharmacy', m.group(1)!.trim()));
  }
  for (final m in _carrierPlan.allMatches(raw)) {
    out.add(Mention('plan', m.group(1)!.trim()));
  }
  // A ZIP is kept as the user wrote it, so a follow-up swaps the ZIP itself.
  final zip = _zip.firstMatch(raw);
  final place = zip != null && !_year.hasMatch(zip.group(1)!) ? zip.group(1)! : (samplePlaceIn(raw) ?? namedPlaceIn(raw));
  if (place != null) out.add(Mention('place', place));
  for (final m in _specialtyWord.allMatches(n)) {
    out.add(Mention('specialty', m.group(1)!));
  }
  for (final m in _year.allMatches(raw)) {
    out.add(Mention('year', m.group(1)!));
  }
  final subject = _coverSubject.firstMatch(raw);
  if (subject != null && !out.any((m) => m.type == 'drug')) out.add(Mention('topic', subject.group(1)!.trim()));
  return out;
}

/// What an answer's cards list.
List<Mention> mentionsInCards(List<FactCard> cards) => [
      for (final card in cards)
        if (card.name.trim().isNotEmpty) Mention(cardEntityType(card), card.name.trim(), id: card.id),
    ];

String cardEntityType(FactCard card) {
  switch (card.type) {
    case 'drug':
    case 'drug_coverage':
      return 'drug';
    case 'clinician':
      return 'doctor';
    case 'hospital':
      return 'hospital';
    case 'pharmacy':
    case 'supplier':
      return 'pharmacy';
  }
  final kind = (card.kind ?? '').toLowerCase();
  if (kind.startsWith('hospital')) return 'hospital';
  if (kind.contains('drug coverage')) return 'drug';
  return 'plan';
}

/// The answer's own focus, from its topic.
List<Mention> mentionsInTopic(Topic? topic, Facts facts) {
  if (topic == null) return const [];
  return [
    if (topic.drugName != null) Mention('drug', topic.drugName!),
    if (topic.specialty != null && topic.specialty != 'doctor') Mention('specialty', topic.specialty!),
    if (topic.place != null) Mention('place', cityNames[topic.place] ?? topic.place!),
    if (topic.faqId != null && facts.faqById(topic.faqId!) != null) Mention('topic', facts.faqById(topic.faqId!)!.title),
  ];
}

// ------------------------------------------------------------------------------------------ referents

final _expletive = RegExp(
    r"\b(is it true|is it possible|is it worth|is it ok|is it okay|is it better|is it too late|is it time|is it normal|is it safe|it is (true|possible|worth|time|too late|ok|okay)|it's (true|possible|worth|time|too late|ok|okay)|what is it like|how is it going|it depends|if it is|make it|get it right)\b");
final _ordinal = RegExp(r"\b(?:the )?(first|second|third|fourth|last|1st|2nd|3rd|4th) (?:one|doctor|hospital|plan|medicine|drug|pharmacy|place)\b|\bnumber (one|two|three|four|1|2|3|4)\b");
final _other = RegExp(r"\b(?:the )?other (?:one|doctor|hospital|plan|medicine|drug|pharmacy|place)?\b");
final _demNoun = RegExp(r"\b(that|this|those|these|the same) (doctor|physician|clinician|hospital|pharmacy|plan|medicine|medication|drug|pill|one|place|supplier|provider|specialist)s?\b");
final _personPronoun = RegExp(r"\b(she|he|her|him|his|hers)\b");
final _thingPronoun = RegExp(r"\b(it|its|they|them|those|these)\b|\b(that|this)\b(?=\s*(?:$|[?.!,]|\b(?:in|on|for|at|covered|cost|costs|include|includes|need|needs|have|has|accept|accepts|take|takes|require|requires|work|works|one)\b))");
final _thereRef = RegExp(r"\b(?:in|near|around|over|from) there\b|\b[a-z]+s there\s*(?:[?.!]|$)");
final _ellipsis = RegExp(r"^(?:and |so |ok |okay |then )?(?:what|how) about (.+?)\s*[?.!]*$|^and (?:for |in |with |at )?(.+?)\s*[?.!]*$|^(.+?) instead\s*[?.!]*$|^(?:in|near|for|at) (.+?)\s*[?.!]*$");
final _attrOnly = RegExp(r"^(?:and |so |ok |okay )?(how much|what tier|which tier|what's the tier|what is the tier|the tier|tier|the price|price|the cost|cost|copay|the copay|what's the copay|what is the copay|generic|the generic|is there a generic|brand|the brand|rating|the rating|what's the rating|stars|premium|the premium|deductible|the deductible|is it covered|covered)\s*[?.!]*$");

/// Attribute words a follow-up asks about, and the entity types each one fits, in order.
final _attributes = <(RegExp, List<String>, String Function(String))>[
  (RegExp(r"\b(accepting new patients|new patients|take new patients|taking new patients)\b"), ['doctor'], (e) => 'Is $e accepting new patients?'),
  (RegExp(r"\b(in network|in-network|network)\b"), ['hospital', 'doctor', 'pharmacy'], (e) => 'Is $e in network?'),
  (RegExp(r"\b(emergency|er)\b"), ['hospital'], (e) => 'Does $e have emergency services?'),
  (RegExp(r"\bgeneric\b"), ['drug'], (e) => 'Is there a generic version of $e?'),
  (RegExp(r"\bbrand\b"), ['drug'], (e) => 'What is the brand name of $e?'),
  (RegExp(r"\btier\b"), ['drug'], (e) => 'What tier is $e?'),
  (RegExp(r"\b(copay|co pay|coinsurance)\b"), ['drug', 'plan', 'topic'], (e) => 'What is the copay for $e?'),
  (RegExp(r"\b(how much|price|cost|costs)\b"), ['drug', 'plan', 'topic'], (e) => 'How much is $e?'),
  (RegExp(r"\b(premium|deductible|out of pocket|moop)\b"), ['plan', 'drug', 'topic'], (e) => 'What is the premium for $e?'),
  (RegExp(r"\b(rating|rated|stars?)\b"), ['hospital', 'plan', 'doctor'], (e) => 'What is the rating for $e?'),
  (RegExp(r"\b(prior auth|prior authorization|quantity limit|step therapy|formulary|on my plan|on the plan|refill|dose)\b"), ['drug'], (e) => 'Is $e covered by my plan?'),
  (RegExp(r"\b(cover|covers|covered|coverage)\b"), ['drug', 'topic', 'plan'], (e) => 'Is $e covered?'),
  (RegExp(r"\b(accept|accepts|take|takes) medicare\b|\bassignment\b"), ['doctor', 'hospital', 'pharmacy'], (e) => 'Does $e accept Medicare?'),
  (RegExp(r"\b(office|address|phone|where is|located|location|hours)\b"), ['doctor', 'hospital', 'pharmacy'], (e) => 'Where is $e?'),
];

const _nounType = {
  'doctor': 'doctor', 'physician': 'doctor', 'clinician': 'doctor', 'provider': 'doctor', 'specialist': 'doctor',
  'hospital': 'hospital', 'pharmacy': 'pharmacy', 'supplier': 'pharmacy', 'plan': 'plan',
  'medicine': 'drug', 'medication': 'drug', 'drug': 'drug', 'pill': 'drug', 'place': 'place',
};

List<String> _typesFor(String n) {
  final out = <String>[];
  for (final (rx, types, _) in _attributes) {
    if (rx.hasMatch(n)) {
      for (final t in types) {
        if (!out.contains(t)) out.add(t);
      }
    }
  }
  return out;
}

String Function(String)? _templateFor(String n) {
  for (final (rx, _, template) in _attributes) {
    if (rx.hasMatch(n)) return template;
  }
  return null;
}

const _anyTypes = ['drug', 'doctor', 'hospital', 'pharmacy', 'plan', 'topic', 'place'];

String _join(List<String> names) {
  if (names.length <= 1) return names.join();
  if (names.length == 2) return '${names[0]} or ${names[1]}';
  return '${names.sublist(0, names.length - 1).join(', ')}, or ${names.last}';
}

String clarifyAmong(String type, List<Mention> options) {
  final noun = _typeNoun[type] ?? 'one';
  return 'Which $noun$clarifyMark: ${_join(options.take(4).map((m) => m.name).toList())}?';
}

String clarifyAbsent(List<String> types) {
  if (types.length == 1) {
    final noun = _typeNoun[types.first] ?? 'one';
    return 'Which $noun$clarifyMark? Please say its name.';
  }
  return 'Which one$clarifyMark? Please name the medicine, doctor, hospital, plan, or place.';
}

bool isClarifyText(String text) => RegExp('^Which [a-z ]+$clarifyMark\\b').hasMatch(text.trim());

/// The candidates for [types] in one turn: user-named first, then the answer's cards.
/// One identity per real entity: a brand name, its generic and the sample card's name are one medicine.
String identityOf(Mention m, Facts facts) {
  if (m.type == 'drug') {
    final l = m.name.toLowerCase().trim();
    for (final d in facts.drugs) {
      if ([d.name, ...d.aliases].any((x) => x.toLowerCase() == l)) return 'drug:${d.name.toLowerCase()}';
    }
  }
  return m.key;
}

(List<Mention>, bool fromList) _candidates(TurnContext turn, List<String> types, Facts facts) {
  for (final group in [turn.named, turn.listed]) {
    for (final t in types) {
      final hits = <Mention>[];
      for (final m in group) {
        if (m.type == t && !hits.any((h) => identityOf(h, facts) == identityOf(m, facts))) hits.add(m);
      }
      if (hits.isNotEmpty) return (hits, identical(group, turn.listed));
    }
  }
  return (const [], false);
}

int? _ordinalIndex(String n, int length) {
  final m = _ordinal.firstMatch(n);
  if (m == null) return null;
  final w = m.group(1) ?? m.group(2)!;
  const idx = {'first': 0, '1st': 0, 'one': 0, '1': 0, 'second': 1, '2nd': 1, 'two': 1, '2': 1, 'third': 2, '3rd': 2, 'three': 2, '3': 2, 'fourth': 3, '4th': 3, 'four': 3, '4': 3};
  if (w == 'last') return length - 1;
  return idx[w];
}

/// Replaces the referring words in [q] with [entity] ("Is she accepting new patients?" ->
/// "Is Dr. Lee accepting new patients?").
String _substitute(String q, String entity, String type) {
  String rep(RegExp rx, String Function(Match) f) {
    final m = rx.firstMatch(q);
    if (m == null) return q;
    return q.replaceRange(m.start, m.end, f(m));
  }

  final low = q.toLowerCase();
  var out = q;
  if (_ordinal.hasMatch(low)) {
    out = rep(RegExp(_ordinal.pattern, caseSensitive: false), (_) => entity);
  } else if (_other.hasMatch(low)) {
    out = rep(RegExp(_other.pattern, caseSensitive: false), (_) => entity);
  } else if (_demNoun.hasMatch(low)) {
    out = rep(RegExp(_demNoun.pattern, caseSensitive: false), (_) => entity);
  } else if (type == 'place' && _thereRef.hasMatch(low)) {
    final hits = RegExp(r'\b(?:in|near|around|over|from) there\b|\bthere\b', caseSensitive: false).allMatches(q).toList();
    out = q.replaceRange(hits.last.start, hits.last.end, 'in $entity');
  } else if (_personPronoun.hasMatch(low) && type == 'doctor') {
    out = q.replaceFirstMapped(RegExp(r"\b(she|he|her|him|his|hers)\b(\s+[a-z]+)?", caseSensitive: false), (m) {
      final word = m.group(1)!.toLowerCase();
      final next = m.group(2) ?? '';
      final possessive = (word == 'his' || word == 'hers') || (word == 'her' && next.isNotEmpty && !RegExp(r'^\s+(a|an|the|to|about|if|for|in|at|on|and|or)$').hasMatch(next));
      return possessive && word != 'hers' ? "$entity's$next" : '$entity$next';
    });
  } else {
    out = q.replaceFirstMapped(RegExp(r"\b(its|it|they|them|those|these|that|this)\b", caseSensitive: false), (m) => m.group(1)!.toLowerCase() == 'its' ? "$entity's" : entity);
  }
  // A question starting with the entity reads with a capital.
  return out.isEmpty ? out : '${out[0].toUpperCase()}${out.substring(1)}';
}

String _replaceMention(String base, Mention old, String replacement) {
  final rx = RegExp(RegExp.escape(old.name), caseSensitive: false);
  if (rx.hasMatch(base)) return base.replaceFirst(rx, replacement);
  return '';
}

const _notPlaceHead = {'my', 'your', 'the', 'a', 'an', 'this', 'that', 'network', 'person', 'general', 'medicare', 'plan', 'part', 'it', 'me', 'here', 'there'};

/// Puts [place] where [base] names its place ("in Boise ID", "near me", a ZIP); '' when it has none.
String _replacePlace(String base, String place) {
  final zip = _zip.firstMatch(base);
  if (zip != null && !_year.hasMatch(zip.group(1)!)) return base.replaceRange(zip.start, zip.end, place);
  final near = RegExp(r'\b(?:near me|nearby|around here|close to me|in my area)\b', caseSensitive: false).firstMatch(base);
  if (near != null) return base.replaceRange(near.start, near.end, 'in $place');
  final rx = RegExp(r"\b(in|near|around)\s+(.+?)(?=\s*(?:[?.!]|$|\b(?:who|that|which|with|for|and|accepting|accept|accepts|taking|take|takes|have|has|is|are|please)\b))", caseSensitive: false);
  for (final m in rx.allMatches(base).toList().reversed) {
    final head = m.group(2)!.toLowerCase().split(' ').first;
    if (_notPlaceHead.contains(head)) continue;
    final start = m.start + m.group(0)!.indexOf(m.group(2)!, m.group(1)!.length);
    return base.replaceRange(start, start + m.group(2)!.length, place);
  }
  final city = samplePlaceIn(base);
  if (city != null) return base.replaceFirst(RegExp('\\b${RegExp.escape(city)}\\b', caseSensitive: false), place);
  return '';
}

String _swapSlot(String base, Mention old, String replacement) =>
    old.type == 'place' ? _replacePlace(base, replacement) : _replaceMention(base, old, replacement);

String _addSlot(String base, Mention added) {
  final stem = base.trim().replaceFirst(RegExp(r'[?.!]+$'), '');
  if (added.type == 'place') {
    final swapped = _replacePlace(base, added.name);
    if (swapped.isNotEmpty) return swapped;
  }
  return '$stem in ${added.name}?';
}

bool _plural(String n) => RegExp(r'\b(they|them|those|these)\b').hasMatch(n);

/// The single resolver. [turns] are this lane's earlier user turns, oldest first.
Resolution resolveTurn(String raw, List<TurnContext> turns, Facts facts, {ProfileFacts? profile, Mention? forced}) {
  final q = raw.trim();
  final n = norm(q);
  if (q.isEmpty || n.isEmpty) return Resolution(q);
  if (crisisKind(q) != null) return Resolution(q);

  // A reply to our own clarifying question picks one of its options (or names a new one).
  if (forced == null && turns.isNotEmpty && turns.last.clarify) {
    final pending = turns.last;
    final before = turns.sublist(0, turns.length - 1);
    final again = resolveTurn(pending.raw, before, facts, profile: profile);
    // Options come from re-resolving the pending question, or from the clarify answer's own cards
    // (the local files asked "Which plan do you mean: A, B, or C?" and showed them).
    final options = again.options.isNotEmpty ? again.options : pending.listed;
    Mention? pick;
    final number = RegExp(r'^#?([1-4])$').firstMatch(n);
    final idx = _ordinalIndex(n, options.length) ?? (number != null ? int.parse(number.group(1)!) - 1 : null);
    if (idx != null && idx >= 0 && idx < options.length) pick = options[idx];
    if (pick == null) {
      for (final m in options) {
        final name = norm(m.name);
        final words = name.split(' ').where((w) => w.length >= 4 && !const {'medical', 'center', 'hospital', 'pharmacy', 'plan', 'clinic'}.contains(w));
        if (n.contains(name) || words.any((w) => RegExp('\\b$w\\b').hasMatch(n))) {
          pick = m;
          break;
        }
      }
    }
    // "the PPO one", "the 057 one": a word only one option has (plan type, plan ID part) picks it.
    if (pick == null && options.length > 1) {
      List<String> toks(String name) => norm(name).split(RegExp(r'[\s()/,#-]+')).where((w) => w.length >= 2).toList();
      final all = options.map((m) => toks(m.name).toSet()).toList();
      final hits = <int>[];
      for (var i = 0; i < options.length; i++) {
        final own = all[i].where((w) => all.where((o) => o.contains(w)).length == 1);
        if (own.any((w) => RegExp('\\b${RegExp.escape(w)}\\b').hasMatch(n))) hits.add(i);
      }
      if (hits.length == 1) pick = options[hits.first];
    }
    if (pick == null && n.split(' ').length <= 6) {
      final wanted = options.isNotEmpty ? [options.first.type] : _anyTypes;
      final named = mentionsIn(q, facts, profile: profile).where((m) => wanted.contains(m.type)).toList();
      if (named.isNotEmpty) pick = named.first;
    }
    if (pick != null) return resolveTurn(pending.raw, before, facts, profile: profile, forced: pick);
  }

  final mine = mentionsIn(q, facts, profile: profile);
  final ordinal = _ordinal.hasMatch(n);
  final other = !ordinal && _other.hasMatch(n);
  final dem = _demNoun.firstMatch(n);
  final relation = otherPerson(q, profile ?? _noProfile) ||
      RegExp(r'\bmy (wife|husband|mother|father|mom|dad|son|daughter|sister|brother|friend|neighbor|spouse|partner|aunt|uncle|grandson|granddaughter)\b').hasMatch(n);
  final person = !relation && _personPronoun.hasMatch(n);
  // "are there dermatologists there?": the existential "are there" is not a place.
  final there = _thereRef.hasMatch(n.replaceAll(RegExp(r'\b(are there|is there|there is|there are|there was|there were)\b'), ''));
  final thing = !_expletive.hasMatch(n) && _thingPronoun.hasMatch(n);
  final ell = _ellipsis.firstMatch(n);
  final attrOnly = _attrOnly.hasMatch(n);
  final words = n.split(' ').length;

  // ---- ellipsis: "what about X?", "and in Denver?", "X instead?"
  if (forced == null && ell != null && words <= 9 && !ordinal && !other && dem == null && !person) {
    final x = (ell.group(1) ?? ell.group(2) ?? ell.group(3) ?? ell.group(4) ?? '').replaceFirst(RegExp(r'^(?:a|an|the|some)\s+'), '').trim();
    final xRaw = _rawSpan(q, x);
    final span = xRaw.isEmpty ? x : xRaw;
    final isAttr = _typesFor(x).isNotEmpty;
    final xMentions = mentionsIn(span, facts, profile: profile);
    if (!isAttr && !xMentions.any((m) => m.type == 'place')) {
      xMentions.addAll(mentionsIn('in $span', facts, profile: profile).where((m) => m.type == 'place'));
    }
    Mention? newOne;
    if (x.split(' ').length <= 5) {
      for (final t in ['specialty', 'drug', 'doctor', 'hospital', 'pharmacy', 'plan', 'year', 'place', 'topic']) {
        if (isAttr && t == 'place') continue;
        final hit = xMentions.where((m) => m.type == t).toList();
        if (hit.isNotEmpty) {
          newOne = hit.first;
          break;
        }
      }
    }
    if (newOne != null) {
      // Same slot in the last question that had one; a place or year is added when the last question had none.
      for (final turn in turns.reversed) {
        if (turn.clarify || turn.question.isEmpty) continue;
        final old = mentionsIn(turn.question, facts, profile: profile).where((m) => m.type == newOne!.type).toList();
        if (old.isNotEmpty) {
          final swapped = _swapSlot(turn.question, old.first, newOne.name);
          if (swapped.isNotEmpty) return Resolution(swapped, used: newOne, changed: true);
        }
        if (newOne.type == 'place' || newOne.type == 'year') return Resolution(_addSlot(turn.question, newOne), used: newOne, changed: true);
        break;
      }
      return Resolution(q, used: newOne);
    }
    if (!isAttr) return Resolution(q);
    // "what about the price?", "what about generic?" need a referent: below.
  }

  final cued = _typesFor(n);
  final strong = forced != null || ordinal || other || dem != null || person || there || attrOnly || (ell != null && words <= 9 && cued.isNotEmpty);
  // "it/that/this" with an attribute cue, or a short bare question; "they/them" only with a cue.
  final weak = thing && (cued.isNotEmpty || (!_plural(n) && words <= 6));
  if (!strong && !weak) return Resolution(q);

  // Types the follow-up needs.
  var types = <String>[];
  if (forced != null) {
    types = [forced.type];
  } else if (person) {
    types = ['doctor'];
  } else if (dem != null && _nounType[dem.group(2)!] != null) {
    types = [_nounType[dem.group(2)!]!];
  } else if (there) {
    types = ['place'];
  } else {
    types = cued;
  }
  final cuedTypes = types.isNotEmpty;
  if (types.isEmpty) types = _anyTypes;

  // A follow-up that names its own entity of the needed type is a new topic, not a referent.
  if (forced == null && !ordinal && !other && mine.any((m) => types.contains(m.type) && m.type != 'place')) return Resolution(q);
  if (forced == null && there && mine.any((m) => m.type == 'place')) return Resolution(q);

  Mention? pick = forced;
  List<Mention> options = const [];
  TurnContext? from;
  if (pick == null && other) {
    // "the other one": the entity of the same type that is not the current focus, gathered across
    // earlier turns (latest first) until there are at least two different ones.
    final all = <Mention>[];
    Mention? focus;
    for (final turn in turns.reversed) {
      if (turn.clarify) continue;
      final here = [...turn.named, ...turn.listed].where((m) => types.contains(m.type) && (focus == null || m.type == focus.type)).toList();
      if (here.isEmpty) continue;
      from ??= turn;
      focus ??= turn.focus != null && here.any((m) => identityOf(m, facts) == identityOf(turn.focus!, facts)) ? turn.focus : here.first;
      for (final m in here) {
        if (!all.any((a) => identityOf(a, facts) == identityOf(m, facts))) all.add(m);
      }
      if (all.length >= 2) break;
    }
    if (all.isNotEmpty) {
      final rest = all.where((m) => focus == null || identityOf(m, facts) != identityOf(focus, facts)).toList();
      if (rest.length == 1) {
        pick = rest.first;
      } else {
        options = rest.isEmpty ? all : rest;
      }
    }
  }
  if (pick == null && !other) {
    for (final turn in turns.reversed) {
      if (turn.clarify) continue;
      final (cands, fromList) = _candidates(turn, types, facts);
      if (ordinal) {
        final list = turn.listed.where((m) => types.contains(m.type)).toList();
        final pool = list.isNotEmpty ? list : cands;
        if (pool.isEmpty) continue;
        final i = _ordinalIndex(n, pool.length);
        if (i != null && i < pool.length) {
          pick = pool[i];
        } else {
          options = pool;
        }
        from = turn;
        break;
      }
      if (cands.isEmpty) continue;
      from = turn;
      final plural = _plural(n);
      final listedOfType = turn.listed.where((m) => m.type == cands.first.type).length;
      if (cands.length == 1 && !(plural && fromList && listedOfType > 1)) {
        pick = cands.first;
      } else if (!fromList && !plural && turn.focus != null && cands.any((m) => m.key == turn.focus!.key)) {
        pick = turn.focus;
      } else {
        options = cands;
      }
      break;
    }
  }
  if (pick == null) {
    if (!cuedTypes && !strong && options.isEmpty) return Resolution(q); // vague "is it bad?" with nothing to point at
    final type = options.isNotEmpty ? options.first.type : null;
    final text = type != null && options.length > 1 ? clarifyAmong(type, options) : clarifyAbsent(cuedTypes ? [types.first] : _anyTypes);
    return Resolution(q, clarify: text, options: options);
  }

  // A pick from our question replaces the partial name the user said ("Humana Gold Plus" -> the plan picked).
  if (forced != null) {
    final partial = mine.where((m) => m.type == forced.type).toList();
    if (partial.isNotEmpty) {
      final swapped = _swapSlot(q, partial.first, forced.name);
      if (swapped.isNotEmpty) return Resolution(swapped, used: forced, changed: true);
    }
  }

  // Rewrite into a self-contained question.
  String rewritten;
  final template = _templateFor(n);
  final pointer = thing || person || dem != null || there;
  if ((ordinal || other) && words <= 4) {
    // "and the other one?" / "the second one?" repeat the last question about that entity.
    final lastQ = from ?? turns.lastWhere((t) => !t.clarify, orElse: () => TurnContext(raw: '', question: '', named: const []));
    final sameType = lastQ.named.where((m) => m.type == pick!.type).length;
    final focus = lastQ.focus;
    final swapped = focus == null || sameType > 1 ? '' : _swapSlot(lastQ.question, focus, pick.name);
    final lastTemplate = _templateFor(norm(lastQ.question));
    rewritten = swapped.isNotEmpty ? swapped : (lastTemplate ?? template)?.call(pick.name) ?? 'What about ${pick.name}?';
  } else if (!pointer && !ordinal && !other && template != null) {
    rewritten = template(pick.name);
  } else if (!pointer && !ordinal && !other) {
    rewritten = 'What about ${pick.name}?';
  } else {
    rewritten = _substitute(q, pick.name, pick.type);
  }
  return Resolution(rewritten, used: pick, changed: rewritten != q);
}

/// The part of [raw] that normalizes to [x] (keeps the user's capitals for names).
String _rawSpan(String raw, String x) {
  if (x.isEmpty) return '';
  final words = x.split(' ');
  final rx = RegExp(words.map(RegExp.escape).join(r"[^A-Za-z0-9']+"), caseSensitive: false);
  final m = rx.firstMatch(raw);
  return m == null ? '' : m.group(0)!;
}

final _noProfile = ProfileFacts(id: '', name: '', firstName: '', zip: '', cluster: '', city: '', planId: '', conditions: const [], prescriptions: const []);

/// Builds this lane's context from its own earlier turns (and its last topic), resolving each
/// earlier user turn in order so chains ("what about a neurologist?" then "and in Denver?") carry.
List<TurnContext> buildContext(List<LocalTurn> history, Facts facts, {Topic? last, ProfileFacts? profile}) {
  final turns = <TurnContext>[];
  for (final turn in history) {
    if (turn.role == 'user') {
      final res = resolveTurn(turn.text, turns, facts, profile: profile);
      final named = mentionsIn(res.question, facts, profile: profile);
      turns.add(TurnContext(raw: turn.text, question: res.question, named: named, focus: res.used ?? (named.isEmpty ? null : named.first)));
    } else if (turns.isNotEmpty) {
      turns.last.listed = [...turns.last.listed, ...mentionsInCards(turn.cards)];
      if (isClarifyText(turn.text)) turns.last.clarify = true;
    }
  }
  final focus = mentionsInTopic(last, facts);
  if (focus.isNotEmpty) {
    if (turns.isEmpty) {
      turns.add(TurnContext(raw: '', question: '', named: focus, focus: focus.first));
    } else if (!turns.last.clarify) {
      final t = turns.last;
      for (final m in focus) {
        if (!t.named.any((x) => x.key == m.key)) t.named.add(m);
      }
      t.focus ??= focus.first;
    }
  }
  return turns;
}

/// The question every answer path uses for this turn.
/// The one [type] entity the user named in this lane ("my doctor" -> the doctor they named), or a short question.
Resolution namedReferent(String type, List<LocalTurn> history, Facts facts, {Topic? last, ProfileFacts? profile}) {
  final turns = buildContext(history, facts, last: last, profile: profile);
  for (final turn in turns.reversed) {
    if (turn.clarify) continue;
    final hits = <Mention>[];
    for (final m in turn.named.where((m) => m.type == type)) {
      if (!hits.any((h) => identityOf(h, facts) == identityOf(m, facts))) hits.add(m);
    }
    if (hits.length == 1) return Resolution(hits.first.name, used: hits.first);
    if (hits.length > 1) return Resolution('', clarify: clarifyAmong(type, hits), options: hits);
  }
  return Resolution('', clarify: clarifyAbsent([type]));
}

Resolution resolveFollowUp(String raw, Facts facts, {List<LocalTurn> history = const [], Topic? last, ProfileFacts? profile}) {
  final turns = buildContext(history, facts, last: last, profile: profile);
  return resolveTurn(raw, turns, facts, profile: profile);
}
