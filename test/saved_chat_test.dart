import 'package:flutter_test/flutter_test.dart';
import 'package:medicare_companion/data/catalog.dart';
import 'package:medicare_companion/state/store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Save keeps a question and New clears only that thread', () async {
    final catalog = await Catalog.load();
    final store = CompanionStore(CatalogFacts(catalog.facts, catalog.profiles));
    expect(store.saveChat(Lane.chat), isFalse);
    await store.ask('p001', 'What is Medicare?', Lane.chat);
    expect(store.buckets['p001']!.chatMessages.any((message) => message.role == 'user'), isTrue);
    expect(store.saveChat(Lane.chat), isTrue);
    expect(store.buckets['p001']!.saved, hasLength(1));
    store.clearLane(Lane.chat);
    expect(store.buckets['p001']!.chatMessages.where((message) => message.role == 'user'), isEmpty);
    expect(store.buckets['p001']!.saved, hasLength(1));
  });
}
