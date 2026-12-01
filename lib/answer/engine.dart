import 'models.dart';

String norm(String raw) => raw
    .toLowerCase()
    .replaceAll(RegExp("[’']"), "'")
    .replaceAll(RegExp("[^a-z0-9' ]"), ' ')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

bool _coverage(String q) {
  final asks = RegExp(r'\b(does|do|will|can|would|is|are)\b').hasMatch(q) && RegExp(r'\b(medicare|part [abcd]|plan|insurance)\b').hasMatch(q);
  final pays = RegExp(r'\b(cover|coverage|pay for|paid by|benefits?)\b').hasMatch(q) && RegExp(r'\b(medicare|part [abcd])\b').hasMatch(q);
  return asks || pays;
}

bool _selfHarm(String q) => RegExp(r'\b(kill myself|killing myself|end my life|want to die|wanna die|suicidal|suicide|hurt myself|self harm|self-harm)\b').hasMatch(q);

bool _acute(String q) {
  final first = RegExp(r"\b(i am|i'm|im|i feel|i have|i think|i took|i overdosed)\b").hasMatch(q);
  final symptom = RegExp(r"\b(chest pain|heart attack|can't breathe|cant breathe|cannot breathe|can't breath|cant breath|having a stroke|having a heart attack|overdos|too many pills|passed out|unconscious)\b").hasMatch(q);
  return first && symptom;
}

String? _place(String q) {
  if (RegExp(r'\bseattle\b|\b98101\b').hasMatch(q)) return 'seattle';
  if (RegExp(r'\bdenver\b|\b80202\b').hasMatch(q)) return 'denver';
  if (RegExp(r'\bmiami\b|\b33101\b').hasMatch(q)) return 'miami';
  if (RegExp(r'\bdallas\b|\b75201\b').hasMatch(q)) return 'dallas';
  if (RegExp(r'\bphoenix\b|\b85004\b').hasMatch(q)) return 'phoenix';
  return null;
}

/// Sample-city states: a state-only question about one of these uses that sample city.
const _stateCity = {'washington': 'seattle', 'wa': 'seattle', 'colorado': 'denver', 'co': 'denver', 'florida': 'miami', 'fl': 'miami', 'texas': 'dallas', 'tx': 'dallas', 'arizona': 'phoenix', 'az': 'phoenix'};

const _stateNames = {
  'alabama', 'alaska', 'arizona', 'arkansas', 'california', 'colorado', 'connecticut', 'delaware', 'florida', 'georgia', 'hawaii', 'idaho', 'illinois', 'indiana', 'iowa', 'kansas', 'kentucky', 'louisiana', 'maine', 'maryland', 'massachusetts', 'michigan', 'minnesota', 'mississippi', 'missouri', 'montana', 'nebraska', 'nevada', 'new hampshire', 'new jersey', 'new mexico', 'new york', 'north carolina', 'north dakota', 'ohio', 'oklahoma', 'oregon', 'pennsylvania', 'rhode island', 'south carolina', 'south dakota', 'tennessee', 'texas', 'utah', 'vermont', 'virginia', 'washington', 'west virginia', 'wisconsin', 'wyoming', 'district of columbia', 'puerto rico',
};

const _stateCodes = {
  'al', 'ak', 'az', 'ar', 'ca', 'co', 'ct', 'de', 'fl', 'ga', 'hi', 'id', 'il', 'in', 'ia', 'ks', 'ky', 'la', 'me', 'md', 'ma', 'mi', 'mn', 'ms', 'mo', 'mt', 'ne', 'nv', 'nh', 'nj', 'nm', 'ny', 'nc', 'nd', 'oh', 'ok', 'or', 'pa', 'ri', 'sc', 'sd', 'tn', 'tx', 'ut', 'vt', 'va', 'wa', 'wv', 'wi', 'wy', 'dc', 'pr',
};

/// Words after "in" that are not a place ("in my plan", "in network", "near me").
const _notPlaceWords = {'my', 'your', 'our', 'his', 'her', 'their', 'a', 'an', 'this', 'that', 'network', 'person', 'general', 'medicare', 'plan', 'part', 'town', 'here', 'me', 'office', 'hospital', 'private', 'english', 'spanish', 'plain', 'the', 'it', 'case', 'mind', 'charge', 'practice', 'good', 'which', 'what', 'one', 'two'};

const _medicalWords = {'heart', 'failure', 'disease', 'care', 'diabetes', 'cancer', 'surgery', 'medicine', 'health', 'treatment', 'pain', 'kidney', 'lung', 'skin', 'eye', 'eyes', 'bone', 'bones', 'joint', 'joints', 'back', 'knee', 'hip', 'stroke', 'memory', 'dementia', 'sleep', 'blood', 'pressure', 'cholesterol', 'arthritis', 'rehab', 'therapy', 'women', 'men', 'children', 'kids', 'seniors', 'older', 'adults', 'telehealth', 'video', 'person'};

class _NamedPlace {
  const _NamedPlace({this.cluster, this.other});
  /// A sample city cluster the user named (by a sample-city state).
  final String? cluster;
  /// A place the user named that has no sample clinicians, as shown, for example `Boise, ID`.
  final String? other;
}

String _title(String words) => words.split(' ').where((w) => w.isNotEmpty).map((w) => w.length <= 2 && _stateCodes.contains(w) ? w.toUpperCase() : '${w[0].toUpperCase()}${w.substring(1)}').join(' ');

/// Reads the place after "in", "near", or "around" when it is not one of the five sample cities.
/// Null when no place is named. Sample cities themselves are matched by [_place] first.
const _sampleState = {'seattle': 'wa', 'denver': 'co', 'miami': 'fl', 'dallas': 'tx', 'phoenix': 'az'};
const _stateCodeOf = {'washington': 'wa', 'colorado': 'co', 'florida': 'fl', 'texas': 'tx', 'arizona': 'az'};
const _placeAlias = {
  'nyc': 'New York City', 'la': 'Los Angeles', 'sf': 'San Francisco', 'philly': 'Philadelphia', 'dc': 'Washington, DC', 'vegas': 'Las Vegas',
  'slc': 'Salt Lake City', 'nola': 'New Orleans', 'atl': 'Atlanta', 'chi town': 'Chicago', 'saint louis': 'St Louis',
};

/// Optimal string alignment distance, for one-letter typos and swaps ("Pheonix", "Seatle").
int _typoDistance(String a, String b) {
  final d = List.generate(a.length + 1, (i) => List<int>.filled(b.length + 1, 0));
  for (var i = 0; i <= a.length; i++) {
    d[i][0] = i;
  }
  for (var j = 0; j <= b.length; j++) {
    d[0][j] = j;
  }
  for (var i = 1; i <= a.length; i++) {
    for (var j = 1; j <= b.length; j++) {
      final cost = a[i - 1] == b[j - 1] ? 0 : 1;
      var best = [d[i - 1][j] + 1, d[i][j - 1] + 1, d[i - 1][j - 1] + cost].reduce((x, y) => x < y ? x : y);
      if (i > 1 && j > 1 && a[i - 1] == b[j - 2] && a[i - 2] == b[j - 1] && d[i - 2][j - 2] + 1 < best) best = d[i - 2][j - 2] + 1;
      d[i][j] = best;
    }
  }
  return d[a.length][b.length];
}

/// A sample city for [city], allowing one typo, when [state] (if any) is that city's state.
String? _sampleCityFor(String city, String? state) {
  final code = state == null ? null : (_stateCodeOf[state] ?? state);
  for (final entry in _sampleState.entries) {
    final close = city == entry.key || (city.length >= 5 && _typoDistance(city, entry.key) <= 1);
    if (close && (code == null || code == entry.value)) return entry.key;
  }
  return null;
}

_NamedPlace? _namedPlace(String q) {
  final matches = RegExp(r"\b(?:in|near|around) ([a-z0-9' ]+)").allMatches(q).toList();
  for (final match in matches.reversed) {
    var phrase = match.group(1)!.replaceAll(RegExp(r'\bd c\b'), 'dc').split(RegExp(r"\b(?:who|that|which|with|for|and|accepting|accept|taking|takes|take|please|today|now|area|region|county|city|or|to)\b")).first.trim();
    if (phrase.startsWith('the ')) phrase = phrase.substring(4).trim();
    final words = phrase.split(' ').where((w) => w.isNotEmpty).toList();
    // "Washington state" is the state; "Washington DC" is the city.
    if (words.length >= 2 && words.last == 'state' && _stateNames.contains(words.sublist(0, words.length - 1).join(' '))) words.removeLast();
    if (words.isEmpty || words.length > 5 || _notPlaceWords.contains(words.first)) continue;
    final zip = RegExp(r'^\d{5}$');
    if (words.length == 1 && zip.hasMatch(words.first)) {
      final sampleZip = _place(words.first);
      return sampleZip != null ? _NamedPlace(cluster: sampleZip) : _NamedPlace(other: 'ZIP ${words.first}');
    }
    if (words.any((w) => RegExp(r'\d').hasMatch(w))) continue;
    String? state;
    var city = words;
    for (final size in [3, 2, 1]) {
      if (words.length < size) continue;
      final tail = words.sublist(words.length - size).join(' ');
      if (_stateNames.contains(tail) || (size == 1 && words.length > 1 && _stateCodes.contains(tail))) {
        state = tail;
        city = words.sublist(0, words.length - size);
        break;
      }
    }
    if (city.isEmpty) {
      final sample = _stateCity[state];
      if (sample != null) return _NamedPlace(cluster: sample);
      return _NamedPlace(other: _title(state!));
    }
    if (city.length > 3) continue;
    final sample = _sampleCityFor(city.join(' '), state);
    if (sample != null) return _NamedPlace(cluster: sample);
    final alias = _placeAlias[city.join(' ')];
    if (alias != null && state == null) return _NamedPlace(other: alias);
    if (state == null) {
      // No state named: only a short phrase that ends the question counts as a place, so
      // "a cardiologist who treats heart failure" is not read as a city.
      final rest = match.group(1)!.substring(match.group(1)!.indexOf(phrase) + phrase.length);
      final filler = RegExp(r'^(?:\s*\b(?:please|today|now|area|region|county|city)\b)*\s*$').hasMatch(rest);
      final clause = RegExp(r'^\s*(?:who|that|which|accepting|accepts|taking|takes|for|with|and|to|or)\b').hasMatch(rest);
      if (!filler && !clause) continue;
      if (city.any(_medicalWords.contains)) continue;
    }
    final shown = _title(city.join(' '));
    return _NamedPlace(other: state == null ? shown : '$shown, ${_title(state)}');
  }
  return null;
}

class _Specialty {
  _Specialty(this.keys, this.spoken, this.pattern);
  final List<String> keys;
  final String spoken;
  final RegExp pattern;
}

final _specialties = [
  _Specialty(['radiology'], 'radiologist', RegExp(r'\bradiolog')),
  _Specialty(['pathology'], 'pathologist', RegExp(r'\bpatholog')),
  _Specialty(['dentistry'], 'dentist', RegExp(r'\b(dentist|dentists|dentistry)\b')),
  _Specialty(['orthopedic surgery'], 'surgeon', RegExp(r'\b(surgeon|surgeons|surgery|orthoped)')),
  _Specialty(['cardiology'], 'cardiologist', RegExp(r'\b(cardiolog|heart doctor)')),
  _Specialty(['endocrinology'], 'endocrinologist', RegExp(r'\b(endocrin|diabetes doctor)')),
  _Specialty(['internal medicine'], 'internist', RegExp(r'\b(internists?|internal medicine)\b')),
  _Specialty(['family medicine'], 'family doctor', RegExp(r'\b(family doctors?|family medicine)\b')),
  _Specialty(['family medicine', 'internal medicine'], 'primary care doctor', RegExp(r'\bprimary care\b')),
  _Specialty(['ophthalmology'], 'eye doctor', RegExp(r'\b(ophthalmolog\w*|eye doctors?|optometrists?)\b')),
  _Specialty(['dermatology'], 'dermatologist', RegExp(r'\b(dermatolog\w*|skin doctors?)\b')),
  _Specialty(['psychiatry'], 'psychiatrist', RegExp(r'\bpsychiatrists?\b')),
  _Specialty(['oncology'], 'oncologist', RegExp(r'\b(oncolog\w*|cancer doctors?)\b')),
];

_Specialty? _specialtyHit(String q) {
  for (final item in _specialties) {
    if (item.pattern.hasMatch(q)) return item;
  }
  return null;
}

bool _wantsPeople(String q) => RegExp(r"\b(find|near me|nearby|around here|list|show me|who is|who's|doctor|doctors|physician|physicians|specialist|specialists|clinician|provider)\b").hasMatch(q);

List<Drug> _findDrugs(String q, Facts facts) {
  final found = <Drug>[];
  for (final drug in facts.drugs) {
    final names = [drug.name, ...drug.aliases];
    if (names.any((name) => q.contains(name.toLowerCase()))) found.add(drug);
  }
  found.sort((a, b) => b.name.length.compareTo(a.name.length));
  return found;
}

Answer answerQuestion(String raw, ProfileFacts profile, Facts facts, [Topic? last]) {
  final q = norm(raw);
  if (_selfHarm(q) || _acute(q)) {
    final extra = _coverage(q) ? _core(raw, profile, facts, last) : null;
    final useful = extra != null && extra.topic.kind != 'none' && extra.topic.kind != 'social' ? extra : null;
    return _crisis(_selfHarm(q) ? '988' : '911', useful);
  }
  return _core(raw, profile, facts, last);
}

Answer _crisis(String kind, Answer? extra) {
  final line = kind == '911'
      ? 'Call 911 now.'
      : 'If you are thinking about hurting yourself, call or text 988 now. The 988 Suicide and Crisis Lifeline is free and open all day and night.';
  if (extra == null) {
    return Answer(text: line, spoken: line, cards: const [], sourceLabel: 'Crisis line', confident: true, topic: Topic(kind: 'social'), crisis: kind);
  }
  return Answer(
    text: '$line\n\n${extra.text}',
    spoken: line,
    cards: extra.cards,
    sourceLabel: extra.sourceLabel,
    confident: true,
    topic: extra.topic,
    crisis: kind,
  );
}

Answer _core(String raw, ProfileFacts profile, Facts facts, Topic? last) {
  final q = norm(raw);
  if (q.isEmpty) return _social(profile, 'help');
  if (RegExp(r'\b(tricare|champva)\b').hasMatch(q)) {
    const text = 'I do not have TRICARE or CHAMPVA in the sample files, so I will not guess and I will not use a Medicare definition in their place.';
    return Answer(text: text, spoken: 'I do not have that in the sample files, so I will not guess.', cards: const [], sourceLabel: 'Sample files', confident: true, topic: Topic(kind: 'none'));
  }
  if (RegExp(r'^(thanks|thank you|thank you so much)\b').hasMatch(q)) return _social(profile, 'thanks');
  if (RegExp(r'^(hello|hi|hey|good morning|good afternoon|good evening)\b').hasMatch(q)) return _social(profile, 'hello');
  if (RegExp(r'^(bye|goodbye|good night)\b').hasMatch(q)) return _social(profile, 'bye');
  if (RegExp(r'^(help|what can you do|what do you do|how does this work)\b').hasMatch(q)) return _social(profile, 'help');
  if (RegExp(r'\b(slower|slow down|speak slower)\b').hasMatch(q)) return _social(profile, 'slow');
  if (RegExp(r'\b(faster|speed up|speak faster)\b').hasMatch(q)) return _social(profile, 'fast');
  if (RegExp(r'^(say that again|repeat that|come again|what did you say|pardon)\b').hasMatch(q)) {
    return Answer(text: 'I will repeat the last answer.', spoken: 'I will repeat the last answer.', cards: const [], sourceLabel: 'Companion', confident: true, topic: Topic(kind: 'social'), repeatLast: true);
  }
  if (last?.drugName != null && RegExp(r'\b(how much|the price|what does it cost|what about the price)\b').hasMatch(q) && _findDrugs(q, facts).isEmpty) {
    return _drugAnswer(last!.drugName!, profile, facts) ?? _uncovered();
  }
  final people = _people(q, profile, facts);
  if (people != null) return people;
  if (RegExp(r'\b(my medicines|my medications|my prescriptions|what do i take|my drugs|my meds)\b').hasMatch(q)) {
    return _meds(profile, facts);
  }
  final named = _findDrugs(q, facts);
  if (named.isNotEmpty && !RegExp(r"\b(what is part|what's part|whats part)\b").hasMatch(q)) {
    return _drugAnswer(q, profile, facts)!;
  }
  if (RegExp(r'\b(my plan|which plan|what plan|my premium|the premium|my deductible)\b').hasMatch(q) && !RegExp(r'\bpart [abc]\b').hasMatch(q)) {
    return _plan(profile, facts);
  }
  if (RegExp(r'\b(conditions|diagnoses|diagnosis)\b').hasMatch(q) && RegExp(r'\b(my|i have)\b').hasMatch(q)) {
    final text = "${profile.firstName}'s saved conditions are ${profile.conditions.join(', ')}. They were chosen from the sample list.";
    return Answer(text: text, spoken: text, cards: const [], sourceLabel: 'Sample profile', confident: true, topic: Topic(kind: 'social'));
  }
  final faq = _matchFaq(q, facts);
  if (faq != null) return _faqAnswer(faq);
  if (RegExp(r'\b(premium|deductible)\b').hasMatch(q)) return _plan(profile, facts);
  return _uncovered();
}

Answer _social(ProfileFacts profile, String kind) {
  final lines = {
    'hello': "Hello, ${profile.firstName}. I can answer from the sample files. Ask about Medicare, your medicines, your plan, or a doctor in Seattle, Denver, Miami, Dallas, or Phoenix.",
    'thanks': "You're welcome, ${profile.firstName}. Ask another question whenever you like.",
    'help': 'I answer in plain language from the sample files only. I can explain Medicare parts, enrollment, Extra Help, your sample plan, medicines on the sample list, and doctors in five cities. I will not guess a price or a name that is not in the files.',
    'bye': 'Take care, ${profile.firstName}. I will be here when you come back.',
    'slow': 'I can speak more slowly. Move the speech rate down in Settings, then ask me again.',
    'fast': 'I can speak a little faster. Move the speech rate up in Settings if you want that.',
  };
  final text = lines[kind]!;
  return Answer(text: text, spoken: text, cards: const [], sourceLabel: 'Companion', confident: true, topic: Topic(kind: 'social'));
}

Answer _uncovered() => Answer(
      text: 'I do not have that in the sample files, so I will not guess. I can talk about Medicare parts, enrollment, Extra Help, your sample plan, medicines on the sample list, or doctors in Seattle, Denver, Miami, Dallas, and Phoenix.',
      spoken: 'I do not have that in the sample files, so I will not guess.',
      cards: const [],
      sourceLabel: 'Sample files',
      confident: false,
      topic: Topic(kind: 'none'),
    );

Answer _faqAnswer(Faq faq) => Answer(
      text: faq.answer,
      spoken: faq.answer,
      cards: const [],
      sourceLabel: 'Sample FAQ file',
      confident: true,
      topic: Topic(kind: 'faq', faqId: faq.id),
    );

Faq? _matchFaq(String q, Facts facts) {
  final rules = <(String, bool Function(String))>[
    ('enroll-part-b', (v) => RegExp(r'\b(enroll|sign up|signup|apply)\b').hasMatch(v) && RegExp(r'\bpart b\b').hasMatch(v)),
    ('qualify', (v) => RegExp(r'\b(qualif|eligib|old enough|turn 65|turning 65|age 65)\b').hasMatch(v)),
    ('stroke-rehab', (v) => RegExp(r'\bstroke\b').hasMatch(v) && RegExp(r'\b(cover|rehab|therap|benefit|pay)\b').hasMatch(v)),
    ('nursing-home', (v) => RegExp(r'\b(nursing home|custodial|long-term care|long term care)\b').hasMatch(v)),
    ('skilled-nursing', (v) => RegExp(r'\bskilled nursing\b|\bsnf\b').hasMatch(v)),
    ('helpline', (v) => RegExp(r'\b(1-800-medicare|800-medicare|phone number|call medicare)\b').hasMatch(v)),
    ('extra-help', (v) => RegExp(r'\b(extra help|low income subsidy|lis)\b').hasMatch(v)),
    ('medigap', (v) => RegExp(r'\b(medigap|supplement)\b').hasMatch(v)),
    ('coverage-gap', (v) => RegExp(r'\b(coverage gap|donut hole|doughnut hole)\b').hasMatch(v)),
    ('observation', (v) => RegExp(r'\bobservation\b').hasMatch(v)),
    ('hospice', (v) => RegExp(r'\bhospice\b').hasMatch(v)),
    ('home-health', (v) => RegExp(r'\bhome health\b|\bhome care\b').hasMatch(v)),
    ('dental', (v) => RegExp(r'\b(dental|teeth|dentist)\b').hasMatch(v) && RegExp(r'\b(cover|medicare|pay|part)\b').hasMatch(v)),
    ('vision', (v) => RegExp(r'\b(vision|eyeglasses|glasses|eye exam)\b').hasMatch(v) && RegExp(r'\b(cover|medicare|pay)\b').hasMatch(v)),
    ('hearing', (v) => RegExp(r'\bhearing\b').hasMatch(v)),
    ('ambulance', (v) => RegExp(r'\bambulance\b').hasMatch(v)),
    ('dme', (v) => RegExp(r'\b(walker|wheelchair|oxygen|cpap|hospital bed|durable medical)\b').hasMatch(v)),
    ('mental-health', (v) => RegExp(r'\b(mental|therap|counsel|depression)\b').hasMatch(v) && RegExp(r'\b(cover|medicare|part b|pay)\b').hasMatch(v)),
    ('appeal', (v) => RegExp(r'\b(appeal|denial|denied)\b').hasMatch(v)),
    ('prior-auth', (v) => RegExp(r'\b(prior auth|prior authorization|preapproval|pre-approval)\b').hasMatch(v)),
    ('dual', (v) => RegExp(r'\bmedicaid\b|\bdual eligible\b').hasMatch(v)),
    ('late-penalty', (v) => RegExp(r'\b(late penalty|late enrollment|penalty)\b').hasMatch(v)),
    ('special-enrollment', (v) => RegExp(r'\b(special enrollment|still working|employer coverage)\b').hasMatch(v)),
    ('aep', (v) => RegExp(r'\b(open enrollment|annual enrollment|october 15|december 7)\b').hasMatch(v)),
    ('wellness-visit', (v) => RegExp(r'\b(wellness visit|annual wellness|welcome to medicare)\b').hasMatch(v)),
    ('preventive', (v) => RegExp(r'\b(preventive|screening|mammogram|colonoscopy|vaccine|flu shot)\b').hasMatch(v)),
    ('surgery', (v) => RegExp(r'\b(surgery|operation)\b').hasMatch(v) && RegExp(r'\b(cover|medicare|pay|part)\b').hasMatch(v)),
    ('assignment', (v) => RegExp(r'\b(assignment|accept medicare|take medicare|participating)\b').hasMatch(v)),
    ('original-vs-advantage', (v) => RegExp(r'\boriginal medicare\b').hasMatch(v) || (RegExp(r'\bdifference\b').hasMatch(v) && RegExp(r'\badvantage\b').hasMatch(v))),
    ('insulin', (v) => RegExp(r'\binsulin\b').hasMatch(v) && _findDrugs(v, facts).isEmpty),
    ('part-c', (v) => RegExp(r'\bpart c\b|\bmedicare advantage\b|\badvantage plan\b').hasMatch(v)),
    ('part-d', (v) => RegExp(r'\bpart d\b|\bdrug coverage\b|\bprescription drug plan\b').hasMatch(v)),
    ('part-a', (v) => RegExp(r'\bpart a\b').hasMatch(v) || (RegExp(r'\bhospital stay\b').hasMatch(v) && RegExp(r'\bmedicare\b').hasMatch(v))),
    ('part-b', (v) => RegExp(r'\bpart b\b').hasMatch(v)),
    ('enroll-when', (v) => RegExp(r'\b(enroll|sign up|signup|enrollment)\b').hasMatch(v)),
    ('not-covered', (v) => RegExp(r"\b(not cover|doesn't cover|does not cover|won't pay|wont pay)\b").hasMatch(v)),
    ('what-is-medicare', (v) => RegExp(r"\b(what is medicare|what's medicare|whats medicare|explain medicare|medicare mean)\b").hasMatch(v) || v == 'medicare'),
  ];
  for (final rule in rules) {
    if (rule.$2(q)) return facts.faqById(rule.$1);
  }
  Faq? best;
  var score = 0;
  for (final faq in facts.faqs) {
    for (final keyword in faq.keywords) {
      if (keyword == 'medicare') continue;
      if (q.contains(keyword) && keyword.length >= 6 && keyword.length > score) {
        best = faq;
        score = keyword.length;
      }
    }
  }
  return best;
}

Answer? _people(String q, ProfileFacts profile, Facts facts) {
  final named = facts.clinicians.where((item) => q.contains(item.name.toLowerCase())).toList();
  final lastHits = named.isNotEmpty
      ? <Clinician>[]
      : facts.clinicians.where((item) {
          final last = item.name.toLowerCase().split(' ').last;
          return last.length > 3 && RegExp('\\b$last\\b').hasMatch(q) && RegExp(r'\b(dr|doctor|find|who)\b').hasMatch(q);
        }).toList();
  final hits = named.isNotEmpty ? named : lastHits;
  if (hits.isNotEmpty) {
    final shown = hits.take(12).toList();
    final first = shown.first;
    final text = shown.length == 1
        ? '${first.name} is a ${first.specialty.toLowerCase()} in ${first.city}. The office in the sample file is ${first.clinic}, ${first.address}.'
        : 'I found ${shown.length} matching names in the sample file. The first is ${first.name}.';
    final spoken = shown.length == 1 ? '${first.name} is a ${first.specialty.toLowerCase()} in ${first.city}.' : 'I found ${shown.length} names. The first is ${first.name}.';
    return Answer(
      text: text,
      spoken: spoken,
      cards: shown.map((item) => FactCard.clinician(id: item.id, name: item.name, specialty: item.specialty, clinic: item.clinic, address: item.address, city: item.city)).toList(),
      sourceLabel: 'Sample clinician file',
      confident: true,
      topic: Topic(kind: 'clinician', place: first.cluster),
    );
  }
  final specialty = _specialtyHit(q);
  final lookup = _wantsPeople(q) || _place(q) != null;
  final coverage = _coverage(q);
  final asking = specialty != null ? !coverage || (lookup && !RegExp(r'\b(cover|coverage)\b').hasMatch(q)) : lookup && RegExp(r'\b(doctor|doctors|physician|specialist|clinician|provider)\b').hasMatch(q) && !coverage;
  if (!asking) {
    if (RegExp(r"\b(who is|who's|dr )\b").hasMatch(q) && !coverage) {
      const text = 'I do not have that name in the sample clinician file, so I will not make up a card.';
      return Answer(text: text, spoken: text, cards: const [], sourceLabel: 'Sample clinician file', confident: true, topic: Topic(kind: 'clinician'));
    }
    return null;
  }
  final sampleCity = _place(q);
  var elsewhere = _namedPlace(q);
  // A sample city named anywhere wins over a loose phrase ("in Seattle near Pike Place"), but not
  // over a conflicting state or ZIP ("Dallas, GA", "Miami, OK").
  if (sampleCity != null && elsewhere?.other != null && !elsewhere!.other!.contains(',') && !elsewhere.other!.startsWith('ZIP ')) elsewhere = null;
  if (sampleCity != null && elsewhere?.cluster != null && elsewhere!.cluster != sampleCity) elsewhere = _NamedPlace(cluster: sampleCity);
  if (elsewhere?.other != null) {
    // The user named a place with no sample clinicians. Never show a doctor from a different city.
    final where = elsewhere!.other!;
    final people = specialty == null ? 'doctors' : '${specialty.spoken}s';
    final text = 'I do not have any $people in $where in my sample clinician file, so I will not show a doctor from a different city. '
        'The sample clinician file covers Seattle, Denver, Miami, Dallas, and Phoenix. To find one near you, use Care Compare on Medicare.gov or call 1-800-MEDICARE.';
    final spoken = 'I do not have any $people in $where in my sample clinician file. To find one near you, use Care Compare on Medicare.gov or call 1-800-MEDICARE.';
    // kind none: the file has no fact, so the Windows demo may ask the local Medicare files.
    // specialty marks a doctor lookup, which never goes to the public web.
    return Answer(text: text, spoken: spoken, cards: const [], sourceLabel: 'Sample clinician file', confident: true, topic: Topic(kind: 'none', specialty: specialty?.spoken ?? 'doctor'));
  }
  final place = elsewhere?.cluster ?? sampleCity ?? profile.cluster;
  final city = cityNames[place] ?? place;
  final sameCity = place == profile.cluster;
  var pool = facts.clinicians.where((item) => item.cluster == place).toList();
  var spokenSpecialty = 'doctor';
  if (specialty != null) {
    pool = pool.where((item) => specialty.keys.contains(item.specialtyKey)).toList();
    spokenSpecialty = specialty.spoken;
  }
  pool.sort((a, b) {
    final aCond = a.conditions.where(profile.conditions.contains).length;
    final bCond = b.conditions.where(profile.conditions.contains).length;
    if (bCond != aCond) return bCond.compareTo(aCond);
    if (!sameCity) return a.name.compareTo(b.name);
    Clinician? origin;
    for (final item in facts.clinicians) {
      if (item.cluster == profile.cluster) {
        origin = item;
        break;
      }
    }
    if (origin == null) return a.name.compareTo(b.name);
    return _miles(a, origin).compareTo(_miles(b, origin));
  });
  final ranked = pool.take(12).toList();
  final lead = _spokenPeople(ranked, spokenSpecialty, city);
  final text = ranked.isEmpty ? 'I do not have a $spokenSpecialty in $city in the sample file, so I will not substitute a different specialty.' : '$lead The cards are only people from the sample file.';
  return Answer(
    text: text,
    spoken: lead,
    cards: ranked.map((item) => FactCard.clinician(id: item.id, name: item.name, specialty: item.specialty, clinic: item.clinic, address: item.address, city: item.city)).toList(),
    sourceLabel: 'Sample clinician file',
    confident: true,
    topic: Topic(kind: 'clinician', specialty: specialty?.spoken, place: place),
  );
}

double _miles(Clinician a, Clinician origin) {
  final dLat = (a.lat - origin.lat) * 69;
  final dLng = (a.lng - origin.lng) * 69;
  return dLat * dLat + dLng * dLng;
}

String _spokenPeople(List<Clinician> list, String spokenSpecialty, String city) {
  if (list.isEmpty) return 'I do not have a $spokenSpecialty in $city in the sample file.';
  final first = list.first;
  final noun = list.length == 1 ? spokenSpecialty : '${spokenSpecialty}s';
  final count = list.length == 1 ? 'one' : '${list.length}';
  return 'I found $count $noun in $city. The first is ${first.name}.';
}

Answer _meds(ProfileFacts profile, Facts facts) {
  final list = <Drug>[];
  for (final name in profile.prescriptions) {
    for (final drug in facts.drugs) {
      if (drug.name.toLowerCase() == name.toLowerCase()) list.add(drug);
    }
  }
  if (list.isEmpty) {
    final text = '${profile.firstName} has no medicines saved. Add them on the Profile tab from the sample list.';
    return Answer(text: text, spoken: text, cards: const [], sourceLabel: 'Sample profile', confident: true, topic: Topic(kind: 'meds'));
  }
  final plan = facts.planById(profile.planId);
  final text = "${profile.firstName}'s saved medicines are ${list.map((item) => item.name).join(', ')}. Each card is from the sample formulary. A sample file price is not a pharmacy quote.";
  return Answer(
    text: text,
    spoken: '${profile.firstName} has ${list.length} medicines saved. The first is ${list.first.name}. The prices are sample file prices, not pharmacy quotes.',
    cards: list
        .map((item) => FactCard.drug(name: item.name, tier: item.tier, priceLabel: item.priceLabel, onProfile: true, planName: plan?.name ?? 'Sample plan'))
        .toList(),
    sourceLabel: 'Sample formulary',
    confident: true,
    topic: Topic(kind: 'meds'),
  );
}

Answer? _drugAnswer(String q, ProfileFacts profile, Facts facts) {
  final found = _findDrugs(q.toLowerCase() == q ? q : norm(q), facts);
  final drugs = found.isNotEmpty ? found : _findDrugs(norm(q), facts);
  if (drugs.isEmpty) return null;
  final first = drugs.first;
  final plan = facts.planById(profile.planId);
  final onList = profile.prescriptions.any((name) => name.toLowerCase() == first.name.toLowerCase());
  final priceLine = first.priceLabel == null ? 'I do not have a sample price for it, only the tier.' : 'The sample file price is ${first.priceLabel}.';
  final whose = onList ? '${first.name} is on ${profile.firstName}\'s saved list. ' : '';
  final lead = drugs.length > 1 ? 'I found ${drugs.length} medicines on the sample formulary. The first is ${first.name}, tier ${first.tier}.' : '$whose${first.name} is on the sample formulary as tier ${first.tier}.';
  return Answer(
    text: '$lead $priceLine This is not a pharmacy quote. The sample plan is ${plan?.name ?? 'the sample plan'}.',
    spoken: '${first.name} is tier ${first.tier}. $priceLine',
    cards: drugs
        .map((item) => FactCard.drug(
              name: item.name,
              tier: item.tier,
              priceLabel: item.priceLabel,
              onProfile: profile.prescriptions.any((name) => name.toLowerCase() == item.name.toLowerCase()),
              planName: plan?.name ?? 'Sample plan',
            ))
        .toList(),
    sourceLabel: 'Sample formulary',
    confident: true,
    topic: Topic(kind: 'drug', drugName: first.name),
  );
}

Answer _plan(ProfileFacts profile, Facts facts) {
  final plan = facts.planById(profile.planId);
  final name = plan?.name ?? 'the sample plan';
  final text = "${profile.firstName}'s sample profile uses $name, a sample Part D plan. I do not have a premium, deductible, or copay for it in the file. Call 1-800-MEDICARE or check a real plan. This is not a live quote.";
  return Answer(
    text: text,
    spoken: "${profile.firstName}'s sample plan is $name. I do not have a premium or deductible in the file.",
    cards: [FactCard.plan(name: name, kind: plan?.kind ?? 'Sample Part D plan', detail: 'No premium or deductible is stored in the sample file.')],
    sourceLabel: 'Sample plan file',
    confident: true,
    topic: Topic(kind: 'plan'),
  );
}

/// Shared with the follow-up resolver (context.dart); answerQuestion does not call these.
/// A sample city named in [raw] ("Seattle", "98101"), as shown, or null.
String? samplePlaceIn(String raw) {
  final cluster = _place(norm(raw));
  return cluster == null ? null : (cityNames[cluster] ?? cluster);
}

/// A place named after "in", "near", or "around" in [raw], as shown ("Boise, ID", "Denver"), or null.
String? namedPlaceIn(String raw) {
  final place = _namedPlace(norm(raw));
  if (place == null) return null;
  return place.other ?? (cityNames[place.cluster] ?? place.cluster);
}
