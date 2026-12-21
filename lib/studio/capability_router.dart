import 'module_registry.dart';
import 'studio_models.dart';

/// Outcome of a capability-routing attempt.
enum CapabilityResolutionKind {
  unmatched,
  discovery,
  available,
  planned,
  unavailable,
  scopeDenied,
}

/// Active data-scope context for a routing request.
class RoutingContext {
  const RoutingContext({
    this.activeScope = DataScope.deviceLocal,
    this.grantedScopes = const <DataScope>{
      DataScope.deviceLocal,
      DataScope.publicApproved,
      DataScope.privateProfile,
      DataScope.privateAuthor,
    },
  });

  /// Typical in-app session on Dennis' device.
  static const RoutingContext deviceSession = RoutingContext();

  /// Public knowledge context: private profile/author scopes stay closed.
  static const RoutingContext publicApproved = RoutingContext(
    activeScope: DataScope.publicApproved,
    grantedScopes: <DataScope>{DataScope.publicApproved, DataScope.deviceLocal},
  );

  final DataScope activeScope;
  final Set<DataScope> grantedScopes;

  bool allows(DataScope required) {
    if (grantedScopes.contains(required)) return true;
    if (activeScope == required) return true;
    if (required == DataScope.publicApproved) return true;
    return false;
  }
}

/// Structured router result consumed by chat, agent, voice and tests.
class CapabilityResolution {
  const CapabilityResolution({
    required this.kind,
    required this.query,
    required this.spokenGerman,
    this.module,
    this.capability,
    this.routeId,
    this.requiresConfirmation = false,
    this.requiredPermissions = const <String>[],
    this.requiredScope,
  });

  final CapabilityResolutionKind kind;
  final String query;
  final String spokenGerman;
  final StudioModule? module;
  final StudioCapability? capability;
  final String? routeId;
  final bool requiresConfirmation;
  final List<String> requiredPermissions;
  final DataScope? requiredScope;

  bool get isMatched => kind != CapabilityResolutionKind.unmatched;

  bool get isExecutable =>
      kind == CapabilityResolutionKind.available &&
      (capability?.status.isExecutable ?? module?.status.isExecutable ?? false);
}

/// Resolves German and basic English studio commands against [ModuleRegistry].
class CapabilityRouter {
  CapabilityRouter({ModuleRegistry? registry})
    : _registry = registry ?? ModuleRegistry.instance;

  static final CapabilityRouter instance = CapabilityRouter();

  final ModuleRegistry _registry;

  static const _discoveryPhrases = <String>[
    'welche funktionen hast du',
    'welche funktionen gibt es',
    'was kannst du',
    'was kannst du alles',
    'welche module gibt es',
    'welche module hast du',
    'welche module sind da',
    'zeig deine funktionen',
    'zeige deine funktionen',
    'liste deine module',
    'what can you do',
    'which modules',
    'what modules',
    'list your capabilities',
    'list modules',
    'your capabilities',
  ];

  static const _discoveryPrefixes = <String>[
    'jarvis ',
    'hey jarvis ',
    'bitte ',
    'please ',
  ];

  CapabilityResolution resolve(
    String rawQuery, {
    RoutingContext context = RoutingContext.deviceSession,
  }) {
    _registry.ensureDefaultsRegistered();
    final query = rawQuery.trim();
    if (query.isEmpty) {
      return CapabilityResolution(
        kind: CapabilityResolutionKind.unmatched,
        query: query,
        spokenGerman: '',
      );
    }

    final normalized = normalizeStudioQuery(query);
    final snapshot = _registry.snapshot();

    if (_isDiscoveryQuery(normalized)) {
      return CapabilityResolution(
        kind: CapabilityResolutionKind.discovery,
        query: query,
        spokenGerman: buildDiscoverySummary(snapshot, context: context),
      );
    }

    final match = _matchModuleOrCapability(normalized, snapshot);
    if (match == null) {
      return CapabilityResolution(
        kind: CapabilityResolutionKind.unmatched,
        query: query,
        spokenGerman: '',
      );
    }

    final module = match.module;
    final capability = match.capability;
    final requiredScope =
        capability?.access.dataScope ?? module.accessRequirements.dataScope;
    final permissions = <String>{
      ...module.accessRequirements.androidPermissions,
      ...?capability?.access.androidPermissions,
    }.toList(growable: false);
    final confirmation =
        (capability?.confirmationRequired ?? false) ||
        module.accessRequirements.confirmationRequired;

    if (!context.allows(requiredScope)) {
      return CapabilityResolution(
        kind: CapabilityResolutionKind.scopeDenied,
        query: query,
        module: module,
        capability: capability,
        requiredScope: requiredScope,
        requiresConfirmation: confirmation,
        requiredPermissions: permissions,
        spokenGerman:
            '„${module.name}“ gehört zum Scope ${requiredScope.germanLabel} '
            '(${requiredScope.wireName}) und darf in diesem Kontext '
            '(${context.activeScope.wireName}) nicht abgefragt oder geöffnet werden.',
      );
    }

    final status = capability?.status ?? module.status;
    if (status == ModuleStatus.planned ||
        module.status == ModuleStatus.planned) {
      return CapabilityResolution(
        kind: CapabilityResolutionKind.planned,
        query: query,
        module: module,
        capability: capability,
        requiredScope: requiredScope,
        requiresConfirmation: confirmation,
        requiredPermissions: permissions,
        spokenGerman: _plannedMessage(
          module,
          capability,
          permissions,
          confirmation,
        ),
      );
    }

    if (!status.isExecutable || !module.status.isExecutable) {
      return CapabilityResolution(
        kind: CapabilityResolutionKind.unavailable,
        query: query,
        module: module,
        capability: capability,
        requiredScope: requiredScope,
        requiresConfirmation: confirmation,
        requiredPermissions: permissions,
        spokenGerman:
            '„${module.name}“ ist registriert, aber derzeit ${module.status.germanLabel}. '
            'Ich führe dazu nichts aus.',
      );
    }

    final routeId = capability?.routeId ?? module.routeId;
    final permissionHint = permissions.isEmpty
        ? ''
        : ' Dafür können Geräteberechtigungen nötig sein: ${permissions.join(', ')}.';
    final confirmHint = confirmation
        ? ' Vor riskanten Agentenaktionen bleibt die bestehende sichtbare Bestätigung aktiv.'
        : '';

    return CapabilityResolution(
      kind: CapabilityResolutionKind.available,
      query: query,
      module: module,
      capability: capability,
      routeId: routeId,
      requiredScope: requiredScope,
      requiresConfirmation: confirmation,
      requiredPermissions: permissions,
      spokenGerman:
          'Ich öffne ${module.name}. Status: ${module.honestStatusLabel}. '
          '${module.description}$permissionHint$confirmHint',
    );
  }

  /// Honest German catalog used by discovery answers and tests.
  String buildDiscoverySummary(
    ModuleRegistrySnapshot snapshot, {
    RoutingContext context = RoutingContext.deviceSession,
  }) {
    final buffer = StringBuffer()
      ..writeln('Ich lese meine Funktionen aus der Modul-Registry.')
      ..writeln()
      ..writeln('Implementiert, Gerätetest auf dem Galaxy S25 noch offen:');
    for (final module in snapshot.modules.where(
      (m) => m.validationState == ValidationState.implementedDeviceTestOpen,
    )) {
      buffer.writeln(
        '• ${module.name} — ${module.honestStatusLabel}. ${module.description}',
      );
    }
    buffer
      ..writeln()
      ..writeln('Unit-/Widget-getestet, On-Device-Layoutprüfung noch offen:');
    for (final module in snapshot.modules.where(
      (m) => m.validationState == ValidationState.widgetTestedLayoutOpen,
    )) {
      buffer.writeln(
        '• ${module.name} — ${module.honestStatusLabel}. ${module.description}',
      );
    }
    final verified = snapshot.modules.where(
      (m) => m.validationState == ValidationState.deviceValidated,
    );
    if (verified.isNotEmpty) {
      buffer
        ..writeln()
        ..writeln('Gerätegeprüft:');
      for (final module in verified) {
        buffer.writeln(
          '• ${module.name} — ${module.honestStatusLabel}. ${module.description}',
        );
      }
    }
    buffer
      ..writeln()
      ..writeln('Geplant, noch nicht aktiv:');
    for (final module in snapshot.modules.where(
      (m) => m.status == ModuleStatus.planned,
    )) {
      final scope = module.accessRequirements.dataScope;
      final blocked = !context.allows(scope);
      buffer.writeln(
        '• ${module.name} — Geplant. Scope: ${scope.germanLabel}.'
        '${blocked ? ' In diesem Kontext gesperrt.' : ''} ${module.description}',
      );
    }
    buffer
      ..writeln()
      ..write(
        'Geplante Module führe ich nicht aus. Sag zum Beispiel „Öffne Studio“ oder „Öffne Chat“.',
      );
    return buffer.toString().trim();
  }

  bool _isDiscoveryQuery(String normalized) {
    var candidate = normalized;
    for (final prefix in _discoveryPrefixes) {
      final foldedPrefix = normalizeStudioQuery(prefix);
      if (candidate.startsWith(foldedPrefix)) {
        candidate = candidate.substring(foldedPrefix.length).trim();
      }
    }
    for (final phrase in _discoveryPhrases) {
      final folded = normalizeStudioQuery(phrase);
      if (folded.isEmpty) continue;
      // Exact discovery questions only. Substring matching would steal
      // normal prompts such as "Was kannst du mir über Quantenphysik erklären?".
      if (candidate == folded) return true;
    }
    return false;
  }

  _StudioMatch? _matchModuleOrCapability(
    String normalized,
    ModuleRegistrySnapshot snapshot,
  ) {
    _StudioMatch? best;
    var bestScore = 0;

    for (final module in snapshot.modules) {
      for (final capability in module.capabilities) {
        for (final trigger in capability.triggerIntents) {
          final needle = normalizeStudioQuery(trigger);
          if (needle.isEmpty) continue;
          if (normalized == needle || normalized.contains(needle)) {
            final score = needle.length + 20;
            if (score > bestScore) {
              bestScore = score;
              best = _StudioMatch(module: module, capability: capability);
            }
          }
        }
      }

      final names = <String>[
        module.id.replaceAll('_', ' '),
        module.name,
        ...module.aliases,
      ];
      for (final name in names) {
        final needle = normalizeStudioQuery(name);
        if (needle.length < 3) continue;
        if (!_looksLikeModuleCommand(normalized, needle)) continue;
        final score = needle.length;
        if (score > bestScore) {
          bestScore = score;
          best = _StudioMatch(
            module: module,
            capability: module.capabilities.isEmpty
                ? null
                : module.capabilities.first,
          );
        }
      }
    }
    return best;
  }

  bool _looksLikeModuleCommand(String normalized, String needle) {
    if (normalized == needle) return true;
    const verbs = <String>[
      'öffne',
      'oeffne',
      'open',
      'starte',
      'start',
      'zeige',
      'zeig',
      'show',
      'suche',
      'search',
      'durchsuche',
    ];
    final hasVerb = verbs.any(
      (verb) => normalized.contains(normalizeStudioQuery(verb)),
    );
    if (!hasVerb) return false;
    return normalized.contains(needle);
  }

  String _plannedMessage(
    StudioModule module,
    StudioCapability? capability,
    List<String> permissions,
    bool confirmation,
  ) {
    final action = capability?.label ?? module.name;
    final permissionHint = permissions.isEmpty
        ? ''
        : ' Vorgesehene Berechtigungen: ${permissions.join(', ')}.';
    final confirmHint = confirmation
        ? ' Später wäre dafür eine ausdrückliche Bestätigung nötig.'
        : '';
    return '„${module.name}“ ist in der Registry als Geplant eingetragen. '
        '$action ist noch nicht aktiv, deshalb führe ich nichts aus.'
        '$permissionHint$confirmHint ${module.description}';
  }
}

class _StudioMatch {
  const _StudioMatch({required this.module, this.capability});

  final StudioModule module;
  final StudioCapability? capability;
}

/// Lowercases, strips punctuation and folds simple German umlauts for matching.
String normalizeStudioQuery(String input) {
  final lower = input.toLowerCase().trim();
  final folded = lower
      .replaceAll('ä', 'ae')
      .replaceAll('ö', 'oe')
      .replaceAll('ü', 'ue')
      .replaceAll('ß', 'ss');
  return folded
      .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}
