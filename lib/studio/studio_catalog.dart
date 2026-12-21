import 'studio_models.dart';

/// Canonical Day-1 module catalog.
///
/// Status values describe the current JARVIS app, not the long-term roadmap.
/// Day 2 can flip Synapse / Kompendium through [ModuleRegistry.updateModule]
/// without inventing a second catalog.
List<StudioModule> buildDayOneStudioCatalog() {
  const deviceLocal = AccessRequirements(dataScope: DataScope.deviceLocal);
  const publicApproved = AccessRequirements(
    dataScope: DataScope.publicApproved,
  );
  const privateProfile = AccessRequirements(
    dataScope: DataScope.privateProfile,
  );
  const privateAuthor = AccessRequirements(dataScope: DataScope.privateAuthor);
  const mediaAccess = AccessRequirements(
    dataScope: DataScope.deviceLocal,
    androidPermissions: <String>['camera', 'photos', 'media'],
    confirmationRequired: true,
  );

  return <StudioModule>[
    StudioModule(
      id: 'jarvis_chat',
      name: 'Chat',
      description:
          'Textunterhaltung mit JARVIS. Antworten laufen über den bestehenden Chat-Pfad.',
      status: ModuleStatus.available,
      validationState: ValidationState.implementedDeviceTestOpen,
      deviceValidated: false,
      accessRequirements: deviceLocal,
      routeId: StudioRouteIds.chat,
      aliases: const <String>['chat', 'unterhaltung', 'gespräch'],
      capabilities: const <StudioCapability>[
        StudioCapability(
          id: 'chat.open',
          label: 'Chat öffnen',
          description: 'Öffnet den bestehenden JARVIS-Chat.',
          triggerIntents: <String>[
            'öffne chat',
            'oeffne chat',
            'chat öffnen',
            'open chat',
            'zeige chat',
            'starte chat',
          ],
          access: deviceLocal,
          status: ModuleStatus.available,
          routeId: StudioRouteIds.chat,
        ),
      ],
    ),
    StudioModule(
      id: 'jarvis_agent',
      name: 'Agent',
      description:
          'Geräteautomation über den bestehenden JARVIS-Agenten mit sichtbarer Bestätigung.',
      status: ModuleStatus.available,
      validationState: ValidationState.implementedDeviceTestOpen,
      deviceValidated: false,
      accessRequirements: const AccessRequirements(
        dataScope: DataScope.deviceLocal,
        confirmationRequired: true,
      ),
      routeId: StudioRouteIds.agent,
      aliases: const <String>['agent', 'automation', 'gerätesteuerung'],
      capabilities: const <StudioCapability>[
        StudioCapability(
          id: 'agent.open',
          label: 'Agent öffnen',
          description: 'Öffnet den bestehenden Agentenmodus.',
          triggerIntents: <String>[
            'öffne agent',
            'oeffne agent',
            'agent öffnen',
            'open agent',
            'starte agent',
            'zeige agent',
          ],
          access: AccessRequirements(
            dataScope: DataScope.deviceLocal,
            confirmationRequired: true,
          ),
          requiresConfirmation: true,
          status: ModuleStatus.available,
          routeId: StudioRouteIds.agent,
        ),
      ],
    ),
    StudioModule(
      id: 'jarvis_audio_tts',
      name: 'Sprache & TTS',
      description:
          'Bestehende Sprachausgabe und Spracheinstellungen von JARVIS. Aufnahme bleibt nutzerinitiiert.',
      status: ModuleStatus.available,
      validationState: ValidationState.implementedDeviceTestOpen,
      deviceValidated: false,
      accessRequirements: const AccessRequirements(
        dataScope: DataScope.deviceLocal,
        androidPermissions: <String>['microphone'],
      ),
      routeId: StudioRouteIds.voice,
      aliases: const <String>[
        'tts',
        'sprache',
        'stimme',
        'voice',
        'audio',
        'sprachausgabe',
      ],
      capabilities: const <StudioCapability>[
        StudioCapability(
          id: 'voice.open',
          label: 'Spracheinstellungen öffnen',
          description: 'Öffnet die bestehenden JARVIS-Spracheinstellungen.',
          triggerIntents: <String>[
            'öffne sprache',
            'öffne tts',
            'öffne stimme',
            'open voice',
            'open tts',
            'spracheinstellungen',
            'voice settings',
          ],
          access: AccessRequirements(
            dataScope: DataScope.deviceLocal,
            androidPermissions: <String>['microphone'],
          ),
          status: ModuleStatus.available,
          routeId: StudioRouteIds.voice,
        ),
      ],
    ),
    StudioModule(
      id: 'jarvis_local_ai_diagnostics',
      name: 'Lokale KI-Diagnose',
      description:
          'Zeigt Gerätedaten, On-Device-Modellstatus und die bestehende Systemdiagnose.',
      status: ModuleStatus.available,
      validationState: ValidationState.implementedDeviceTestOpen,
      deviceValidated: false,
      accessRequirements: deviceLocal,
      routeId: StudioRouteIds.diagnostics,
      aliases: const <String>[
        'diagnose',
        'diagnostik',
        'diagnostics',
        'lokale ki',
        'local ai',
      ],
      capabilities: const <StudioCapability>[
        StudioCapability(
          id: 'diagnostics.open',
          label: 'Diagnose öffnen',
          description: 'Öffnet die bestehende System- und KI-Diagnose.',
          triggerIntents: <String>[
            'öffne diagnose',
            'öffne diagnostik',
            'open diagnostics',
            'zeige diagnose',
            'lokale ki diagnose',
          ],
          access: deviceLocal,
          status: ModuleStatus.available,
          routeId: StudioRouteIds.diagnostics,
        ),
        StudioCapability(
          id: 'settings.open',
          label: 'Einstellungen öffnen',
          description: 'Öffnet die bestehenden JARVIS-Einstellungen.',
          triggerIntents: <String>[
            'öffne einstellungen',
            'oeffne einstellungen',
            'einstellungen öffnen',
            'open settings',
            'open jarvis settings',
            'zeige einstellungen',
          ],
          access: deviceLocal,
          status: ModuleStatus.available,
          routeId: StudioRouteIds.settings,
        ),
      ],
    ),
    StudioModule(
      id: 'studio_home',
      name: 'Studio Home',
      description:
          'Zentrale Modul-Übersicht. Zeigt denselben Registry-Stand wie die gesprochene Auskunft.',
      status: ModuleStatus.available,
      validationState: ValidationState.widgetTestedLayoutOpen,
      deviceValidated: false,
      accessRequirements: deviceLocal,
      routeId: StudioRouteIds.studioHome,
      aliases: const <String>[
        'studio',
        'studio home',
        'modulübersicht',
        'moduluebersicht',
        'module',
      ],
      capabilities: const <StudioCapability>[
        StudioCapability(
          id: 'studio.open',
          label: 'Studio öffnen',
          description: 'Öffnet die Studio-Home-Übersicht.',
          triggerIntents: <String>[
            'öffne studio',
            'oeffne studio',
            'studio öffnen',
            'open studio',
            'zeige studio',
            'studio home',
            'öffne studio home',
          ],
          access: deviceLocal,
          status: ModuleStatus.available,
          routeId: StudioRouteIds.studioHome,
        ),
      ],
    ),
    StudioModule(
      id: 'synapse_chronos',
      name: 'Synapse / Chronos-Matrix',
      description:
          'Persönliche 13-Knoten-Matrix und symbolische Zeitzyklen. Noch nicht in dieser Preview aktiv.',
      status: ModuleStatus.planned,
      validationState: ValidationState.planned,
      deviceValidated: false,
      accessRequirements: privateProfile,
      aliases: const <String>[
        'synapse',
        'chronos',
        'chronos-matrix',
        'chronos matrix',
      ],
      capabilities: const <StudioCapability>[
        StudioCapability(
          id: 'synapse.profile.open',
          label: 'Synapse-Profil öffnen',
          description:
              'Würde das private Chronos-Profil öffnen. Aktuell nur geplant.',
          triggerIntents: <String>[
            'öffne synapse',
            'oeffne synapse',
            'open synapse',
            'starte synapse',
            'öffne chronos',
            'zeige synapse',
            'synapse profil',
          ],
          access: privateProfile,
          status: ModuleStatus.planned,
        ),
      ],
    ),
    StudioModule(
      id: 'knowledge_kompendium',
      name: 'Knowledge Center / Kompendium',
      description:
          'Lokales, freigegebenes Wissenskompendium mit Quellenangaben. Die Suche ist noch nicht aktiv.',
      status: ModuleStatus.planned,
      validationState: ValidationState.planned,
      deviceValidated: false,
      accessRequirements: publicApproved,
      aliases: const <String>[
        'kompendium',
        'knowledge',
        'knowledge center',
        'wissenszentrum',
      ],
      capabilities: const <StudioCapability>[
        StudioCapability(
          id: 'knowledge.search',
          label: 'Kompendium durchsuchen',
          description:
              'Würde im freigegebenen Kompendium suchen. Aktuell nur geplant.',
          triggerIntents: <String>[
            'suche im kompendium',
            'durchsuche das kompendium',
            'kompendium suche',
            'search the compendium',
            'öffne kompendium',
            'open knowledge',
            'öffne knowledge center',
          ],
          access: publicApproved,
          status: ModuleStatus.planned,
        ),
      ],
    ),
    StudioModule(
      id: 'dsa_hub_author',
      name: 'DSA Hub / BuchWerkstatt',
      description:
          'Private Autorenwerkstatt für Manuskripte und Buchprojekte. Noch nicht angebunden.',
      status: ModuleStatus.planned,
      validationState: ValidationState.planned,
      deviceValidated: false,
      accessRequirements: privateAuthor,
      aliases: const <String>[
        'dsa hub',
        'dsa',
        'buchwerkstatt',
        'buch werkstatt',
      ],
      capabilities: const <StudioCapability>[
        StudioCapability(
          id: 'dsa.hub.open',
          label: 'DSA Hub öffnen',
          description:
              'Würde die private BuchWerkstatt öffnen. Aktuell nur geplant.',
          triggerIntents: <String>[
            'öffne dsa hub',
            'öffne dsa',
            'öffne buchwerkstatt',
            'open dsa hub',
            'starte buchwerkstatt',
          ],
          access: privateAuthor,
          status: ModuleStatus.planned,
        ),
      ],
    ),
    StudioModule(
      id: 'mediaforge',
      name: 'MediaForge',
      description:
          'Lokale Medienbearbeitung. Kamera- und Medienzugriff bleiben gesperrt, bis das Modul aktiv ist.',
      status: ModuleStatus.planned,
      validationState: ValidationState.planned,
      deviceValidated: false,
      accessRequirements: mediaAccess,
      aliases: const <String>['mediaforge', 'media forge', 'medien studio'],
      capabilities: const <StudioCapability>[
        StudioCapability(
          id: 'mediaforge.open',
          label: 'MediaForge starten',
          description:
              'Würde MediaForge starten. Aktuell nur geplant, ohne Kamera- oder Medienzugriff.',
          triggerIntents: <String>[
            'starte mediaforge',
            'öffne mediaforge',
            'oeffne mediaforge',
            'open mediaforge',
            'start mediaforge',
          ],
          access: mediaAccess,
          requiresConfirmation: true,
          status: ModuleStatus.planned,
        ),
      ],
    ),
    StudioModule(
      id: 'soulmonsters_studio',
      name: 'Soulmonsters Studio',
      description:
          'Projekt- und Asset-Studio für Soulmonsters. Noch nicht in dieser Preview aktiv.',
      status: ModuleStatus.planned,
      validationState: ValidationState.planned,
      deviceValidated: false,
      accessRequirements: privateAuthor,
      aliases: const <String>[
        'soulmonsters',
        'soulmonsters studio',
        'soul monsters',
      ],
      capabilities: const <StudioCapability>[
        StudioCapability(
          id: 'soulmonsters.open',
          label: 'Soulmonsters Studio öffnen',
          description:
              'Würde das private Soulmonsters-Studio öffnen. Aktuell nur geplant.',
          triggerIntents: <String>[
            'öffne soulmonsters',
            'öffne soulmonsters studio',
            'open soulmonsters',
            'starte soulmonsters',
          ],
          access: privateAuthor,
          status: ModuleStatus.planned,
        ),
      ],
    ),
  ];
}

/// Stable in-app route identifiers for available Day-1 surfaces.
class StudioRouteIds {
  StudioRouteIds._();

  static const studioHome = 'studio.home';
  static const chat = 'jarvis.chat';
  static const agent = 'jarvis.agent';
  static const voice = 'jarvis.voice';
  static const settings = 'jarvis.settings';
  static const diagnostics = 'jarvis.diagnostics';
}
