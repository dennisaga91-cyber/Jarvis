import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:private_agent/services/diagnostic_report.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(DiagnosticReport.resetForTests);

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
    expect(report, contains('"lastFlutterError": null'));
    expect(report, contains('"processExitReasons": []'));
  });

  test('diagnostic report includes redacted crash and exit reasons', () async {
    DiagnosticReport.recordFlutterError(
      Exception(
        'failed for user@example.com token sk-abcdefghijklmnopqrstuvwxyz012345',
      ),
      StackTrace.fromString('#0 main (package:private_agent/main.dart:1)'),
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('com.privateagent/crash_diagnostics'),
          (call) async {
            expect(call.method, 'getProcessExitReasons');
            return <Map<String, Object?>>[
              {
                'reason': 3,
                'reasonName': 'LOW_MEMORY',
                'importance': 100,
                'pssKb': 1200000,
                'rssKb': 1800000,
                'timestamp': 123,
                'description':
                    'oom user@example.com ghp_abcdefghijklmnopqrstuvwxyz prompt secret',
              },
            ];
          },
        );

    await DiagnosticReport.refreshProcessExitReasons();
    final report = DiagnosticReport.build(
      const {},
      now: DateTime.utc(2026, 12, 21),
    );

    expect(report, contains('lastFlutterError'));
    expect(report, contains('processExitReasons'));
    expect(report, contains('LOW_MEMORY'));
    expect(report, contains('1200000'));
    expect(report, isNot(contains('user@example.com')));
    expect(report, isNot(contains('sk-abcdefghijklmnopqrstuvwxyz012345')));
    expect(report, isNot(contains('ghp_abcdefghijklmnopqrstuvwxyz')));
  });
}
