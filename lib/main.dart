import 'package:flutter/material.dart';

import 'data/catalog.dart';
import 'screens/companion_shell.dart';
import 'state/store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final catalog = await Catalog.load();
  final store = CompanionStore(CatalogFacts(catalog.facts, catalog.profiles));
  await store.restore();
  runApp(MedicareApp(store: store));
}

class MedicareApp extends StatelessWidget {
  const MedicareApp({super.key, required this.store});
  final CompanionStore store;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Medicare Companion',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0F5F5C)),
        scaffoldBackgroundColor: const Color(0xFFF7F3EA),
        textTheme: const TextTheme(bodyLarge: TextStyle(fontSize: 18, height: 1.4), bodyMedium: TextStyle(fontSize: 16, height: 1.4)),
      ),
      home: CompanionShell(store: store),
    );
  }
}
