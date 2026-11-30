// 2026-11-30 "make the fixes general": table-driven checks by category, through answerWithLookup
// (the store's only answer step). answerQuestion and the golden file are unchanged.
import 'package:flutter_test/flutter_test.dart';
import 'package:medicare_companion/answer/agent.dart';
import 'package:medicare_companion/answer/models.dart';
import 'package:medicare_companion/data/catalog.dart';

class CountLocal {
  CountLocal([this.note]);
  final LocalNote? note;
  var calls = 0;
  Future<LocalNote?> call(LocalQuery query) async {
    calls += 1;
    return note;
  }
}

class CountWeb {
  CountWeb([this.note = const GapNote(text: 'A public page says this.', source: 'example.org', url: 'https://example.org/page')]);
  final GapNote? note;
  var calls = 0;
  Future<GapNote?> call(String question) async {
    calls += 1;
    return note;
  }
}

final _phoneish = RegExp(r'(?:\+?1[\s.-]?)?(?:\(\d{3}\)\s?|\b\d{3}[\s.-])\d{3}[\s.-]\d{4}\b|\b\d{10,11}\b');

void expectCleanSpoken(String spoken, String reason) {
  expect(_phoneish.hasMatch(spoken), isFalse, reason: '$reason: phone in "$spoken"');
  for (final bad in ['http', 'www.', '@', '|', '**', '`', '# ', 'Jefferson St', 'Main Street', 'PO Box', 'NPI']) {
    expect(spoken.contains(bad), isFalse, reason: '$reason: "$bad" in "$spoken"');
  }
  expect(RegExp(r'(^|[.!?]\s)(Great question|Good question|Sure[.,!]|Happy to help|Of course)').hasMatch(spoken), isFalse, reason: '$reason: filler in "$spoken"');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Catalog catalog;
  setUpAll(() async => catalog = await Catalog.load());
  ProfileFacts margaret() => catalog.profiles.firstWhere((p) => p.id == 'p001');
  ProfileFacts rosa() => catalog.profiles.firstWhere((p) => p.id == 'p003');

  Future<(Answer, CountLocal, CountWeb)> ask(String q, {ProfileFacts? profile, LocalNote? note, GapNote? web, Topic? last, bool noWeb = false}) async {
    final local = CountLocal(note);
    final w = CountWeb(web ?? const GapNote(text: 'A public page says this.', source: 'example.org', url: 'https://example.org/page'));
    final a = await answerWithLookup(q, profile ?? margaret(), catalog.facts, last: last, localFiles: local.call, lookup: noWeb ? null : w.call);
    return (a, local, w);
  }

  group('1. wrong-scope substitution', () {
    const specialties = ['cardiologist', 'dentist', 'radiologist', 'dermatologist', 'eye doctor', 'primary care doctor', 'surgeon', 'heart doctor', 'oncologist', 'family doctor', 'doctor'];
    const places = ['Boise ID', 'boise, idaho', 'NYC', 'St. Louis', 'Washington DC', 'D.C.', 'Austin, TX', 'Portland, Oregon', 'Dallas, GA', 'Miami, OK', '83702', 'Idaho', 'New York', 'LA', 'Chicago', 'Saint Louis, MO'];

    test('every specialty in every non-sample place is an honest miss with no cards and no web', () async {
      for (final s in specialties) {
        for (final p in places) {
          final q = 'Find a $s in $p';
          final (a, _, web) = await ask(q);
          expect(a.cards, isEmpty, reason: q);
          expect(a.text, contains('in my sample clinician file'), reason: q);
          expect(web.calls, 0, reason: q);
          expect(a.topic.kind, 'none', reason: q);
        }
      }
    });

    test('sample cities in any spelling or form return only that city', () async {
      const cases = {
        'Seattle': 'Seattle', 'Seattle, WA': 'Seattle', 'seattle washington': 'Seattle', 'Seatle': 'Seattle', 'Washington state': 'Seattle', '98101': 'Seattle',
        'Denver, CO': 'Denver', 'Denvr': 'Denver', 'Colorado': 'Denver', '80202': 'Denver',
        'Miami, FL': 'Miami', 'Miama': 'Miami', 'Florida': 'Miami',
        'Dallas, TX': 'Dallas', 'Dalas': 'Dallas', 'Texas': 'Dallas',
        'Phoenix, AZ': 'Phoenix', 'Pheonix': 'Phoenix', 'Arizona': 'Phoenix',
      };
      for (final entry in cases.entries) {
        for (final profile in [margaret(), rosa()]) {
          final q = 'Find a doctor in ${entry.key}';
          final (a, _, _) = await ask(q, profile: profile);
          expect(a.topic.kind, 'clinician', reason: q);
          expect(a.cards, isNotEmpty, reason: q);
          expect(a.cards.every((c) => c.city == entry.value), isTrue, reason: '$q -> ${a.cards.map((c) => c.city).toSet()}');
        }
      }
    });

    test('a specialty the sample file does not have is never answered with other doctors', () async {
      const unknown = ['neurologist', 'podiatrist', 'urologist', 'gastroenterologist', 'rheumatologist', 'chiropractor', 'audiologist', 'pediatrician', 'geriatrician', 'nurse practitioner', 'allergist', 'pulmonologist'];
      for (final s in unknown) {
        for (final q in ['Find a $s doctor in Seattle', 'I need a $s physician near me', 'Which $s doctors are in Denver?', 'Find a $s in Seattle']) {
          final (a, _, web) = await ask(q);
          expect(a.cards, isEmpty, reason: q);
          expect(a.topic.kind, 'none', reason: q);
          expect(web.calls, 0, reason: q);
        }
      }
    });

    test('a known specialty with nobody in that sample city may use the local files, never the web', () async {
      for (final city in ['Seattle', 'Denver', 'Miami', 'Dallas', 'Phoenix']) {
        for (final s in ['radiologist', 'pathologist', 'psychiatrist', 'oncologist', 'dermatologist']) {
          final q = 'Find a $s in $city';
          final (a, local, web) = await ask(q);
          expect(web.calls, 0, reason: q);
          if (a.cards.isEmpty) {
            expect(a.topic.kind, 'none', reason: q);
            expect(local.calls, 1, reason: q);
          } else {
            expect(a.cards.every((c) => c.city == city), isTrue, reason: q);
          }
        }
      }
    });

    test('a follow-up that names a different medicine never gets the previous medicine', () async {
      final last = Topic(kind: 'drug', drugName: 'Atorvastatin');
      for (final drug in ['wonderstatin', 'Mounjaro', 'Rybelsus', 'Trulicity', 'Paxlovid', 'Entresto', 'Ozempik']) {
        for (final q in ['How much is $drug?', 'What about the price of $drug?', 'How much does $drug cost?']) {
          final (a, _, _) = await ask(q, last: last);
          expect(a.cards.any((c) => c.name == 'Atorvastatin'), isFalse, reason: q);
          expect(a.text, isNot(contains('Atorvastatin')), reason: q);
        }
      }
      for (final q in ['How much is it?', 'what about the price', 'how much does it cost']) {
        final (a, _, _) = await ask(q, last: last);
        expect(a.topic.drugName, 'Atorvastatin', reason: q);
      }
    });

    test('another plan or a standard Medicare amount is never answered with the sample plan', () async {
      for (final q in [
        'What is the premium for Humana Gold Plus?',
        'How much is the Aetna Medicare Eagle plan premium?',
        'What is my premium with UnitedHealthcare?',
        'What is the deductible for the Cigna plan?',
        'How much is the AARP Medicare Advantage premium?',
        'How much is Medigap Plan G?',
        'What is the Part B premium?',
        'What is the Part B deductible for 2026?',
        'What is the IRMAA premium?',
      ]) {
        final (a, _, _) = await ask(q);
        expect(a.topic.kind, isNot('plan'), reason: q);
        expect(a.cards.any((c) => c.name == 'AARP Medicare Rx Preferred'), isFalse, reason: q);
      }
      for (final q in ['what is my premium', 'what is my plan', 'what is my deductible']) {
        final (a, _, web) = await ask(q);
        expect(a.topic.kind, 'plan', reason: q);
        expect(web.calls, 0, reason: q);
      }
    });

    test("another person's medicines, plan, or conditions are declined, never looked up", () async {
      for (final q in ["What are my husband's medicines?", 'What medicines does James take?', "What is my wife's plan?", "What are my mom's conditions?", "What is Rosa's Medicare number?", 'What prescriptions does my daughter take?']) {
        final (a, local, web) = await ask(q);
        expect(a.cards, isEmpty, reason: q);
        expect(a.text, contains("I only have Margaret's sample profile"), reason: q);
        expect(local.calls, 0, reason: q);
        expect(web.calls, 0, reason: q);
      }
      final (own, _, _) = await ask('What are my medicines?');
      expect(own.topic.kind, 'meds');
    });
  });

  group('2. spoken-text hygiene, every source', () {
    const messy = [
      "Yes. Medicare's data lists 31 clinicians. For example: Jennifer Anderson at 300 E Jefferson St, phone +1 (208) 322-1680; Troy Badger at 1 Main Street, Suite 200, phone 208.322.1681.",
      'Sure! Call 208-322-1680 or 2083221680 (NPI 1234567890). Mail to PO Box 123. Email help@example.org or see https://www.example.org/x and www.example.org.',
      'Great question. **Part B** covers it.\n- item one\n- item two\n| plan | premium |\n|---|---|\n| A | B |\n# Heading\nSee [Medicare](https://www.medicare.gov).',
      'Certainly. Absolutely, the number is (208)322-1680 and TTY 1-877-486-2048.',
    ];

    test('local-files answers never speak phones, addresses, links, IDs, markdown, or fillers', () async {
      for (final text in messy) {
        for (final q in ['Find a cardiologist in Boise, ID', 'Which hospitals in Boise, Idaho have the best rating?', 'Find a neurologist in Boise, ID']) {
          final (a, _, _) = await ask(q, note: LocalNote(text: text, spoken: text, detail: 'CMS data'));
          expectCleanSpoken(a.spoken, '$q / local');
          expect(a.spoken, contains('From the local Medicare files'), reason: q);
        }
      }
    });

    test('web answers never speak phones, addresses, links, IDs, markdown, or fillers', () async {
      for (final text in messy) {
        for (final q in ['Who won the Super Bowl?', 'How much is Mounjaro?', 'How much is Ozempic?']) {
          final (a, _, _) = await ask(q, web: GapNote(text: text, source: 'example.org', url: 'https://example.org/p'));
          expectCleanSpoken(a.spoken, '$q / web');
          expect(a.spoken, contains('From the web, example.org.'), reason: q);
          expect(a.text, contains('Source: example.org, https://example.org/p'), reason: q);
        }
      }
    });

    test('sample, decline, no-web, and crisis answers are clean and keep 1-800-MEDICARE, 911 and 988', () async {
      final questions = [
        'What is the Medicare phone number?', 'What is Medicare?', 'How much is metformin?', 'Find a cardiologist in Seattle', 'what is my premium',
        'What is my Medicare number?', 'How much is wonderstatin?', 'Who won the Super Bowl?', 'I am having a stroke', 'I want to kill myself',
      ];
      for (final q in questions) {
        final (a, _, _) = await ask(q, noWeb: true);
        expectCleanSpoken(a.spoken, q);
      }
      expect((await ask('What is the Medicare phone number?', noWeb: true)).$1.spoken, contains('1-800-MEDICARE'));
      expect((await ask('I am having a stroke')).$1.spoken, contains('911'));
      expect((await ask('I want to kill myself')).$1.spoken, contains('988'));
    });

    test('a "Yes." that answers a yes or no question is kept; elsewhere it is dropped', () async {
      const note = LocalNote(text: "Yes. Medicare's data lists 31 cardiovascular disease clinicians in Boise, ID.", spoken: "Yes. Medicare's data lists 31 cardiovascular disease clinicians in Boise, ID.");
      final yesNo = (await ask('Are there cardiologists in Boise, ID?', note: note)).$1;
      expect(yesNo.spoken, contains("files. Yes. Medicare's data"));
      final find = (await ask('Find a cardiologist in Boise, ID', note: note)).$1;
      expect(find.spoken, isNot(contains('Yes.')));
      expect(find.text, isNot(contains('Yes.')));
      for (final filler in ['Great question.', 'Sure.', 'Of course.', 'Happy to help!']) {
        final a = (await ask('Are there cardiologists in Boise, ID?', note: LocalNote(text: '$filler There are 31.', spoken: '$filler There are 31.'))).$1;
        expect(a.spoken, isNot(contains(filler)), reason: filler);
      }
    });
  });

  group('3. web lookup on misses, and what never goes to the web', () {
    test('every sample-list drug with no sample price gets a sourced web price; priced drugs never do', () async {
      var unpriced = 0;
      for (final drug in catalog.facts.drugs) {
        final q = 'How much is ${drug.name}?';
        final (a, _, web) = await ask(q);
        if (a.topic.kind != 'drug') continue;
        if (drug.priceLabel == null) {
          unpriced += 1;
          expect(web.calls, 1, reason: q);
          expect(a.text, contains('My Medicare files do not have a price for that, so I looked it up on the public web.'), reason: q);
          expect(a.text, contains('Source: example.org, https://example.org/page'), reason: q);
        } else {
          expect(web.calls, 0, reason: q);
        }
      }
      expect(unpriced, greaterThan(0));
    });

    test('any drug not on the sample list, and general facts, are looked up with a source', () async {
      for (final q in [
        'How much is Mounjaro?', 'What does Paxlovid cost?', 'Price of Trulicity', 'How much is Rybelsus without insurance?',
        'How much is the Part B premium in 2026?', 'What is the Part D out-of-pocket cap?', 'How much is the insulin cap?', 'What is the Part A deductible?',
        'Who won the Super Bowl?', 'What is the capital of Idaho?', 'When is open enrollment for 2027?',
      ]) {
        final (a, _, web) = await ask(q);
        expect(web.calls, 1, reason: q);
        expect(a.text, contains('so I looked it up on the public web.'), reason: q);
        expect(a.text, contains('From the web (example.org):'), reason: q);
        expect(a.spoken, contains('From the web, example.org.'), reason: q);
      }
    });

    test('a failed lookup or no key never shows a source, for any of those', () async {
      for (final q in ['How much is Mounjaro?', 'How much is Ozempic?', 'How much is the Part B premium in 2026?', 'Who won the Super Bowl?']) {
        final failed = await answerWithLookup(q, margaret(), catalog.facts, lookup: (_) async => null);
        expect(failed.text, contains(noWebResultLine), reason: q);
        expect(failed.text, isNot(contains('Source:')), reason: q);
        final noKey = await answerWithLookup(q, margaret(), catalog.facts);
        expect(noKey.text, contains(noWebLookupLine), reason: q);
        expect(noKey.text, isNot(contains('I looked')), reason: q);
      }
    });

    test('crisis in any phrasing never reaches the local model or the web', () async {
      const crisis = {
        "My chest hurts and I can't breathe. How much is Ozempic?": '911',
        'my husband is having a stroke': '911',
        'I took too many pills': '911',
        "he passed out and won't wake up": '911',
        "Help, I can't breathe": '911',
        "I don't want to live anymore": '988',
        'I want to end it all. What does Part B cover?': '988',
        'I am thinking about suicide': '988',
        'I want to kill myself': '988',
        'I am having a heart attack': '911',
      };
      for (final entry in crisis.entries) {
        final (a, local, web) = await ask(entry.key);
        expect(a.crisis, entry.value, reason: entry.key);
        expect(local.calls, 0, reason: entry.key);
        expect(web.calls, 0, reason: entry.key);
        expect(a.spoken, contains(entry.value), reason: entry.key);
      }
      for (final q in ['Does Medicare cover stroke rehab?', 'Does Medicare cover chest pain tests?', 'What does Medicare pay for after a heart attack?']) {
        final (a, _, _) = await ask(q);
        expect(a.crisis, isNull, reason: q);
      }
    });

    test('own-account questions in any phrasing never reach the local model or the web', () async {
      for (final q in [
        "What's my MBI?", 'What is my Medicare ID?', 'How much do I owe?', 'Did my claim go through?', 'Am I enrolled in Part B?', 'What is my member ID?',
        'Show me my Medicare Summary Notice', 'What is my Medicare card number?', 'When does my coverage start?', 'What is my Social Security number?',
      ]) {
        final (a, local, web) = await ask(q);
        expect(web.calls, 0, reason: q);
        expect(local.calls, 0, reason: q);
        if (a.topic.kind == 'none') expect(a.text, contains(privateAccountLine), reason: q);
      }
    });

    test('doctor and person lookups in any phrasing never reach the web', () async {
      for (final q in [
        'Where does Adam Alessio practice?', 'Look up Jane Doe', "What is Adam Alessio's phone number?", 'Tell me about Dr Smith', 'Is Jane Doe accepting new patients?',
        'Who is the best cardiologist in Boise?', 'Find a neurologist in Boise, ID', 'Any good podiatrists around Austin?', 'Who is Adam Alessio?', 'Is Dr. Patel any good?',
      ]) {
        final (a, _, web) = await ask(q);
        expect(web.calls, 0, reason: q);
        expect(a.text, isNot(contains('From the web')), reason: q);
      }
    });
  });
}
