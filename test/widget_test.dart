import 'package:flutter_test/flutter_test.dart';
import 'package:medicare_companion/answer/agent.dart';
import 'package:medicare_companion/data/catalog.dart';
import 'package:medicare_companion/state/store.dart';

/// CompanionStore.ask is the only ask path. It sends the local Medicare files service
/// only the earlier turns of the lane that asked, and a local answer stays in that lane.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('ask sends only this lane\'s earlier turns to the local files and keeps Chat and Voice apart', () async {
    final catalog = await Catalog.load();
    final store = CompanionStore(CatalogFacts(catalog.facts, catalog.profiles));
    final seen = <LocalQuery>[];
    store.localLookup = (query) async {
      seen.add(query);
      return const LocalNote(text: 'The files list 2 plans with 4.5 stars in Ada County, ID.', spoken: 'Two plans have 4.5 stars.', detail: 'CMS 2027 Medicare plan data');
    };
    var webCalls = 0;
    store.gapLookup = (question) async {
      webCalls += 1;
      return null;
    };

    await store.ask('p001', 'What is Medicare?', Lane.chat);
    expect(seen, isEmpty);

    final chat = await store.ask('p001', 'Which plans in ZIP 83702 have the best star rating?', Lane.chat);
    expect(seen, hasLength(1));
    expect(seen.last.lane, 'chat');
    expect(seen.last.history.map((turn) => turn.text), contains('What is Medicare?'));
    expect(seen.last.history.any((turn) => turn.text.startsWith('Hello,')), isFalse);
    expect(chat!.sourceLabel, 'Sample files, then Local Medicare files');

    await store.ask('p001', 'Which plans in ZIP 83702 have the best star rating?', Lane.voice);
    expect(seen, hasLength(2));
    expect(seen.last.lane, 'voice');
    expect(seen.last.history, isEmpty);
    expect(webCalls, 0);

    final voice = store.buckets['p001']!.voiceMessages;
    final chatMessages = store.buckets['p001']!.chatMessages;
    expect(voice.where((message) => message.role == 'user').map((message) => message.text), ['Which plans in ZIP 83702 have the best star rating?']);
    expect(chatMessages.where((message) => message.role == 'user'), hasLength(2));
    expect(voice.last.spoken, contains('From the local Medicare files.'));
  });
}
