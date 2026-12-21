import 'package:flutter_test/flutter_test.dart';
import 'package:private_agent/studio/capability_router.dart';
import 'package:private_agent/studio/module_registry.dart';
import 'package:private_agent/studio/studio_catalog.dart';
import 'package:private_agent/studio/studio_models.dart';

void main() {
  setUp(() {
    ModuleRegistry.instance.resetForTests();
  });

  group('ModuleRegistry', () {
    test('registers the honest Day-1 catalog', () {
      final snapshot = ModuleRegistry.instance.snapshot();
      final ids = snapshot.modules.map((m) => m.id).toSet();

      expect(
        ids,
        containsAll(<String>[
          'jarvis_chat',
          'jarvis_agent',
          'jarvis_audio_tts',
          'jarvis_local_ai_diagnostics',
          'studio_home',
          'synapse_chronos',
          'knowledge_kompendium',
          'dsa_hub_author',
          'mediaforge',
          'soulmonsters_studio',
        ]),
      );

      expect(
        ModuleRegistry.instance.lookup('studio_home')!.status,
        ModuleStatus.available,
      );
      expect(
        ModuleRegistry.instance.lookup('jarvis_chat')!.status,
        ModuleStatus.available,
      );
      expect(
        ModuleRegistry.instance.lookup('jarvis_chat')!.validationState,
        ValidationState.implementedDeviceTestOpen,
      );
      expect(
        ModuleRegistry.instance.lookup('jarvis_agent')!.validationState,
        ValidationState.implementedDeviceTestOpen,
      );
      expect(
        ModuleRegistry.instance.lookup('jarvis_audio_tts')!.validationState,
        ValidationState.implementedDeviceTestOpen,
      );
      expect(
        ModuleRegistry.instance
            .lookup('jarvis_local_ai_diagnostics')!
            .validationState,
        ValidationState.implementedDeviceTestOpen,
      );
      expect(
        ModuleRegistry.instance.lookup('studio_home')!.validationState,
        ValidationState.widgetTestedLayoutOpen,
      );
      expect(
        ModuleRegistry.instance.lookup('jarvis_chat')!.deviceValidated,
        isFalse,
      );
      expect(
        ModuleRegistry.instance.lookup('synapse_chronos')!.validationState,
        ValidationState.planned,
      );
      expect(
        ModuleRegistry.instance.lookup('synapse_chronos')!.status,
        ModuleStatus.planned,
      );
      expect(
        ModuleRegistry.instance.lookup('knowledge_kompendium')!.status,
        ModuleStatus.planned,
      );
      expect(
        ModuleRegistry.instance.lookup('dsa_hub_author')!.status,
        ModuleStatus.planned,
      );
      expect(
        ModuleRegistry.instance.lookup('mediaforge')!.status,
        ModuleStatus.planned,
      );
      expect(
        ModuleRegistry.instance.lookup('soulmonsters_studio')!.status,
        ModuleStatus.planned,
      );

      expect(
        ModuleRegistry.instance
            .lookup('synapse_chronos')!
            .accessRequirements
            .dataScope,
        DataScope.privateProfile,
      );
      expect(
        ModuleRegistry.instance
            .lookup('knowledge_kompendium')!
            .accessRequirements
            .dataScope,
        DataScope.publicApproved,
      );
      expect(
        ModuleRegistry.instance
            .lookup('dsa_hub_author')!
            .accessRequirements
            .dataScope,
        DataScope.privateAuthor,
      );
      expect(
        ModuleRegistry.instance
            .lookup('mediaforge')!
            .accessRequirements
            .dataScope,
        DataScope.deviceLocal,
      );
    });

    test('lookup returns registered modules and rejects duplicates', () {
      final registry = ModuleRegistry.instance;
      expect(registry.lookup('studio_home')?.name, 'Studio Home');
      expect(registry.lookup('missing_module'), isNull);

      expect(
        () => registry.register(registry.lookup('studio_home')!),
        throwsStateError,
      );
    });

    test('capability lookup stays attached to the owning module', () {
      final capability = ModuleRegistry.instance.capabilityById('studio.open');
      expect(capability, isNotNull);
      expect(capability!.status, ModuleStatus.available);
      expect(
        ModuleRegistry.instance.moduleForCapability('synapse.profile.open')?.id,
        'synapse_chronos',
      );
    });

    test('UI and chat discovery read the same live snapshot', () {
      final snapshot = ModuleRegistry.instance.snapshot();
      final summary = CapabilityRouter.instance.buildDiscoverySummary(snapshot);

      for (final module in snapshot.modules) {
        expect(summary, contains(module.name));
        expect(summary, contains(module.honestStatusLabel));
      }
      expect(summary, contains('Implementiert · Gerätetest offen'));
      expect(summary, contains('Widget-getestet · Layouttest offen'));
      expect(summary, contains('Geplant'));
      expect(summary, isNot(contains('Gerätegeprüft')));
      expect(
        snapshot.availableModules.map((m) => m.id),
        contains('studio_home'),
      );
      expect(snapshot.plannedModules.map((m) => m.id), contains('mediaforge'));
    });

    test(
      'Day-2 update hook can change a registered module without a second catalog',
      () {
        final current = ModuleRegistry.instance.lookup('synapse_chronos')!;
        ModuleRegistry.instance.updateModule(
          current.copyWith(status: ModuleStatus.preview),
        );
        expect(
          ModuleRegistry.instance.lookup('synapse_chronos')!.status,
          ModuleStatus.preview,
        );
        ModuleRegistry.instance.resetForTests();
        expect(
          ModuleRegistry.instance.lookup('synapse_chronos')!.status,
          ModuleStatus.planned,
        );
      },
    );

    test('default catalog entries expose German descriptions', () {
      for (final module in buildDayOneStudioCatalog()) {
        expect(module.description, isNotEmpty);
        expect(module.capabilities, isNotEmpty);
        for (final capability in module.capabilities) {
          expect(capability.id, isNotEmpty);
          expect(capability.label, isNotEmpty);
          expect(capability.triggerIntents, isNotEmpty);
        }
      }
    });
  });
}
