import 'package:flutter/foundation.dart';

import 'studio_catalog.dart';
import 'studio_models.dart';

/// Single source of truth for studio modules and capabilities.
///
/// Studio Home and conversational discovery both read [snapshot].
class ModuleRegistry extends ChangeNotifier {
  ModuleRegistry._();

  static final ModuleRegistry instance = ModuleRegistry._();

  final Map<String, StudioModule> _modules = <String, StudioModule>{};
  bool _defaultsRegistered = false;

  /// Registers the Day-1 catalog once. Safe to call from UI, chat and tests.
  void ensureDefaultsRegistered() {
    if (_defaultsRegistered && _modules.isNotEmpty) return;
    for (final module in buildDayOneStudioCatalog()) {
      if (_modules.containsKey(module.id)) continue;
      register(module);
    }
    _defaultsRegistered = true;
  }

  /// Registers [module]. Duplicate ids are rejected.
  void register(StudioModule module) {
    final id = module.id.trim();
    if (id.isEmpty) {
      throw ArgumentError('Module id must not be empty.');
    }
    if (_modules.containsKey(id)) {
      throw StateError('Module "$id" is already registered.');
    }
    _modules[id] = module;
    notifyListeners();
  }

  /// Day-2 hook: replace status/capabilities of an already registered module.
  void updateModule(StudioModule module) {
    if (!_modules.containsKey(module.id)) {
      throw StateError('Module "${module.id}" is not registered.');
    }
    _modules[module.id] = module;
    notifyListeners();
  }

  StudioModule? lookup(String id) {
    ensureDefaultsRegistered();
    return _modules[id];
  }

  List<StudioModule> get modules {
    ensureDefaultsRegistered();
    return List<StudioModule>.unmodifiable(_modules.values);
  }

  ModuleRegistrySnapshot snapshot() {
    ensureDefaultsRegistered();
    return ModuleRegistrySnapshot(
      modules: List<StudioModule>.unmodifiable(_modules.values),
      capturedAt: DateTime.now().toUtc(),
    );
  }

  StudioCapability? capabilityById(String capabilityId) {
    ensureDefaultsRegistered();
    for (final module in _modules.values) {
      for (final capability in module.capabilities) {
        if (capability.id == capabilityId) return capability;
      }
    }
    return null;
  }

  StudioModule? moduleForCapability(String capabilityId) {
    ensureDefaultsRegistered();
    for (final module in _modules.values) {
      for (final capability in module.capabilities) {
        if (capability.id == capabilityId) return module;
      }
    }
    return null;
  }

  /// Clears runtime state between tests and restores the Day-1 catalog.
  @visibleForTesting
  void resetForTests() {
    _modules.clear();
    _defaultsRegistered = false;
    ensureDefaultsRegistered();
  }
}
