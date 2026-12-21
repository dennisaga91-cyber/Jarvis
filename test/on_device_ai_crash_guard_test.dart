import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:private_agent/models/chat_message.dart';
import 'package:private_agent/models/task_history_entry.dart';
import 'package:private_agent/services/settings_service.dart';
import 'package:private_agent/services/task_executor.dart';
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

  Object? generateResult = '';
  Completer<String>? generateGate;
  var generateCalls = 0;

  setUp(() async {
    HttpOverrides.global = _ForbidCloud();
    cloudAttempts = 0;
    generateCalls = 0;
    generateGate = null;
    generateResult = '';
    SharedPreferences.setMockInitialValues({
      'ai_provider': 'on_device',
      'agent_skills_enabled': false,
      'agent_step_delay_ms': 0,
      'agent_max_steps': 3,
      'voice_feedback': false,
      'ai_use_system_prompt': true,
    });
    SettingsService.instance.resetForTests();
    await SettingsService.instance.init();
    TaskExecutor.instance.resetForTests();

    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(onDeviceChannel, (call) async {
      if (call.method == 'generate') {
        generateCalls += 1;
        final gate = generateGate;
        if (gate != null) return gate.future;
        final result = generateResult;
        if (result is PlatformException) throw result;
        return result?.toString() ?? '';
      }
      if (call.method == 'cancelGeneration') return false;
      if (call.method == 'status') {
        return <String, Object?>{
          'supportsVision': false,
          'supportsAudio': false,
          'selectedModelId': 'gemma4_e4b',
        };
      }
      return null;
    });
    messenger.setMockMethodCallHandler(accessibilityChannel, (call) async {
      switch (call.method) {
        case 'getAccessibilityStatus':
          return <String, Object?>{
            'registered': true,
            'enabled': true,
            'connected': true,
            'serviceName': 'J.A.R.V.I.S. Screen Control',
            'checkedAt': 0,
          };
        case 'dumpScreen':
          return <Map<String, Object?>>[
            {
              'index': 0,
              'text': 'Weather',
              'contentDescription': '',
              'className': 'android.widget.TextView',
              'viewId': 'weather',
              'isClickable': false,
              'isEnabled': true,
              'left': 0,
              'top': 0,
              'right': 20,
              'bottom': 20,
              'centerX': 10,
              'centerY': 10,
            },
          ];
        default:
          return null;
      }
    });
  });

  tearDown(() {
    HttpOverrides.global = null;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(onDeviceChannel, null);
    messenger.setMockMethodCallHandler(accessibilityChannel, null);
  });

  Future<void> expectChatFailure(PlatformException error) async {
    generateResult = error;
    await TaskExecutor.instance.sendChatMessage('Wie ist das Wetter?');
    final executor = TaskExecutor.instance;
    expect(executor.isChatBusy, isFalse);
    expect(executor.isBusy, isFalse);
    expect(generateCalls, 1);
    expect(cloudAttempts, 0);
    expect(SettingsService.instance.provider, 'on_device');
    final errors = executor.logs.where(
      (message) => message.role == ChatRole.error,
    );
    expect(errors, isNotEmpty);
    final text = errors.map((message) => message.text).join('\n');
    expect(text, contains(error.code));
    if ((error.message ?? '').isNotEmpty) {
      expect(text, contains(error.message));
    } else {
      expect(text, contains('Gemma 4 E2B'));
      expect(text, contains('SmolLM2 360M'));
      expect(text, contains('Cloud-Modell'));
    }
  }

  Future<void> expectAgentFailure(PlatformException error) async {
    generateResult = error;
    final status = await TaskExecutor.instance.executeTask('read the weather');
    final executor = TaskExecutor.instance;
    expect(status, TaskStatus.failed);
    expect(executor.isBusy, isFalse);
    expect(executor.isChatBusy, isFalse);
    expect(executor.state, ExecutorState.idle);
    expect(generateCalls, 1);
    expect(cloudAttempts, 0);
    expect(SettingsService.instance.provider, 'on_device');
    final text = executor.logs
        .where((message) => message.role == ChatRole.error)
        .map((message) => message.text)
        .join('\n');
    expect(text, contains(error.code));
    if ((error.message ?? '').isNotEmpty) {
      expect(text, contains(error.message));
    } else {
      expect(text, contains('Cloud-Modell'));
    }
  }

  for (final code in const [
    'ON_DEVICE_INSUFFICIENT_RAM',
    'ON_DEVICE_OOM',
    'ON_DEVICE_AI_FAILED',
  ]) {
    test('chat reports $code, resets busy, and stays off the cloud', () async {
      await expectChatFailure(
        PlatformException(code: code, message: 'Lokal gestoppt $code'),
      );
    });

    test(
      'agent reports $code, resets running, and stays off the cloud',
      () async {
        await expectAgentFailure(
          PlatformException(code: code, message: 'Lokal gestoppt $code'),
        );
      },
    );
  }

  test('chat reports a platform exception without a native message', () async {
    await expectChatFailure(
      PlatformException(code: 'ON_DEVICE_INSUFFICIENT_RAM'),
    );
  });

  test(
    'agent reports a generic platform exception without cloud fallback',
    () async {
      await expectAgentFailure(
        PlatformException(code: 'ENGINE_BROKEN', message: 'native init failed'),
      );
    },
  );

  test('a second chat message does not start parallel inference', () async {
    final gate = Completer<String>();
    generateGate = gate;
    final first = TaskExecutor.instance.sendChatMessage('erste Frage');
    await pumpEventQueue();
    expect(TaskExecutor.instance.isChatBusy, isTrue);
    await TaskExecutor.instance.sendChatMessage('zweite Frage');
    expect(generateCalls, 1);
    expect(TaskExecutor.instance.isChatBusy, isTrue);
    expect(cloudAttempts, 0);
    gate.complete('Kurze Antwort.');
    await first;
    expect(TaskExecutor.instance.isChatBusy, isFalse);
    expect(TaskExecutor.instance.isBusy, isFalse);
    expect(generateCalls, 1);
  });

  test('agent does not start while a chat reply is running', () async {
    final gate = Completer<String>();
    generateGate = gate;
    final chat = TaskExecutor.instance.sendChatMessage('erste Frage');
    await pumpEventQueue();
    expect(TaskExecutor.instance.isChatBusy, isTrue);
    final status = await TaskExecutor.instance.executeTask('read the weather');
    expect(status, TaskStatus.failed);
    expect(generateCalls, 1);
    expect(cloudAttempts, 0);
    expect(TaskExecutor.instance.isBusy, isFalse);
    expect(TaskExecutor.instance.isChatBusy, isTrue);
    expect(
      TaskExecutor.instance.logs.map((message) => message.text).join('\n'),
      contains('chat reply is still running'),
    );
    gate.complete('Kurze Antwort.');
    await chat;
    expect(TaskExecutor.instance.isChatBusy, isFalse);
    expect(TaskExecutor.instance.state, ExecutorState.idle);
  });

  test('chat can run again after an on-device failure', () async {
    generateResult = PlatformException(
      code: 'ON_DEVICE_OOM',
      message: 'Lokal gestoppt ON_DEVICE_OOM',
    );
    await TaskExecutor.instance.sendChatMessage('erste Frage');
    expect(TaskExecutor.instance.isChatBusy, isFalse);
    generateResult = 'Zweite Antwort.';
    await TaskExecutor.instance.sendChatMessage('zweite Frage');
    expect(TaskExecutor.instance.isChatBusy, isFalse);
    expect(generateCalls, 2);
    expect(cloudAttempts, 0);
    expect(
      TaskExecutor.instance.logs.map((message) => message.text).join('\n'),
      contains('Zweite Antwort.'),
    );
  });
}
