import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'hermes_evolution_service.dart';

/// A remembered fact or user preference that persists across sessions.
class MemoryFact {
  final String id;
  final String fact;
  final String category; // 'preference', 'personal', 'work', 'habit'
  final DateTime createdAt;

  const MemoryFact({
    required this.id,
    required this.fact,
    this.category = 'personal',
    required this.createdAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'fact': fact,
        'category': category,
        'createdAt': createdAt.toIso8601String(),
      };

  factory MemoryFact.fromJson(Map<String, dynamic> json) => MemoryFact(
        id: json['id'] as String? ?? UniqueKey().toString(),
        fact: json['fact'] as String? ?? '',
        category: json['category'] as String? ?? 'personal',
        createdAt: json['createdAt'] != null
            ? DateTime.tryParse(json['createdAt'].toString()) ?? DateTime.now()
            : DateTime.now(),
      );
}

/// Persistent memory service:
/// 1. Remembers short-term conversation context across app restarts.
/// 2. Remembers long-term user facts, preferences, and habits.
/// 3. Injects user memory into AI system prompts.
/// 4. Provides full privacy controls (view, delete individually, wipe all).
class ConversationalMemoryService extends ChangeNotifier {
  ConversationalMemoryService._();
  static final ConversationalMemoryService instance =
      ConversationalMemoryService._();

  static const _legacyFactsKey = 'jarvis_memory_facts_v1';
  static const _legacyHistoryKey = 'jarvis_memory_history_v1';
  static const _profilesKey = 'jarvis_memory_profiles_v1';
  static const _activeProfileKey = 'jarvis_memory_active_profile_v1';
  static const _retentionKey = 'jarvis_memory_retention_days_v1';
  static const _maxHistoryMessages = 20;

  /// The default profile keeps the pre-existing storage keys so current
  /// installations retain their memory without migration.
  static const defaultProfileId = 'default';

  String _profileId = defaultProfileId;
  final Map<String, String> _profiles = {defaultProfileId: 'Default'};

  /// 0 keeps everything until the user deletes it.
  int _retentionDays = 0;

  String get activeProfileId => _profileId;
  Map<String, String> get profiles => Map.unmodifiable(_profiles);
  int get retentionDays => _retentionDays;

  String get _factsKey => _profileId == defaultProfileId
      ? _legacyFactsKey
      : 'jarvis_memory_facts_v1_$_profileId';
  String get _historyKey => _profileId == defaultProfileId
      ? _legacyHistoryKey
      : 'jarvis_memory_history_v1_$_profileId';

  final List<MemoryFact> _facts = [];
  final List<Map<String, String>> _persistedHistory = [];
  bool _initialized = false;

  List<MemoryFact> get facts => List.unmodifiable(_facts);
  List<Map<String, String>> get persistedHistory =>
      List.unmodifiable(_persistedHistory);

  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;
    final prefs = await SharedPreferences.getInstance();
    final rawProfiles = prefs.getString(_profilesKey);
    if (rawProfiles != null && rawProfiles.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawProfiles);
        if (decoded is Map) {
          _profiles
            ..clear()
            ..addAll(decoded.map((k, v) => MapEntry('$k', '$v')));
        }
      } catch (_) {}
    }
    _profiles.putIfAbsent(defaultProfileId, () => 'Default');
    final active = prefs.getString(_activeProfileKey);
    _profileId = active != null && _profiles.containsKey(active)
        ? active
        : defaultProfileId;
    _retentionDays = prefs.getInt(_retentionKey) ?? 0;
    await _loadActiveProfile(prefs);
    await purgeExpired();
    notifyListeners();
  }

  Future<void> _loadActiveProfile(SharedPreferences prefs) async {
    _facts.clear();
    _persistedHistory.clear();

    // 1. Load long-term facts
    final factsRaw = prefs.getString(_factsKey);
    if (factsRaw != null && factsRaw.isNotEmpty) {
      try {
        final decoded = jsonDecode(factsRaw);
        if (decoded is List) {
          _facts.clear();
          for (final item in decoded) {
            if (item is Map) {
              _facts.add(
                MemoryFact.fromJson(item.map((k, v) => MapEntry('$k', v))),
              );
            }
          }
        }
      } catch (_) {}
    }

    // 2. Load short-term history across sessions
    final historyRaw = prefs.getString(_historyKey);
    if (historyRaw != null && historyRaw.isNotEmpty) {
      try {
        final decoded = jsonDecode(historyRaw);
        if (decoded is List) {
          _persistedHistory.clear();
          for (final item in decoded) {
            if (item is Map) {
              _persistedHistory.add({
                'role': item['role']?.toString() ?? 'user',
                'content': item['content']?.toString() ?? '',
                if (item['at'] != null) 'at': item['at'].toString(),
              });
            }
          }
        }
      } catch (_) {}
    }
  }

  Future<void> _saveProfiles() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_profilesKey, jsonEncode(_profiles));
    await prefs.setString(_activeProfileKey, _profileId);
  }

  /// Creates a separate local memory profile and returns its id.
  Future<String> createProfile(String name) async {
    await init();
    final id = 'p${DateTime.now().microsecondsSinceEpoch}';
    _profiles[id] = name.trim().isEmpty ? 'Profile' : name.trim();
    await _saveProfiles();
    notifyListeners();
    return id;
  }

  /// Switches the active profile; memories are never shared or merged.
  Future<void> switchProfile(String id) async {
    await init();
    if (!_profiles.containsKey(id) || id == _profileId) return;
    _profileId = id;
    await _saveProfiles();
    await _loadActiveProfile(await SharedPreferences.getInstance());
    notifyListeners();
  }

  /// Deletes a non-default profile together with its stored memory. Callers
  /// must obtain user confirmation first.
  Future<void> deleteProfile(String id) async {
    await init();
    if (id == defaultProfileId || !_profiles.containsKey(id)) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('jarvis_memory_facts_v1_$id');
    await prefs.remove('jarvis_memory_history_v1_$id');
    _profiles.remove(id);
    if (_profileId == id) {
      _profileId = defaultProfileId;
      await _loadActiveProfile(prefs);
    }
    await _saveProfiles();
    notifyListeners();
  }

  Future<void> _persistFacts() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _factsKey,
      jsonEncode(_facts.map((f) => f.toJson()).toList()),
    );
    notifyListeners();
  }

  Future<void> _persistHistory() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _historyKey,
      jsonEncode(_persistedHistory),
    );
  }

  /// Adds a short-term message pair to cross-session memory.
  Future<void> recordTurn(String userText, String assistantText) async {
    await init();
    final stamp = DateTime.now().toIso8601String();
    _persistedHistory.add({'role': 'user', 'content': userText.trim(), 'at': stamp});
    _persistedHistory.add({'role': 'assistant', 'content': assistantText.trim(), 'at': stamp});
    if (_persistedHistory.length > _maxHistoryMessages) {
      _persistedHistory.removeRange(
        0,
        _persistedHistory.length - _maxHistoryMessages,
      );
    }
    await _persistHistory();

    // Check if user explicitly asked to remember something
    await extractAndSaveImplicitFacts(userText);
  }

  /// Extracts "Remember that...", "My favorite ... is ...", etc.
  Future<void> extractAndSaveImplicitFacts(String text) async {
    final lower = text.toLowerCase().trim();
    String? fact;
    String category = 'personal';

    final multi = RegExp(
      r'^(merk dir,? dass |merke dir,? dass |merk dir |merke dir |'
      r'unutma,? |şunu hatırla:? |hatırla:? )',
    ).firstMatch(lower);
    if (multi != null) {
      fact = text.substring(multi.end).trim();
    } else if (lower.startsWith('remember that ') || lower.startsWith('remember ')) {
      fact = text.replaceFirst(RegExp(r'remember\s+(that\s+)?', caseSensitive: false), '').trim();
    } else if (lower.startsWith('note that ') || lower.startsWith('keep in mind that ')) {
      fact = text.replaceFirst(RegExp(r'(note|keep in mind)\s+that\s+', caseSensitive: false), '').trim();
    } else if (lower.contains('my favorite ') && lower.contains(' is ')) {
      fact = text.trim();
      category = 'preference';
    } else if (lower.contains('my name is ') || lower.contains('i live in ') || lower.contains('my email is ')) {
      fact = text.trim();
      category = 'personal';
    }

    if (fact != null && fact.isNotEmpty && fact.length >= 3) {
      await addFact(fact, category: category);
    }
  }

  /// Saves a persistent fact into long-term memory.
  Future<MemoryFact> addFact(String fact, {String category = 'personal'}) async {
    await init();
    final clean = fact.trim();
    // Avoid exact duplicates
    final existingIndex = _facts.indexWhere(
      (f) => f.fact.toLowerCase() == clean.toLowerCase(),
    );
    if (existingIndex >= 0) {
      return _facts[existingIndex];
    }

    final newFact = MemoryFact(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      fact: clean,
      category: category,
      createdAt: DateTime.now(),
    );
    _facts.insert(0, newFact);
    await _persistFacts();
    try {
      HermesEvolutionService.instance.evolveContext().catchError((_) {});
    } catch (_) {}
    return newFact;
  }

  /// Removes an individual fact from memory.
  Future<void> deleteFact(String id) async {
    await init();
    _facts.removeWhere((f) => f.id == id);
    await _persistFacts();
    try {
      HermesEvolutionService.instance.evolveContext().catchError((_) {});
    } catch (_) {}
  }

  /// Privacy: Clears all stored long-term facts.
  Future<void> clearAllFacts() async {
    await init();
    _facts.clear();
    await _persistFacts();
  }

  /// Privacy: Clears conversation session history.
  Future<void> clearAllHistory() async {
    await init();
    _persistedHistory.clear();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_historyKey);
    notifyListeners();
  }

  /// Privacy: Complete wipe of all conversational memory.
  Future<void> wipeAll() async {
    await clearAllFacts();
    await clearAllHistory();
  }

  /// Builds context string of remembered facts to inject into AI system prompt.
  String buildMemoryContext() {
    if (_facts.isEmpty) return '';
    final buffer = StringBuffer('USER MEMORY & PREFERENCES:\n');
    for (final f in _facts.take(12)) {
      buffer.writeln('- ${f.fact}');
    }
    return buffer.toString().trim();
  }

  /// Edits the text and/or category of an existing fact.
  Future<void> updateFact(String id, String text, {String? category}) async {
    await init();
    final index = _facts.indexWhere((f) => f.id == id);
    final clean = text.trim();
    if (index < 0 || clean.isEmpty) return;
    final old = _facts[index];
    _facts[index] = MemoryFact(
      id: old.id,
      fact: clean,
      category: category ?? old.category,
      createdAt: old.createdAt,
    );
    await _persistFacts();
  }

  /// Sets how long facts and dialogue history are kept; 0 keeps them until
  /// the user deletes them. Shortening the period removes expired entries of
  /// the active profile, so callers must make this consequence visible.
  Future<void> setRetentionDays(int days) async {
    await init();
    _retentionDays = days < 0 ? 0 : days;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_retentionKey, _retentionDays);
    await purgeExpired();
    notifyListeners();
  }

  /// Removes active-profile entries older than the retention period.
  Future<void> purgeExpired() async {
    if (_retentionDays <= 0) return;
    final cutoff = DateTime.now().subtract(Duration(days: _retentionDays));
    final factCount = _facts.length;
    _facts.removeWhere((f) => f.createdAt.isBefore(cutoff));
    final historyCount = _persistedHistory.length;
    _persistedHistory.removeWhere((m) {
      final at = DateTime.tryParse(m['at'] ?? '');
      return at != null && at.isBefore(cutoff);
    });
    if (_facts.length != factCount) await _persistFacts();
    if (_persistedHistory.length != historyCount) await _persistHistory();
  }

  /// Technical counters only; never contains remembered or dialogue content.
  Map<String, Object> diagnosticCounters() => {
        'profileCount': _profiles.length,
        'factCount': _facts.length,
        'historyMessageCount': _persistedHistory.length,
        'retentionDays': _retentionDays,
      };
}

