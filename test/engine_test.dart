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
}
