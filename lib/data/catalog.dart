import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../answer/models.dart';

class Catalog {
  Catalog(this.facts, this.profiles);
  final Facts facts;
  final List<ProfileFacts> profiles;

  static Future<Catalog> load() async {
    final faqJson = jsonDecode(await rootBundle.loadString('assets/data/faq.json')) as List<dynamic>;
    final formJson = jsonDecode(await rootBundle.loadString('assets/data/formulary_sample.json')) as List<dynamic>;
    final priceJson = jsonDecode(await rootBundle.loadString('assets/data/prices.json')) as List<dynamic>;
    final planJson = jsonDecode(await rootBundle.loadString('assets/data/plans.json')) as List<dynamic>;
    final patientJson = jsonDecode(await rootBundle.loadString('assets/data/patients.json')) as List<dynamic>;
    final prices = {for (final row in priceJson) (row as Map<String, dynamic>)['name'] as String: row['sampleFill'] as int?};
    final drugs = formJson.map((row) {
      final map = row as Map<String, dynamic>;
      final name = map['name'] as String;
      return Drug(
        name: name,
        tier: map['tier'] as int,
        sampleFill: prices[name],
        form: map['form'] as String? ?? '30-day sample fill',
        aliases: (map['aliases'] as List<dynamic>? ?? []).cast<String>(),
      );
    }).toList();
    final faqs = faqJson.map((row) => Faq.fromJson(row as Map<String, dynamic>)).toList();
    final plans = planJson.map((row) {
      final map = row as Map<String, dynamic>;
      return PlanInfo(id: map['id'] as String, name: map['name'] as String, kind: map['kind'] as String? ?? 'Sample Part D plan');
    }).toList();
    final clinicians = await _clinicians();
    final profiles = patientJson.map((row) {
      final map = row as Map<String, dynamic>;
      final name = map['name'] as String;
      final cluster = map['cluster'] as String;
      return ProfileFacts(
        id: map['id'] as String,
        name: name,
        firstName: name.split(' ').first,
        zip: map['zip'] as String,
        cluster: cluster,
        city: cityNames[cluster] ?? cluster,
        planId: map['planId'] as String,
        conditions: (map['conditions'] as String).split('\n').where((line) => line.trim().isNotEmpty).toList(),
        prescriptions: (map['prescriptions'] as String).split('\n').where((line) => line.trim().isNotEmpty).toList(),
      );
    }).toList();
    return Catalog(Facts(faqs: faqs, drugs: drugs, clinicians: clinicians, plans: plans), profiles);
  }

  static Future<List<Clinician>> _clinicians() async {
    try {
      final dir = await getDatabasesPath();
      final path = p.join(dir, 'medicare.db');
      final data = await rootBundle.load('assets/data/medicare.db');
      final file = File(path);
      if (!file.existsSync() || file.lengthSync() != data.lengthInBytes) {
        await file.parent.create(recursive: true);
        await file.writeAsBytes(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes), flush: true);
      }
      final db = await openDatabase(path, readOnly: true);
      final rows = await db.query('clinicians');
      await db.close();
      return rows
          .map((row) => Clinician(
                id: row['id'] as String,
                name: row['name'] as String,
                specialty: row['specialty'] as String,
                specialtyKey: row['specialty_key'] as String,
                city: row['city'] as String,
                cluster: row['cluster'] as String,
                zip: row['zip'] as String,
                clinic: row['clinic'] as String,
                address: row['address'] as String,
                conditions: (row['conditions'] as String).split('\n').where((line) => line.trim().isNotEmpty).toList(),
                lat: (row['lat'] as num).toDouble(),
                lng: (row['lng'] as num).toDouble(),
              ))
          .toList();
    } catch (_) {
      final json = jsonDecode(await rootBundle.loadString('assets/data/providers.json')) as List<dynamic>;
      return json.map((row) => Clinician.fromJson(row as Map<String, dynamic>)).toList();
    }
  }
}
