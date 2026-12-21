import 'package:flutter_test/flutter_test.dart';
import 'package:private_agent/studio/capability_router.dart';
import 'package:private_agent/studio/module_registry.dart';
import 'package:private_agent/studio/studio_catalog.dart';
import 'package:private_agent/studio/studio_models.dart';

void main() {
  late CapabilityRouter router;

  setUp(() {
    ModuleRegistry.instance.resetForTests();
    router = CapabilityRouter.instance;
  });

  group('CapabilityRouter discovery', () {
    test('answers German discovery queries from the live registry', () {
      for (final query in <String>[
        'Welche Funktionen hast du?',
        'Was kannst du?',
        'Welche Module gibt es?',
      ]) {
        final result = router.resolve(query);
        expect(result.kind, CapabilityResolutionKind.discovery, reason: query);
        expect(result.spokenGerman, contains('Modul-Registry'));
        expect(result.spokenGerman, contains('Chat'));
        expect(result.spokenGerman, contains('Studio Home'));
        expect(result.spokenGerman, contains('Synapse / Chronos-Matrix'));
        expect(result.spokenGerman, contains('Geplant'));
        expect(
          result.spokenGerman,
          contains('Implementiert · Gerätetest offen'),
        );
        expect(
          result.spokenGerman,
          contains('Widget-getestet · Layouttest offen'),
        );
        expect(result.spokenGerman, isNot(contains('Gerätegeprüft')));
      }
    });

    test('answers basic English discovery queries', () {
      final result = router.resolve('What can you do?');
      expect(result.kind, CapabilityResolutionKind.discovery);
      expect(result.spokenGerman, contains('Knowledge Center / Kompendium'));
    });
  });

  group('CapabilityRouter available commands', () {
    test('routes available studio and chat commands', () {
      final studio = router.resolve('Öffne Studio');
      expect(studio.kind, CapabilityResolutionKind.available);
      expect(studio.routeId, StudioRouteIds.studioHome);
      expect(studio.isExecutable, isTrue);

      final chat = router.resolve('Öffne Chat');
      expect(chat.kind, CapabilityResolutionKind.available);
      expect(chat.routeId, StudioRouteIds.chat);

      final settings = router.resolve('Öffne Einstellungen');
      expect(settings.kind, CapabilityResolutionKind.available);
      expect(settings.routeId, StudioRouteIds.settings);

      final english = router.resolve('Open studio');
      expect(english.kind, CapabilityResolutionKind.available);
      expect(english.module?.id, 'studio_home');
    });
  });

  group('CapabilityRouter planned honesty', () {
    test('never treats planned modules as executable', () {
      final synapse = router.resolve('Öffne Synapse');
      expect(synapse.kind, CapabilityResolutionKind.planned);
      expect(synapse.isExecutable, isFalse);
      expect(synapse.routeId, isNull);
      expect(synapse.spokenGerman, contains('Geplant'));
      expect(
        synapse.spokenGerman.toLowerCase(),
        isNot(contains('öffne synapse jetzt')),
      );

      final kompendium = router.resolve('Suche im Kompendium');
      expect(kompendium.kind, CapabilityResolutionKind.planned);
      expect(kompendium.module?.id, 'knowledge_kompendium');
      expect(kompendium.spokenGerman, contains('nicht aktiv'));

      final media = router.resolve('Starte MediaForge');
      expect(media.kind, CapabilityResolutionKind.planned);
      expect(
        media.requiredPermissions,
        containsAll(<String>['camera', 'media']),
      );
      expect(media.requiresConfirmation, isTrue);
      expect(media.spokenGerman, contains('MediaForge'));
    });
  });

  group('CapabilityRouter unknown commands', () {
    test('leaves unrelated chat and device commands unmatched', () {
      for (final query in <String>[
        'Wie wird das Wetter morgen?',
        'Erzähl mir einen Witz',
        'open youtube',
        'play some music',
        'hello there',
        'Hallo, wie geht es dir?',
        'Erkläre mir kurz Quantenphysik',
        'Was kannst du mir über Quantenphysik erklären?',
        'What can you do with this photo?',
      ]) {
        final result = router.resolve(query);
        expect(result.kind, CapabilityResolutionKind.unmatched, reason: query);
        expect(result.isMatched, isFalse);
      }
    });
  });

  group('CapabilityRouter scope and permission boundaries', () {
    test('blocks private profile and author scopes in a public context', () {
      final synapse = router.resolve(
        'Öffne Synapse',
        context: RoutingContext.publicApproved,
      );
      expect(synapse.kind, CapabilityResolutionKind.scopeDenied);
      expect(synapse.requiredScope, DataScope.privateProfile);
      expect(synapse.spokenGerman, contains('private_profile'));

      final dsa = router.resolve(
        'Öffne DSA Hub',
        context: RoutingContext.publicApproved,
      );
      expect(dsa.kind, CapabilityResolutionKind.scopeDenied);
      expect(dsa.requiredScope, DataScope.privateAuthor);

      final soul = router.resolve(
        'Öffne Soulmonsters',
        context: RoutingContext.publicApproved,
      );
      expect(soul.kind, CapabilityResolutionKind.scopeDenied);
    });

    test(
      'allows public kompendium queries in a public context but keeps them planned',
      () {
        final result = router.resolve(
          'Suche im Kompendium',
          context: RoutingContext.publicApproved,
        );
        expect(result.kind, CapabilityResolutionKind.planned);
        expect(result.requiredScope, DataScope.publicApproved);
      },
    );

    test(
      'flags confirmation for agent navigation without executing device actions',
      () {
        final agent = router.resolve('Öffne Agent');
        expect(agent.kind, CapabilityResolutionKind.available);
        expect(agent.requiresConfirmation, isTrue);
        expect(agent.routeId, StudioRouteIds.agent);
      },
    );
  });
}
