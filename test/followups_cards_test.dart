// 2026-11-30 "fix them categorically": follow-up referents and card fields, table-driven.
// answerQuestion and the golden file are unchanged; the resolver runs before every answer path.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:medicare_companion/answer/agent.dart';
import 'package:medicare_companion/answer/models.dart';
import 'package:medicare_companion/data/catalog.dart';
import 'package:medicare_companion/state/store.dart';

FactCard hospital(String name, {String city = 'Seattle', String state = 'WA'}) => FactCard.local(
    type: 'hospital', name: name, kind: 'Acute care hospital', city: city, state: state, fields: const [CardField('Medicare overall rating', '5 of 5 stars')]);
FactCard doctor(String name, {String city = 'Boise'}) =>
    FactCard.clinician(id: name, name: name, specialty: 'Cardiology', clinic: 'Heart Clinic', address: '1 Main St', city: city, state: 'ID');
FactCard pharmacy(String name) => FactCard.local(type: 'pharmacy', name: name, kind: 'Pharmacy (Medicare medical equipment supplier)', city: 'Boise', state: 'ID');
FactCard plan(String name) => FactCard.plan(name: name, kind: 'HMO plan, 2027, Ada County, ID', detail: 'Monthly premium \$0.');

/// One lane's earlier turns: (user question, answer cards).
List<LocalTurn> lane(List<(String, List<FactCard>)> turns, {String answer = 'Here is what I found.'}) => [
      for (final (q, cards) in turns) ...[
        LocalTurn(role: 'user', text: q),
        LocalTurn(role: 'assistant', text: answer, cards: cards),
      ],
    ];

class SeenLocal {
  final questions = <String>[];
  LocalNote? reply;
  Future<LocalNote?> call(LocalQuery query) async {
    questions.add(query.question);
    return reply;
  }
}

class SeenWeb {
  final questions = <String>[];
  Future<GapNote?> call(String q) async {
    questions.add(q);
    return const GapNote(text: 'A public page says this.', source: 'medicare.gov', url: 'https://www.medicare.gov/');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Catalog catalog;
  setUpAll(() async => catalog = await Catalog.load());
  ProfileFacts margaret() => catalog.profiles.firstWhere((p) => p.id == 'p001');

  Resolution resolve(String q, List<LocalTurn> history, {Topic? last}) => resolveFollowUp(q, catalog.facts, history: history, last: last, profile: margaret());

  group('1. follow-up referents', () {
    test('a medicine follow-up carries the medicine, sample or not, in every phrasing', () {
      const drugs = ['Atorvastatin', 'Metformin', 'Lisinopril', 'Lipitor', 'Mounjaro', 'Ozempic', 'Eliquis', 'Jardiance', 'Trulicity', 'wonderstatin'];
      const followUps = ['Is it on my plan?', 'how much is it?', 'What tier is it?', 'does my plan cover that?', 'Is it covered?', 'what about the price?', 'How much?', 'What tier?', 'is there a prior authorization for it?', 'what about generic?', 'Does it need prior auth?'];
      for (final d in drugs) {
        for (final f in followUps) {
          final r = resolve(f, lane([('How much is $d?', const [])]));
          expect(r.clarify, isNull, reason: '$d / $f');
          expect(r.question.toLowerCase(), contains(d.toLowerCase()), reason: '$d / $f -> ${r.question}');
          expect(r.used?.type, 'drug', reason: '$d / $f');
        }
      }
    });

    test('the shared follow-up case table (the local service test reads the same file)', () {
      final cases = jsonDecode(File('test/followup_cases.json').readAsStringSync()) as List<dynamic>;
      expect(cases.length, greaterThan(15));
      for (final c in cases.cast<Map<String, dynamic>>()) {
        final q = c['q'] as String;
        final r = resolve(q, lane([for (final h in (c['history'] as List<dynamic>)) (h as String, const <FactCard>[])]));
        final want = c['want'] as String?;
        if (want == null) {
          expect(r.clarify, isNotNull, reason: '$c -> ${r.question}');
        } else if (want == '=') {
          expect(r.question, q, reason: '$c');
          expect(r.clarify, isNull, reason: '$c');
        } else {
          expect(r.question.toLowerCase(), contains(want.toLowerCase()), reason: '$c -> ${r.question} ${r.clarify}');
        }
      }
    });

    test('the sample topic alone (no history) is enough context', () {
      for (final f in ['How much is it?', 'what about the price', 'how much does it cost', 'what tier is it?', 'is it on my plan?']) {
        final r = resolve(f, const [], last: Topic(kind: 'drug', drugName: 'Atorvastatin'));
        expect(r.question, contains('Atorvastatin'), reason: f);
      }
    });

    test('what about generic or brand points at the last medicine', () {
      expect(resolve('what about generic?', lane([('How much is Lipitor?', const [])])).question, 'Is there a generic version of Lipitor?');
      expect(resolve('And the brand?', lane([('What tier is atorvastatin?', const [])])).question, contains('brand name of'));
    });

    test('a place or kind-of-doctor ellipsis swaps that slot in the last question, through a chain', () {
      final cases = <(List<String>, String, String)>[
        (['Find a cardiologist in Seattle'], 'what about in Denver?', 'Find a cardiologist in Denver'),
        (['Find a cardiologist in Boise ID'], 'What about a neurologist?', 'Find a neurologist in Boise ID'),
        (['Find a cardiologist in Boise ID', 'What about a neurologist?'], 'and in Denver?', 'Find a neurologist in Denver'),
        (['Find a dermatologist near me'], 'what about in Phoenix?', 'Find a dermatologist in Phoenix'),
        (['Which hospitals in 98101 have the best rating?'], 'What about 80202?', 'Which hospitals in 80202 have the best rating?'),
        (['Which plans in Boise have a \$0 premium?'], 'how about in Austin, TX?', 'Which plans in Austin, TX have a \$0 premium?'),
        (['Find a cardiologist'], 'what about in Miami?', 'Find a cardiologist in Miami?'),
        (['Find a cardiologist in Boise ID'], 'are there dermatologists there?', 'are there dermatologists in Boise'),
        (['What is the Part B premium in 2027?'], 'what about 2026?', 'What is the Part B premium in 2026?'),
        (['How much is Atorvastatin?'], 'What about Mounjaro?', 'How much is Mounjaro?'),
        (['How much is Atorvastatin?', 'What about Mounjaro?'], 'is it on my plan?', 'Is Mounjaro on my plan?'),
      ];
      for (final (before, q, want) in cases) {
        final r = resolve(q, lane([for (final b in before) (b, const <FactCard>[])]));
        expect(r.question.toLowerCase(), contains(want.toLowerCase()), reason: '$before / $q -> ${r.question}');
      }
    });

    test('a person pronoun or "that doctor" carries the one doctor; several doctors get a short question', () {
      const followUps = ['Is she accepting new patients?', 'is he accepting new patients?', 'Does she take Medicare?', 'Where is her office?', 'is that doctor in network?', 'Is he in network?'];
      for (final f in followUps) {
        final one = resolve(f, lane([('Find a cardiologist in Boise ID', [doctor('Jennifer Anderson, MD')])]));
        expect(one.question, contains('Jennifer Anderson'), reason: f);
        final many = resolve(f, lane([('Find a cardiologist in Boise ID', [doctor('Jennifer Anderson, MD'), doctor('Troy Badger, MD'), doctor('Sarah Barker, MD')])]));
        expect(many.clarify, startsWith('Which doctor do you mean: Jennifer Anderson, MD, Troy Badger, MD, or Sarah Barker, MD'), reason: f);
      }
      expect(resolve('Is he accepting new patients?', lane([('Who is David Okada?', [doctor('David Okada', city: 'Seattle')])])).question, 'Is David Okada accepting new patients?');
    });

    test('"that hospital", "that pharmacy", "that plan" carry the one shown, or ask which', () {
      final cases = <(FactCard Function(String), List<String>, String)>[
        (hospital, ['Virginia Mason Medical Center', 'Swedish Medical Center', 'Harborview Medical Center'], 'Is that hospital in network?'),
        (hospital, ['Virginia Mason Medical Center', 'Swedish Medical Center'], 'does that hospital have an emergency room?'),
        (pharmacy, ['Bartell Drugs', 'Fred Meyer Pharmacy'], 'Is that pharmacy in network?'),
        (plan, ['Humana Gold Plus (HMO)', 'AARP Medicare Advantage (PPO)'], 'What is the premium for that plan?'),
      ];
      for (final (make, names, q) in cases) {
        final one = resolve(q, lane([('Show me some', [make(names.first)])]));
        expect(one.question, contains(names.first), reason: q);
        final many = resolve(q, lane([('Show me some', [for (final n in names) make(n)])]));
        expect(many.clarify, contains(names.first), reason: q);
        expect(many.clarify, contains(names[1]), reason: q);
      }
    });

    test('ordinals and "the other one" pick from the list; a reply to our question resolves it', () {
      final shown = lane([('Which hospitals in Seattle have the best rating?', [hospital('Virginia Mason Medical Center'), hospital('Swedish Medical Center'), hospital('Harborview Medical Center')])]);
      expect(resolve('Is the second one in network?', shown).question, 'Is Swedish Medical Center in network?');
      expect(resolve('what about the last one?', shown).question, contains('Harborview'));
      final asked = [...shown, const LocalTurn(role: 'user', text: 'Is that hospital in network?'), LocalTurn(role: 'assistant', text: resolve('Is that hospital in network?', shown).clarify!)];
      for (final (reply, want) in [('the second one', 'Swedish Medical Center'), ('Harborview', 'Harborview Medical Center'), ('2', 'Swedish Medical Center'), ('Virginia Mason', 'Virginia Mason Medical Center')]) {
        expect(resolve(reply, asked).question, 'Is $want in network?', reason: reply);
      }
      final two = lane([('How much are Metformin and Lisinopril?', const [])]);
      expect(resolve('and the other one?', two, last: Topic(kind: 'drug', drugName: 'Metformin')).question, 'How much is Lisinopril?');
    });

    test('"the other one" looks back across turns; a brand, its generic and its card are one medicine', () {
      FactCard drugCard(String n) => FactCard.drug(name: n, tier: 3, priceLabel: '\$70 for a 30-day sample fill', onProfile: false, planName: 'AARP Medicare Rx Preferred');
      final drugs = catalog.facts.drugs;
      var checked = 0;
      for (final d in drugs.where((d) => d.aliases.isNotEmpty)) {
        for (final o in drugs.where((o) => o.name != d.name).take(3)) {
          for (final said in [d.name, ...d.aliases]) {
            final chain = lane([('How much is ${o.name}?', [drugCard(o.name)]), ('How much is $said?', [drugCard(d.name)])]);
            final r = resolve('and the other one?', chain, last: Topic(kind: 'drug', drugName: d.name));
            expect(r.clarify, isNull, reason: '${o.name} then $said');
            expect(r.question, 'How much is ${o.name}?', reason: '${o.name} then $said');
            checked += 1;
          }
        }
      }
      expect(checked, greaterThan(10));
      // The same medicine said twice is still one: "is it covered?" does not ask which.
      for (final d in drugs.where((d) => d.aliases.isNotEmpty)) {
        final r = resolve('is it covered?', lane([('How much is ${d.aliases.first}?', [drugCard(d.name)])]));
        expect(r.clarify, isNull, reason: d.name);
      }
    });

    test('a reply to our question that lands on a miss names the entity, for every type', () async {
      final shown = <(String, String, List<FactCard>)>[
        ('Find a neurologist in Denver', 'Is she accepting new patients?', [doctor('Fuad-Al Ali, MD', city: 'Denver'), doctor('Maysun Ali, DO', city: 'Denver')]),
        ('Which hospitals in Seattle have the best rating?', 'Is that hospital in network?', [hospital('Virginia Mason Medical Center'), hospital('Swedish Medical Center')]),
        ('pharmacies in Boise', 'Is that pharmacy in network?', [pharmacy('Albertsons Pharmacy #199'), pharmacy('CVS Pharmacy #11169')]),
      ];
      for (final (first, follow, cards) in shown) {
        final h = lane([(first, cards)]);
        final ask = await answerWithLookup(follow, margaret(), catalog.facts, history: h);
        expect(ask.topic.kind, 'clarify', reason: follow);
        final asked = [...h, LocalTurn(role: 'user', text: follow), LocalTurn(role: 'assistant', text: ask.text)];
        final web = SeenWeb();
        final a = await answerWithLookup('the second one', margaret(), catalog.facts, history: asked, last: ask.topic, localFiles: SeenLocal().call, lookup: web.call);
        if (follow.contains('network')) {
          // Round 2 (2026-11-30): a network question about the picked place gets the honest network answer, never the web.
          expect(a.text, startsWith('Whether ${cards[1].name.split(' #').first}'), reason: follow);
          expect(a.text, contains('network depends on your exact'), reason: follow);
          expect(web.questions, isEmpty, reason: follow);
        } else {
          expect(a.text, startsWith('I do not have ${cards[1].name} in the sample files'), reason: follow);
        }
        if (cards[1].type == 'clinician') expect(web.questions, isEmpty, reason: 'doctor lookups stay off the web');
      }
    });

    test('with nothing to point at, a short question is asked instead of a guess', () {
      final cases = {
        'How much is it?': 'Which medicine do you mean',
        'Is she accepting new patients?': 'Which doctor do you mean',
        'Is that hospital in network?': 'Which hospital do you mean',
        'What is the premium for that plan?': 'Which plan do you mean',
        'what tier is it?': 'Which medicine do you mean',
        'and the other one?': 'Which one do you mean',
      };
      for (final e in cases.entries) {
        expect(resolve(e.key, const []).clarify, startsWith(e.value), reason: e.key);
      }
    });

    test('a newly named entity wins (topic switch), and ordinary questions are left alone', () {
      final h = lane([('How much is Atorvastatin?', const [])]);
      for (final q in [
        'Is Metformin on my plan?',
        'How much is Mounjaro?',
        'Is it true that Medicare covers dental?',
        'Are there cardiologists in Boise, ID?',
        'What is Part B?',
        'Why is my bill so high this month?',
        'My wife has diabetes, is she covered?',
        'Can they drop me from my plan?',
        'Does Medicare cover hearing aids?',
      ]) {
        final r = resolve(q, h);
        expect(r.question, q, reason: q);
        expect(r.clarify, isNull, reason: q);
      }
    });

    test('a crisis turn is never rewritten or held for a question', () async {
      for (final q in ['I cant breathe', 'my husband is having a stroke', 'I want to end it all', 'is it a heart attack? i have chest pain']) {
        final a = await answerWithLookup(q, margaret(), catalog.facts, history: lane([('How much is Atorvastatin?', const [])]));
        expect(a.crisis, isNotNull, reason: q);
      }
    });

    test('every answer path gets the resolved question: sample engine, local files, web', () async {
      // Sample: the sample engine answers about the carried medicine.
      final sample = await answerWithLookup('Is it on my plan?', margaret(), catalog.facts, history: lane([('How much is Lisinopril?', const [])]));
      expect(sample.topic.drugName, 'Lisinopril');
      expect(sample.cards.first.name, 'Lisinopril');
      // Local and web: a non-sample medicine is an honest miss, and both get the medicine's name.
      final local = SeenLocal();
      final web = SeenWeb();
      final a = await answerWithLookup('is it on my plan?', margaret(), catalog.facts, history: lane([('How much is Mounjaro?', const [])]), localFiles: local.call, lookup: web.call);
      expect(local.questions.single, contains('Mounjaro'));
      expect(web.questions.single, contains('Mounjaro'));
      expect(a.cards, isEmpty);
      // A doctor follow-up never goes to the web, even when rewritten with the name.
      final w2 = SeenWeb();
      await answerWithLookup('Is she accepting new patients?', margaret(), catalog.facts, history: lane([('Find a cardiologist in Boise ID', [doctor('Jennifer Anderson, MD')])]), localFiles: SeenLocal().call, lookup: w2.call);
      expect(w2.questions, isEmpty);
    });

    test('wrong-scope rules still hold after resolution: no cross-city doctors, honest miss', () async {
      for (final place in ['Boise ID', 'Austin, TX', 'NYC', '83702']) {
        final w = SeenWeb();
        final a = await answerWithLookup('what about in $place?', margaret(), catalog.facts, history: lane([('Find a cardiologist in Seattle', const [])]), lookup: w.call);
        expect(a.cards, isEmpty, reason: place);
        expect(w.questions, isEmpty, reason: place);
      }
      final denver = await answerWithLookup('what about in Denver?', margaret(), catalog.facts, history: lane([('Find a cardiologist in Seattle', const [])]));
      expect(denver.cards, isNotEmpty);
      expect(denver.cards.every((c) => c.city == 'Denver'), isTrue);
    });

    test('a clarifying answer stays on screen and in speech, keeps the topic, and asks nothing else', () async {
      final local = SeenLocal();
      final web = SeenWeb();
      final a = await answerWithLookup('How much is it?', margaret(), catalog.facts, localFiles: local.call, lookup: web.call);
      expect(a.text, startsWith('Which medicine do you mean'));
      expect(a.spoken, a.text);
      expect(a.topic.kind, 'clarify');
      expect(local.questions, isEmpty);
      expect(web.questions, isEmpty);
    });

    test('Chat and Voice keep their own context', () async {
      final store = CompanionStore(CatalogFacts(catalog.facts, catalog.profiles));
      await store.ask('p001', 'How much is Lisinopril?', Lane.chat);
      final voice = await store.ask('p001', 'how much is it?', Lane.voice);
      expect(voice!.text, startsWith('Which medicine do you mean'));
      final chat = await store.ask('p001', 'how much is it?', Lane.chat);
      expect(chat!.topic.drugName, 'Lisinopril');
      await store.ask('p001', 'How much is Metformin?', Lane.voice);
      final voice2 = await store.ask('p001', 'what tier is it?', Lane.voice);
      expect(voice2!.topic.drugName, 'Metformin');
      final chat2 = await store.ask('p001', 'what tier is it?', Lane.chat);
      expect(chat2!.topic.drugName, 'Lisinopril');
      // A clarifying question, then the answer to it, in one lane.
      await store.ask('p001', 'Find a cardiologist in Seattle', Lane.chat);
      final shown = store.buckets['p001']!.chatMessages.last.cards;
      if (shown.length > 1) {
        final ask = await store.ask('p001', 'Is he accepting new patients?', Lane.chat);
        expect(ask!.text, startsWith('Which doctor do you mean'));
        final pick = await store.ask('p001', 'the first one', Lane.chat);
        expect(pick!.text, contains(shown.first.name));
      }
    });
  });

  group('2. card fields', () {
    bool clean(List<String> lines) => lines.every((l) => l.trim().isNotEmpty && !l.contains('null') && !RegExp(r':\s*$').hasMatch(l) && !RegExp(r'^,|, ,|,\s*$').hasMatch(l));

    test('every sample card shows its identity fields and no blank or null line', () async {
      for (final c in catalog.facts.clinicians) {
        final card = FactCard.clinician(id: c.id, name: c.name, specialty: c.specialty, clinic: c.clinic, address: c.address, city: c.city);
        final lines = cardLines(card);
        expect(lines.first, c.name);
        expect(lines, contains(c.specialty));
        expect(lines.any((l) => l.contains(c.city)), isTrue, reason: c.id);
        expect(clean(lines), isTrue, reason: '$lines');
      }
      for (final d in catalog.facts.drugs) {
        final lines = cardLines(FactCard.drug(name: d.name, tier: d.tier, priceLabel: d.priceLabel, onProfile: false, planName: 'AARP Medicare Rx Preferred'));
        expect(lines.first, d.name);
        expect(lines, contains('Tier ${d.tier}'));
        expect(clean(lines), isTrue, reason: '$lines');
      }
      for (final q in ['What is my plan?', 'Find a cardiologist in Denver', 'Find a doctor in Miami', 'my medicines', 'How much is Metformin?', 'Find a dentist in Phoenix']) {
        final a = await answerWithLookup(q, margaret(), catalog.facts);
        for (final card in a.cards) {
          expect(clean(cardLines(card)), isTrue, reason: '$q ${cardLines(card)}');
        }
      }
    });

    test('every local card type reads from the per-table field map and drops missing values', () {
      final rows = <Map<String, dynamic>>[
        {'type': 'hospital', 'id': '130006', 'name': 'St Luke\'s Regional Medical Center', 'kind': 'Acute care hospital', 'city': 'Boise', 'state': 'ID',
          'fields': [{'label': 'Medicare overall rating', 'value': '5 of 5 stars'}, {'label': 'Emergency services', 'value': 'Yes'}, {'label': 'Phone', 'value': null}, {'label': 'Address', 'value': ''}]},
        {'type': 'clinician', 'id': '1234567890', 'name': 'Jennifer Anderson, MD', 'specialty': 'Cardiovascular Disease (Cardiology)', 'clinic': '', 'address': '300 E Jefferson St', 'city': 'Boise', 'state': 'ID',
          'fields': [{'label': 'Phone', 'value': '(208) 322-1680'}, {'label': 'Accepts Medicare assignment', 'value': 'Yes'}]},
        {'type': 'clinician', 'id': '1', 'name': 'Troy Badger, MD', 'specialty': 'Cardiology', 'clinic': null, 'address': null, 'city': 'Boise', 'state': 'ID', 'fields': []},
        {'type': 'plan', 'name': 'Humana Gold Plus (HMO)', 'kind': 'HMO plan, 2027', 'city': null, 'state': 'ID', 'fields': [{'label': 'County', 'value': 'Ada County'}, {'label': 'Monthly premium', 'value': '\$0'}, {'label': 'Overall stars', 'value': ''}]},
        {'type': 'plan', 'name': 'Wellcare Value Script (PDP)', 'kind': '2027 stand-alone drug plan', 'state': 'WA', 'fields': [{'label': 'Monthly premium', 'value': '\$0.00'}]},
        {'type': 'drug_coverage', 'name': 'atorvastatin 20 mg tablets', 'kind': '2027 drug coverage', 'state': 'WA', 'fields': [{'label': 'Plans with it on their drug list', 'value': '114 of 114'}]},
        {'type': 'pharmacy', 'id': '20574245', 'name': 'Bartell Drugs', 'kind': 'Pharmacy (Medicare medical equipment supplier)', 'city': 'Seattle', 'state': 'WA', 'fields': [{'label': 'Phone', 'value': '(206) 555-0100'}, {'label': 'Address', 'value': '1628 5th Ave'}]},
        {'type': 'supplier', 'name': 'Quality Assured Services Inc', 'kind': 'Medical supply company', 'city': 'Lake Mary', 'state': 'FL', 'fields': [{'label': 'Supplies', 'value': 'Walkers, wheelchairs'}]},
        // Older service reply (kind/detail only) still reads, and a hospital in it gets its place from kind.
        {'type': 'plan', 'name': 'Virginia Mason Medical Center', 'kind': 'Hospital, Seattle, WA', 'detail': 'Medicare overall rating 5 of 5 stars.'},
      ];
      for (final row in rows) {
        final card = parseLocalCard(row)!;
        final lines = cardLines(card);
        expect(lines.first, row['name'], reason: '$row');
        expect(clean(lines), isTrue, reason: '$lines');
        final place = [row['city'], row['state']].where((v) => v != null && '$v'.isNotEmpty).join(', ');
        if (place.isNotEmpty) expect(lines.any((l) => l.contains(place) || l.contains('${row['state']}')), isTrue, reason: '$lines');
        expect(lines.any((l) => l.endsWith(': ') || l.contains('Phone: null')), isFalse);
      }
      expect(parseLocalCard({'type': 'hospital', 'name': ''}), isNull);
      expect(parseLocalCard({'type': 'hospital', 'name': null}), isNull);
    });

    test('a follow-up can point at a local card of any type', () {
      for (final (card, q, want) in [
        (hospital('Virginia Mason Medical Center'), 'Is that hospital in network?', 'Virginia Mason Medical Center'),
        (parseLocalCard({'type': 'plan', 'name': 'Harborview Medical Center', 'kind': 'Hospital, Seattle, WA', 'detail': 'x'})!, 'does it have an emergency room?', 'Harborview Medical Center'),
        (pharmacy('Bartell Drugs'), 'Is that pharmacy in network?', 'Bartell Drugs'),
        (plan('Humana Gold Plus (HMO)'), 'what is the premium for that plan?', 'Humana Gold Plus (HMO)'),
        (parseLocalCard({'type': 'drug_coverage', 'name': 'atorvastatin 20 mg tablets', 'kind': '2027 drug coverage', 'state': 'WA'})!, 'what tier is it?', 'atorvastatin 20 mg tablets'),
      ]) {
        expect(resolve(q, lane([('Show me', [card])])).question, contains(want), reason: q);
      }
    });
  });
}
