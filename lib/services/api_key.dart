import 'dart:convert';

import 'package:flutter/services.dart';

class ApiKey {
  static Future<String?> read() async {
    const defined = String.fromEnvironment('XAI_API_KEY');
    if (defined.isNotEmpty && !defined.startsWith('PASTE_')) return defined;
    try {
      final json = jsonDecode(await rootBundle.loadString('assets/secrets.json')) as Map<String, dynamic>;
      final value = (json['XAI_API_KEY'] as String? ?? '').trim();
      if (value.isEmpty || value.startsWith('PASTE_')) return null;
      return value;
    } catch (_) {
      return null;
    }
  }
}
