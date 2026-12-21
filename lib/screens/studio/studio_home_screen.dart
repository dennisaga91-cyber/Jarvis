import 'package:flutter/material.dart';

import '../../studio/capability_router.dart';
import '../../studio/module_registry.dart';
import '../../studio/studio_catalog.dart';
import '../../studio/studio_models.dart';
import '../../studio/studio_navigation.dart';

/// Day-1 studio palette: deep blue, ice blue, white, restrained gold.
class StudioPalette {
  StudioPalette._();

  static const deepBlue = Color(0xFF061428);
  static const panel = Color(0xFF0B1F3A);
  static const ice = Color(0xFF9BE7FF);
  static const iceStrong = Color(0xFF4FD2FF);
  static const gold = Color(0xFFD4AF67);
  static const line = Color(0xFF1E3A5F);
  static const muted = Color(0xFFB7C7D9);
}

/// Functional studio landing page backed by the live [ModuleRegistry].
class StudioHomeScreen extends StatefulWidget {
  const StudioHomeScreen({super.key});

  @override
  State<StudioHomeScreen> createState() => _StudioHomeScreenState();
}

class _StudioHomeScreenState extends State<StudioHomeScreen> {
  final _registry = ModuleRegistry.instance;
  final _searchController = TextEditingController();
  String _query = '';

  @override
  void initState() {
    super.initState();
    _registry.ensureDefaultsRegistered();
    _registry.addListener(_onRegistryChanged);
  }

  @override
  void dispose() {
    _registry.removeListener(_onRegistryChanged);
    _searchController.dispose();
    super.dispose();
  }

  void _onRegistryChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final snapshot = _registry.snapshot();
    final modules = snapshot.modules.where(_matchesQuery).toList();

    return Scaffold(
      backgroundColor: StudioPalette.deepBlue,
      appBar: AppBar(
        backgroundColor: StudioPalette.deepBlue,
        foregroundColor: Colors.white,
        title: const Text(
          'JARVIS Studio',
          style: TextStyle(
            color: StudioPalette.ice,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.6,
          ),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                children: [
                  const Text(
                    'Studio Home & Modul-Übersicht',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Eine Übersicht über aktive JARVIS-Flächen und registrierte Module. Status und Auskunft kommen aus derselben Registry.',
                    style: TextStyle(color: StudioPalette.muted, height: 1.4),
                  ),
                  const SizedBox(height: 16),
                  _QuickActions(onOpen: _openAvailableRoute),
                  const SizedBox(height: 18),
                  TextField(
                    controller: _searchController,
                    onChanged: (value) => setState(() => _query = value),
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      hintText: 'Module suchen',
                      hintStyle: const TextStyle(color: StudioPalette.muted),
                      prefixIcon: const Icon(
                        Icons.search,
                        color: StudioPalette.ice,
                      ),
                      filled: true,
                      fillColor: StudioPalette.panel,
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(color: StudioPalette.line),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(color: StudioPalette.ice),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Registrierte Module',
                    style: TextStyle(
                      color: StudioPalette.gold,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.4,
                    ),
                  ),
                  const SizedBox(height: 10),
                  for (final module in modules) ...[
                    _ModuleCard(
                      module: module,
                      onOpenAvailable: () => _openModule(module),
                      onShowPlannedInfo: () => _showPlannedInfo(module),
                    ),
                    const SizedBox(height: 10),
                  ],
                ],
              ),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'by Dennis Sabri Aga',
                  style: TextStyle(
                    color: StudioPalette.gold,
                    fontSize: 12,
                    letterSpacing: 0.3,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  bool _matchesQuery(StudioModule module) {
    final needle = normalizeStudioQuery(_query);
    if (needle.isEmpty) return true;
    final haystack = normalizeStudioQuery(
      '${module.name} ${module.description} ${module.id} ${module.aliases.join(' ')}',
    );
    return haystack.contains(needle);
  }

  Future<void> _openAvailableRoute(String routeId) {
    return StudioNavigation.openRoute(routeId, context: context);
  }

  Future<void> _openModule(StudioModule module) async {
    if (!module.isExecutable || module.routeId == null) {
      await _showPlannedInfo(module);
      return;
    }
    await StudioNavigation.openRoute(module.routeId!, context: context);
  }

  Future<void> _showPlannedInfo(StudioModule module) {
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: StudioPalette.panel,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  module.name,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                _StatusBadge(
                  status: module.status,
                  label: module.honestStatusLabel,
                  validationState: module.validationState,
                ),
                const SizedBox(height: 12),
                Text(
                  module.description,
                  style: const TextStyle(
                    color: StudioPalette.muted,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Scope: ${module.accessRequirements.dataScope.germanLabel} '
                  '(${module.accessRequirements.dataScope.wireName})',
                  style: const TextStyle(color: StudioPalette.ice),
                ),
                if (module
                    .accessRequirements
                    .androidPermissions
                    .isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Vorgesehene Berechtigungen: '
                    '${module.accessRequirements.androidPermissions.join(', ')}',
                    style: const TextStyle(color: StudioPalette.muted),
                  ),
                ],
                const SizedBox(height: 12),
                const Text(
                  'Dieses Modul ist geplant und in dieser Preview nicht startbar.',
                  style: TextStyle(color: Colors.white, height: 1.4),
                ),
                const SizedBox(height: 16),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => Navigator.of(sheetContext).pop(),
                    child: const Text('Schließen'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _QuickActions extends StatelessWidget {
  const _QuickActions({required this.onOpen});

  final Future<void> Function(String routeId) onOpen;

  @override
  Widget build(BuildContext context) {
    const actions = <(String, String, IconData)>[
      (StudioRouteIds.chat, 'Chat', Icons.chat_bubble_outline),
      (StudioRouteIds.agent, 'Agent', Icons.smart_toy_outlined),
      (StudioRouteIds.voice, 'Sprache & TTS', Icons.record_voice_over_outlined),
      (StudioRouteIds.settings, 'Einstellungen', Icons.settings_outlined),
      (StudioRouteIds.diagnostics, 'Diagnose', Icons.monitor_heart_outlined),
    ];

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final action in actions)
          ActionChip(
            avatar: Icon(action.$3, size: 18, color: StudioPalette.deepBlue),
            label: Text(action.$2),
            backgroundColor: StudioPalette.ice,
            labelStyle: const TextStyle(
              color: StudioPalette.deepBlue,
              fontWeight: FontWeight.w700,
            ),
            onPressed: () => onOpen(action.$1),
          ),
      ],
    );
  }
}

class _ModuleCard extends StatelessWidget {
  const _ModuleCard({
    required this.module,
    required this.onOpenAvailable,
    required this.onShowPlannedInfo,
  });

  final StudioModule module;
  final VoidCallback onOpenAvailable;
  final VoidCallback onShowPlannedInfo;

  @override
  Widget build(BuildContext context) {
    final planned = !module.isExecutable;
    return Material(
      color: StudioPalette.panel,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: StudioPalette.line),
      ),
      child: InkWell(
        key: Key('studio-module-${module.id}'),
        borderRadius: BorderRadius.circular(16),
        onTap: planned ? onShowPlannedInfo : onOpenAvailable,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      module.name,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  _StatusBadge(
                    status: module.status,
                    label: module.honestStatusLabel,
                    validationState: module.validationState,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                module.description,
                style: const TextStyle(
                  color: StudioPalette.muted,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  _MetaChip(
                    label: module.accessRequirements.dataScope.germanLabel,
                  ),
                  _MetaChip(label: module.offline ? 'Offline' : 'Online'),
                  for (final capability in module.capabilities)
                    _MetaChip(label: capability.label),
                ],
              ),
              const SizedBox(height: 12),
              if (planned)
                const Text(
                  'Nur Information — kein Start in dieser Preview.',
                  style: TextStyle(color: StudioPalette.gold, fontSize: 12),
                )
              else
                Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton(
                    key: Key('studio-open-${module.id}'),
                    onPressed: onOpenAvailable,
                    style: FilledButton.styleFrom(
                      backgroundColor: StudioPalette.iceStrong,
                      foregroundColor: StudioPalette.deepBlue,
                    ),
                    child: const Text('Öffnen'),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({
    required this.status,
    required this.label,
    required this.validationState,
  });

  final ModuleStatus status;
  final String label;
  final ValidationState validationState;

  @override
  Widget build(BuildContext context) {
    final planned = status == ModuleStatus.planned;
    final verified = validationState == ValidationState.deviceValidated;
    final color = planned
        ? StudioPalette.gold
        : verified
        ? StudioPalette.ice
        : StudioPalette.gold;
    return Container(
      key: Key('studio-status-${validationState.wireName}'),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _MetaChip extends StatelessWidget {
  const _MetaChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: StudioPalette.line),
      ),
      child: Text(
        label,
        style: const TextStyle(color: StudioPalette.muted, fontSize: 11),
      ),
    );
  }
}
