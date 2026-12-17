import 'dart:convert';

import 'package:flutter/services.dart';

class ApiKey {
  static Future<String?> read() => _read('XAI_API_KEY');

  static Future<String?> gemini() => _read('GEMINI_API_KEY');

  static Future<String?> _read(String name) async {
    const definedXai = String.fromEnvironment('XAI_API_KEY');
    const definedGemini = String.fromEnvironment('GEMINI_API_KEY');
    final defined = name == 'GEMINI_API_KEY' ? definedGemini : definedXai;
    if (defined.isNotEmpty && !defined.startsWith('PASTE_')) return defined;
    try {
      final json = jsonDecode(await rootBundle.loadString('assets/secrets.json')) as Map<String, dynamic>;
      final value = (json[name] as String? ?? '').trim();
      if (value.isEmpty || value.startsWith('PASTE_')) return null;
      return value;
    } catch (_) {
      return null;
    }
  }
}
