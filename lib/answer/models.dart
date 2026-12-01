class Faq {
  Faq({required this.id, required this.title, required this.keywords, required this.answer});
  final String id;
  final String title;
  final List<String> keywords;
  final String answer;

  factory Faq.fromJson(Map<String, dynamic> json) => Faq(
        id: json['id'] as String,
        title: json['title'] as String? ?? '',
        keywords: (json['keywords'] as List<dynamic>? ?? []).cast<String>(),
        answer: json['answer'] as String,
      );
}

class Drug {
  Drug({required this.name, required this.tier, required this.sampleFill, required this.form, required this.aliases});
  final String name;
  final int tier;
  final int? sampleFill;
  final String form;
  final List<String> aliases;

  String? get priceLabel => sampleFill == null ? null : '\$$sampleFill for a $form';
}

class PlanInfo {
  PlanInfo({required this.id, required this.name, required this.kind});
  final String id;
  final String name;
  final String kind;
}

class Clinician {
  Clinician({
    required this.id,
    required this.name,
    required this.specialty,
    required this.specialtyKey,
    required this.city,
    required this.cluster,
    required this.zip,
    required this.clinic,
    required this.address,
    required this.conditions,
    required this.lat,
    required this.lng,
  });
  final String id;
  final String name;
  final String specialty;
  final String specialtyKey;
  final String city;
  final String cluster;
  final String zip;
  final String clinic;
  final String address;
  final List<String> conditions;
  final double lat;
  final double lng;

  factory Clinician.fromJson(Map<String, dynamic> json) => Clinician(
        id: json['id'] as String,
        name: json['name'] as String,
        specialty: json['specialty'] as String,
        specialtyKey: json['specialtyKey'] as String,
        city: json['city'] as String,
        cluster: json['cluster'] as String,
        zip: json['zip'] as String,
        clinic: json['clinic'] as String,
        address: json['address'] as String,
        conditions: (json['conditions'] as List<dynamic>? ?? []).cast<String>(),
        lat: (json['lat'] as num).toDouble(),
        lng: (json['lng'] as num).toDouble(),
      );
}

class ProfileFacts {
  ProfileFacts({
    required this.id,
    required this.name,
    required this.firstName,
    required this.zip,
    required this.cluster,
    required this.city,
    required this.planId,
    required this.conditions,
    required this.prescriptions,
  });
  final String id;
  final String name;
  final String firstName;
  final String zip;
  final String cluster;
  final String city;
  final String planId;
  final List<String> conditions;
  final List<String> prescriptions;

  ProfileFacts copyWith({List<String>? conditions, List<String>? prescriptions}) => ProfileFacts(
        id: id,
        name: name,
        firstName: firstName,
        zip: zip,
        cluster: cluster,
        city: city,
        planId: planId,
        conditions: conditions ?? this.conditions,
        prescriptions: prescriptions ?? this.prescriptions,
      );
}

/// One labeled line on a card ("Phone", "(208) 555-0100"). A blank value is never shown.
class CardField {
  const CardField(this.label, this.value);
  final String label;
  final String value;
}

class FactCard {
  FactCard.drug({required this.name, required this.tier, required this.priceLabel, required this.onProfile, required this.planName})
      : type = 'drug',
        id = name,
        specialty = null,
        clinic = null,
        address = null,
        city = null,
        state = null,
        kind = null,
        detail = null,
        fields = const [];
  FactCard.clinician({required this.id, required this.name, required this.specialty, required this.clinic, required this.address, required this.city, this.state, this.fields = const []})
      : type = 'clinician',
        tier = null,
        priceLabel = null,
        onProfile = false,
        planName = null,
        kind = null,
        detail = null;
  FactCard.plan({required this.name, required this.kind, required this.detail, this.city, this.state, this.fields = const []})
      : type = 'plan',
        id = name,
        specialty = null,
        clinic = null,
        address = null,
        tier = null,
        priceLabel = null,
        onProfile = false,
        planName = null;

  /// A card from a local Medicare files row (hospital, pharmacy, supplier, plan, drug coverage).
  /// [fields] come from the service's per-table field map; blank ones are already left out.
  FactCard.local({required this.type, required this.name, this.id, this.kind, this.city, this.state, this.detail, this.fields = const []})
      : specialty = null,
        clinic = null,
        address = null,
        tier = null,
        priceLabel = null,
        onProfile = false,
        planName = null;

  final String type;
  final String? id;
  final String name;
  final int? tier;
  final String? priceLabel;
  final bool onProfile;
  final String? planName;
  final String? specialty;
  final String? clinic;
  final String? address;
  final String? city;
  final String? state;
  final String? kind;
  final String? detail;
  final List<CardField> fields;
}

bool _blank(String? value) {
  final v = (value ?? '').trim();
  return v.isEmpty || v == 'null' || v.toLowerCase() == 'not available' || v.toLowerCase() == 'not listed' || v == ',' || v == '-';
}

/// "Boise, ID" from a city and a state; either may be missing.
String placeLine(String? city, String? state) => [city, state].where((v) => !_blank(v)).map((v) => v!.trim()).join(', ');

/// The lines a card shows, in order. Every card type goes through here, so a missing value
/// drops its line (or its label) instead of showing a blank or "null".
List<String> cardLines(FactCard card) {
  final lines = <String>[];
  void add(String? line) {
    if (!_blank(line)) lines.add(line!.trim());
  }

  add(card.name);
  switch (card.type) {
    case 'drug':
      if (card.tier != null && card.tier! > 0) add('Tier ${card.tier}');
      add(card.priceLabel ?? 'No sample price, tier only.');
      final plan = _blank(card.planName) ? 'Sample plan' : card.planName!.trim();
      add('${card.onProfile ? 'On this saved list. ' : ''}$plan. Sample file, not a pharmacy price.');
    case 'clinician':
      add(card.specialty);
      add(card.clinic);
      final address = (card.address ?? '').trim();
      final where = placeLine(card.city, card.state);
      if (!_blank(address)) {
        add(where.isEmpty || address.toLowerCase().contains((card.city ?? '').toLowerCase()) ? address : '$address, $where');
      } else {
        add(where);
      }
    default:
      add(card.kind);
      final where = placeLine(card.city, card.state);
      final kind = (card.kind ?? '').toLowerCase();
      if (where.isNotEmpty && !(card.city != null && kind.contains(card.city!.toLowerCase()) && (card.state == null || kind.contains(card.state!.toLowerCase())))) add(where);
      if (card.fields.isEmpty) add(card.detail);
  }
  for (final field in card.fields) {
    if (_blank(field.value)) continue;
    add(_blank(field.label) ? field.value : '${field.label}: ${field.value}');
  }
  return lines;
}

class Topic {
  Topic({required this.kind, this.faqId, this.drugName, this.specialty, this.place});
  final String kind;
  final String? faqId;
  final String? drugName;
  final String? specialty;
  final String? place;
}

class Answer {
  Answer({
    required this.text,
    required this.spoken,
    required this.cards,
    required this.sourceLabel,
    required this.confident,
    required this.topic,
    this.crisis,
    this.repeatLast = false,
  });
  final String text;
  final String spoken;
  final List<FactCard> cards;
  final String sourceLabel;
  final bool confident;
  final Topic topic;
  final String? crisis;
  final bool repeatLast;
}

class Facts {
  Facts({required this.faqs, required this.drugs, required this.clinicians, required this.plans});
  final List<Faq> faqs;
  final List<Drug> drugs;
  final List<Clinician> clinicians;
  final List<PlanInfo> plans;

  Faq? faqById(String id) {
    for (final faq in faqs) {
      if (faq.id == id) return faq;
    }
    return null;
  }

  PlanInfo? planById(String id) {
    for (final plan in plans) {
      if (plan.id == id) return plan;
    }
    return null;
  }
}

const conditionChoices = [
  'Type 2 diabetes',
  'High blood pressure',
  'High cholesterol',
  'Atrial fibrillation',
  'Osteoarthritis of the knee',
  'Hypothyroidism',
  'Osteoporosis',
  'Acid reflux',
  'Chronic kidney disease',
  'COPD',
  'Heart failure',
  'Depression',
];

const cityNames = {
  'seattle': 'Seattle',
  'denver': 'Denver',
  'miami': 'Miami',
  'dallas': 'Dallas',
  'phoenix': 'Phoenix',
};

String? _str(Object? value) {
  if (value == null) return null;
  final s = value.toString().trim();
  return s.isEmpty || s == 'null' ? null : s;
}

/// One service row card. The service sends a per-table field map (name, city, state, fields);
/// older replies with only kind/detail still read. A card with no name is dropped.
FactCard? parseLocalCard(Map<String, dynamic> card) {
  final type = _str(card['type']) ?? 'plan';
  final name = _str(card['name']);
  if (name == null) return null;
  final fields = <CardField>[
    if (card['fields'] is List)
      for (final f in card['fields'] as List)
        if (f is Map && _str(f['value']) != null) CardField(_str(f['label']) ?? '', _str(f['value'])!),
  ];
  if (type == 'clinician') {
    return FactCard.clinician(
      id: _str(card['id']) ?? name,
      name: name,
      specialty: _str(card['specialty']),
      clinic: _str(card['clinic']),
      address: _str(card['address']),
      city: _str(card['city']),
      state: _str(card['state']),
      fields: fields,
    );
  }
  if (type == 'plan') {
    return FactCard.plan(name: name, kind: _str(card['kind']), detail: _str(card['detail']), city: _str(card['city']), state: _str(card['state']), fields: fields);
  }
  return FactCard.local(
    type: type,
    id: _str(card['id']),
    name: name,
    kind: _str(card['kind']),
    city: _str(card['city']),
    state: _str(card['state']),
    detail: _str(card['detail']),
    fields: fields,
  );
}
