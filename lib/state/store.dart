import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../answer/engine.dart';
import '../answer/models.dart';

class ChatMessage {
  ChatMessage({required this.id, required this.role, required this.text, this.spoken, this.cards = const [], this.crisis, this.source});
  final String id;
  final String role;
  final String text;
  final String? spoken;
  final List<FactCard> cards;
  final String? crisis;
  final String? source;
}

class SavedChat {
  SavedChat({required this.id, required this.title, required this.messages});
  final String id;
  final String title;
  final List<ChatMessage> messages;
}

class Bucket {
  Bucket({required this.conditions, required this.prescriptions, required this.messages, required this.saved, this.topic});
  List<String> conditions;
  List<String> prescriptions;
  List<ChatMessage> messages;
  List<SavedChat> saved;
  Topic? topic;
}

class CompanionStore extends ChangeNotifier {
  CompanionStore(this.catalog) {
    for (final profile in catalog.profiles) {
      buckets[profile.id] = Bucket(
        conditions: [...profile.conditions],
        prescriptions: [...profile.prescriptions],
        messages: [_welcome(profile.firstName)],
        saved: [],
      );
    }
  }

  final CatalogFacts catalog;
  final buckets = <String, Bucket>{};
  String activeId = 'p001';
  double speechRate = 1;
  int? _turn;

  bool get busy => _turn != null;

  ProfileFacts live(String id) {
    final base = catalog.profiles.firstWhere((profile) => profile.id == id);
    final bucket = buckets[id]!;
    return base.copyWith(conditions: bucket.conditions, prescriptions: bucket.prescriptions);
  }

  ProfileFacts get active => live(activeId);

  int? beginTurn() {
    if (_turn != null) return null;
    _turn = DateTime.now().microsecondsSinceEpoch;
    notifyListeners();
    return _turn;
  }

  void endTurn(int id) {
    if (_turn == id) {
      _turn = null;
      notifyListeners();
    }
  }

  void setActive(String id) {
    activeId = id;
    notifyListeners();
    _save();
  }

  void setRate(double rate) {
    speechRate = rate.clamp(0.7, 1.5).toDouble();
    notifyListeners();
    _save();
  }

  void toggleCondition(String name) {
    final bucket = buckets[activeId]!;
    bucket.conditions.contains(name) ? bucket.conditions.remove(name) : bucket.conditions.add(name);
    notifyListeners();
    _save();
  }

  void toggleMedicine(String name) {
    final bucket = buckets[activeId]!;
    bucket.prescriptions.contains(name) ? bucket.prescriptions.remove(name) : bucket.prescriptions.add(name);
    notifyListeners();
    _save();
  }

  Answer? ask(String profileId, String question) {
    final trimmed = question.trim();
    if (trimmed.isEmpty) return null;
    final bucket = buckets[profileId]!;
    final answer = answerQuestion(trimmed, live(profileId), catalog.facts, bucket.topic);
    if (answer.repeatLast) return answer;
    bucket.topic = answer.topic;
    bucket.messages.add(ChatMessage(id: _id(), role: 'user', text: trimmed));
    bucket.messages.add(ChatMessage(
      id: _id(),
      role: 'assistant',
      text: answer.text,
      spoken: answer.spoken,
      cards: answer.cards,
      crisis: answer.crisis,
      source: answer.sourceLabel,
    ));
    notifyListeners();
    _save();
    return answer;
  }

  String? lastSpoken(String profileId) {
    final messages = buckets[profileId]?.messages ?? [];
    for (var i = messages.length - 1; i >= 0; i--) {
      final spoken = messages[i].spoken;
      if (messages[i].role == 'assistant' && spoken != null) return spoken;
    }
    return null;
  }

  void saveChat() {
    final bucket = buckets[activeId]!;
    if (!bucket.messages.any((message) => message.role == 'user')) return;
    final title = bucket.messages.firstWhere((message) => message.role == 'user').text;
    bucket.saved.insert(0, SavedChat(id: _id(), title: title.length > 72 ? title.substring(0, 72) : title, messages: [...bucket.messages]));
    notifyListeners();
    _save();
  }

  void removeSaved(String id) {
    buckets[activeId]!.saved.removeWhere((item) => item.id == id);
    notifyListeners();
    _save();
  }

  void clearChat() {
    final bucket = buckets[activeId]!;
    bucket.messages = [_welcome(active.firstName)];
    bucket.topic = null;
    notifyListeners();
    _save();
  }

  Future<void> restore() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('medicare-companion');
      if (raw == null) return;
      final json = jsonDecode(raw) as Map<String, dynamic>;
      activeId = json['activeId'] as String? ?? activeId;
      speechRate = ((json['rate'] as num?)?.toDouble() ?? speechRate).clamp(0.7, 1.5).toDouble();
      final savedBuckets = json['buckets'] as Map<String, dynamic>? ?? {};
      for (final entry in savedBuckets.entries) {
        final bucket = buckets[entry.key];
        if (bucket == null || entry.value is! Map) continue;
        final map = Map<String, dynamic>.from(entry.value as Map);
        final conditions = map['conditions'];
        final prescriptions = map['prescriptions'];
        if (conditions is List) bucket.conditions = conditions.map((item) => item.toString()).toList();
        if (prescriptions is List) bucket.prescriptions = prescriptions.map((item) => item.toString()).toList();
        final saved = map['saved'];
        if (saved is List) {
          bucket.saved = [
            for (final item in saved)
              if (item is Map) _savedFromJson(Map<String, dynamic>.from(item)),
          ];
        }
      }
      notifyListeners();
    } catch (_) {}
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('medicare-companion', jsonEncode({
      'activeId': activeId,
      'rate': speechRate,
      'buckets': {
        for (final entry in buckets.entries)
          entry.key: {
            'conditions': entry.value.conditions,
            'prescriptions': entry.value.prescriptions,
            'saved': entry.value.saved.map(_savedToJson).toList(),
          },
      },
    }));
  }

  static ChatMessage _welcome(String name) {
    final text = 'Hello, $name. Ask in your own words. I answer from the sample Medicare files, and I will not guess a price, a premium, or a doctor who is not in those files.';
    return ChatMessage(id: 'welcome-$name', role: 'assistant', text: text, spoken: text, source: 'Companion');
  }

  static String _id() => DateTime.now().microsecondsSinceEpoch.toString();
}

Map<String, dynamic> _savedToJson(SavedChat chat) => {
      'id': chat.id,
      'title': chat.title,
      'messages': chat.messages.map(_messageToJson).toList(),
    };

SavedChat _savedFromJson(Map<String, dynamic> json) {
  final messages = json['messages'];
  return SavedChat(
    id: json['id'] as String? ?? '',
    title: json['title'] as String? ?? 'Saved chat',
    messages: [
      if (messages is List)
        for (final item in messages)
          if (item is Map) _messageFromJson(Map<String, dynamic>.from(item)),
    ],
  );
}

Map<String, dynamic> _messageToJson(ChatMessage message) => {
      'id': message.id,
      'role': message.role,
      'text': message.text,
      'spoken': message.spoken,
      'crisis': message.crisis,
      'source': message.source,
      'cards': message.cards.map(_cardToJson).toList(),
    };

ChatMessage _messageFromJson(Map<String, dynamic> json) {
  final cards = json['cards'];
  return ChatMessage(
    id: json['id'] as String? ?? '',
    role: json['role'] as String? ?? 'assistant',
    text: json['text'] as String? ?? '',
    spoken: json['spoken'] as String?,
    crisis: json['crisis'] as String?,
    source: json['source'] as String?,
    cards: [
      if (cards is List)
        for (final item in cards)
          if (item is Map) _cardFromJson(Map<String, dynamic>.from(item)),
    ],
  );
}

Map<String, dynamic> _cardToJson(FactCard card) => {
      'type': card.type,
      'id': card.id,
      'name': card.name,
      'tier': card.tier,
      'priceLabel': card.priceLabel,
      'onProfile': card.onProfile,
      'planName': card.planName,
      'specialty': card.specialty,
      'clinic': card.clinic,
      'address': card.address,
      'city': card.city,
      'kind': card.kind,
      'detail': card.detail,
    };

FactCard _cardFromJson(Map<String, dynamic> json) {
  final type = json['type'] as String? ?? 'drug';
  if (type == 'clinician') {
    return FactCard.clinician(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      specialty: json['specialty'] as String?,
      clinic: json['clinic'] as String?,
      address: json['address'] as String?,
      city: json['city'] as String?,
    );
  }
  if (type == 'plan') {
    return FactCard.plan(
      name: json['name'] as String? ?? '',
      kind: json['kind'] as String?,
      detail: json['detail'] as String?,
    );
  }
  return FactCard.drug(
    name: json['name'] as String? ?? '',
    tier: (json['tier'] as num?)?.toInt() ?? 0,
    priceLabel: json['priceLabel'] as String?,
    onProfile: json['onProfile'] == true,
    planName: json['planName'] as String? ?? 'Sample plan',
  );
}

class CatalogFacts {
  CatalogFacts(this.facts, this.profiles);
  final Facts facts;
  final List<ProfileFacts> profiles;
}
