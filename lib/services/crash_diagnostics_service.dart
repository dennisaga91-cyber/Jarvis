import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'diagnostic_report.dart';
import 'settings_service.dart';

/// Persistent, redacted crash breadcrumbs for Chat, Agent and JARVIS.
class CrashDiagnosticsService extends ChangeNotifier {
  CrashDiagnosticsService._();
  static final CrashDiagnosticsService instance = CrashDiagnosticsService._();

  static const _prefsKey = 'jarvis_crash_breadcrumb_v1';
  static const MethodChannel _channel = MethodChannel(
    'com.privateagent/crash_diagnostics',
  );

  Map<String, Object?> _lastBreadcrumb = const {};
  List<Map<String, Object?>> _exitReasons = const [];
  String? _startupExplanation;

  Map<String, Object?> get lastBreadcrumb => _lastBreadcrumb;
  List<Map<String, Object?>> get exitReasons => _exitReasons;
  String? get startupExplanation => _startupExplanation;

  Future<void> recordStep({
    required String step,
    String? mode,
    String? modelId,
    String? errorClass,
    String? errorMessage,
  }) async {
    final payload = <String, Object?>{
      'timestamp': DateTime.now().toUtc().toIso8601String(),
      'mode': mode ?? SettingsService.instance.appMode.name,
      'modelId': modelId ?? SettingsService.instance.model,
      'runtime': SettingsService.instance.provider == 'on_device'
          ? 'LiteRT-LM'
          : SettingsService.instance.provider,
      'lastStep': step,
      'errorClass': errorClass,
      'errorMessage': errorMessage == null
          ? null
          : DiagnosticReport.redactValue(errorMessage),
    };
    _lastBreadcrumb = payload;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsKey, payload.toString());
    } catch (_) {}
    notifyListeners();
  }

  Future<void> evaluatePreviousProcessExit() async {
    await DiagnosticReport.refreshProcessExitReasons();
    _exitReasons = DiagnosticReport.processExitReasons;
    try {
      final native = await _channel.invokeMapMethod<String, Object?>(
        'getLastNativeBreadcrumb',
      );
      if (native != null && native.isNotEmpty) {
        _lastBreadcrumb = {
          ..._lastBreadcrumb,
          ...native.map((key, value) => MapEntry(key, value)),
        };
      }
    } catch (_) {}

    final latest = _exitReasons.isEmpty ? null : _exitReasons.first;
    if (latest == null) {
      _startupExplanation = null;
      notifyListeners();
      return;
    }
    final reason = latest['reasonName']?.toString() ?? 'UNKNOWN';
    final unexpected = const {
      'CRASH',
      'CRASH_NATIVE',
      'LOW_MEMORY',
      'ANR',
      'SIGNALED',
      'INITIALIZATION_FAILURE',
      'EXCESSIVE_RESOURCE_USAGE',
    }.contains(reason);
    if (!unexpected) {
      _startupExplanation = null;
      notifyListeners();
      return;
    }
    final step = _lastBreadcrumb['lastStep'] ?? 'unbekannt';
    final model = _lastBreadcrumb['modelId'] ?? 'unbekannt';
    _startupExplanation =
        'Die App wurde unerwartet beendet ($reason). '
        'Letzter bekannter Schritt: $step. Modell: $model. '
        'Das ist kein normaler RAM-Prüffehler, sondern ein Prozessabbruch durch Android oder die native Laufzeit.';
    notifyListeners();
  }

  @visibleForTesting
  void resetForTests() {
    _lastBreadcrumb = const {};
    _exitReasons = const [];
    _startupExplanation = null;
  }
}
