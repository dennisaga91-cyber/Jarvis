import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../generated/l10n/app_localizations.dart';
import '../../services/ai_service.dart';
import '../../services/crash_diagnostics_service.dart';
import '../../services/conversational_memory_service.dart';
import '../../services/diagnostic_report.dart';
import '../../services/screen_automation_service.dart';
import '../../services/settings_service.dart';
import '../../services/system_diagnostics_service.dart';

class SystemDiagnosticsScreen extends StatefulWidget {
  const SystemDiagnosticsScreen({super.key});

  @override
  State<SystemDiagnosticsScreen> createState() =>
      _SystemDiagnosticsScreenState();
}

class _SystemDiagnosticsScreenState extends State<SystemDiagnosticsScreen>
    with WidgetsBindingObserver {
  Map<String, dynamic>? _device;
  Map<String, dynamic>? _model;
  AccessibilityServiceStatus? _accessibility;
  Object? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await CrashDiagnosticsService.instance.evaluatePreviousProcessExit();
      final values = await Future.wait<Object?>([
        SystemDiagnosticsService.instance.getDiagnostics(),
        ScreenAutomationService.instance.getAccessibilityStatus(),
        AiService.instance.getOnDeviceStatus(),
      ]);
      if (!mounted) return;
      setState(() {
        _device = values[0] as Map<String, dynamic>?;
        _accessibility = values[1] as AccessibilityServiceStatus;
        _model = values[2] as Map<String, dynamic>?;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _device = null;
        _accessibility = null;
        _model = null;
        _error = error;
        _loading = false;
      });
    }
  }

  Future<void> _export(AppLocalizations strings) async {
    final status = _accessibility;
    await DiagnosticReport.refreshProcessExitReasons();
    final report = DiagnosticReport.build({
      'device': _device,
      'localModel': _model,
      'screenControl': status == null
          ? null
          : {
              'registered': status.registered,
              'enabled': status.enabled,
              'connected': status.connected,
              'checkedAt': status.checkedAt?.toUtc().toIso8601String(),
            },
      'app': {'language': SettingsService.instance.appLanguage},
      'localStorage': ConversationalMemoryService.instance.diagnosticCounters(),
    });
    await Clipboard.setData(ClipboardData(text: report));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(strings.diagnosticsExported)));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final strings = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(strings.diagnosticsTitle),
        actions: [
          IconButton(
            tooltip: strings.exportDiagnostics,
            onPressed: _loading ? null : () => _export(strings),
            icon: const Icon(Icons.copy_all_outlined),
          ),
          IconButton(
            tooltip: strings.refreshStatus,
            onPressed: _loading ? null : _refresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (_error != null)
                  Card(
                    color: theme.colorScheme.errorContainer,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(strings.diagnosticsFailed(_error.toString())),
                    ),
                  ),
                _section(
                  context,
                  strings.deviceSection,
                  [
                    _row(
                      strings.deviceModel,
                      '${_device?['manufacturer'] ?? ''} ${_device?['model'] ?? strings.diagnosticsUnavailable}',
                    ),
                    _row(strings.androidVersion, '${_device?['androidVersion'] ?? strings.diagnosticsUnavailable}'),
                    _row(
                      strings.memory,
                      '${_device?['availRamMb'] ?? '–'} MB frei / ${_device?['totalRamMb'] ?? '–'} MB',
                    ),
                    _row(
                      strings.storage,
                      '${_device?['freeRomGb'] ?? '–'} GB frei / ${_device?['totalRomGb'] ?? '–'} GB',
                    ),
                    _row(
                      strings.battery,
                      '${_device?['batteryLevel'] ?? '–'}%${_device?['isCharging'] == true ? ' · ${strings.charging}' : ''}',
                    ),
                  ],
                ),
                _section(
                  context,
                  strings.screenControlSection,
                  [
                    _row(strings.deviceModel, _accessibility?.serviceName ?? strings.unknown),
                    _row(strings.registered, _yesNo(strings, _accessibility?.registered)),
                    _row(strings.enabled, _yesNo(strings, _accessibility?.enabled)),
                    _row(strings.connected, _yesNo(strings, _accessibility?.connected)),
                    _row(
                      strings.lastCheck,
                      _accessibility?.checkedAt?.toLocal().toString() ??
                          strings.diagnosticsUnavailable,
                    ),
                    if (_accessibility?.lastError != null)
                      _row(strings.lastError, _accessibility!.lastError!),
                    OutlinedButton.icon(
                      onPressed: () => ScreenAutomationService.instance
                          .openAccessibilitySettings(),
                      icon: const Icon(Icons.settings_accessibility),
                      label: Text(strings.openAccessibility),
                    ),
                  ],
                ),
                _section(
                  context,
                  'Crash-Diagnose',
                  [
                    _row(
                      'Letzter Prozessabbruch',
                      CrashDiagnosticsService.instance.startupExplanation ??
                          'Kein unerwarteter Abbruch erkannt',
                    ),
                    _row(
                      'Letzter Schritt',
                      '${CrashDiagnosticsService.instance.lastBreadcrumb['lastStep'] ?? '–'}',
                    ),
                    _row(
                      'Modell / Runtime',
                      '${CrashDiagnosticsService.instance.lastBreadcrumb['modelId'] ?? '–'} · '
                          '${CrashDiagnosticsService.instance.lastBreadcrumb['runtime'] ?? 'LiteRT-LM'}',
                    ),
                  ],
                ),
                _section(
                  context,
                  strings.aiVoiceSection,
                  [
                    _row(
                      strings.provider,
                      '${SettingsService.instance.provider} · '
                          '${_model?['engine'] ?? strings.unknown}',
                    ),
                    _row(
                      strings.modelLabel,
                      _model?['selectedModelId']?.toString() ??
                          SettingsService.instance.model,
                    ),
                    _row(strings.appLanguageLabel, SettingsService.instance.appLanguage),
                    _row(strings.speechLocale, SettingsService.instance.speechLocale),
                    _row(
                      strings.localModel,
                      _model == null
                          ? strings.unknown
                          : _model?['selectedModelInstalled'] == true ||
                                  _model?['modelInstalled'] == true
                              ? strings.installed
                              : strings.notInstalled,
                    ),
                    _row(
                      strings.modelLoaded,
                      '${_yesNo(strings, _model?['modelLoaded'] == true)} · '
                          '${_model?['modelState'] ?? strings.unknown}',
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    strings.diagnosticsPrivacy,
                  ),
                ),
              ],
            ),
    );
  }

  String _yesNo(AppLocalizations strings, bool? value) => value == null
      ? strings.unknown
      : value
          ? strings.yes
          : strings.no;

  Widget _section(BuildContext context, String title, List<Widget> children) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            ...children,
          ],
        ),
      ),
    );
  }

  Widget _row(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: 132, child: Text(label)),
            Expanded(child: Text(value)),
          ],
        ),
      );
}
