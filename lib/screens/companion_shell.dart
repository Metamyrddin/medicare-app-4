import 'dart:async';

import 'package:flutter/material.dart';
import 'package:release_permissions/release_permissions.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../answer/models.dart';
import '../services/api_key.dart';
import '../services/local_service.dart';
import '../services/speaker.dart';
import '../services/web_lookup.dart';
import '../state/store.dart';

/// speech.listen finishes when listening starts, not when the person stops.
/// Wait for the final transcript, and join a short pause into one question.
Future<String> _capture(SpeechToText speech) async {
  final done = Completer<String>();
  var latest = '';
  void finish() {
    if (!done.isCompleted) done.complete(latest.trim());
  }

  try {
    await speech.listen(
      onResult: (result) {
        final words = result.recognizedWords.trim();
        if (words.isNotEmpty) latest = words;
        if (result.finalResult) finish();
      },
      listenOptions: SpeechListenOptions(
        partialResults: true,
        pauseFor: const Duration(milliseconds: 1400),
        listenFor: const Duration(seconds: 20),
      ),
    );
  } catch (_) {
    return latest.trim();
  }
  return done.future.timeout(const Duration(seconds: 22), onTimeout: () {
    speech.stop();
    return latest.trim();
  });
}

class CompanionShell extends StatefulWidget {
  const CompanionShell({super.key, required this.store});
  final CompanionStore store;

  @override
  State<CompanionShell> createState() => _CompanionShellState();
}

class _CompanionShellState extends State<CompanionShell> with WidgetsBindingObserver {
  var _tab = 0;
  final _speaker = Speaker();
  final _speech = SpeechToText();
  String? _apiKey;
  String? _geminiKey;
  var _keyReady = false;

  CompanionStore get store => widget.store;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    store.addListener(_onStore);
    // Windows demo: local Medicare files + medicare-qwen1.5b-lora-v4 on 127.0.0.1, asked only after a sample-file miss.
    store.localLookup = LocalServiceClient().lookup;
    ApiKey.read().then((key) {
      if (!mounted) return;
      store.gapLookup = key == null ? null : (question) => lookupPublicGap(question, key);
      setState(() {
        _apiKey = key;
        _keyReady = key != null;
      });
    });
    ApiKey.gemini().then((key) {
      if (!mounted) return;
      setState(() => _geminiKey = key);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    store.removeListener(_onStore);
    _speaker.stop();
    _speech.stop();
    super.dispose();
  }

  void _onStore() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive) return;
    if (state == AppLifecycleState.hidden || state == AppLifecycleState.paused || state == AppLifecycleState.detached) {
      _speech.stop();
      _speaker.stop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      ChatPage(store: store, speech: _speech),
      VoicePage(store: store, speech: _speech, speaker: _speaker, apiKey: _apiKey, geminiKey: _geminiKey),
      SavedPage(store: store, speaker: _speaker, apiKey: _apiKey, geminiKey: _geminiKey),
      ProfilePage(store: store),
      SettingsPage(store: store, eveReady: _keyReady, geminiReady: _geminiKey != null, speaker: _speaker),
    ];
    return Scaffold(
      body: SafeArea(child: pages[_tab]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (index) {
          _speech.stop();
          _speaker.stop();
          setState(() => _tab = index);
        },
        destinations: const [
          NavigationDestination(icon: Icon(Icons.chat_bubble_outline), label: 'Chat'),
          NavigationDestination(icon: Icon(Icons.mic_none), label: 'Voice'),
          NavigationDestination(icon: Icon(Icons.bookmark_outline), label: 'Saved'),
          NavigationDestination(icon: Icon(Icons.person_outline), label: 'Profile'),
          NavigationDestination(icon: Icon(Icons.settings_outlined), label: 'Settings'),
        ],
      ),
    );
  }
}

class ChatPage extends StatefulWidget {
  const ChatPage({super.key, required this.store, required this.speech});
  final CompanionStore store;
  final SpeechToText speech;

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final _controller = TextEditingController();
  final _scroll = ScrollController();
  var _listening = false;

  @override
  void dispose() {
    _controller.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _saveLane(Lane lane) {
    final saved = widget.store.saveChat(lane);
    _toast(saved ? 'Saved. Open the Saved tab to see it.' : 'Ask a question first, then tap Save.');
  }

  void _newLane(Lane lane) {
    widget.store.clearLane(lane);
    if (_scroll.hasClients) _scroll.jumpTo(0);
    _toast('New chat. Anything you already saved stays on the Saved tab.');
  }

  void _toast(String text) {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _send(String text) async {
    if (widget.store.busy) return;
    final turn = widget.store.beginTurn();
    if (turn == null) return;
    try {
      await widget.store.ask(widget.store.activeId, text, Lane.chat);
      _controller.clear();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
      });
    } finally {
      widget.store.endTurn(turn);
    }
  }

  Future<void> _dictate() async {
    try {
      if (_listening) {
        await widget.speech.stop();
        if (mounted) setState(() => _listening = false);
        return;
      }
      final allowed = await ReleasePermissions.microphone();
      if (!allowed || !mounted) return;
      final ready = await widget.speech.initialize();
      if (!ready || !mounted) return;
      setState(() => _listening = true);
      final heard = await _capture(widget.speech);
      if (!mounted) return;
      if (heard.isNotEmpty) _controller.text = heard;
      setState(() => _listening = false);
    } catch (_) {
      if (mounted) setState(() => _listening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bucket = widget.store.buckets[widget.store.activeId]!;
    const prompts = ['What is Medicare?', 'Do I qualify for Medicare?', 'How much is metformin?', 'Find a cardiologist near me', 'Does Medicare cover stroke rehab?'];
    return Column(
      children: [
        _Header(store: widget.store, trailing: [
          TextButton(onPressed: widget.store.busy ? null : () => _saveLane(Lane.chat), child: const Text('Save')),
          TextButton(onPressed: widget.store.busy ? null : () => _newLane(Lane.chat), child: const Text('New')),
        ]),
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 0, 16, 4),
          child: Text('Text only. Voice keeps its own conversation. The microphone only fills the box. It does not send, and Chat is not spoken aloud.'),
        ),
        Expanded(
          child: ListView(
            controller: _scroll,
            padding: const EdgeInsets.all(16),
            children: [
              for (final message in bucket.chatMessages) _Bubble(message: message),
            ],
          ),
        ),
        SizedBox(
          height: 48,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            children: [for (final prompt in prompts) Padding(padding: const EdgeInsets.only(right: 8), child: ActionChip(label: Text(prompt), onPressed: () => _send(prompt)))],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
          child: Row(
            children: [
              Expanded(child: TextField(controller: _controller, minLines: 1, maxLines: 3, decoration: const InputDecoration(hintText: 'Ask about Medicare, a medicine, or a doctor', border: OutlineInputBorder()))),
              IconButton(tooltip: 'Dictate into the box. This does not send.', onPressed: _dictate, icon: Icon(_listening ? Icons.stop : Icons.mic_none)),
              IconButton(tooltip: 'Send', onPressed: widget.store.busy ? null : () => _send(_controller.text), icon: const Icon(Icons.send)),
            ],
          ),
        ),
      ],
    );
  }
}

class VoicePage extends StatefulWidget {
  const VoicePage({super.key, required this.store, required this.speech, required this.speaker, required this.apiKey, required this.geminiKey});
  final CompanionStore store;
  final SpeechToText speech;
  final Speaker speaker;
  final String? apiKey;
  final String? geminiKey;

  @override
  State<VoicePage> createState() => _VoicePageState();
}

class _VoicePageState extends State<VoicePage> {
  var _phase = 'idle';
  var _note = 'Tap and ask. The chosen voice speaks only the answer already chosen from the files.';
  final _typed = TextEditingController();
  var _token = 0;

  @override
  void dispose() {
    _token += 1;
    _typed.dispose();
    super.dispose();
  }

  void _saveVoice() {
    final saved = widget.store.saveChat(Lane.voice);
    _toast(saved ? 'Saved. Open the Saved tab to see it.' : 'Ask a question first, then tap Save.');
  }

  void _newVoice() {
    widget.store.clearLane(Lane.voice);
    _toast('New voice chat. Anything you already saved stays on the Saved tab.');
  }

  void _toast(String text) {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _ask(String text) async {
    if (widget.store.busy) return;
    final turn = widget.store.beginTurn();
    if (turn == null) return;
    final token = ++_token;
    setState(() {
      _phase = 'thinking';
      _note = 'Checking the sample files.';
    });
    try {
      final answer = await widget.store.ask(widget.store.activeId, text, Lane.voice);
      if (!mounted || token != _token || answer == null) {
        if (mounted) setState(() => _phase = 'idle');
        return;
      }
      final spoken = answer.repeatLast ? widget.store.lastSpoken(widget.store.activeId, Lane.voice) : answer.spoken;
      if (spoken == null) {
        if (mounted) setState(() => _phase = 'idle');
        return;
      }
      final life = WidgetsBinding.instance.lifecycleState;
      final hidden = life == AppLifecycleState.hidden || life == AppLifecycleState.paused || life == AppLifecycleState.detached;
      if (hidden) {
        if (!mounted) return;
        setState(() {
          _phase = 'idle';
          _note = 'The answer is on the screen. I did not speak it because the app was in the background.';
        });
        return;
      }
      final name = voiceLabel(widget.store.voice);
      setState(() {
        _phase = 'speaking';
        _note = answer.sourceLabel.contains('web') ? '$name is speaking. The web sentence is labeled.' : '$name is speaking the file answer.';
      });
      final status = await widget.speaker.speakChosen(
        spoken,
        key: widget.store.voice == SpokenVoice.eve ? widget.apiKey : widget.geminiKey,
        rate: widget.store.speechRate,
        voice: widget.store.voice,
      );
      if (mounted && token == _token) {
        setState(() {
          _phase = 'idle';
          _note = status == 'unavailable' ? voiceUnavailable : 'Tap to ask another question.';
        });
      }
    } finally {
      widget.store.endTurn(turn);
    }
  }

  Future<void> _press() async {
    if (_phase == 'speaking') {
      _token += 1;
      await widget.speaker.stop();
      if (mounted) {
        setState(() {
          _phase = 'idle';
          _note = 'Stopped. Nothing was sent.';
        });
      }
      return;
    }
    if (_phase == 'thinking' || widget.store.busy) return;
    if (_phase == 'listening') {
      await widget.speech.stop();
      return;
    }
    final typed = _typed.text.trim();
    if (typed.isNotEmpty) {
      _typed.clear();
      await _ask(typed);
      return;
    }
    try {
      final allowed = await ReleasePermissions.microphone();
      if (!allowed) {
        if (mounted) setState(() => _note = 'The microphone is blocked. Type your question instead.');
        return;
      }
      final ready = await widget.speech.initialize();
      if (!ready) {
        if (mounted) setState(() => _note = 'This device cannot listen. Type your question instead.');
        return;
      }
      final token = ++_token;
      if (!mounted) return;
      setState(() {
        _phase = 'listening';
        _note = 'Listening. Pause when you finish.';
      });
      final heard = await _capture(widget.speech);
      if (!mounted || token != _token) return;
      if (heard.trim().isEmpty) {
        setState(() {
          _phase = 'idle';
          _note = 'I did not catch that. Tap and try again, or type it.';
        });
        return;
      }
      await _ask(heard);
    } catch (_) {
      if (mounted) {
        setState(() {
          _phase = 'idle';
          _note = 'Listening failed. Type your question instead.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final messages = widget.store.buckets[widget.store.activeId]!.voiceMessages;
    final caption = _phase == 'listening' ? 'Tap to send' : _phase == 'speaking' ? 'Tap to stop' : _phase == 'thinking' ? 'One moment' : 'Tap to talk';
    return Column(
      children: [
        _Header(store: widget.store, trailing: [
          TextButton(onPressed: widget.store.busy ? null : () => _saveVoice(), child: const Text('Save')),
          TextButton(onPressed: widget.store.busy ? null : () => _newVoice(), child: const Text('New')),
        ]),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              const Text('Voice. This conversation stays here. Chat is separate.', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Color(0xFF0F5F5C))),
              const SizedBox(height: 8),
              Text(_note, style: const TextStyle(fontSize: 18)),
              for (final message in messages) ...[
                const SizedBox(height: 14),
                Text(message.role == 'user' ? 'You' : 'Read aloud', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                Text(message.text, style: const TextStyle(fontSize: 20, height: 1.35)),
                _Cards(cards: message.cards),
              ],
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            children: [
              TextField(controller: _typed, enabled: _phase == 'idle', decoration: const InputDecoration(hintText: 'Or type your question', border: OutlineInputBorder()), onSubmitted: (_) => _press()),
              const SizedBox(height: 16),
              SizedBox(
                width: 128,
                height: 128,
                child: FilledButton(
                  style: FilledButton.styleFrom(shape: const CircleBorder(), backgroundColor: const Color(0xFFC24B32)),
                  onPressed: _phase == 'thinking' ? null : _press,
                  child: Icon(_phase == 'speaking' || _phase == 'listening' ? Icons.stop : Icons.mic, size: 42),
                ),
              ),
              const SizedBox(height: 8),
              Text(caption, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            ],
          ),
        ),
      ],
    );
  }
}

class SavedPage extends StatefulWidget {
  const SavedPage({super.key, required this.store, required this.speaker, required this.apiKey, required this.geminiKey});
  final CompanionStore store;
  final Speaker speaker;
  final String? apiKey;
  final String? geminiKey;
  @override
  State<SavedPage> createState() => _SavedPageState();
}

class _SavedPageState extends State<SavedPage> {
  SavedChat? _open;
  var _line = -1;
  var _note = '';

  Future<void> _replay(SavedChat chat) async {
    final lines = chat.messages.where((message) => message.role == 'assistant' && message.spoken != null).map((message) => message.spoken!).toList();
    if (lines.isEmpty) {
      setState(() => _note = 'This Chat was typed. There is nothing to read aloud.');
      return;
    }
    setState(() => _note = '');
    for (var i = 0; i < lines.length; i++) {
      if (!mounted || _open?.id != chat.id) return;
      setState(() => _line = i);
      final status = await widget.speaker.speakChosen(
        lines[i],
        key: widget.store.voice == SpokenVoice.eve ? widget.apiKey : widget.geminiKey,
        rate: widget.store.speechRate,
        voice: widget.store.voice,
      );
      if (!mounted || _open?.id != chat.id) return;
      if (status == 'stopped') break;
      if (status == 'unavailable') {
        setState(() => _note = voiceUnavailable);
        break;
      }
    }
    if (mounted) setState(() => _line = -1);
  }

  @override
  Widget build(BuildContext context) {
    final saved = widget.store.buckets[widget.store.activeId]!.saved;
    if (_open != null) {
      final chat = _open!;
      final spoken = chat.messages.where((message) => message.role == 'assistant' && message.spoken != null).toList();
      return Column(
        children: [
          Row(children: [
            TextButton(onPressed: () { widget.speaker.stop(); setState(() { _open = null; _line = -1; _note = ''; }); }, child: const Text('Back')),
            const Spacer(),
            FilledButton(onPressed: () => _replay(chat), child: Text('Replay with ${voiceLabel(widget.store.voice)}')),
          ]),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                _KindMark(kind: chat.kind),
                const SizedBox(width: 8),
                Expanded(child: Text('Replay uses ${voiceLabel(widget.store.voice)}, never the phone.')),
              ],
            ),
          ),
          if (_note.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 0), child: Text(_note)),
          Expanded(child: ListView(padding: const EdgeInsets.all(16), children: [
            for (final message in chat.messages)
              Container(
                color: spoken.indexOf(message) == _line ? const Color(0xFFE5F2F0) : null,
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(message.text, style: const TextStyle(fontSize: 18)),
              ),
          ])),
        ],
      );
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Saved', style: Theme.of(context).textTheme.headlineMedium),
        Text("Only ${widget.store.active.firstName}'s chats are here. Chat and Voice are labeled."),
        const SizedBox(height: 12),
        if (saved.isEmpty) const Text('Nothing saved yet. On Chat or Voice, tap Save after a question you want to keep.'),
        for (final item in saved)
          ListTile(
            leading: _KindMark(kind: item.kind),
            title: Text(item.title),
            trailing: IconButton(onPressed: () => widget.store.removeSaved(item.id), icon: const Icon(Icons.delete_outline)),
            onTap: () => setState(() { _open = item; _note = ''; _line = -1; }),
          ),
      ],
    );
  }
}

class _KindMark extends StatelessWidget {
  const _KindMark({required this.kind});
  final Lane kind;

  @override
  Widget build(BuildContext context) {
    final voice = kind == Lane.voice;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: voice ? const Color(0xFFC24B32) : const Color(0xFF0F5F5C), borderRadius: BorderRadius.circular(20)),
      child: Text(voice ? 'Voice' : 'Chat', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
    );
  }
}

class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key, required this.store});
  final CompanionStore store;

  @override
  Widget build(BuildContext context) {
    final bucket = store.buckets[store.activeId]!;
    final remaining = store.catalog.facts.drugs.where((drug) => !bucket.prescriptions.contains(drug.name)).toList();
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Profile', style: Theme.of(context).textTheme.headlineMedium),
        const Text('Three sample people. Not a login. Each one keeps their own chat, conditions, and medicines.'),
        const SizedBox(height: 12),
        for (final profile in store.catalog.profiles)
          Card(
            color: profile.id == store.activeId ? const Color(0xFFE5F2F0) : null,
            child: ListTile(
              title: Text(profile.name, style: const TextStyle(fontSize: 20)),
              subtitle: Text('${profile.city} ${profile.zip}'),
              onTap: () => store.setActive(profile.id),
            ),
          ),
        const SizedBox(height: 12),
        const Text('Conditions', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
        Wrap(spacing: 8, children: [
          for (final condition in conditionChoices)
            FilterChip(label: Text(condition), selected: bucket.conditions.contains(condition), onSelected: (_) => store.toggleCondition(condition)),
        ]),
        const SizedBox(height: 12),
        const Text('Medicines', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
        const Text('Chosen from the sample list only.'),
        Wrap(spacing: 8, children: [
          for (final name in bucket.prescriptions) InputChip(label: Text(name), onDeleted: () => store.toggleMedicine(name)),
        ]),
        DropdownButton<String>(
          hint: const Text('Add a medicine'),
          isExpanded: true,
          items: [for (final drug in remaining) DropdownMenuItem(value: drug.name, child: Text(drug.name))],
          onChanged: (value) {
            if (value != null) store.toggleMedicine(value);
          },
        ),
      ],
    );
  }
}

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, required this.store, required this.eveReady, required this.geminiReady, required this.speaker});
  final CompanionStore store;
  final bool eveReady;
  final bool geminiReady;
  final Speaker speaker;

  @override
  Widget build(BuildContext context) {
    final facts = store.catalog.facts;
    final gemini = store.voice == SpokenVoice.geminiLive;
    final ready = gemini ? geminiReady : eveReady;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Settings', style: Theme.of(context).textTheme.headlineMedium),
        const Text('Voice'),
        const SizedBox(height: 8),
        SegmentedButton<SpokenVoice>(
          segments: const [
            ButtonSegment(value: SpokenVoice.geminiLive, label: Text('Gemini Live 1')),
            ButtonSegment(value: SpokenVoice.eve, label: Text('Eve')),
          ],
          selected: {store.voice},
          onSelectionChanged: (next) {
            speaker.stop();
            store.setVoice(next.first);
          },
        ),
        const SizedBox(height: 8),
        const Text('Gemini Live 1 is the voice. It only reads the sentence this app already chose. Eve is still here if you switch back. Neither voice writes the answer, and the phone voice is never used.'),
        const SizedBox(height: 12),
        Text('Speech rate ${store.speechRate.toStringAsFixed(1)}'),
        Slider(min: 0.7, max: 1.5, divisions: 8, value: store.speechRate, onChanged: store.setRate),
        const Text('0.7 is slower. 1.5 is faster.'),
        const SizedBox(height: 12),
        Text(ready
            ? '${voiceLabel(store.voice)} is ready. The phone\'s voice is never used.'
            : '${voiceLabel(store.voice)} needs its key. Spoken answers stay on the screen. The phone\'s voice is not used.'),
        const SizedBox(height: 12),
        Text('${facts.faqs.length} answers · ${facts.drugs.length} medicines · ${facts.clinicians.length} clinicians · ${facts.plans.length} plan'),
        const SizedBox(height: 12),
        OutlinedButton(onPressed: store.clearChat, child: const Text("Clear this person's Chat and Voice")),
        const SizedBox(height: 16),
        const Text('Practice files only. Not a Medicare plan and not medical advice. For an emergency, call 911. For Medicare, call 1-800-MEDICARE.'),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.store, this.trailing = const []});
  final CompanionStore store;
  final List<Widget> trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Medicare Companion', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
                Text(store.active.firstName, style: const TextStyle(fontSize: 16)),
              ],
            ),
          ),
          ...trailing,
        ],
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.message});
  final ChatMessage message;

  @override
  Widget build(BuildContext context) {
    final mine = message.role == 'user';
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        constraints: const BoxConstraints(maxWidth: 420),
        decoration: BoxDecoration(
          color: mine ? const Color(0xFF0F5F5C) : Colors.white,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(message.text, style: TextStyle(color: mine ? Colors.white : const Color(0xFF1C2B2A), fontSize: 18, height: 1.35)),
            _Cards(cards: message.cards),
            if (message.source != null && !mine) Padding(padding: const EdgeInsets.only(top: 6), child: Text(message.source!, style: const TextStyle(color: Color(0xFF5C6A66), fontSize: 13))),
          ],
        ),
      ),
    );
  }
}

class _Cards extends StatelessWidget {
  const _Cards({required this.cards});
  final List<FactCard> cards;
  @override
  Widget build(BuildContext context) {
    if (cards.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        children: [
          for (final card in cards)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: const Color(0xFFE5F2F0), borderRadius: BorderRadius.circular(12)),
              // One renderer for every card type: a missing value drops its line instead of showing blank or null.
              child: Text(cardLines(card).join('\n')),
            ),
        ],
      ),
    );
  }
}
