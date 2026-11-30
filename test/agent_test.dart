import 'package:flutter_test/flutter_test.dart';
import 'package:medicare_companion/answer/agent.dart';
import 'package:medicare_companion/answer/engine.dart';
import 'package:medicare_companion/data/catalog.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Catalog catalog;

  setUpAll(() async {
    catalog = await Catalog.load();
  });

  margaret() => catalog.profiles.firstWhere((profile) => profile.id == 'p001');

  test('a file answer is not sent to the web', () async {
    var calls = 0;
    final answer = await answerWithLookup('What is Medicare?', margaret(), catalog.facts, lookup: (question) async {
      calls += 1;
      return const GapNote(text: 'This must not appear.', source: 'example.com');
    });
    expect(calls, 0);
    expect(answer.topic.faqId, 'what-is-medicare');
    expect(answer.text, isNot(contains('example.com')));
    expect(answer.text, answerQuestion('What is Medicare?', margaret(), catalog.facts).text);
  });

  test('a crisis is not sent to the web', () async {
    var calls = 0;
    final answer = await answerWithLookup('I am having a stroke', margaret(), catalog.facts, lookup: (question) async {
      calls += 1;
      return const GapNote(text: 'not this', source: 'example.com');
    });
    expect(calls, 0);
    expect(answer.crisis, '911');
    expect(answer.text, startsWith('Call 911 now.'));
  });

  // Owner spec change 2026-11-30: a missing price is looked up on the web and must name its source.
  test('a missing price is looked up on the web, keeps the file sentence, and names the source', () async {
    var calls = 0;
    final answer = await answerWithLookup('How much is wonderstatin?', margaret(), catalog.facts, lookup: (question) async {
      calls += 1;
      return const GapNote(text: 'A public price page says it is not a real drug.', source: 'example.com', url: 'https://example.com/price');
    });
    expect(calls, 1);
    expect(answer.text, contains('do not have that in the sample files'));
    expect(answer.text, contains('From the web (example.com): A public price page'));
    expect(answer.text, contains('Source: example.com, https://example.com/price'));
    expect(answer.sourceLabel, 'Sample files, then the web');
    expect(answer.cards, isEmpty);
  });

  test('a missing doctor name stays on the file', () async {
    var calls = 0;
    final answer = await answerWithLookup('Who is Adam Alessio?', margaret(), catalog.facts, lookup: (question) async {
      calls += 1;
      return const GapNote(text: 'A made up doctor.', source: 'example.com');
    });
    expect(calls, 0);
    expect(answer.text.toLowerCase(), contains('do not have that name'));
    expect(answer.cards, isEmpty);
  });

  test('a file miss keeps the file sentence and labels the web sentence', () async {
    final answer = await answerWithLookup('What is TRICARE?', margaret(), catalog.facts, lookup: (question) async {
      return const GapNote(text: 'TRICARE is a health program for uniformed service members. This sample does not decide eligibility.', source: 'tricare.mil');
    });
    expect(answer.text, contains('do not have TRICARE'));
    expect(answer.text, contains('From the web (tricare.mil):'));
    expect(answer.text, isNot(contains('federal government')));
    expect(answer.spoken, contains('From the web, tricare.mil'));
    expect(answer.sourceLabel, 'Sample files, then the web');
    expect(answer.cards, isEmpty);
  });

  test('a failed lookup leaves the file sentence alone', () async {
    final answer = await answerWithLookup('What is the cancellation policy for Product Z?', margaret(), catalog.facts, lookup: (question) async => null);
    expect(answer.text, contains('do not have that in the sample files'));
    expect(answer.text, isNot(contains('From the web')));
  });
}
