import 'package:flutter_test/flutter_test.dart';
import 'package:private_agent/services/hermes_evolution_service.dart';
import 'package:private_agent/services/personality_service.dart';
import 'package:private_agent/services/task_executor.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'shipped persona defaults are German, direct, and not a British butler',
    () {
      final soul = HermesEvolutionService.defaultSoulMd;
      final user = HermesEvolutionService.defaultUserMd;
      final agent = HermesEvolutionService.defaultAgentMd;

      expect(soul, contains('own character'));
      expect(soul.toLowerCase(), isNot(contains('british')));
      expect(soul, contains('Never use "Sir" or "sir"'));
      expect(soul, contains('Abuzar'));
      expect(soul, contains('Dennis Sabri Aga'));
      expect(user, contains('German'));
      expect(user, isNot(contains('English (UK/US)')));
      expect(user, contains('No "Sir"'));
      expect(agent, contains('MNN'));
      expect(agent, contains('Ollama is not a silent local fallback'));
      expect(agent, isNot(contains('Degrades gracefully to offline Ollama')));
    },
  );

  test('plain questions stay conversational and device commands do not', () {
    expect(TaskExecutor.isConversationalTurn('Wie spät ist es?'), isTrue);
    expect(TaskExecutor.isConversationalTurn('Hallo Jarvis'), isTrue);
    expect(TaskExecutor.isConversationalTurn('hi'), isTrue);
    expect(TaskExecutor.isConversationalTurn('Hi Jarvis'), isTrue);
    expect(TaskExecutor.isConversationalTurn('Was ist ein Compiler?'), isTrue);
    expect(
      TaskExecutor.isConversationalTurn('Öffne die Einstellungen'),
      isFalse,
    );
    expect(TaskExecutor.isConversationalTurn('Installiere WhatsApp'), isFalse);
  });

  test('JARVIS persona prompt does not require sir or British formality', () {
    final prompt = PersonalityService.instance.buildPersonaPrompt('Hallo');
    expect(prompt.toLowerCase(), isNot(contains('british english')));
    expect(prompt.toLowerCase(), isNot(contains('essentially, sir')));
    expect(prompt.toLowerCase(), isNot(contains('at your service, sir')));
    expect(prompt, contains('Never address the user as "Sir"'));
    expect(prompt, contains('Abuzar'));
  });

  test('old British Hermes defaults are replaced on init', () async {
    SharedPreferences.setMockInitialValues({
      'hermes_soul_md_v1':
          'Archetype: Elite British AI companion. Address the operator respectfully as "sir".',
      'hermes_user_md_v1':
          'Primary Language**: English (UK/US). Salutation**: "sir".',
      'hermes_agent_md_v1':
          'Failsafe fallback: Degrades gracefully to offline Ollama.',
    });
    final hermes = HermesEvolutionService.instance;
    await hermes.init();
    expect(hermes.soulMd, HermesEvolutionService.defaultSoulMd);
    expect(hermes.userMd, HermesEvolutionService.defaultUserMd);
    expect(hermes.agentMd, HermesEvolutionService.defaultAgentMd);
  });
}
