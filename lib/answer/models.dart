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

class FactCard {
  FactCard.drug({required this.name, required this.tier, required this.priceLabel, required this.onProfile, required this.planName})
      : type = 'drug',
        id = name,
        specialty = null,
        clinic = null,
        address = null,
        city = null,
        kind = null,
        detail = null;
  FactCard.clinician({required this.id, required this.name, required this.specialty, required this.clinic, required this.address, required this.city})
      : type = 'clinician',
        tier = null,
        priceLabel = null,
        onProfile = false,
        planName = null,
        kind = null,
        detail = null;
  FactCard.plan({required this.name, required this.kind, required this.detail})
      : type = 'plan',
        id = name,
        specialty = null,
        clinic = null,
        address = null,
        city = null,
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
  final String? kind;
  final String? detail;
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
