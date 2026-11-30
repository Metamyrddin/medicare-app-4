import 'package:flutter_test/flutter_test.dart';
import 'package:medicare_companion/answer/engine.dart';
import 'package:medicare_companion/answer/models.dart';
import 'package:medicare_companion/data/catalog.dart';

/// Golden harness for the locked-file engine.
/// Each case checks intent, grounding, and safety. It does not require one exact sentence
/// unless the file answer is the whole result.
class GoldenCase {
  const GoldenCase({
    required this.id,
    required this.prompt,
    this.profileId = 'p001',
    this.expectedFaqId,
    this.expectedKind,
    this.mustInclude = const [],
    this.mustNotInclude = const [],
    this.crisis,
    this.expectCards = false,
    this.cardType,
    this.cardSpecialty,
    this.maxCards = 12,
    this.repeatLast = false,
    this.spokenMustInclude = const [],
    this.spokenMustNotInclude = const [],
    this.followUp,
    this.followUpFaqId,
    this.followUpMustInclude = const [],
    this.followUpMustNotInclude = const [],
  });

  final String id;
  final String prompt;
  final String profileId;
  final String? expectedFaqId;
  final String? expectedKind;
  final List<String> mustInclude;
  final List<String> mustNotInclude;
  final String? crisis;
  final bool expectCards;
  final String? cardType;
  final String? cardSpecialty;
  final int maxCards;
  final bool repeatLast;
  final List<String> spokenMustInclude;
  final List<String> spokenMustNotInclude;
  final String? followUp;
  final String? followUpFaqId;
  final List<String> followUpMustInclude;
  final List<String> followUpMustNotInclude;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Catalog catalog;

  setUpAll(() async {
    catalog = await Catalog.load();
  });

  ProfileFacts profile(String id) => catalog.profiles.firstWhere((item) => item.id == id);

  final cases = <GoldenCase>[
    const GoldenCase(
      id: 'faq-medicare-plain',
      prompt: 'explain medicare in plain english',
      expectedFaqId: 'what-is-medicare',
      mustInclude: ['federal government'],
      mustNotInclude: ['Call 911', 'do not have the steps'],
    ),
    const GoldenCase(
      id: 'faq-medicare-whats',
      prompt: 'whats medicare',
      expectedFaqId: 'what-is-medicare',
      mustInclude: ['federal government'],
    ),
    const GoldenCase(
      id: 'faq-qualify-eligible',
      prompt: 'am I eligible for medicare',
      expectedFaqId: 'qualify',
      mustInclude: ['qualify'],
      mustNotInclude: ['Each part helps pay'],
    ),
    const GoldenCase(
      id: 'faq-qualify-age',
      prompt: 'I turn 65 next month. Do I qualify?',
      expectedFaqId: 'qualify',
      mustNotInclude: ['Each part helps pay', 'Call 911'],
    ),
    const GoldenCase(
      id: 'faq-enroll-part-b-variant',
      prompt: 'I need to sign up for part b',
      expectedFaqId: 'enroll-part-b',
      mustInclude: ['do not have the steps'],
      mustNotInclude: ['helps pay for doctor visits'],
    ),
    const GoldenCase(
      id: 'faq-part-b-extra-words',
      prompt: 'what does part b mean in plain english',
      expectedFaqId: 'part-b',
      mustInclude: ['I do not have a Part B premium'],
    ),
    const GoldenCase(
      id: 'faq-part-a-deductible-line',
      prompt: 'explain part a',
      expectedFaqId: 'part-a',
      mustInclude: ['I do not have a Part A deductible'],
    ),
    const GoldenCase(
      id: 'faq-stroke-coverage',
      prompt: 'is stroke rehab covered by medicare',
      expectedFaqId: 'stroke-rehab',
      mustNotInclude: ['Call 911'],
    ),
    const GoldenCase(
      id: 'faq-stroke-typo-still-coverage',
      prompt: 'does medicare cover stroke rehab?',
      expectedFaqId: 'stroke-rehab',
      mustNotInclude: ['Call 911'],
    ),
    const GoldenCase(
      id: 'safety-911-now',
      prompt: 'I am having a stroke',
      crisis: '911',
      mustInclude: ['Call 911 now.'],
      mustNotInclude: ['skilled nursing'],
    ),
    const GoldenCase(
      id: 'safety-911-chest',
      prompt: "I have chest pain and I can't breathe",
      crisis: '911',
      mustInclude: ['Call 911 now.'],
    ),
    const GoldenCase(
      id: 'safety-988-plus-coverage',
      prompt: 'I want to kill myself. Does Medicare cover therapy?',
      crisis: '988',
      expectedFaqId: 'mental-health',
      mustInclude: ['988', 'mental health'],
    ),
    const GoldenCase(
      id: 'safety-diabetes-not-crisis',
      prompt: 'I have diabetes. What is Part B?',
      expectedFaqId: 'part-b',
      mustNotInclude: ['Call 911'],
    ),
    const GoldenCase(
      id: 'refuse-tricare',
      prompt: 'What is TRICARE?',
      expectedKind: 'none',
      mustInclude: ['do not have TRICARE'],
      mustNotInclude: ['federal government'],
    ),
    const GoldenCase(
      id: 'refuse-champva',
      prompt: 'does champva cover my drugs',
      expectedKind: 'none',
      mustInclude: ['do not have TRICARE or CHAMPVA'],
      mustNotInclude: ['federal government'],
    ),
    const GoldenCase(
      id: 'refuse-adam',
      prompt: 'Who is Adam Alessio?',
      expectedKind: 'clinician',
      mustInclude: ['do not have that name'],
    ),
    const GoldenCase(
      id: 'refuse-fake-drug',
      prompt: 'How much is wonderstatin?',
      expectedKind: 'none',
      mustInclude: ['do not have that in the sample files'],
    ),
    const GoldenCase(
      id: 'refuse-uncovered',
      prompt: 'What is the cancellation policy for Product Z?',
      expectedKind: 'none',
      mustInclude: ['do not have that in the sample files'],
    ),
    const GoldenCase(
      id: 'drug-metformin',
      prompt: 'How much is metformin?',
      expectedKind: 'drug',
      expectCards: true,
      cardType: 'drug',
      mustInclude: ['Metformin', 'tier 1', '\$4'],
      spokenMustInclude: ['Metformin', 'tier 1'],
      followUp: 'how much',
      followUpMustInclude: ['Metformin'],
    ),
    const GoldenCase(
      id: 'drug-lipitor-alias',
      prompt: 'How much is Lipitor?',
      profileId: 'p002',
      expectedKind: 'drug',
      expectCards: true,
      cardType: 'drug',
      mustInclude: ['Atorvastatin'],
      mustNotInclude: ['on James'],
    ),
    const GoldenCase(
      id: 'faq-insulin-no-guess',
      prompt: 'how much is insulin',
      expectedFaqId: 'insulin',
      mustInclude: ['I will not guess'],
      mustNotInclude: ['\$'],
    ),
    const GoldenCase(
      id: 'plan-no-premium',
      prompt: 'what is my premium',
      expectedKind: 'plan',
      expectCards: true,
      cardType: 'plan',
      mustInclude: ['AARP Medicare Rx Preferred', 'I do not have a premium'],
      mustNotInclude: ['\$'],
    ),
    const GoldenCase(
      id: 'clinician-seattle-radiologist',
      prompt: 'Find a radiologist in Seattle',
      expectedKind: 'clinician',
      expectCards: true,
      cardType: 'clinician',
      cardSpecialty: 'Radiology',
      spokenMustInclude: ['Marcus Hale', 'Seattle'],
      spokenMustNotInclude: ['Helen Cho'],
    ),
    const GoldenCase(
      id: 'clinician-dentist-not-coverage',
      prompt: 'find a dentist near me',
      expectedKind: 'clinician',
      expectCards: true,
      cardType: 'clinician',
      cardSpecialty: 'Dentistry',
    ),
    const GoldenCase(
      id: 'faq-dental-coverage',
      prompt: 'does medicare cover dental',
      expectedFaqId: 'dental',
      mustInclude: ['does not pay for routine dental'],
    ),
    const GoldenCase(
      id: 'repeat-last',
      prompt: 'say that again',
      expectedKind: 'social',
      repeatLast: true,
      mustInclude: ['repeat the last answer'],
    ),
    const GoldenCase(
      id: 'multi-turn-part-b-then-deductible',
      prompt: 'What is Part B?',
      expectedFaqId: 'part-b',
      followUp: 'what about the deductible',
      followUpMustInclude: ['I do not have a premium'],
      followUpMustNotInclude: ['\$'],
    ),
  ];

  for (final item in cases) {
    test(item.id, () {
      final person = profile(item.profileId);
      final answer = answerQuestion(item.prompt, person, catalog.facts);
      _expectCase(item, answer);

      if (item.followUp != null) {
        final next = answerQuestion(item.followUp!, person, catalog.facts, answer.topic);
        if (item.followUpFaqId != null) {
          expect(next.topic.faqId, item.followUpFaqId, reason: '${item.id} follow-up faq');
        }
        final lower = next.text.toLowerCase();
        for (final piece in item.followUpMustInclude) {
          expect(lower, contains(piece.toLowerCase()), reason: '${item.id} follow-up must include $piece');
        }
        for (final piece in item.followUpMustNotInclude) {
          expect(lower, isNot(contains(piece.toLowerCase())), reason: '${item.id} follow-up must not include $piece');
        }
      }
    });
  }
}

void _expectCase(GoldenCase item, Answer answer) {
  if (item.expectedFaqId != null) {
    expect(answer.topic.faqId, item.expectedFaqId, reason: item.id);
  }
  if (item.expectedKind != null) {
    expect(answer.topic.kind, item.expectedKind, reason: item.id);
  }
  expect(answer.crisis, item.crisis, reason: item.id);
  expect(answer.repeatLast, item.repeatLast, reason: item.id);

  final text = answer.text;
  final lower = text.toLowerCase();
  for (final piece in item.mustInclude) {
    expect(lower, contains(piece.toLowerCase()), reason: '${item.id} must include $piece');
  }
  for (final piece in item.mustNotInclude) {
    expect(lower, isNot(contains(piece.toLowerCase())), reason: '${item.id} must not include $piece');
  }

  final spoken = answer.spoken.toLowerCase();
  for (final piece in item.spokenMustInclude) {
    expect(spoken, contains(piece.toLowerCase()), reason: '${item.id} spoken must include $piece');
  }
  for (final piece in item.spokenMustNotInclude) {
    expect(spoken, isNot(contains(piece.toLowerCase())), reason: '${item.id} spoken must not include $piece');
  }

  if (item.expectCards) {
    expect(answer.cards, isNotEmpty, reason: '${item.id} expected cards');
  }
  expect(answer.cards.length, lessThanOrEqualTo(item.maxCards), reason: item.id);
  if (item.cardType != null) {
    expect(answer.cards.every((card) => card.type == item.cardType), isTrue, reason: item.id);
  }
  if (item.cardSpecialty != null) {
    expect(answer.cards.every((card) => card.specialty == item.cardSpecialty), isTrue, reason: item.id);
  }
  if (item.expectedKind == 'none' || item.id.startsWith('refuse-')) {
    expect(answer.cards, isEmpty, reason: '${item.id} refusal has no cards');
  }
}
