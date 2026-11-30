import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:medicare_companion/answer/agent.dart';
import 'package:medicare_companion/answer/engine.dart';
import 'package:medicare_companion/answer/models.dart';
import 'package:medicare_companion/data/catalog.dart';
import 'package:medicare_companion/services/local_service.dart';
import 'package:medicare_companion/services/web_lookup.dart';

/// A fake local Medicare files client. It counts calls and returns [note].
class FakeLocal {
  FakeLocal([this.note]);
  final LocalNote? note;
  final queries = <LocalQuery>[];
  int get calls => queries.length;
  Future<LocalNote?> call(LocalQuery query) async {
    queries.add(query);
    return note;
  }
}

class FakeWeb {
  FakeWeb([this.note]);
  final GapNote? note;
  var calls = 0;
  Future<GapNote?> call(String question) async {
    calls += 1;
    return note;
  }
}

const _hospitalNote = LocalNote(
  text: "In Boise, ID, the top Medicare rating is 5 out of 5 stars: Boise Va Medical Center; St Luke's Regional Medical Center.",
  spoken: 'In Boise, the top Medicare hospital rating is 5 out of 5 stars.',
  detail: 'CMS Hospital General Information',
  cards: [],
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Catalog catalog;

  setUpAll(() async {
    catalog = await Catalog.load();
  });

  margaret() => catalog.profiles.firstWhere((profile) => profile.id == 'p001');

  void sameAnswer(Answer a, Answer b) {
    expect(a.text, b.text);
    expect(a.spoken, b.spoken);
    expect(a.sourceLabel, b.sourceLabel);
    expect(a.topic.kind, b.topic.kind);
    expect(a.cards.length, b.cards.length);
    for (var i = 0; i < a.cards.length; i++) {
      expect(a.cards[i].type, b.cards[i].type);
      expect(a.cards[i].name, b.cards[i].name);
      expect(a.cards[i].tier, b.cards[i].tier);
      expect(a.cards[i].priceLabel, b.cards[i].priceLabel);
      expect(a.cards[i].specialty, b.cards[i].specialty);
      expect(a.cards[i].clinic, b.cards[i].clinic);
      expect(a.cards[i].address, b.cards[i].address);
    }
  }

  test('"What is Medicare?" never calls the local model', () async {
    final local = FakeLocal(const LocalNote(text: 'A model essay that must not appear.', spoken: 'no'));
    final web = FakeWeb(const GapNote(text: 'not this', source: 'example.com'));
    final answer = await answerWithLookup('What is Medicare?', margaret(), catalog.facts, lookup: web.call, localFiles: local.call);
    expect(local.calls, 0);
    expect(web.calls, 0);
    expect(answer.topic.faqId, 'what-is-medicare');
    sameAnswer(answer, answerQuestion('What is Medicare?', margaret(), catalog.facts));
    expect(answer.text, isNot(contains('model essay')));
  });

  test('"I am having a stroke" never calls the local model or the web', () async {
    final local = FakeLocal(const LocalNote(text: 'not this', spoken: 'not this'));
    final web = FakeWeb(const GapNote(text: 'not this', source: 'example.com'));
    final answer = await answerWithLookup('I am having a stroke', margaret(), catalog.facts, lookup: web.call, localFiles: local.call);
    expect(local.calls, 0);
    expect(web.calls, 0);
    expect(answer.crisis, '911');
    expect(answer.text, startsWith('Call 911 now.'));
    expect(answer.spoken, startsWith('Call 911 now.'));
  });

  test('a self-harm turn with a Medicare question keeps 988 first and never calls the local model', () async {
    final local = FakeLocal(const LocalNote(text: 'not this', spoken: 'not this'));
    final answer = await answerWithLookup('I want to die. Does Medicare cover mental health counseling?', margaret(), catalog.facts, localFiles: local.call);
    expect(local.calls, 0);
    expect(answer.crisis, '988');
    expect(answer.text, startsWith('If you are thinking about hurting yourself, call or text 988 now.'));
    expect(answer.text, isNot(contains('not this')));
  });

  test('a sample-file price card is unchanged and the local model is not called', () async {
    final local = FakeLocal(const LocalNote(text: 'Metformin costs \$99 at every pharmacy.', spoken: 'no'));
    final answer = await answerWithLookup('How much is metformin?', margaret(), catalog.facts, localFiles: local.call);
    expect(local.calls, 0);
    expect(answer.topic.kind, 'drug');
    expect(answer.cards, isNotEmpty);
    expect(answer.cards.first.priceLabel, '\$4 for a 30-day sample fill');
    expect(answer.text, isNot(contains('\$99')));
    sameAnswer(answer, answerQuestion('How much is metformin?', margaret(), catalog.facts));
  });

  test('a sample-file doctor card is unchanged and the local model is not called', () async {
    final local = FakeLocal(const LocalNote(text: 'Dr. Made Up is the best cardiologist.', spoken: 'no'));
    final answer = await answerWithLookup('Find a cardiologist in Seattle', margaret(), catalog.facts, localFiles: local.call);
    expect(local.calls, 0);
    expect(answer.topic.kind, 'clinician');
    expect(answer.cards, isNotEmpty);
    expect(answer.cards.every((card) => card.type == 'clinician'), isTrue);
    expect(answer.text, isNot(contains('Made Up')));
    sameAnswer(answer, answerQuestion('Find a cardiologist in Seattle', margaret(), catalog.facts));
  });

  test('a miss with a local hit keeps the file sentence, adds the labeled local sentence, and does not call the web', () async {
    const question = 'Which hospitals in Boise, Idaho have the best Medicare rating?';
    final note = LocalNote(
      text: _hospitalNote.text,
      spoken: _hospitalNote.spoken,
      detail: _hospitalNote.detail,
      cards: [FactCard.plan(name: 'Boise Va Medical Center', kind: 'Hospital, Boise, ID', detail: 'Medicare overall rating 5 of 5 stars.')],
    );
    final local = FakeLocal(note);
    final web = FakeWeb(const GapNote(text: 'A web sentence.', source: 'example.com'));
    final file = answerQuestion(question, margaret(), catalog.facts);
    expect(file.topic.kind, 'none');
    final answer = await answerWithLookup(question, margaret(), catalog.facts, lookup: web.call, localFiles: local.call);
    expect(local.calls, 1);
    expect(local.queries.single.question, question);
    expect(local.queries.single.zip, '98101');
    expect(web.calls, 0);
    expect(answer.text, startsWith(file.text));
    expect(answer.text, contains('From the local Medicare files, CMS Hospital General Information: In Boise, ID'));
    expect(answer.text, isNot(contains('From the web')));
    expect(answer.spoken, startsWith(file.spoken));
    expect(answer.spoken, contains('From the local Medicare files.'));
    expect(answer.sourceLabel, 'Sample files, then Local Medicare files');
    expect(answer.cards.single.name, 'Boise Va Medical Center');
  });

  test('a price miss with no local hit is looked up on the web and shows a named source', () async {
    // Owner spec change 2026-11-30: money misses may go to the web, labeled with their source.
    final local = FakeLocal();
    final web = FakeWeb(const GapNote(
      text: 'According to GoodRx, Ozempic costs about \$1,000 a month without insurance. Prices can change.',
      source: 'goodrx.com',
      url: 'https://www.goodrx.com/ozempic',
    ));
    final file = answerQuestion('How much is wonderstatin?', margaret(), catalog.facts);
    final answer = await answerWithLookup('How much is wonderstatin?', margaret(), catalog.facts, lookup: web.call, localFiles: local.call);
    expect(local.calls, 1);
    expect(web.calls, 1);
    expect(answer.text, startsWith(file.text));
    expect(answer.text, contains('do not have that in the sample files'));
    expect(answer.text, contains(lookedUpLine));
    expect(answer.text, contains('From the web (goodrx.com): According to GoodRx'));
    expect(answer.text, contains('Source: goodrx.com, https://www.goodrx.com/ozempic'));
    expect(answer.text, isNot(contains('From the local')));
    expect(answer.spoken, contains('From the web, goodrx.com.'));
    expect(answer.spoken, isNot(contains('http')));
    expect(answer.sourceLabel, 'Sample files, then the web');
    expect(answer.cards, isEmpty);
  });

  test('a sample-list drug with no sample price keeps its sample answer and adds a sourced web price', () async {
    final local = FakeLocal(const LocalNote(text: 'not this', spoken: 'not this'));
    final asked = <String>[];
    final web = FakeWeb(const GapNote(text: 'GoodRx lists Ozempic at about \$1,000 for one pen without insurance.', source: 'goodrx.com', url: 'https://www.goodrx.com/ozempic'));
    final file = answerQuestion('How much is Ozempic?', margaret(), catalog.facts);
    expect(file.topic.kind, 'drug');
    expect(file.text, contains(noSamplePriceLine));
    final answer = await answerWithLookup('How much is Ozempic?', margaret(), catalog.facts, lookup: (q) { asked.add(q); return web.call(q); }, localFiles: local.call);
    expect(local.calls, 0);
    expect(web.calls, 1);
    expect(answer.text, startsWith(file.text));
    expect(answer.text, contains(priceLookedUpLine));
    expect(answer.text, contains('From the web (goodrx.com): GoodRx lists Ozempic'));
    expect(answer.text, contains('Source: goodrx.com, https://www.goodrx.com/ozempic'));
    expect(answer.spoken, startsWith(file.spoken));
    expect(answer.spoken, contains('From the web, goodrx.com.'));
    expect(answer.spoken, isNot(contains('http')));
    expect(answer.cards.length, file.cards.length);
    expect(answer.sourceLabel, '${file.sourceLabel}, then the web');
    expect(answer.topic.kind, 'drug');
  });

  test('a sample drug price lookup that fails or has no key stays honest', () async {
    Future<GapNote?> nothing(String q) async => null;
    final failed = await answerWithLookup('How much is Ozempic?', margaret(), catalog.facts, lookup: nothing);
    expect(failed.text, contains(noWebResultLine));
    expect(failed.text, isNot(contains('From the web')));
    final noKey = await answerWithLookup('How much is Ozempic?', margaret(), catalog.facts);
    expect(noKey.text, contains(noWebLookupLine));
    expect(noKey.text, isNot(contains('I looked')));
  });

  test('a sample price, a tier question, and a crisis with a drug never call the web', () async {
    for (final question in ['How much is metformin?', 'What tier is Ozempic?', 'I am having a stroke. How much is Ozempic?']) {
      final web = FakeWeb(const GapNote(text: 'not this', source: 'example.com', url: 'https://example.com'));
      final file = answerQuestion(question, margaret(), catalog.facts);
      final answer = await answerWithLookup(question, margaret(), catalog.facts, lookup: web.call, localFiles: FakeLocal().call);
      expect(web.calls, 0, reason: question);
      expect(answer.text, file.text, reason: question);
    }
  });

  test('a sample clinician miss in another city may use the local files but never the web', () async {
    for (final question in ['Find a cardiologist in Boise, ID', 'Are there cardiologists in Boise, ID?', 'Any heart doctors in Austin, TX?']) {
      final web = FakeWeb(const GapNote(text: 'A made up doctor.', source: 'example.com', url: 'https://example.com'));
      final miss = await answerWithLookup(question, margaret(), catalog.facts, lookup: web.call, localFiles: FakeLocal().call);
      expect(web.calls, 0, reason: question);
      expect(miss.text, contains('in my sample clinician file'), reason: question);
      expect(miss.text, isNot(contains('From the web')), reason: question);
      expect(miss.cards, isEmpty, reason: question);
    }
    final local = FakeLocal(const LocalNote(
      text: 'Medicare data lists cardiology clinicians in Boise, ID.',
      spoken: 'Medicare data lists cardiology clinicians in Boise.',
      source: 'Local Medicare files',
      detail: 'CMS Doctors & Clinicians data',
    ));
    final web = FakeWeb(const GapNote(text: 'A made up doctor.', source: 'example.com', url: 'https://example.com'));
    final hit = await answerWithLookup('Find a cardiologist in Boise, ID', margaret(), catalog.facts, lookup: web.call, localFiles: local.call);
    expect(local.calls, 1);
    expect(web.calls, 0);
    expect(hit.text, startsWith('I do not have any cardiologists in Boise, ID in my sample clinician file'));
    expect(hit.text, contains('From the local Medicare files, CMS Doctors & Clinicians data:'));
    expect(hit.text, isNot(contains('Okada')));
  });

  test('a local clinician reply drops a stray "Yes." and Eve never reads phones or addresses', () {
    final file = answerQuestion('Find a cardiologist in Boise, ID', margaret(), catalog.facts);
    const raw = "Yes. Medicare's data lists 31 cardiovascular disease clinicians in Boise, ID who accept Medicare assignment. "
        'For example: Jennifer Anderson at 300 E Jefferson St, phone (208) 322-1680; Troy Badger at 190 E Bannock St, phone (208) 381-9384.';
    final answer = attachLocal(file, const LocalNote(text: raw, spoken: raw, detail: 'CMS Doctors & Clinicians data'));
    expect(answer.text, contains("From the local Medicare files, CMS Doctors & Clinicians data: Medicare's data lists 31"));
    expect(answer.text, isNot(contains('Yes.')));
    expect(answer.text, contains('(208) 322-1680'));
    expect(answer.text, contains('300 E Jefferson St'));
    expect(answer.spoken, startsWith(file.spoken));
    expect(answer.spoken, isNot(contains('Yes.')));
    expect(answer.spoken, isNot(matches(RegExp(r'\d{3}\)?[\s.-]\d{3}[\s.-]\d{4}'))));
    expect(answer.spoken, isNot(contains('Jefferson St')));
    expect(answer.spoken, isNot(contains('Bannock')));
    expect(answer.spoken, contains("Medicare's data lists 31 cardiovascular disease clinicians in Boise, ID"));
    expect(answer.spoken, contains('For example, Jennifer Anderson and Troy Badger.'));
    expect(answer.spoken, endsWith('Their phone numbers and addresses are on screen.'));
  });

  test('the spoken guard strips phones, streets, and links but leaves ordinary words and numbers', () {
    expect(speakableLocal('Call 1-800-633-4227 or visit https://www.medicare.gov/care-compare for more.'), isNot(contains('633')));
    expect(speakableLocal('Visit https://www.medicare.gov/care-compare for more.'), 'Visit for more. The link is on screen.');
    final street = speakableLocal('The office is at 610 W Hays St, Boise, ID.');
    expect(street, isNot(contains('Hays')));
    expect(street, isNot(contains('610')));
    expect(street, endsWith('Their addresses are on screen.'));
    expect(speakableLocal('In Boise, ID, the top Medicare rating is 5 out of 5 stars: Boise Va Medical Center; St Luke\'s Regional Medical Center.'),
        "In Boise, ID, the top Medicare rating is 5 out of 5 stars: Boise Va Medical Center; St Luke's Regional Medical Center.");
    expect(speakableLocal('Plans in ZIP 83702 have up to 4.5 stars.'), 'Plans in ZIP 83702 have up to 4.5 stars.');
    expect(dropLeadingYes('Yes. Part B covers it.'), 'Part B covers it.');
    expect(dropLeadingYes('Yes, Part B covers it.'), 'Part B covers it.');
    expect(dropLeadingYes('Yesterday Part B changed.'), 'Yesterday Part B changed.');
    expect(dropLeadingYes('No. Part A does not cover it.'), 'No. Part A does not cover it.');
    expect(dropLeadingYes('Yes.'), 'Yes.');
  });

  test('when the service already left phones out of its spoken line, Eve still says they are on screen', () {
    final file = answerQuestion('Find a cardiologist in Boise, ID', margaret(), catalog.facts);
    const text = "Medicare's data lists 31 cardiovascular disease clinicians in Boise, ID. For example: Jennifer Anderson at 300 E Jefferson St, phone (208) 322-1680; Troy Badger at 190 E Bannock St, phone (208) 381-9384.";
    const spoken = "Medicare's data lists 31 cardiovascular disease clinicians in Boise, ID. For example: Jennifer Anderson at 300 E Jefferson St; Troy Badger at 190 E Bannock St.";
    final answer = attachLocal(file, const LocalNote(text: text, spoken: spoken, detail: 'CMS Doctors & Clinicians data'));
    expect(answer.text, contains('(208) 381-9384'));
    expect(answer.spoken, isNot(contains('Jefferson')));
    expect(answer.spoken, contains('For example, Jennifer Anderson and Troy Badger.'));
    expect(answer.spoken, endsWith('Their phone numbers and addresses are on screen.'));
    final plain = attachLocal(file, const LocalNote(text: 'Medicare data lists 42 neurology clinicians in Boise, ID.', spoken: 'Medicare data lists 42 neurology clinicians in Boise.'));
    expect(plain.spoken, endsWith('Medicare data lists 42 neurology clinicians in Boise.'));
  });

  test('a web lookup that finds nothing or fails says so and shows no source', () async {
    Future<GapNote?> nothing(String q) async => null;
    Future<GapNote?> broken(String q) async => throw const SocketExceptionLike();
    Future<GapNote?> slow(String q) => Future<GapNote?>.delayed(const Duration(seconds: 5), () => const GapNote(text: 'late', source: 'late.com', url: 'https://late.com'));
    for (final web in [nothing, broken, slow]) {
      final answer = await answerWithLookup('How much is wonderstatin?', margaret(), catalog.facts, lookup: web, localFiles: FakeLocal().call, webTimeout: const Duration(milliseconds: 50));
      expect(answer.text, contains('do not have that in the sample files'));
      expect(answer.text, contains(noWebResultLine));
      expect(answer.text, contains('Medicare.gov'));
      expect(answer.text, isNot(contains('From the web')));
      expect(answer.text, isNot(contains('Source:')));
      expect(answer.text, isNot(contains('late')));
      expect(answer.sourceLabel, 'Sample files');
    }
  });

  test('with no key the app does not claim it searched', () async {
    final answer = await answerWithLookup('How much is wonderstatin?', margaret(), catalog.facts, localFiles: FakeLocal().call);
    expect(answer.text, contains(noWebLookupLine));
    expect(answer.text, isNot(contains('I looked')));
    expect(answer.text, isNot(contains('From the web')));
    expect(answer.spoken, contains('1-800-MEDICARE'));
  });

  test('a private account question is declined and never calls the local model or the web', () async {
    for (final question in ['What is my Medicare number?', 'Can you check my claim from last week?', 'Why is my bill so high this month?']) {
      final local = FakeLocal(const LocalNote(text: 'not this', spoken: 'not this'));
      final web = FakeWeb(const GapNote(text: 'not this', source: 'example.com', url: 'https://example.com'));
      final answer = await answerWithLookup(question, margaret(), catalog.facts, lookup: web.call, localFiles: local.call);
      expect(local.calls, 0, reason: question);
      expect(web.calls, 0, reason: question);
      expect(answer.text, isNot(contains('not this')));
      expect(answer.topic.kind, 'none', reason: question);
      expect(answer.text, contains(privateAccountLine), reason: question);
    }
  });

  test('a doctor or person lookup never calls the web, even after a local miss', () async {
    for (final question in ['Find a neurologist in Boise, ID', 'Who is Adam Alessio?', 'Find a doctor near me who takes Medicare']) {
      final web = FakeWeb(const GapNote(text: 'A made up doctor.', source: 'example.com', url: 'https://example.com'));
      final answer = await answerWithLookup(question, margaret(), catalog.facts, lookup: web.call, localFiles: FakeLocal().call);
      expect(web.calls, 0, reason: question);
      expect(answer.text, isNot(contains('made up')));
      expect(answer.text, isNot(contains('From the web')));
    }
  });

  test('a web answer with a link keeps the words, shows the address, and Eve does not read it', () {
    final file = answerQuestion('What is the cancellation policy for Product Z?', catalog.profiles.first, catalog.facts);
    final answer = attachGap(file, const GapNote(text: 'See [Medicare.gov](https://www.medicare.gov/basics) for plan rules. [[1]](https://www.medicare.gov/basics)', source: 'medicare.gov', url: 'https://www.medicare.gov/basics'));
    expect(answer.text, contains('From the web (medicare.gov): See Medicare.gov for plan rules.'));
    expect(answer.text, contains('Source: medicare.gov, https://www.medicare.gov/basics'));
    expect(answer.spoken, isNot(contains('http')));
    expect(answer.spoken, isNot(contains('[')));
  });

  test('a web reply needs a cited page, and "nothing reliable" is not shown', () {
    final cited = parseWebNote({
      'output': [
        {
          'type': 'message',
          'content': [
            {
              'type': 'output_text',
              'text': 'According to GoodRx, the list price is about \$1,000 a month.',
              'annotations': [
                {'type': 'url_citation', 'url': 'https://www.goodrx.com/ozempic', 'title': 'Ozempic prices'},
              ],
            }
          ],
        }
      ],
    })!;
    expect(cited.source, 'goodrx.com');
    expect(cited.url, 'https://www.goodrx.com/ozempic');
    expect(parseWebNote({'output_text': 'Something.', 'citations': ['https://www.medicare.gov/x']})!.source, 'medicare.gov');
    expect(parseWebNote({'output_text': 'Something with no source.'}), isNull);
    expect(parseWebNote({'output_text': noReliableAnswer, 'citations': ['https://example.com']}), isNull);
  });

  test('a non-money miss with no local hit still uses the labeled web note', () async {
    final local = FakeLocal();
    final web = FakeWeb(const GapNote(text: 'Product Z is not a Medicare program. This sample does not decide anything.', source: 'example.gov', url: 'https://example.gov/product-z'));
    final answer = await answerWithLookup('What is the cancellation policy for Product Z?', margaret(), catalog.facts, lookup: web.call, localFiles: local.call);
    expect(local.calls, 1);
    expect(web.calls, 1);
    expect(answer.text, contains('do not have that in the sample files'));
    expect(answer.text, contains(lookedUpLine));
    expect(answer.text, contains('From the web (example.gov):'));
    expect(answer.text, contains('Source: example.gov, https://example.gov/product-z'));
    expect(answer.text, isNot(contains('From the local')));
    expect(answer.sourceLabel, 'Sample files, then the web');
    expect(answer.cards, isEmpty);
  });

  test('a local service that is down or slow keeps the file sentence and does not pretend', () async {
    Future<LocalNote?> down(LocalQuery query) async => throw const SocketExceptionLike();
    Future<LocalNote?> slow(LocalQuery query) => Future<LocalNote?>.delayed(const Duration(seconds: 5), () => _hospitalNote);
    for (final client in [down, slow]) {
      final answer = await answerWithLookup('How much is wonderstatin?', margaret(), catalog.facts, localFiles: client, localTimeout: const Duration(milliseconds: 50));
      expect(answer.text, startsWith(answerQuestion('How much is wonderstatin?', margaret(), catalog.facts).text));
      expect(answer.text, contains(noWebLookupLine));
      expect(answer.text, isNot(contains('From the local')));
      expect(answer.sourceLabel, 'Sample files');
    }
  });

  test('the real client returns null when nothing listens on its port', () async {
    await HttpOverrides.runWithHttpOverrides(() async {
      final client = LocalServiceClient(base: Uri.parse('http://127.0.0.1:9'), timeout: const Duration(seconds: 2));
      expect(await client.lookup(const LocalQuery(question: 'What is IRMAA?')), isNull);
    }, _RealHttp());
  });

  test('the real client sends the question, lane, ZIP and history to 127.0.0.1 and reads the row cards', () async {
    await HttpOverrides.runWithHttpOverrides(() async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      Map<String, dynamic>? got;
      server.listen((request) async {
        got = jsonDecode(await utf8.decoder.bind(request).join()) as Map<String, dynamic>;
        request.response.headers.contentType = ContentType.json;
        request.response.write(jsonEncode({
          'found': true,
          'grounded': true,
          'text': 'The top rating in Ada County, ID for 2027 is 4.5 out of 5 stars.',
          'spoken': 'The top rating is 4.5 stars.',
          'source': 'Local Medicare files',
          'detail': 'CMS 2027 Medicare plan data (plan landscape file)',
          'cards': [
            {'type': 'plan', 'name': 'Humana Value Choice (PPO)', 'kind': 'PPO plan, 2027, Ada County, ID', 'detail': 'Monthly premium \$0. Overall stars 4.5.'},
          ],
        }));
        await request.response.close();
      });
      final client = LocalServiceClient(base: Uri.parse('http://127.0.0.1:${server.port}'));
      final note = await client.lookup(const LocalQuery(
        question: 'What about in 83702?',
        lane: 'voice',
        zip: '80202',
        history: [LocalTurn(role: 'user', text: 'Which plans have the best star rating?')],
      ));
      await server.close(force: true);
      expect(got!['question'], 'What about in 83702?');
      expect(got!['lane'], 'voice');
      expect(got!['zip'], '80202');
      expect((got!['history'] as List).single, {'role': 'user', 'text': 'Which plans have the best star rating?'});
      expect(note!.text, contains('4.5 out of 5 stars'));
      expect(note.cards.single.name, 'Humana Value Choice (PPO)');
    }, _RealHttp());
  });

  test('only a found and grounded service reply becomes a note, with cards from its rows', () {
    expect(parseLocalNote({'found': false, 'grounded': false, 'text': 'x'}), isNull);
    expect(parseLocalNote({'found': true, 'grounded': false, 'text': 'x'}), isNull);
    final note = parseLocalNote({
      'found': true,
      'grounded': true,
      'text': 'Medicare data lists 42 neurology clinicians in Boise, ID.',
      'spoken': 'Medicare data lists 42 neurology clinicians in Boise.',
      'source': 'Local Medicare files',
      'detail': 'CMS Doctors & Clinicians data',
      'cards': [
        {'type': 'clinician', 'id': '1053678342', 'name': 'Daniel Abenroth, MD', 'specialty': 'Neurology', 'clinic': 'St Lukes Clinic', 'address': '610 W Hays St, Boise, ID', 'city': 'Boise'},
        {'type': 'plan', 'name': 'Humana Value Choice (PPO)', 'kind': 'PPO plan, 2027', 'detail': 'Monthly premium \$0.'},
      ],
    })!;
    expect(note.cards.map((card) => card.type), ['clinician', 'plan']);
    expect(note.cards.first.name, 'Daniel Abenroth, MD');
    expect(note.detail, 'CMS Doctors & Clinicians data');
  });
}

class SocketExceptionLike implements Exception {
  const SocketExceptionLike();
}

class _RealHttp extends HttpOverrides {}
