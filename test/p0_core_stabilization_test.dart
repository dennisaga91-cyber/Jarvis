import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:private_agent/models/chat_message.dart';
import 'package:private_agent/models/task_history_entry.dart';
import 'package:private_agent/services/ai_service.dart';
import 'package:private_agent/services/audio_output_coordinator.dart';
import 'package:private_agent/services/crash_diagnostics_service.dart';
import 'package:private_agent/services/settings_service.dart';
import 'package:private_agent/services/task_executor.dart';
import 'package:private_agent/studio/capability_router.dart';
import 'package:private_agent/studio/module_registry.dart';
import 'package:shared_preferences/shared_preferences.dart';

int cloudAttempts = 0;

class _ForbidCloud extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) {
    final client = super.createHttpClient(context);
    client.connectionFactory = (uri, proxyHost, proxyPort) {
      cloudAttempts += 1;
      throw StateError('Cloud fallback blocked for $uri');
    };
    return client;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const onDeviceChannel = MethodChannel('com.privateagent/on_device_ai');
  const accessibilityChannel = MethodChannel('com.privateagent/accessibility');
  const crashChannel = MethodChannel('com.privateagent/crash_diagnostics');

  var generateCalls = 0;
  Object generateResult = 'Hallo.';
  final prompts = <String>[];

  setUp(() async {
    HttpOverrides.global = _ForbidCloud();
    cloudAttempts = 0;
    generateCalls = 0;
    generateResult = 'Hallo.';
    prompts.clear();
    SharedPreferences.setMockInitialValues({
      'ai_provider': 'on_device',
      'app_language': 'de',
      'agent_skills_enabled': false,
      'agent_step_delay_ms': 0,
      'voice_feedback': false,
      'ai_use_system_prompt': true,
    });
    SettingsService.instance.resetForTests();
    await SettingsService.instance.init();
    TaskExecutor.instance.resetForTests();
    ModuleRegistry.instance.resetForTests();
    CrashDiagnosticsService.instance.resetForTests();

    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(onDeviceChannel, (call) async {
      if (call.method == 'generate') {
        generateCalls += 1;
        final args = call.arguments as Map?;
        prompts.add(args?['message']?.toString() ?? '');
        if (generateResult is PlatformException) {
          throw generateResult as PlatformException;
        }
        return generateResult.toString();
      }
      if (call.method == 'status') {
        return <String, Object?>{
          'supportsVision': false,
          'supportsAudio': false,
          'selectedModelId': 'smollm2_360m',
          'modelState': 'idle',
          'engine': 'LiteRT-LM',
        };
      }
      if (call.method == 'unloadModel') {
        return <String, Object?>{'modelLoaded': false, 'modelState': 'idle'};
      }
      return null;
    });
    messenger.setMockMethodCallHandler(accessibilityChannel, (call) async {
      if (call.method == 'getAccessibilityStatus') {
        return <String, Object?>{
          'registered': true,
          'enabled': true,
          'connected': true,
          'serviceName': 'J.A.R.V.I.S. Screen Control',
          'checkedAt': 0,
          'lastError': null,
        };
      }
      return null;
    });
    messenger.setMockMethodCallHandler(crashChannel, (call) async {
      if (call.method == 'getProcessExitReasons') {
        return <Map<String, Object?>>[
          <String, Object?>{
            'reason': 5,
            'reasonName': 'CRASH_NATIVE',
            'timestamp': 1,
            'description': 'native abort',
          },
        ];
      }
      if (call.method == 'getLastNativeBreadcrumb') {
        return <String, Object?>{
          'lastStep': 'inference_started',
          'modelId': 'smollm2_360m',
          'runtime': 'LiteRT-LM',
        };
      }
      return null;
    });
  });

  tearDown(() {
    HttpOverrides.global = null;
  });

  test(
    '1 chat greeting uses on-device generate and stays off the cloud',
    () async {
      generateResult = 'Hallo.';
      await TaskExecutor.instance.sendChatMessage(
        'Hallo. Antworte bitte nur mit Hallo.',
      );
      expect(generateCalls, 1);
      expect(cloudAttempts, 0);
      expect(
        TaskExecutor.instance.logs.map((m) => m.text).join('\n'),
        contains('Hallo.'),
      );
    },
  );

  test('2 chat can answer ten sequential messages', () async {
    for (var i = 1; i <= 10; i++) {
      generateResult = 'Antwort $i';
      await TaskExecutor.instance.sendChatMessage('Nachricht $i');
    }
    expect(generateCalls, 10);
    expect(cloudAttempts, 0);
    expect(
      TaskExecutor.instance.logs.map((m) => m.text).join('\n'),
      contains('Antwort 10'),
    );
  });

  test('3 chat keeps a multi-part question on the local path', () async {
    generateResult = 'Teilantwort';
    await TaskExecutor.instance.sendChatMessage(
      'Erkläre kurz, was RAM ist und warum freier Speicher zählt.',
    );
    expect(generateCalls, 1);
    expect(prompts.single, contains('RAM'));
    expect(cloudAttempts, 0);
  });

  test('4 agent answers a simple question without planning loop', () async {
    generateResult = 'Quantenphysik beschreibt...';
    final status = await TaskExecutor.instance.executeTask(
      'Erkläre mir kurz Quantenphysik?',
    );
    expect(status, TaskStatus.success);
    expect(generateCalls, 1);
    expect(cloudAttempts, 0);
  });

  test('4b agent greetings hallo/hi do not require screen control', () async {
    generateResult = 'Hallo.';
    expect(await TaskExecutor.instance.executeTask('hallo'), TaskStatus.success);
    expect(await TaskExecutor.instance.executeTask('hi'), TaskStatus.success);
    expect(
      await TaskExecutor.instance.executeTask('kannst du auch deutsch'),
      TaskStatus.success,
    );
    expect(generateCalls, 3);
    expect(cloudAttempts, 0);
  });

  test('5 agent conversational success does not fall back to cloud', () async {
    generateResult = 'Erledigt erklärt.';
    final status = await TaskExecutor.instance.executeTask(
      'Was ist ein Neuron?',
    );
    expect(status, TaskStatus.success);
    expect(cloudAttempts, 0);
  });

  test('6 agent local failure does not loop or use the cloud', () async {
    generateResult = PlatformException(
      code: 'ON_DEVICE_AI_FAILED',
      message: 'skill failed',
    );
    final status = await TaskExecutor.instance.executeTask(
      'Was ist ein kaputter Skill?',
    );
    expect(status, TaskStatus.failed);
    expect(generateCalls, 1);
    expect(cloudAttempts, 0);
    expect(TaskExecutor.instance.isBusy, isFalse);
  });

  test('7 German remains the default language and voice', () {
    expect(SettingsService.instance.appLanguage, 'de');
    expect(SettingsService.instance.speechLocale, 'de-DE');
    expect(SettingsService.instance.jarvisVoice, 'de_male');
    expect(SettingsService.instance.jarvisNeuralVoice, 'de-DE-ConradNeural');
    expect(SettingsService.instance.useNeuralVoice, isFalse);
  });

  test('8 chat system prompt is German and does not require sir', () {
    final prompt = AiService.instance.buildChatSystemPrompt('Hallo');
    expect(prompt, contains('natural, fluent German'));
    expect(
      prompt.toLowerCase(),
      isNot(contains('address the operator respectfully as "sir"')),
    );
  });

  test('9 discovery does not steal ordinary German questions', () {
    final router = CapabilityRouter.instance;
    expect(
      router.resolve('Hallo. Antworte bitte nur mit Hallo.').isMatched,
      isFalse,
    );
    expect(router.resolve('Erkläre mir kurz Quantenphysik').isMatched, isFalse);
    expect(router.resolve('Welche Funktionen hast du?').isMatched, isTrue);
  });

  test('10 crash diagnostics explain a native process abort', () async {
    await CrashDiagnosticsService.instance.recordStep(
      step: 'inference_started',
      mode: 'chat',
      modelId: 'smollm2_360m',
    );
    await CrashDiagnosticsService.instance.evaluatePreviousProcessExit();
    expect(
      CrashDiagnosticsService.instance.startupExplanation,
      contains('CRASH_NATIVE'),
    );
    expect(
      CrashDiagnosticsService.instance.startupExplanation,
      contains('Prozessabbruch'),
    );
  });

  test(
    '11 audio coordinator issues unique request ids and can interrupt',
    () async {
      final first = AudioOutputCoordinator.instance.beginRequest();
      final second = AudioOutputCoordinator.instance.beginRequest();
      expect(first, isNot(second));
      expect(AudioOutputCoordinator.instance.isCurrent(first), isFalse);
      expect(AudioOutputCoordinator.instance.isCurrent(second), isTrue);
      await AudioOutputCoordinator.instance.interrupt();
      expect(AudioOutputCoordinator.instance.activeRequestId, isNull);
    },
  );

  test('12 mode switch persists chat, agent and jarvis', () async {
    await SettingsService.instance.setAppMode(AppMode.chat);
    expect(SettingsService.instance.appMode, AppMode.chat);
    await SettingsService.instance.setAppMode(AppMode.agent);
    expect(SettingsService.instance.appMode, AppMode.agent);
    await SettingsService.instance.setAppMode(AppMode.jarvis);
    expect(SettingsService.instance.appMode, AppMode.jarvis);
  });

  test(
    '13 on-device status reports LiteRT-LM without cloud fallback',
    () async {
      final status = await AiService.instance.getOnDeviceStatus();
      expect(status['engine'], 'LiteRT-LM');
      expect(status['selectedModelId'], 'smollm2_360m');
      expect(cloudAttempts, 0);
    },
  );

  test('14 failed local chat stays local', () async {
    generateResult = PlatformException(code: 'ON_DEVICE_OOM', message: 'OOM');
    await TaskExecutor.instance.sendChatMessage('Hallo');
    expect(cloudAttempts, 0);
    expect(
      TaskExecutor.instance.logs.any((m) => m.role == ChatRole.error),
      isTrue,
    );
  });
}
