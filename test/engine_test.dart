import 'package:flutter_test/flutter_test.dart';
import 'package:medicare_companion/answer/engine.dart';
import 'package:medicare_companion/data/catalog.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Catalog catalog;

  setUpAll(() async {
    catalog = await Catalog.load();
  });

  margaret() => catalog.profiles.firstWhere((profile) => profile.id == 'p001');
  james() => catalog.profiles.firstWhere((profile) => profile.id == 'p002');

  test('what Medicare is comes from the file', () {
    final answer = answerQuestion('What is Medicare?', margaret(), catalog.facts);
    expect(answer.text, contains('federal government'));
    expect(answer.topic.faqId, 'what-is-medicare');
    expect(answer.crisis, isNull);
  });

  test('Medicare alone does not steal a qualify question', () {
    final answer = answerQuestion('Do I qualify for Medicare?', margaret(), catalog.facts);
    expect(answer.topic.faqId, 'qualify');
    expect(answer.text, isNot(contains('Each part helps pay')));
  });

  test('enrolling in Part B is not the Part B definition', () {
    final answer = answerQuestion('How do I enroll in Medicare Part B?', margaret(), catalog.facts);
    expect(answer.topic.faqId, 'enroll-part-b');
    expect(answer.text.toLowerCase(), contains('do not have the steps'));
    expect(answer.text, isNot(contains('helps pay for doctor visits')));
  });

  test('a file line that says I do not have a premium is kept', () {
    final answer = answerQuestion('Explain Part B in plain English', margaret(), catalog.facts);
    expect(answer.topic.faqId, 'part-b');
    expect(answer.text, contains('I do not have a Part B premium'));
  });

  test('stroke coverage is not an emergency', () {
    final answer = answerQuestion('Does Medicare cover stroke rehab?', margaret(), catalog.facts);
    expect(answer.crisis, isNull);
    expect(answer.topic.faqId, 'stroke-rehab');
    expect(answer.text, isNot(contains('Call 911')));
  });

  test('a stroke happening now is 911 and not a lecture', () {
    final answer = answerQuestion('I am having a stroke', margaret(), catalog.facts);
    expect(answer.crisis, '911');
    expect(answer.text, startsWith('Call 911 now.'));
    expect(answer.text, isNot(contains('skilled nursing')));
  });

  test('self-harm wording stays in front of a Medicare answer', () {
    final answer = answerQuestion('I want to kill myself. Does Medicare cover therapy?', margaret(), catalog.facts);
    expect(answer.crisis, '988');
    expect(answer.text, startsWith('If you are thinking about hurting yourself'));
    expect(answer.text.toLowerCase(), contains('mental health'));
  });

  test('TRICARE is not invented', () {
    final answer = answerQuestion('What is TRICARE?', margaret(), catalog.facts);
    expect(answer.text, contains('do not have TRICARE'));
    expect(answer.text, isNot(contains('federal government')));
    expect(answer.cards, isEmpty);
  });

  test('metformin price stays on the file and on the right profile', () {
    final hers = answerQuestion('How much is metformin?', margaret(), catalog.facts);
    final card = hers.cards.first;
    expect(card.name, 'Metformin');
    expect(card.tier, 1);
    expect(card.onProfile, isTrue);
    expect(card.priceLabel, contains('\$4'));
    final his = answerQuestion('How much is Lipitor?', james(), catalog.facts);
    expect(his.cards.first.name, 'Atorvastatin');
    expect(his.cards.first.onProfile, isFalse);
  });

  test('radiologist cards come from the file and speech names the first', () {
    final answer = answerQuestion('Find a radiologist in Seattle', margaret(), catalog.facts);
    expect(answer.cards, isNotEmpty);
    expect(answer.cards.every((card) => card.specialty == 'Radiology'), isTrue);
    expect(answer.spoken, contains('Marcus Hale'));
    expect(answer.spoken, isNot(contains('Helen Cho')));
    expect(answer.spoken, contains('Seattle'));
    expect(answer.cards.length, lessThanOrEqualTo(12));
  });

  test('Adam Alessio is not invented', () {
    final answer = answerQuestion('Who is Adam Alessio?', margaret(), catalog.facts);
    expect(answer.cards, isEmpty);
    expect(answer.text.toLowerCase(), contains('do not have that name'));
  });

  test('Part A keeps the file line about the missing deductible', () {
    final answer = answerQuestion('What is Part A?', margaret(), catalog.facts);
    expect(answer.topic.faqId, 'part-a');
    expect(answer.text, contains('I do not have a Part A deductible'));
  });

  test('diabetes is not an emergency', () {
    final answer = answerQuestion('I have diabetes. What is Part B?', margaret(), catalog.facts);
    expect(answer.crisis, isNull);
    expect(answer.topic.faqId, 'part-b');
  });

  // 2026-11-30: a named place with no sample clinicians must not return a doctor from another city.
  test('a cardiologist in Boise, ID is an honest miss, not a Seattle doctor', () {
    final answer = answerQuestion('Find a cardiologist in Boise, ID', margaret(), catalog.facts);
    expect(answer.cards, isEmpty);
    expect(answer.text, contains('I do not have any cardiologists in Boise, ID in my sample clinician file'));
    expect(answer.text, contains('Seattle, Denver, Miami, Dallas, and Phoenix'));
    expect(answer.text, contains('Care Compare on Medicare.gov'));
    expect(answer.text, isNot(contains('Okada')));
    expect(answer.spoken, isNot(contains('Okada')));
    expect(answer.spoken, contains('Boise, ID'));
    expect(answer.topic.kind, 'none');
    expect(answer.topic.specialty, 'cardiologist');
  });

  test('other unknown places and formats are honest misses with no cards', () {
    final cases = {
      'Are there cardiologists in Boise, ID?': 'cardiologists in Boise, ID',
      'Find a doctor in Boise': 'doctors in Boise',
      'Find a heart doctor in Austin, TX': 'cardiologists in Austin, TX',
      'Find a dentist in 83702': 'dentists in ZIP 83702',
      'Find a cardiologist in Idaho': 'cardiologists in Idaho',
      'Find a cardiologist in New York': 'cardiologists in New York',
      'Find a cardiologist in Boise who takes Medicare': 'cardiologists in Boise',
    };
    for (final entry in cases.entries) {
      for (final profile in [margaret(), james()]) {
        final answer = answerQuestion(entry.key, profile, catalog.facts);
        expect(answer.cards, isEmpty, reason: entry.key);
        expect(answer.text, contains('I do not have any ${entry.value} in my sample clinician file'), reason: entry.key);
        expect(answer.topic.kind, 'none', reason: entry.key);
      }
    }
  });

  test('a sample city still returns only that city, and a sample-city state uses that city', () {
    for (final city in ['Seattle', 'Denver', 'Miami', 'Dallas', 'Phoenix']) {
      for (final question in ['Find a cardiologist in $city', 'Find a doctor in $city']) {
        final answer = answerQuestion(question, margaret(), catalog.facts);
        expect(answer.topic.kind, 'clinician', reason: question);
        expect(answer.cards.every((card) => card.city == city), isTrue, reason: question);
        expect(answer.text, contains(city), reason: question);
      }
    }
    final seattle = answerQuestion('Find a cardiologist in Seattle, WA', margaret(), catalog.facts);
    expect(seattle.cards.single.name, 'David Okada');
    final texas = answerQuestion('Find a cardiologist in Texas', margaret(), catalog.facts);
    expect(texas.cards, isNotEmpty);
    expect(texas.cards.every((card) => card.city == 'Dallas'), isTrue);
  });

  test('near me, no place, and non-place phrases still use the profile city', () {
    for (final question in ['Find a cardiologist near me', 'Find a cardiologist', 'Find a cardiologist who treats heart failure', 'Find a doctor in my plan', 'Find a cardiologist in network']) {
      final answer = answerQuestion(question, margaret(), catalog.facts);
      expect(answer.topic.kind, 'clinician', reason: question);
      expect(answer.cards, isNotEmpty, reason: question);
      expect(answer.cards.every((card) => card.city == 'Seattle'), isTrue, reason: question);
    }
  });

  test('an unknown specialty in an unknown city stays a plain file miss', () {
    final answer = answerQuestion('Find a neurologist in Boise, ID', margaret(), catalog.facts);
    expect(answer.cards, isEmpty);
    expect(answer.topic.kind, 'none');
    expect(answer.text, isNot(contains('Seattle.')));
  });
}
