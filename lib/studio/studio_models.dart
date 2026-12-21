/// Shared data model for the JARVIS Modular Studio registry.
///
/// Day-1 statuses are honest: a module is [ModuleStatus.available] only when
/// the corresponding JARVIS surface already exists in this app.
library;

/// Runtime status of a module or capability.
enum ModuleStatus {
  available,
  preview,
  partial,
  planned,
  disabled,
  unsupported,
  error,
}

/// Data-scope isolation used by the registry and capability router.
enum DataScope { publicApproved, privateProfile, privateAuthor, deviceLocal }

/// German labels and wire names for [ModuleStatus].
extension ModuleStatusLabels on ModuleStatus {
  String get wireName => switch (this) {
    ModuleStatus.available => 'available',
    ModuleStatus.preview => 'preview',
    ModuleStatus.partial => 'partial',
    ModuleStatus.planned => 'planned',
    ModuleStatus.disabled => 'disabled',
    ModuleStatus.unsupported => 'unsupported',
    ModuleStatus.error => 'error',
  };

  String get germanLabel => switch (this) {
    ModuleStatus.available => 'Verfügbar',
    ModuleStatus.preview => 'Vorschau',
    ModuleStatus.partial => 'Teilweise',
    ModuleStatus.planned => 'Geplant',
    ModuleStatus.disabled => 'Deaktiviert',
    ModuleStatus.unsupported => 'Nicht unterstützt',
    ModuleStatus.error => 'Fehler',
  };

  /// True when the module/capability may be offered as an executable action.
  bool get isExecutable =>
      this == ModuleStatus.available ||
      this == ModuleStatus.preview ||
      this == ModuleStatus.partial;
}

/// Wire names and German labels for [DataScope].
extension DataScopeLabels on DataScope {
  String get wireName => switch (this) {
    DataScope.publicApproved => 'public_approved',
    DataScope.privateProfile => 'private_profile',
    DataScope.privateAuthor => 'private_author',
    DataScope.deviceLocal => 'device_local',
  };

  String get germanLabel => switch (this) {
    DataScope.publicApproved => 'Öffentlich freigegeben',
    DataScope.privateProfile => 'Privates Profil',
    DataScope.privateAuthor => 'Privates Autorenarchiv',
    DataScope.deviceLocal => 'Nur auf dem Gerät',
  };

  bool get isPrivate =>
      this == DataScope.privateProfile || this == DataScope.privateAuthor;
}

/// Access boundary attached to a module or capability.
class AccessRequirements {
  const AccessRequirements({
    required this.dataScope,
    this.androidPermissions = const <String>[],
    this.confirmationRequired = false,
  });

  final DataScope dataScope;
  final List<String> androidPermissions;
  final bool confirmationRequired;

  Map<String, Object?> toJson() => <String, Object?>{
    'dataScope': dataScope.wireName,
    'androidPermissions': androidPermissions,
    'confirmationRequired': confirmationRequired,
  };
}

/// A single routable capability owned by a studio module.
class StudioCapability {
  const StudioCapability({
    required this.id,
    required this.label,
    required this.description,
    required this.triggerIntents,
    required this.access,
    required this.status,
    this.requiresConfirmation = false,
    this.routeId,
  });

  final String id;
  final String label;
  final String description;
  final List<String> triggerIntents;
  final AccessRequirements access;
  final bool requiresConfirmation;
  final ModuleStatus status;

  /// Optional in-app navigation target used by available capabilities.
  final String? routeId;

  bool get confirmationRequired =>
      requiresConfirmation || access.confirmationRequired;

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'label': label,
    'description': description,
    'triggerIntents': triggerIntents,
    'requiredScope': access.dataScope.wireName,
    'permissions': access.androidPermissions,
    'requiresConfirmation': confirmationRequired,
    'status': status.wireName,
    'routeId': routeId,
  };
}

/// Registered studio module. UI and conversational discovery share this type.
class StudioModule {
  const StudioModule({
    required this.id,
    required this.name,
    required this.description,
    required this.capabilities,
    required this.status,
    required this.accessRequirements,
    this.aliases = const <String>[],
    this.offline = true,
    this.routeId,
  });

  final String id;
  final String name;
  final String description;
  final List<StudioCapability> capabilities;
  final ModuleStatus status;
  final AccessRequirements accessRequirements;
  final List<String> aliases;
  final bool offline;
  final String? routeId;

  bool get isExecutable => status.isExecutable;

  StudioModule copyWith({
    ModuleStatus? status,
    List<StudioCapability>? capabilities,
    AccessRequirements? accessRequirements,
    String? description,
  }) {
    return StudioModule(
      id: id,
      name: name,
      description: description ?? this.description,
      capabilities: capabilities ?? this.capabilities,
      status: status ?? this.status,
      accessRequirements: accessRequirements ?? this.accessRequirements,
      aliases: aliases,
      offline: offline,
      routeId: routeId,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'name': name,
    'description': description,
    'status': status.wireName,
    'offline': offline,
    'accessRequirements': accessRequirements.toJson(),
    'capabilities': capabilities.map((c) => c.toJson()).toList(),
  };
}

/// Immutable snapshot used by Studio Home and conversational discovery.
class ModuleRegistrySnapshot {
  const ModuleRegistrySnapshot({
    required this.modules,
    required this.capturedAt,
  });

  final List<StudioModule> modules;
  final DateTime capturedAt;

  List<StudioModule> get availableModules =>
      modules.where((m) => m.status.isExecutable).toList(growable: false);

  List<StudioModule> get plannedModules => modules
      .where((m) => m.status == ModuleStatus.planned)
      .toList(growable: false);

  StudioModule? byId(String id) {
    for (final module in modules) {
      if (module.id == id) return module;
    }
    return null;
  }
}
