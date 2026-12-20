import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:private_agent/app.dart';
import 'package:private_agent/models/skill.dart';
import 'package:private_agent/models/task_step.dart';
import 'package:private_agent/screens/settings/settings_screen.dart';
import 'package:private_agent/services/jarvis_tools_service.dart';
import 'package:private_agent/services/settings_service.dart';
import 'package:private_agent/services/voice_service.dart';
import 'package:private_agent/services/workflow_service.dart';

final Map<String, String> _secureStorageValues = <String, String>{};

void _installSecureStorageMock() {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
    const MethodChannel('com.privateagent/security'),
    (MethodCall call) async {
      final arguments = call.arguments as Map<dynamic, dynamic>? ?? const {};
      final key = arguments['key']?.toString() ?? '';
      switch (call.method) {
        case 'readSecret':
          return _secureStorageValues[key];
        case 'writeSecret':
          _secureStorageValues[key] = arguments['value']?.toString() ?? '';
          return true;
        case 'deleteSecret':
          _secureStorageValues.remove(key);
          return true;
        default:
          throw MissingPluginException(
            'No secure-storage mock for ${call.method}.',
          );
      }
    },
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_installSecureStorageMock);
  setUp(() async {
    _secureStorageValues.clear();
    SharedPreferences.setMockInitialValues({});
    SettingsService.instance.resetForTests();
  });
  group('TaskStep parsing', () {
    test('parses a plain JSON object', () {
      final step = TaskStep.tryParse(
        '{"action":"click_text","params":{"text":"Search"},'
        '"reasoning":"tap search","is_complete":false}',
      );
      expect(step, isNotNull);
      expect(step!.action, TaskStep.actionClickText);
      expect(step.stringParam('text'), 'Search');
      expect(step.isComplete, isFalse);
    });

    test('parses JSON wrapped in markdown fences with prose around it', () {
      final step = TaskStep.tryParse(
        'Here is my decision:\n```json\n{"action":"scroll",'
        '"params":{"direction":"down"},"is_complete":false}\n```\nDone.',
      );
      expect(step, isNotNull);
      expect(step!.action, TaskStep.actionScroll);
      expect(step.stringParam('direction'), 'down');
    });

    test('parses done action with is_complete', () {
      final step = TaskStep.tryParse('{"action":"done","is_complete":true}');
      expect(step, isNotNull);
      expect(step!.isComplete, isTrue);
    });

    test('rejects non-JSON and unknown actions', () {
      expect(TaskStep.tryParse('I cannot help with that'), isNull);
      expect(TaskStep.tryParse('{"action":"explode"}'), isNull);
    });
  });

  group('Skill matching', () {
    test('normalize collapses whitespace and case', () {
      expect(Skill.normalize('  Open   YouTube '), 'open youtube');
    });

    test('similarity rewards shared tokens', () {
      expect(Skill.similarity('open youtube', 'open youtube'), 1.0);
      expect(
        Skill.similarity(
          'open youtube and play lofi',
          'open youtube and play jazz',
        ),
        greaterThan(0.5),
      );
      expect(Skill.similarity('open youtube', 'call mom'), 0.0);
    });
  });

  group('SettingsService', () {
    test('persists AI settings', () async {
      SharedPreferences.setMockInitialValues({});
      final settings = SettingsService.instance;
      await settings.init();

      await settings.setProvider('openrouter_free');
      expect(settings.provider, 'openrouter_free');
      expect(settings.baseUrl, 'https://openrouter.ai/api/v1');

      await settings.setMaxSteps(25);
      expect(settings.maxSteps, 25);

      await settings.setThemeMode(ThemeMode.dark);
      expect(settings.themeMode, ThemeMode.dark);

      await settings.setApiKey('test-api-key');
      expect(settings.apiKey, 'test-api-key');
      final preferences = await SharedPreferences.getInstance();
      expect(preferences.getString('ai_api_key'), isNull);
      expect(_secureStorageValues['ai_api_key_openrouter_free'], 'test-api-key');

      await settings.setConfirmRiskyActions(false);
      expect(settings.confirmRiskyActions, isTrue);
    });

    test('persists the interaction mode, defaulting to agent', () async {
      SharedPreferences.setMockInitialValues({});
      final settings = SettingsService.instance;
      await settings.init();

      expect(settings.appMode, AppMode.agent);

      await settings.setAppMode(AppMode.chat);
      expect(settings.appMode, AppMode.chat);

      await settings.setAppMode(AppMode.jarvis);
      expect(settings.appMode, AppMode.jarvis);

      await settings.setAppMode(AppMode.agent);
      expect(settings.appMode, AppMode.agent);
    });

    test('backward compatibility migrates saved genie to agent', () async {
      SharedPreferences.setMockInitialValues({'ui_app_mode': 'genie'});
      final settings = SettingsService.instance;
      await settings.init();

      expect(settings.appMode, AppMode.agent);
    });
  });

  testWidgets('app boots into onboarding on first run', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await SettingsService.instance.init();

    await tester.pumpWidget(const PrivateAgentApp());
    await tester.pumpAndSettle();

    expect(find.text('Meet J.A.R.V.I.S.'), findsOneWidget);
    expect(find.text('Continue'), findsOneWidget);
  });

  testWidgets('custom Ollama model survives unrelated settings changes', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final settings = SettingsService.instance;
    await settings.init();

    await tester.pumpWidget(const MaterialApp(home: SettingsScreen()));
    await tester.pumpAndSettle();

    // Select the Ollama provider chip (fills the default model).
    await tester.tap(find.text('Ollama · local server'));
    await tester.pumpAndSettle();
    expect(find.text('llama3.2'), findsOneWidget);

    // Type a custom model name into the Model field.
    await tester.enterText(
      find.widgetWithText(TextField, 'Model'),
      'qwen2.5:7b',
    );

    // Change an unrelated setting — this used to reset the Model field
    // back to the provider default. The settings page is a long ListView, so
    // explicitly scroll each target into the viewport before interacting.
    final systemPromptToggle = find.text('Send system prompt');
    await tester.ensureVisible(systemPromptToggle);
    await tester.pumpAndSettle();
    await tester.tap(systemPromptToggle);
    await tester.pumpAndSettle();

    final modelField = tester.widget<TextField>(
      find.widgetWithText(TextField, 'Model'),
    );
    expect(modelField.controller!.text, 'qwen2.5:7b');

    // Saving persists the custom model, not the default.
    final saveButton = find.text('Save changes');
    await tester.ensureVisible(saveButton);
    await tester.pumpAndSettle();
    await tester.tap(saveButton);
    await tester.pumpAndSettle();
    expect(settings.model, 'qwen2.5:7b');
  });

  group('JARVIS & Hermes Workflow tests', () {
    test('WorkflowService matches study, sleep, and cinema protocols', () async {
      SharedPreferences.setMockInitialValues({});
      final workflows = WorkflowService.instance;
      await workflows.init();

      final studyMatch = workflows.findMatch('Jarvis I have to study for exams');
      expect(studyMatch, isNotNull);
      expect(studyMatch!.id, 'study');
      expect(studyMatch.brightness, 0.45);
      expect(studyMatch.volume, 0.0);

      final nightMatch = workflows.findMatch('going to sleep now goodnight');
      expect(nightMatch, isNotNull);
      expect(nightMatch!.id, 'night');
      expect(nightMatch.brightness, 0.05);

      final cinemaMatch = workflows.findMatch('let us watch a movie in cinema mode');
      expect(cinemaMatch, isNotNull);
      expect(cinemaMatch!.id, 'cinema');
      expect(cinemaMatch.volume, 0.70);
    });

    test('SettingsService persists JARVIS configuration', () async {
      SharedPreferences.setMockInitialValues({});
      final settings = SettingsService.instance;
      await settings.init();

      expect(settings.jarvisAlwaysOn, isTrue);
      expect(settings.provider, 'on_device');
      expect(settings.model, 'device-auto');
      expect(settings.localFirstPrivacyMode, isTrue);
      expect(settings.jarvisVoice, 'paul');
      expect(settings.jarvisNeuralVoice, 'en-GB-RyanNeural');
      // The integrated on-device provider defaults to local/offline speech
      // and therefore must not enable remote Neural Voice by default.
      expect(settings.provider, 'on_device');
      expect(settings.useNeuralVoice, isFalse);
      expect(settings.jarvisWorkflowsEnabled, isTrue);

      await settings.setProvider('deepseek');
      expect(settings.localFirstPrivacyMode, isFalse);
      await settings.setProvider('on_device');
      expect(settings.localFirstPrivacyMode, isTrue);

      await settings.setJarvisAlwaysOn(false);
      await settings.setJarvisVoice('friday');
      await settings.setJarvisNeuralVoice('en-US-GuyNeural');
      await settings.setUseNeuralVoice(false);
      await settings.setJarvisWorkflowsEnabled(false);

      expect(settings.jarvisAlwaysOn, isFalse);
      expect(settings.jarvisVoice, 'friday');
      expect(settings.jarvisNeuralVoice, 'en-US-GuyNeural');
      expect(settings.useNeuralVoice, isFalse);
      expect(settings.jarvisWorkflowsEnabled, isFalse);
    });

    test('JarvisToolsService formats temporal diagnostics', () {
      final dt = JarvisToolsService.instance.getCurrentDateTime();
      expect(dt, isNotEmpty);
      expect(dt.contains(DateTime.now().year.toString()), isTrue);
    });

    test('VoiceService sanitizes J.A.R.V.I.S. into natural spoken Jarvis', () {
      final voice = VoiceService.instance;
      expect(voice.sanitizeForSpeech('I am J.A.R.V.I.S., sir.'), 'I am Jarvis, sir.');
      expect(voice.sanitizeForSpeech('Hello J.A.R.V.I.S'), 'Hello Jarvis');
      expect(voice.sanitizeForSpeech('Welcome to JARVIS mode'), 'Welcome to Jarvis mode');
    });
  });
}
