import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:private_agent/screens/settings/settings_screen.dart';
import 'package:private_agent/screens/studio/studio_home_screen.dart';
import 'package:private_agent/services/settings_service.dart';
import 'package:private_agent/studio/module_registry.dart';
import 'package:private_agent/studio/studio_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/localized_app.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    installPlatformChannelMocks();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('com.privateagent/security'),
          (call) async {
            switch (call.method) {
              case 'readSecret':
                return null;
              case 'writeSecret':
              case 'deleteSecret':
                return true;
              default:
                return null;
            }
          },
        );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('com.privateagent/on_device_ai'),
          (call) async {
            if (call.method == 'status') {
              return <String, Object>{
                'selectedModelId': 'gemma4_e4b',
                'recommendedModelId': 'gemma4_e4b',
                'deviceProfileName': 'test',
                'deviceRamMb': 12288,
                'supportsVision': true,
                'supportsAudio': true,
                'modelName': 'Gemma 4 E4B',
                'modelInstalled': true,
                'modelLoaded': false,
                'backend': 'not loaded',
                'modelOptions': <Map<String, Object>>[],
              };
            }
            return null;
          },
        );
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    SettingsService.instance.resetForTests();
    await SettingsService.instance.init();
    ModuleRegistry.instance.resetForTests();
  });

  testWidgets(
    'Studio Home shows registry modules, planned badges, credit and no fake launches',
    (tester) async {
      await tester.pumpWidget(localizedTestApp(const StudioHomeScreen()));
      await tester.pumpAndSettle();

      expect(find.text('JARVIS Studio'), findsOneWidget);
      expect(find.text('Studio Home & Modul-Übersicht'), findsOneWidget);
      expect(find.text('by Dennis Sabri Aga'), findsOneWidget);
      expect(find.text('Sir'), findsNothing);
      expect(find.text('sir'), findsNothing);

      expect(find.text('Chat'), findsWidgets);
      expect(find.text('Agent'), findsWidgets);
      expect(find.text('Sprache & TTS'), findsWidgets);
      expect(find.text('Einstellungen'), findsWidgets);
      expect(find.text('Diagnose'), findsWidgets);

      final snapshot = ModuleRegistry.instance.snapshot();
      for (final module in snapshot.modules) {
        final card = find.byKey(Key('studio-module-${module.id}'));
        await tester.scrollUntilVisible(
          card,
          300,
          scrollable: find.byType(Scrollable).first,
        );
        expect(card, findsOneWidget);
        expect(
          find.descendant(of: card, matching: find.text(module.name)),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: card,
            matching: find.text(module.status.germanLabel),
          ),
          findsOneWidget,
        );
        if (module.isExecutable) {
          expect(find.byKey(Key('studio-open-${module.id}')), findsOneWidget);
        } else {
          expect(find.byKey(Key('studio-open-${module.id}')), findsNothing);
          expect(
            find.descendant(of: card, matching: find.text('Öffnen')),
            findsNothing,
          );
        }
      }

      final synapseCard = find.byKey(
        const Key('studio-module-synapse_chronos'),
      );
      await tester.scrollUntilVisible(
        synapseCard,
        -300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(synapseCard);
      await tester.pumpAndSettle();
      await tester.tap(synapseCard);
      await tester.pumpAndSettle();

      expect(
        find.text(
          'Dieses Modul ist geplant und in dieser Preview nicht startbar.',
        ),
        findsOneWidget,
      );
      expect(find.text('Schließen'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Öffnen'), findsNothing);
      expect(find.text('Starten'), findsNothing);
      expect(find.text('Ausführen'), findsNothing);
    },
  );

  testWidgets('available Chat action is a real navigation target', (
    tester,
  ) async {
    await tester.pumpWidget(localizedTestApp(const StudioHomeScreen()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Einstellungen'));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.byKey(const Key('studio-open-jarvis_chat')),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byKey(const Key('studio-open-jarvis_chat')), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const Key('studio-open-studio_home')),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byKey(const Key('studio-open-studio_home')), findsOneWidget);
  });
}
