import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:private_agent/services/settings_service.dart';
import 'package:private_agent/services/task_executor.dart';
import 'package:private_agent/studio/module_registry.dart';
import 'package:private_agent/studio/studio_assistant_bridge.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/localized_app.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(installPlatformChannelMocks);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    SettingsService.instance.resetForTests();
    await SettingsService.instance.init();
    ModuleRegistry.instance.resetForTests();
    TaskExecutor.instance.resetForTests();
  });

  test(
    'bridge returns null for unmatched commands so chat can continue',
    () async {
      final result = await StudioAssistantBridge.tryHandle(
        'Wie spät ist es in Berlin?',
        navigate: false,
      );
      expect(result, isNull);
    },
  );

  test(
    'bridge returns honest planned replies without navigation targets',
    () async {
      final result = await StudioAssistantBridge.tryHandle(
        'Öffne Synapse',
        navigate: false,
      );
      expect(result, isNotNull);
      expect(result!.reply, contains('Geplant'));
      expect(result.resolution.routeId, isNull);
    },
  );

  test(
    'chat mode answers discovery from the registry without an LLM call',
    () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('com.privateagent/on_device_ai'),
            (call) async {
              fail(
                'Studio discovery must not call on-device inference: ${call.method}',
              );
            },
          );

      await TaskExecutor.instance.sendChatMessage('Welche Funktionen hast du?');

      final texts = TaskExecutor.instance.logs.map((m) => m.text).join('\n');
      expect(texts, contains('Welche Funktionen hast du?'));
      expect(texts, contains('Modul-Registry'));
      expect(texts, contains('Geplant'));
      expect(texts, contains('Studio Home'));
    },
  );
}
