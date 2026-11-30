import 'models.dart';

String norm(String raw) => raw
    .toLowerCase()
    .replaceAll(RegExp("[\u2019']"), "'")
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
  _Specialty(['internal medicine'], 'internist', RegExp(r'\b(internist|internal medicine)\b')),
  _Specialty(['family medicine'], 'family doctor', RegExp(r'\b(family doctor|family medicine)\b')),
  _Specialty(['family medicine', 'internal medicine'], 'primary care doctor', RegExp(r'\bprimary care\b')),
  _Specialty(['ophthalmology'], 'eye doctor', RegExp(r'\b(ophthalmolog|eye doctor|optometrist)\b')),
  _Specialty(['dermatology'], 'dermatologist', RegExp(r'\b(dermatolog|skin doctor)\b')),
  _Specialty(['psychiatry'], 'psychiatrist', RegExp(r'\bpsychiatrist\b')),
  _Specialty(['oncology'], 'oncologist', RegExp(r'\b(oncolog|cancer doctor)\b')),
];

_Specialty? _specialtyHit(String q) {
  for (final item in _specialties) {
    if (item.pattern.hasMatch(q)) return item;
  }
  return null;
}
