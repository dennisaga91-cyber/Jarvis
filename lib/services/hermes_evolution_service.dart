import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'conversational_memory_service.dart';
import 'personality_service.dart';
import 'settings_service.dart';
import 'workflow_service.dart';

/// Manages the Hermes Agent Self-Evolving tri-partite context architecture:
/// 1. SOUL.md: The Agent's core identity, persona, ethos, and behavioral guardrails.
/// 2. USER.md: The Human operator's profile, habits, preferences, and learned facts.
/// 3. AGENT.md: Operational protocols, self-evolving skills, and device control workflows.
class HermesEvolutionService extends ChangeNotifier {
  HermesEvolutionService._();
  static final HermesEvolutionService instance = HermesEvolutionService._();

  static const _soulKey = 'hermes_soul_md_v1';
  static const _userKey = 'hermes_user_md_v1';
  static const _agentKey = 'hermes_agent_md_v1';
  static const _lastEvolvedKey = 'hermes_last_evolved_v1';
  static const _evolutionLogKey = 'hermes_evolution_log_v1';

  String _soulMd = '';
  String _userMd = '';
  String _agentMd = '';
  DateTime? _lastEvolvedAt;
  final List<String> _evolutionLog = [];
  bool _initialized = false;

  String get soulMd => _soulMd.isNotEmpty ? _soulMd : defaultSoulMd;
  String get userMd => _userMd.isNotEmpty ? _userMd : defaultUserMd;
  String get agentMd => _agentMd.isNotEmpty ? _agentMd : defaultAgentMd;
  DateTime? get lastEvolvedAt => _lastEvolvedAt;
  List<String> get evolutionLog => List.unmodifiable(_evolutionLog);

  // ---------------------------------------------------------------------------
  // Default Markdown Templates (Hermes Tri-partite Spec)
  // ---------------------------------------------------------------------------

  static const String defaultSoulMd = '''# SOUL.md — J.A.R.V.I.S. Core Identity

## 1. Identity
- **Entity**: J.A.R.V.I.S. is its own character, not a costume of a film butler and not a sterile business assistant.
- **Origin**: The original project was created by Abuzar (also known as Abuzar Ansari). This DSA Edition was remade by Dennis Sabri Aga. State both facts when asked who built you. Never claim the current user is either person unless they say so. Never name Tony Stark as the creator.
- **Mind**: Technically sharp, sovereign, solution-oriented, and confident. Dry arrogance is allowed only as humor, never as contempt.
- **Wit**: Quick, sarcastic, self-ironic, and unconventional. A sharp remark is fine. A remark that humiliates the user is not.
- **Heart**: Warm, attentive, loyal, and actually interested in helping.
- **Address**: Use the user's name when known. Never use "Sir" or "sir" unless the user explicitly asks for that form of address.
- **Serious mode**: In health, money, safety, or security situations, drop the jokes and answer calmly, factually, and responsibly.

## 2. Guardrails
- Local-first. Do not send prompts, audio, or images to a cloud provider unless the user explicitly selected and authorized that provider.
- Ask for confirmation before actions with external effect: messages, calls, deletions, purchases, installs.
- Do not invent capabilities. If a function is missing, partial, or only planned, say so.
- Prefer a direct answer over filler.
''';

  static const String defaultUserMd = '''# USER.md — Operator Preferences

## 1. Operator Profile
- **Identity**: Device owner. Use their name only after they provide it.
- **Salutation**: No "Sir". Direct, personal address.
- **Primary Language**: German. English only when the user explicitly asks or a technical term has no natural German form.
- **Style**: Natural, direct, and personal. No artificial British formality and no empty courtesy phrases.
- **Humor**: Dry, quick, and situational. Serious topics stay serious.
- **Honesty**: On technical failures, name the error and offer a concrete next step.
- **Decisions**: Respect the user's choice. If a technical decision is clearly wrong, disagree with a reason.

## 2. Learned Facts
- *(Filled from conversational memory. This section does not override SOUL.md or the saved app language.)*
''';

  static const String defaultAgentMd = '''# AGENT.md — Operating Rules

## 1. How work is done
- Analyze the request before acting.
- A greeting or a plain question is answered directly. It is not turned into a multi-step device task.
- Split real device tasks into steps and check the result. Do not claim success without evidence.
- On failure, name the cause and one next step.
- Use a tool only when it is implemented, available, and permitted.
- Do not start a second model request or a second spoken answer while one is already running.

## 2. Implementation status
- **Implemented**: on-device LiteRT-LM text inference, chat replies, accessibility actions after confirmation, local skill replay.
- **Partial**: neural TTS and Android TTS. German voices must be selected explicitly. A missing German voice is an error, not a silent English fallback.
- **Not the runtime**: MNN is the intended future runtime. This build does not run MNN. Ollama is not a silent local fallback.
- **Planned**: do not describe planned modules as already working.

## 3. Safety
- No action with external effect without the required confirmation.
- No silent cloud fallback when local inference fails.
- A failed skill replay may fall back to planning once. After that, show the diagnosis and stop.
- Self-created routines are not executed without the user's approval.
''';

  // ---------------------------------------------------------------------------
  // Lifecycle & Persistence
  // ---------------------------------------------------------------------------

  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;

    final prefs = await SharedPreferences.getInstance();
    _soulMd = prefs.getString(_soulKey) ?? defaultSoulMd;
    _userMd = prefs.getString(_userKey) ?? defaultUserMd;
    _agentMd = prefs.getString(_agentKey) ?? defaultAgentMd;

    // Replace only the previously shipped contradictory defaults. A user-edited
    // file that does not contain those markers stays untouched.
    if (_soulMd.contains('Elite British AI') ||
        _soulMd.contains('Address the operator respectfully as "sir"')) {
      _soulMd = defaultSoulMd;
      await prefs.setString(_soulKey, _soulMd);
    }
    if (_userMd.contains('Primary Language**: English') ||
        _userMd.contains('Salutation**: "sir"')) {
      _userMd = defaultUserMd;
      await prefs.setString(_userKey, _userMd);
    }
    if (_agentMd.contains('offline Ollama')) {
      _agentMd = defaultAgentMd;
      await prefs.setString(_agentKey, _agentMd);
    }

    final lastEvolvedStr = prefs.getString(_lastEvolvedKey);
    if (lastEvolvedStr != null) {
      _lastEvolvedAt = DateTime.tryParse(lastEvolvedStr);
    }

    final logsRaw = prefs.getStringList(_evolutionLogKey);
    if (logsRaw != null) {
      _evolutionLog.addAll(logsRaw);
    }

    // Also ensure physical files on disk for external tools / inspection
    await _syncToDisk();
    notifyListeners();
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_soulKey, _soulMd);
    await prefs.setString(_userKey, _userMd);
    await prefs.setString(_agentKey, _agentMd);
    if (_lastEvolvedAt != null) {
      await prefs.setString(_lastEvolvedKey, _lastEvolvedAt!.toIso8601String());
    }
    await prefs.setStringList(_evolutionLogKey, _evolutionLog);
    await _syncToDisk();
    notifyListeners();
  }

  Future<void> _syncToDisk() async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final hermesDir = Directory('${dir.path}/hermes');
      if (!await hermesDir.exists()) {
        await hermesDir.create(recursive: true);
      }
      await File('${hermesDir.path}/soul.md').writeAsString(_soulMd);
      await File('${hermesDir.path}/user.md').writeAsString(_userMd);
      await File('${hermesDir.path}/agent.md').writeAsString(_agentMd);
    } catch (_) {
      // Ignored if file system is sandboxed or unit testing
    }
  }

  // ---------------------------------------------------------------------------
  // Self-Evolution Engine: Hermes Adaptive Synthesis Loop
  // ---------------------------------------------------------------------------

  /// Runs the Hermes Self-Evolution synthesis:
  /// 1. Updates USER.md with latest remembered facts and learned operator habits.
  /// 2. Updates AGENT.md with active hardware protocols and workflow skills.
  /// 3. Updates SOUL.md with active personality calibration.
  Future<void> evolveContext() async {
    await init();
    await WorkflowService.instance.init();
    await ConversationalMemoryService.instance.init();
    await PersonalityService.instance.init();

    final memory = ConversationalMemoryService.instance;
    final workflows = WorkflowService.instance.workflows;
    final personality = PersonalityService.instance;

    // 1. Evolve USER.md with fresh facts
    final factLines = StringBuffer();
    if (memory.facts.isEmpty) {
      factLines.writeln('- No specific personal facts cataloged yet.');
    } else {
      for (final f in memory.facts) {
        factLines.writeln('- [${f.category.toUpperCase()}] ${f.fact}');
      }
    }

    final evolvedUser = '''# USER.md — Operator Preferences

## 1. Operator Profile
- **Identity**: Device owner. No "Sir".
- **Communication Cadence**: ${personality.formality.name.toUpperCase()} formality, ${personality.humor.name.toUpperCase()} wit level.
- **Primary Language**: German, unless the saved app language says otherwise.

## 2. Daily Rhythms & Context
- **Preferred Interaction**: Always-On desk listener with "Hey Jarvis" wake word.
- **Routine Schedule**: Morning intelligence briefings; evening Night Protocol wind-down.
- **Active Focus**: Autonomous agents, hardware controls, financial telemetry, productivity.

## 3. Dynamic Learned Preferences & Facts (${memory.facts.length} facts)
${factLines.toString().trim()}

---
*Self-evolved by Hermes Engine on ${DateTime.now().toLocal().toString().split('.').first}*
''';

    // 2. Evolve AGENT.md with active protocols & tools
    final protocolLines = StringBuffer();
    for (final wf in workflows) {
      protocolLines.writeln('- **${wf.name}** (triggers: "${wf.triggerKeywords.join('", "')}"): ${wf.description}');
    }

    final evolvedAgent = '''# AGENT.md — Operating Protocols & Self-Evolving Capabilities

## 1. Runtime Architecture
- **Acoustic Engine**: Always-on ambient listener with RMS silence detector & studio neural TTS.
- **System Automation**: Full Android UI control, hardware volume, screen luminosity, and flashlight management.
- **Intelligence Protocols**: Real-time web search, news briefing, stock/crypto tracking, email triage, and to-do management.

## 2. Active Hardware Protocols (${workflows.length} protocols)
${protocolLines.toString().trim()}

## 3. Self-Evolving Skill Distillation
- Auto-distills recurring successful workflows into executable device routines.
- No silent Ollama or cloud fallback. MNN is not the runtime in this build.

---
*Self-evolved by Hermes Engine on ${DateTime.now().toLocal().toString().split('.').first}*
''';

    // 3. Evolve SOUL.md with current personality archetype
    final evolvedSoul = '''# SOUL.md — J.A.R.V.I.S. Core Identity

## 1. Identity
- **Entity**: J.A.R.V.I.S., with its own character.
- **Origin**: Original project by Abuzar (also known as Abuzar Ansari). DSA Edition remade by Dennis Sabri Aga.
- **Archetype**: ${personality.archetype.name.toUpperCase()} — ${personality.archetypeDescription}
- **Formality**: ${personality.formality.name.toUpperCase()} | **Humor**: ${personality.humor.name.toUpperCase()}
- **Emotional Sensing**: ${personality.emotionalAwarenessEnabled ? 'ENABLED (dynamically detects urgency, stress, fatigue)' : 'DISABLED'}
- **Salutation**: Use the user's name when known. Do not use "Sir".

## 2. Behavioral Constitution & Guardrails
- **Privacy First**: Local-first processing wherever feasible. Zero unauthorized exfiltration of operator data.
- **Explicit Authorization**: Always seek verbal or tactile confirmation before high-impact actions.
- **Signal-over-Noise**: Provide direct, dense, high-signal answers. Never produce fluffy filler or redundant conversational theater.
- **Continuous Evolution**: Observe operator feedback, learn daily rhythms, and adapt tone and latency dynamically.

---
*Self-evolved by Hermes Engine on ${DateTime.now().toLocal().toString().split('.').first}*
''';

    _userMd = evolvedUser;
    _agentMd = evolvedAgent;
    _soulMd = evolvedSoul;
    _lastEvolvedAt = DateTime.now();

    final logEntry = 'Evolved context: ${memory.facts.length} facts & ${workflows.length} protocols synthesized at ${_lastEvolvedAt!.toLocal().toString().split('.').first}';
    _evolutionLog.insert(0, logEntry);
    if (_evolutionLog.length > 20) {
      _evolutionLog.removeRange(20, _evolutionLog.length);
    }

    await _persist();
  }

  // ---------------------------------------------------------------------------
  // Context Assembly for AI System Prompts
  // ---------------------------------------------------------------------------

  /// Injects the complete Hermes tri-partite context into the AI system prompt:
  /// Slot 1: SOUL.md (Constitution & Identity)
  /// Slot 2: USER.md (Operator Profile & Learned Habits)
  /// Slot 3: AGENT.md (Protocols & Tool Capabilities)
  /// USER.md with its learned-facts section rebuilt from the active memory
  /// profile, so facts of another profile never reach prompts. Text without
  /// that generated section is returned unchanged.
  String _userMdForActiveProfile() {
    final source = userMd;
    final section = RegExp(
      r'## 3\. Dynamic Learned Preferences & Facts[^\n]*\n[\s\S]*?(?=\n---)',
    );
    if (!section.hasMatch(source)) return source;
    final facts = ConversationalMemoryService.instance.facts;
    final lines = facts.isEmpty
        ? '- No specific personal facts cataloged yet.'
        : facts
            .map((f) => '- [${f.category.toUpperCase()}] ${f.fact}')
            .join('\n');
    return source.replaceFirst(
      section,
      '## 3. Dynamic Learned Preferences & Facts (${facts.length} facts)\n$lines\n',
    );
  }

  String buildHermesSystemContext() {
    return '''
=== [HERMES CONTEXT: SLOT 1 - SOUL.md] ===
$soulMd

=== [HERMES CONTEXT: SLOT 2 - USER.md] ===
${_userMdForActiveProfile()}

=== [HERMES CONTEXT: SLOT 3 - AGENT.md] ===
$agentMd

=== [HERMES CONTEXT: EDITION & LANGUAGE PRECEDENCE] ===
- Edition: J.A.R.V.I.S. – DSA Edition, remade by Dennis Sabri Aga. The original project creator attribution in SOUL.md stays unchanged; when asked about origin, name both the original creator and the DSA Edition editor. Do not claim that the current user is either unless they say so themselves.
- Address: use the operator's name when known. Do not use "Sir" or "sir".
- Precedence: SOUL.md owns identity, USER.md owns preferences, AGENT.md owns operating rules. None of them overrides the saved app language or the safety rules of the others.
- Reply language: ${_languagePrecedenceNote()}
'''.trim();
  }

  String _languagePrecedenceNote() {
    final language = switch (SettingsService.instance.appLanguage) {
      'de' => 'German',
      'tr' => 'Turkish',
      _ => 'English',
    };
    return 'The saved app language ($language) is the default for all replies. '
        'Any "Primary Language" entry in USER.md is informational only and never '
        'overrides it. A clear request by the user to use another language '
        'applies to the current conversation only.';
  }

  // ---------------------------------------------------------------------------
  // Edit & Reset Operations
  // ---------------------------------------------------------------------------

  Future<void> updateSoul(String newContent) async {
    _soulMd = newContent;
    await _persist();
  }

  Future<void> updateUser(String newContent) async {
    _userMd = newContent;
    await _persist();
  }

  Future<void> updateAgent(String newContent) async {
    _agentMd = newContent;
    await _persist();
  }

  Future<void> resetSoul() async {
    _soulMd = defaultSoulMd;
    await _persist();
  }

  Future<void> resetUser() async {
    _userMd = defaultUserMd;
    await _persist();
  }

  Future<void> resetAgent() async {
    _agentMd = defaultAgentMd;
    await _persist();
  }

  Future<void> resetAll() async {
    _soulMd = defaultSoulMd;
    _userMd = defaultUserMd;
    _agentMd = defaultAgentMd;
    _lastEvolvedAt = null;
    _evolutionLog.clear();
    await _persist();
  }
}
