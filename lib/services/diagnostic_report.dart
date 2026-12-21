import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Builds a privacy-sanitized diagnostics report. Only technical status values
/// are exported; anything resembling secrets or personal data is redacted.
class DiagnosticReport {
  DiagnosticReport._();

  static const MethodChannel _crashChannel = MethodChannel(
    'com.privateagent/crash_diagnostics',
  );

  static String? _lastFlutterError;
  static List<Map<String, Object?>> _processExitReasons = const [];

  /// Last redacted Flutter framework or platform-dispatcher error, if any.
  static String? get lastFlutterError => _lastFlutterError;

  /// Cached Android process-exit reasons from the last refresh.
  static List<Map<String, Object?>> get processExitReasons =>
      List<Map<String, Object?>>.unmodifiable(_processExitReasons);

  /// Stores a redacted technical summary. Prompts and secrets are not kept.
  static void recordFlutterError(Object error, StackTrace? stack) {
    final message = redactValue(error.toString());
    final clipped = message.length > 240
        ? '${message.substring(0, 240)}…'
        : message;
    final rawStack = stack?.toString();
    final frame = rawStack == null
        ? ''
        : rawStack
              .split('\n')
              .map((line) => line.trim())
              .firstWhere((line) => line.isNotEmpty, orElse: () => '');
    final safeFrame = frame.isEmpty ? '' : redactValue(frame);
    _lastFlutterError = safeFrame.isEmpty
        ? '${error.runtimeType}: $clipped'
        : '${error.runtimeType}: $clipped @ $safeFrame';
  }

  /// Replaces the cached exit reasons with already technical fields.
  static void recordProcessExitReasons(List<Map<dynamic, dynamic>> reasons) {
    _processExitReasons = [
      for (final raw in reasons)
        _technicalExitReason(Map<String, Object?>.from(raw)),
    ];
  }

  /// Reads Android 11+ historical process exit reasons. Failures stay empty.
  static Future<void> refreshProcessExitReasons() async {
    try {
      final raw = await _crashChannel.invokeListMethod<dynamic>(
        'getProcessExitReasons',
      );
      recordProcessExitReasons([
        for (final item in raw ?? const <dynamic>[])
          if (item is Map) Map<dynamic, dynamic>.from(item),
      ]);
    } catch (_) {
      _processExitReasons = const [];
    }
  }

  static Map<String, Object?> _technicalExitReason(Map<String, Object?> raw) {
    final description = raw['description']?.toString();
    return <String, Object?>{
      'reason': raw['reason'],
      'reasonName': raw['reasonName']?.toString(),
      'importance': raw['importance'],
      'pssKb': raw['pssKb'],
      'rssKb': raw['rssKb'],
      'timestamp': raw['timestamp'],
      'description': description == null ? null : redactValue(description),
    };
  }

  @visibleForTesting
  static void resetForTests() {
    _lastFlutterError = null;
    _processExitReasons = const [];
  }

  static final RegExp _secretKey = RegExp(
    r'key|token|secret|password|passwort|credential|authorization|cookie|'
    r'message|chat|memory|prompt|transcript|content|email|phone|contact|text',
    caseSensitive: false,
  );

  static final List<RegExp> _valuePatterns = [
    RegExp(r'[\w.+-]+@[\w-]+\.[\w.-]+'),
    RegExp(r'\b(?:sk|ghp|gho|ghs|xox[bap]|AIza)[-_A-Za-z0-9]{16,}'),
    RegExp(r'\b[A-Za-z0-9_\-]{32,}\b'),
    RegExp(r'\+?\d[\d\s().-]{8,}\d'),
  ];

  /// Redacts a single value if it looks like a secret or personal datum.
  static String redactValue(String value) {
    var result = value;
    for (final pattern in _valuePatterns) {
      result = result.replaceAll(pattern, '[redacted]');
    }
    return result;
  }

  static Object? _sanitize(String key, Object? value) {
    if (_secretKey.hasMatch(key)) return '[redacted]';
    if (value is Map) {
      return value.map((k, v) => MapEntry('$k', _sanitize('$k', v)));
    }
    if (value is Iterable) {
      return value.map((v) => _sanitize(key, v)).toList();
    }
    if (value is String) return redactValue(value);
    return value;
  }

  /// Produces a JSON report from named sections of technical metadata.
  static String build(
    Map<String, Map<String, dynamic>?> sections, {
    DateTime? now,
  }) {
    final report = <String, Object?>{
      'generatedAt': (now ?? DateTime.now()).toUtc().toIso8601String(),
      'privacy': 'No messages, memories, screen contents, keys or tokens.',
      'lastFlutterError': _lastFlutterError == null
          ? null
          : redactValue(_lastFlutterError!),
      'processExitReasons': _sanitize(
        'processExitReasons',
        _processExitReasons,
      ),
      for (final entry in sections.entries)
        entry.key: entry.value == null
            ? null
            : _sanitize(entry.key, entry.value),
    };
    return const JsonEncoder.withIndent('  ').convert(report);
  }
}
