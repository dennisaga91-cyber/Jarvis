import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:private_agent/services/conversational_memory_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('profiles are separated, facts editable, retention purges old entries',
      () async {
    final old = DateTime.now().subtract(const Duration(days: 100));
    SharedPreferences.setMockInitialValues({
      'jarvis_memory_facts_v1': jsonEncode([
        {
          'id': 'legacy',
          'fact': 'Legacy fact',
          'category': 'personal',
          'createdAt': old.toIso8601String(),
        },
      ]),
    });
    final memory = ConversationalMemoryService.instance;
    await memory.init();
    // Existing installations keep their data in the default profile.
    expect(memory.facts.single.fact, 'Legacy fact');

    final other = await memory.createProfile('Guest');
    await memory.switchProfile(other);
    expect(memory.facts, isEmpty);
    final added = await memory.addFact('Guest fact');
    await memory.updateFact(added.id, 'Edited guest fact');
    expect(memory.facts.single.fact, 'Edited guest fact');

    await memory.switchProfile(ConversationalMemoryService.defaultProfileId);
    expect(memory.facts.single.fact, 'Legacy fact');

    await memory.setRetentionDays(30);
    expect(memory.facts, isEmpty);

    await memory.switchProfile(other);
    expect(memory.facts.single.fact, 'Edited guest fact');
    expect(memory.diagnosticCounters().toString(), isNot(contains('guest')));
  });
}
