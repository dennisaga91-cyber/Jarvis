import 'dart:convert';

/// Builds a privacy-sanitized diagnostics report. Only technical status values
/// are exported; anything resembling secrets or personal data is redacted.
class DiagnosticReport {
  DiagnosticReport._();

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
      for (final entry in sections.entries)
        entry.key: entry.value == null
            ? null
            : _sanitize(entry.key, entry.value),
    };
    return const JsonEncoder.withIndent('  ').convert(report);
  }
}
