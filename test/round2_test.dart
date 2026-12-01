// 2026-11-30 leftovers round 2, table-driven: generic sample answers get the local files' answer below them,
// provider and facility network questions (never the web), named plans that ask which one, and "my doctor".
// answerQuestion and the golden file are unchanged.
import 'package:flutter_test/flutter_test.dart';
import 'package:medicare_companion/answer/agent.dart';
import 'package:medicare_companion/answer/engine.dart';
import 'package:medicare_companion/answer/models.dart';
import 'package:medicare_companion/data/catalog.dart';

class SeenLocal {
  SeenLocal([this.reply]);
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

FactCard planCard(String name) => FactCard.local(type: 'plan', name: name, kind: 'HMO plan, 2027', state: 'WA', fields: const [CardField('Monthly premium', '\$0')]);
FactCard hospitalCard(String name) => FactCard.local(type: 'hospital', name: name, kind: 'Acute care hospital', city: 'Seattle', state: 'WA');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Catalog catalog;
  setUpAll(() async => catalog = await Catalog.load());
  ProfileFacts margaret() => catalog.profiles.firstWhere((p) => p.id == 'p001');
  // The sample answer exactly as the ask path sees it (the engine, then the scope and entity guards).
  Answer sampleFor(String q) => entityGuard(q, scopeGuard(q, answerQuestion(q, margaret(), catalog.facts, null), margaret(), catalog.facts), catalog.facts);

  group('a. a general sample answer gets the local files below it', () {
    const appendCases = [
      'Part D plans in WA', 'Part D plans in Idaho', 'Part D drug plans in Washington', 'stand-alone drug plans in Colorado',
      'wheelchair suppliers in Denver', 'walker suppliers in Boise', 'medical equipment suppliers in Seattle',
      'nursing homes in Boise', 'nursing homes near me', 'hospice providers in Seattle', 'home health agencies in Denver',
      'Medicare Advantage plans in Seattle', 'Medicare Advantage plans in 98101', 'Medicare Advantage plans under \$50 in Boise',
      '\$0 premium plans in 98101', 'zero premium plans in Denver', 'cheapest Medicare Advantage plans', 'best rated plans in 80203',
      'plans with 4 stars or more in Boise', 'compare Humana Gold Plus and AARP Medicare Advantage', 'Is Humana Gold Plus better than my plan?',
      'dialysis centers in Denver', 'Medicare Advantage plans with no premium near me',
    ];
    test('every list or entity question whose sample answer is general keeps the sample text and adds the local answer and cards', () async {
      var general = 0;
      for (final q in appendCases) {
        final sample = sampleFor(q);
        final local = SeenLocal(LocalNote(text: 'Rows from the files.', spoken: 'Rows from the files.', cards: [planCard('Plan From Rows')]));
        final web = SeenWeb();
        final a = await answerWithLookup(q, margaret(), catalog.facts, localFiles: local.call, lookup: web.call);
        expect(local.questions, [q], reason: q);
        expect(a.text, contains('From the local Medicare files'), reason: q);
        expect(a.cards.map((c) => c.name), contains('Plan From Rows'), reason: q);
        if (sample.topic.kind == 'faq' || sample.topic.kind == 'plan') {
          general += 1;
          expect(genericSampleAnswer(q, sample, catalog.facts), isTrue, reason: q);
          expect(a.text, startsWith(sample.text.split('\n').first), reason: '$q keeps the sample text first');
        }
        expect(web.questions, isEmpty, reason: q);
      }
      expect(general, greaterThanOrEqualTo(12), reason: 'the rule is exercised on general sample answers, not only misses');
    });

    const finalCases = [
      'What is Part D?', 'What is Medicare Advantage?', 'Part D plans', 'Tell me about my plan', 'What is my plan?', 'How much is Atorvastatin?',
      'Find a cardiologist in Seattle', 'What does Part B cover?', 'When can I join a Medicare Advantage plan?', 'What is Extra Help?',
      'Does Medicare cover a wheelchair?', 'What is a Medigap plan?', 'How do I change plans?', 'What is the Part B premium?',
    ];
    test('a sample answer that answers the question stays final, with no local append', () async {
      for (final q in finalCases) {
        final sample = sampleFor(q);
        if (sample.topic.kind == 'none') continue; // a miss goes to the local files anyway
        final local = SeenLocal(const LocalNote(text: 'Should not show.', spoken: 'Should not show.'));
        final a = await answerWithLookup(q, margaret(), catalog.facts, localFiles: local.call);
        expect(genericSampleAnswer(q, sample, catalog.facts), isFalse, reason: q);
        // A final answer that lacks the asked-for amount (partialMiss) already asks the local files; that path is unchanged.
        if (partialMiss(q, sample) != null) continue;
        expect(local.questions, isEmpty, reason: q);
        expect(a.text, isNot(contains('Should not show')), reason: q);
      }
    });

    test('the local files down or empty: the general sample answer is still given', () async {
      for (final q in appendCases.take(6)) {
        final sample = sampleFor(q);
        if (sample.topic.kind == 'none') continue;
        final a = await answerWithLookup(q, margaret(), catalog.facts, localFiles: SeenLocal().call);
        expect(a.text, startsWith(sample.text.split('\n').first), reason: q);
      }
    });
  });

  group('b. provider and facility network questions never go to the web', () {
    const named = ['Swedish Medical Center', 'Virginia Mason Medical Center', "St. Luke's Regional Medical Center", 'Walgreens', 'CVS', 'Dr. Jane Smith', 'Dr. Helen Cho', 'Harborview Medical Center'];
    const phrasings = [
      'Is {e} in network?', 'Is {e} in my network?', "Is {e} in my plan's network?", 'Does {e} take my plan?', 'Does {e} accept my plan?',
      'Is {e} covered by my plan?', 'Is {e} out of network?', 'Does {e} participate with my plan?', 'is {e} in network for my medicare advantage plan?',
    ];
    const general = ['Are urgent care centers in network?', 'Is my hospital in network?', 'Is the ER in network for my plan?', 'Is my pharmacy in network?',
      'Are labs in my network?', 'Is the clinic down the street in my network?', 'Do hospitals in Boise take my plan?', 'Is Swedish in network?', 'Is Virginia Mason covered by my plan?'];

    Future<void> expectNetwork(String q, {String? names}) async {
      final local = SeenLocal(LocalNote(text: 'Medicare\'s hospital file lists it.', spoken: 'Medicare\'s hospital file lists it.', cards: [hospitalCard('Facility From Rows')]));
      final web = SeenWeb();
      final a = await answerWithLookup(q, margaret(), catalog.facts, localFiles: local.call, lookup: web.call);
      expect(web.questions, isEmpty, reason: q);
      expect(a.text, contains('network depends on your exact'), reason: q);
      expect(a.text, contains('1-800-MEDICARE'), reason: q);
      expect(a.spoken, isNot(contains('http')), reason: q);
      expect(local.questions.length, 1, reason: '$q asks the local files once for facts');
      expect(a.cards.map((c) => c.name), contains('Facility From Rows'), reason: q);
      if (names != null) expect(a.text, contains(names), reason: q);
      final miss = Answer(text: '', spoken: '', cards: const [], sourceLabel: '', confident: false, topic: Topic(kind: 'none'));
      expect(shouldLookUp(q, miss), isFalse, reason: 'web gate for $q');
    }

    test('every phrasing x every named hospital, pharmacy, and doctor', () async {
      for (final e in named) {
        for (final p in phrasings) {
          final q = p.replaceAll('{e}', e);
          expect(networkAsk(q, catalog.facts), isNotNull, reason: q);
          await expectNetwork(q, names: e.replaceFirst(RegExp(r'^Dr\. '), ''));
        }
      }
    });

    test('unnamed facilities and facility types', () async {
      for (final q in general) {
        expect(networkAsk(q, catalog.facts), isNotNull, reason: q);
        await expectNetwork(q);
      }
    });

    test('a plan list from the local files is never attached to a network answer', () async {
      final local = SeenLocal(LocalNote(text: 'Plans in King County.', spoken: 'Plans in King County.', cards: [planCard('Some Plan')]));
      final a = await answerWithLookup('Is Swedish Medical Center covered by my plan?', margaret(), catalog.facts, localFiles: local.call, lookup: SeenWeb().call);
      expect(a.cards, isEmpty);
      expect(a.text, isNot(contains('King County')));
    });

    test('a hospital named after a doctor is a hospital', () {
      for (final q in ['Is Dr Dan C Trigg Memorial Hospital in network?', 'Does Dr. John Smith Memorial Hospital take my plan?', 'Is Dr Dan C Trigg Memorial Hospital covered by my plan?']) {
        final ask = networkAsk(q, catalog.facts);
        expect(ask?.type, 'hospital', reason: q);
        expect(ask?.name, contains('Memorial Hospital'), reason: q);
      }
    });

    test('benefit, medicine, and general network questions are not provider network questions', () {
      for (final q in ['Is a hospital stay covered?', 'Is a hospital stay covered by my plan?', 'Is Mounjaro on my plan?', 'Is Eliquis covered by my plan?', 'What is an HMO network?',
        'How do networks work?', 'Does Medicare cover dialysis?', 'Does my plan cover Boise?', 'Is Part B covered by my plan?', 'What does in-network mean?', 'Does my plan cover Eliquis?']) {
        expect(networkAsk(q, catalog.facts), isNull, reason: q);
      }
    });

    test('"my doctor" with no doctor named asks which doctor; the reply carries into the network answer', () async {
      for (final q in ['Is my doctor on my plan?', 'Does my plan cover my doctor?', 'Is my doctor in network?', 'Does my doctor take my plan?', 'Is my cardiologist in my network?',
        'Is my regular doctor covered by my plan?', 'does my primary care doctor accept my plan']) {
        final web = SeenWeb();
        final a = await answerWithLookup(q, margaret(), catalog.facts, localFiles: SeenLocal().call, lookup: web.call);
        expect(a.topic.kind, 'clarify', reason: q);
        expect(a.text, startsWith('Which doctor do you mean'), reason: q);
        final asked = [LocalTurn(role: 'user', text: q), LocalTurn(role: 'assistant', text: a.text)];
        for (final reply in ['Dr. Helen Cho', 'Helen Cho']) {
          final local = SeenLocal();
          final b = await answerWithLookup(reply, margaret(), catalog.facts, history: asked, last: a.topic, localFiles: local.call, lookup: web.call);
          expect(b.text, contains('Helen Cho'), reason: '$q -> $reply');
          expect(b.text, contains('network depends on your exact'), reason: '$q -> $reply');
          expect(local.questions.single, contains('Helen Cho'), reason: '$q -> $reply');
        }
        expect(web.questions, isEmpty, reason: q);
      }
    });

    test('"my doctor" after the user named their doctor uses that doctor', () async {
      final history = [const LocalTurn(role: 'user', text: 'My doctor is Dr. Priya Shah. What does she specialize in?'), const LocalTurn(role: 'assistant', text: 'Here is what I found.')];
      final a = await answerWithLookup('Is my doctor on my plan?', margaret(), catalog.facts, history: history, localFiles: SeenLocal().call, lookup: SeenWeb().call);
      expect(a.text, contains('Priya Shah'));
      expect(a.topic.kind, 'network');
    });
  });

  group('c. named plans: the local files ask which one, and the reply resolves', () {
    test('a clarify from the local files is shown as a question with its options; ordinal or name replies pick one', () async {
      final options = [planCard('Humana Gold Plus H1036-321 (HMO)'), planCard('Humana Gold Plus H5619-057 (HMO)'), planCard('Humana Gold Plus H5619-061 (HMO)')];
      final ask = SeenLocal(LocalNote(text: 'Which plan do you mean: Humana Gold Plus H1036-321 (HMO), Humana Gold Plus H5619-057 (HMO), or Humana Gold Plus H5619-061 (HMO)?',
          spoken: 'Which plan do you mean: Humana Gold Plus H1036-321 (HMO), Humana Gold Plus H5619-057 (HMO), or Humana Gold Plus H5619-061 (HMO)?', cards: options, clarify: true));
      for (final q in ['Is Humana Gold Plus a good plan?', 'tell me about Humana Gold Plus', 'What is the premium for Humana Gold Plus?']) {
        final a = await answerWithLookup(q, margaret(), catalog.facts, localFiles: ask.call, lookup: SeenWeb().call);
        expect(a.topic.kind, 'clarify', reason: q);
        expect(a.cards.length, 3, reason: q);
        final asked = [LocalTurn(role: 'user', text: q), LocalTurn(role: 'assistant', text: a.text, cards: a.cards)];
        for (final (reply, want) in [('the second one', 'H5619-057'), ('2', 'H5619-057'), ('the last one', 'H5619-061'), ('the first one', 'H1036-321'),
            ('the 061 one', 'H5619-061'), ('H1036-321', 'H1036-321'), ('the 321 plan', 'H1036-321')]) {
          final r = resolveFollowUp(reply, catalog.facts, history: asked, profile: margaret());
          expect(r.question, contains(want), reason: '$q -> $reply');
          expect(r.question.toLowerCase(), contains(q.toLowerCase().contains('premium') ? 'premium' : (q.toLowerCase().contains('good') ? 'good plan' : 'tell me about')), reason: '$q -> $reply keeps the question');
          final seen = SeenLocal(const LocalNote(text: 'From the plan files.', spoken: 'From the plan files.'));
          await answerWithLookup(reply, margaret(), catalog.facts, history: asked, last: a.topic, localFiles: seen.call);
          expect(seen.questions.single, contains(want), reason: '$q -> $reply goes to the local files with the picked plan');
        }
      }
    });

    test('a word only one option has (plan type, ID part) picks it; the reply never goes to the web', () async {
      final sets = [
        ['Aetna Medicare Eagle (HMO)', 'Aetna Medicare Eagle (PPO)'],
        ['AARP Medicare Advantage Patriot No RX WA-MA3 (PPO)', 'AARP Medicare Advantage Patriot No Rx WA-MA02 (HMO-POS)'],
        ['Humana Gold Plus H1036-321 (HMO)', 'Humana Gold Plus H5619-057 (HMO)', 'Humana Gold Plus H5619-061 (HMO)'],
      ];
      for (final names in sets) {
        final options = names.map(planCard).toList();
        final text = 'Which plan do you mean: ${names.join(', ')}?';
        final q = 'tell me about ${names.first.split(' ').take(3).join(' ')}';
        final asked = [LocalTurn(role: 'user', text: q), LocalTurn(role: 'assistant', text: text, cards: options)];
        final picks = <(String, String)>[
          for (final nm in names)
            for (final w in norm(nm).split(' ').where((w) => w.length >= 2 && names.where((o) => norm(o).split(' ').contains(w)).length == 1))
              ('the $w one', nm),
        ];
        expect(picks, isNotEmpty, reason: names.join(' | '));
        for (final (reply, want) in picks) {
          final r = resolveFollowUp(reply, catalog.facts, history: asked, profile: margaret());
          expect(r.question, contains(want), reason: '$reply -> $want');
          final web = SeenWeb();
          final seen = SeenLocal(const LocalNote(text: 'From the plan files.', spoken: 'From the plan files.'));
          await answerWithLookup(reply, margaret(), catalog.facts, history: asked, last: Topic(kind: 'clarify'), localFiles: seen.call, lookup: web.call);
          expect(seen.questions.single, contains(want), reason: reply);
          expect(web.questions, isEmpty, reason: reply);
        }
      }
    });
  });
}
