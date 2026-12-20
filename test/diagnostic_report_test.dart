import 'package:flutter_test/flutter_test.dart';
import 'package:private_agent/services/diagnostic_report.dart';

void main() {
  test('diagnostic report redacts secrets and private content', () {
    final report = DiagnosticReport.build({
      'device': {'model': 'SM-S931B', 'apiKey': 'abc', 'lastMessage': 'hi'},
      'note': {'mail': 'dennis@example.com', 'ok': 'fine'},
    }, now: DateTime.utc(2026, 12, 20));
    expect(report, contains('SM-S931B'));
    expect(report, isNot(contains('abc')));
    expect(report, isNot(contains('"hi"')));
    expect(report, isNot(contains('dennis@example.com')));
    expect(report, contains('fine'));
  });
}
