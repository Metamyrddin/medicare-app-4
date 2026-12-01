// 2026-11-30 leftovers round 2: provider and facility network questions, as one category.
// "Is <hospital / pharmacy / clinic / doctor> in network / covered by my plan / accepted?" in any phrasing.
// Medicare's files do not list plan networks, so the answer says so plainly, shows what the local files
// have about that place or person, and points to the plan's directory, member services, or 1-800-MEDICARE.
// These questions never go to the web.
import 'context.dart';
import 'engine.dart';
import 'models.dart';

/// Words that ask about a plan's network ("in network", "takes my plan", "participates with").
final _networkCue = RegExp(
    r"\b(in[- ]network|out[- ]of[- ]network|networks?|accepts? (?:my|our|the|this|his|her|their) (?:plan|insurance|coverage|medicare advantage)|"
    r"accept(?:s|ed|ing)? (?:medicare advantage|my medicare)|takes? (?:my|our|his|her|their) (?:plan|insurance|medicare advantage)|"
    r"participat\w* (?:in|with)|contracted with|in (?:my|our|his|her) plan'?s? network)\b");

/// "covered by my plan" style words: a network question only when they point at a provider or facility.
final _planCoverCue = RegExp(r"\b(covered (?:by|under|with) (?:my|our|the|his|her|their) plan|on (?:my|our|his|her|their) plan|part of (?:my|our) plan|in (?:my|our) plan|"
    r"(?:my|our|his|her) plan (?:cover|covers|include|includes|take|takes|accept|accepts))\b");

final _doctorWord = RegExp(r"\b(dr|doctor|doctors|physician|physicians|specialist|specialists|surgeon|surgeons|pcp|primary care (?:doctor|provider|physician)|"
    r"provider|providers|clinician|clinicians|dentist|therapist|nurse practitioner|[a-z]+ologist|[a-z]+ologists|[a-z]+iatrist|[a-z]+iatrists|pediatrician|internist)\b");
final _myDoctor = RegExp(r"\b(?:my|our|his|her) (?:own |regular |usual |current |family |primary care )?(dr|doctor|physician|specialist|surgeon|pcp|provider|[a-z]+ologist|[a-z]+iatrist|internist)\b");
final _pharmacyWord = RegExp(r"\b(pharmacy|pharmacies|drugstore|drug store|walgreens|cvs|rite aid|walmart|costco|kroger|safeway|fred meyer|publix|albertsons|bartell'?s?|mail order pharmacy)\b");
final _facilityWord = RegExp(r"\b(hospital|hospitals|medical center|clinic|clinics|urgent care|emergency room|er|nursing home|nursing homes|skilled nursing|rehab|rehabilitation center|"
    r"dialysis (?:center|clinic|facility)|lab|labs|laboratory|imaging center|surgery center|surgical center|facility|facilities|health system|cancer center)\b");
// "Is a hospital stay covered by my plan?" asks about a benefit, not a network.
final _serviceWord = RegExp(r"\b(stay|stays|visit|visits|bill|bills|surgery|admission|observation|test|tests|services|copay|copays|cost|costs|price|charge|charges|ambulance|treatment|care at)\b");

/// What a network question is about.
class NetworkAsk {
  const NetworkAsk(this.type, this.name);
  /// doctor, hospital, pharmacy, or facility.
  final String type;
  /// The named doctor or place, or null ("my doctor", "a hospital").
  final String? name;
}

/// A network question about a provider or facility, or null. Plain questions about networks in general
/// ("What is an HMO network?") are not this; they stay with the sample files and the guides.
NetworkAsk? networkAsk(String q, Facts facts) {
  final n = norm(q);
  final net = _networkCue.hasMatch(n);
  final cover = _planCoverCue.hasMatch(n);
  if (!net && !cover) return null;
  final named = mentionsIn(q, facts).where((m) => const ['doctor', 'hospital', 'pharmacy'].contains(m.type)).toList();
  if (named.isNotEmpty) {
    // "Dr Dan C Trigg Memorial Hospital" is a hospital named after a doctor: the place wins.
    final pick = named.firstWhere((m) => m.type == 'hospital', orElse: () => named.first);
    return NetworkAsk(pick.type, _cleanName(pick.name));
  }
  if (_myDoctor.hasMatch(n)) return const NetworkAsk('doctor', null);
  if (_pharmacyWord.hasMatch(n)) return NetworkAsk('pharmacy', _chain(n));
  if (_facilityWord.hasMatch(n) && (net || !_serviceWord.hasMatch(n))) return NetworkAsk(_facilityType(n), null);
  final dr = _drName(q);
  if (dr != null) return NetworkAsk('doctor', dr);
  if (_doctorWord.hasMatch(n) && net) return const NetworkAsk('doctor', null);
  // "Is Swedish in network?", "Is Virginia Mason covered by my plan?": a capitalized name that is not a medicine or a plan.
  // With only "covered by my plan" words, the name must come first and have two or more words
  // ("Is Eliquis covered by my plan?" and "Does my plan cover Boise?" are not provider questions).
  if (!RegExp(r'^\s*(what|how|why|when|which|explain|define|tell me what)\b').hasMatch(n) &&
      !mentionsIn(q, facts).any((m) => m.type == 'drug' || m.type == 'plan')) {
    final name = net ? _capitalName(q) : _coverName(q);
    final places = mentionsIn(q, facts).where((m) => m.type == 'place').map((m) => m.name.toLowerCase());
    if (name != null && !places.any((p) => p.contains(name.toLowerCase()) || name.toLowerCase().contains(p))) return NetworkAsk('facility', name);
  }
  return null;
}

/// The web never answers these: a network question about a provider or facility in any phrasing.
bool networkWebBlock(String raw, [Facts? facts]) {
  final n = norm(raw);
  if (!_networkCue.hasMatch(n) && !_planCoverCue.hasMatch(n)) return false;
  if (facts != null && networkAsk(raw, facts) != null) return true;
  if (_networkCue.hasMatch(n)) {
    return _doctorWord.hasMatch(n) || _pharmacyWord.hasMatch(n) || _facilityWord.hasMatch(n) || _myDoctor.hasMatch(n) || _capitalName(raw) != null;
  }
  return _drName(raw) != null || _myDoctor.hasMatch(n) || _pharmacyWord.hasMatch(n) ||
      (_facilityWord.hasMatch(n) && !_serviceWord.hasMatch(n)) || _coverName(raw) != null;
}

/// "Dr. Helen Cho" / "Doctor Jane Smith": a named doctor.
String? _drName(String raw) {
  if (RegExp(r'\b(hospital|medical cent(?:er|re)|clinic|infirmary|health (?:center|system)|memorial)\b', caseSensitive: false).hasMatch(raw)) return null;
  final m = RegExp(r"\b(?:Dr\.?|Doctor)\s+([A-Z][a-zA-Z'-]+(?:\s+[A-Z][a-zA-Z'-]+){0,3})").firstMatch(raw);
  return m == null ? null : 'Dr. ${m.group(1)}';
}

/// A name of two or more capitalized words said before "covered by my plan" / "take my plan".
String? _coverName(String raw) {
  final cue = _planCoverCue.firstMatch(raw.toLowerCase());
  if (cue == null) return null;
  final name = _capitalName(raw.substring(0, cue.start));
  return name != null && name.split(' ').length >= 2 ? name : null;
}

/// "Is Swedish Medical Center" -> "Swedish Medical Center": a name caught with the question word in front.
String _cleanName(String name) =>
    name.replaceFirst(RegExp(r"^(?:(?:is|are|does|do|can|will|would|should|could|how|what|which|where|tell|about|and|the|my|our)\s+)+", caseSensitive: false), '').trim();

String? _chain(String n) {
  final m = RegExp(r"\b(walgreens|cvs|rite aid|walmart|costco|kroger|safeway|fred meyer|publix|albertsons|bartell'?s?)\b").firstMatch(n);
  if (m == null) return null;
  final w = m.group(1)!;
  return w == 'cvs' ? 'CVS' : w.split(' ').map((x) => '${x[0].toUpperCase()}${x.substring(1)}').join(' ');
}

String _facilityType(String n) => RegExp(r'\b(hospital|hospitals|medical center|emergency room|er)\b').hasMatch(n) ? 'hospital' : 'facility';

const _notName = {
  'is', 'are', 'does', 'do', 'can', 'will', 'my', 'the', 'a', 'medicare', 'advantage', 'original', 'part', 'plan', 'i', 'in', 'network', 'hmo', 'ppo',
  'what', 'which', 'who', 'how', 'why', 'when', 'where', 'eve', 'please', 'ok', 'okay', 'hi', 'hello', 'and', 'or', 'still', 'would', 'should', 'could',
  'social', 'security', 'extra', 'help', 'medigap', 'medicaid', 'supplement', 'rx', 'preferred',
  'aarp', 'humana', 'aetna', 'cigna', 'unitedhealthcare', 'uhc', 'wellcare', 'kaiser', 'anthem', 'regence', 'premera', 'molina', 'devoted', 'clover',
};

String? _capitalName(String raw) {
  final words = RegExp(r"\b[A-Z][a-zA-Z'&.-]+\b").allMatches(raw).map((m) => m.group(0)!).where((w) => !_notName.contains(w.toLowerCase())).toList();
  return words.isEmpty ? null : words.join(' ');
}

/// A doctor's name as the local files search it ("Maysun Ali, DO" -> "Dr. Maysun Ali").
String doctorQueryName(String name) {
  final bare = name.replaceFirst(RegExp(r',\s*[A-Z.]{2,6}$'), '').replaceFirst(RegExp(r'^Dr\.?\s+'), '').trim();
  return 'Dr. $bare';
}

/// The honest network sentence. Said for every provider and facility type.
String networkLine(NetworkAsk ask) {
  final name = ask.name;
  switch (ask.type) {
    case 'doctor':
      final who = name ?? 'your doctor';
      return 'Whether $who is in your plan\'s network depends on your exact plan, and Medicare\'s files do not list plan networks, so I cannot confirm it. '
          'With Original Medicare there is no network: any doctor who accepts Medicare works. '
          'With a Medicare Advantage plan, check the plan\'s provider directory or call the member services number on your plan card, or call 1-800-MEDICARE.';
    case 'pharmacy':
      final which = name ?? 'a pharmacy';
      return 'Whether $which is in your plan\'s pharmacy network depends on your exact drug plan, and Medicare\'s files do not list pharmacy networks, so I cannot confirm it. '
          'Check your plan\'s pharmacy directory or call the member services number on your plan card, or call 1-800-MEDICARE.';
    default:
      final which = name ?? (ask.type == 'hospital' ? 'a hospital' : 'that place');
      return 'Whether $which is in your plan\'s network depends on your exact plan, and Medicare\'s files do not list plan networks, so I cannot confirm it. '
          'With Original Medicare there is no network: any hospital or provider that accepts Medicare works. '
          'With a Medicare Advantage plan, check the plan\'s provider directory or call the member services number on your plan card, or call 1-800-MEDICARE.';
  }
}

/// The sample-file part of a network answer: the honest line, plus the sample clinician card when the
/// doctor is in the sample file.
Answer networkAnswer(NetworkAsk ask, Facts facts) {
  final line = networkLine(ask);
  final cards = <FactCard>[];
  if (ask.type == 'doctor' && ask.name != null) {
    final low = ask.name!.toLowerCase().replaceFirst(RegExp(r'^dr\.?\s+'), '');
    for (final c in facts.clinicians) {
      if (low.contains(c.name.toLowerCase()) || c.name.toLowerCase().contains(low.replaceFirst(RegExp(r',\s*[a-z.]{2,6}$'), ''))) {
        cards.add(FactCard.clinician(id: c.id, name: c.name, specialty: c.specialty, clinic: c.clinic, address: c.address, city: c.city));
        break;
      }
    }
  }
  return Answer(text: line, spoken: line, cards: cards, sourceLabel: 'Companion', confident: true, topic: Topic(kind: 'network'));
}

/// Card types that are facts about a provider or facility (a plan list is never attached to a network answer).
bool providerCard(FactCard c) => const ['clinician', 'hospital', 'pharmacy', 'supplier'].contains(c.type);
