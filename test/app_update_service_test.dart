import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:private_agent/services/app_update_service.dart';

const _channel = MethodChannel('com.privateagent/updates');
const _signer = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
const _otherSigner = 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, null);
  });

  void mockInstalledInfo({
    String packageName = JarvisUpdateService.stablePackageName,
    int versionCode = 3,
    String versionName = '1.2.0',
    String signer = _signer,
  }) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async {
      if (call.method == 'getAppInfo') {
        return <String, Object>{
          'packageName': packageName,
          'versionName': versionName,
          'versionCode': versionCode,
          'signerSha256': <String>[signer],
          'canRequestInstallPackages': true,
        };
      }
      return null;
    });
  }

  Map<String, Object> releaseResponse() => <String, Object>{
        'tag_name': 'v1.2.1',
        'assets': <Map<String, Object>>[
          <String, Object>{
            'name': 'jarvis-update.json',
            'browser_download_url':
                'https://github.com/dennisaga91-cyber/Jarvis/releases/download/v1.2.1/jarvis-update.json',
          },
          <String, Object>{
            'name': 'JARVIS-1.2.1-4.apk',
            'browser_download_url':
                'https://github.com/dennisaga91-cyber/Jarvis/releases/download/v1.2.1/JARVIS-1.2.1-4.apk',
          },
        ],
      };

  Map<String, Object> updateManifest({String signer = _signer}) =>
      <String, Object>{
        'schemaVersion': 1,
        'packageName': JarvisUpdateService.stablePackageName,
        'versionName': '1.2.1',
        'versionCode': 4,
        'apkAsset': 'JARVIS-1.2.1-4.apk',
        'apkSha256': 'cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc',
        'signerCertificateSha256': signer,
        'changelog': 'Sicherheits- und Qualitätsverbesserungen.',
      };

  test('does not offer a stable update for the preview package', () async {
    mockInstalledInfo(
      packageName: 'com.privateagent.private_agent.preview',
    );
    final client = MockClient((request) async {
      fail('Preview package must not query the stable release endpoint.');
    });
    final service = JarvisUpdateService(client: client);

    final result = await service.checkForUpdates();

    expect(result.update, isNull);
    expect(result.message, contains('Preview-Version'));
    service.dispose();
  });

  test('reports when no official stable release exists', () async {
    mockInstalledInfo();
    final client = MockClient((request) async => http.Response('{}', 404));
    final service = JarvisUpdateService(client: client);

    final result = await service.checkForUpdates();

    expect(result.update, isNull);
    expect(result.message, contains('noch kein offizielles Stable-Release'));
    service.dispose();
  });

  test('recognizes a newer release signed with the installed key', () async {
    mockInstalledInfo();
    final client = MockClient((request) async {
      if (request.url.path.endsWith('/releases/latest')) {
        return http.Response(jsonEncode(releaseResponse()), 200);
      }
      if (request.url.path.endsWith('/jarvis-update.json')) {
        return http.Response(jsonEncode(updateManifest()), 200);
      }
      fail('Unexpected release URL: ${request.url}');
    });
    final service = JarvisUpdateService(client: client);

    final result = await service.checkForUpdates();

    expect(result.update, isNotNull);
    expect(result.update!.versionName, '1.2.1');
    expect(result.update!.versionCode, 4);
    expect(result.update!.apkSha256, 'cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc');
    service.dispose();
  });

  test('blocks a release signed with a different certificate', () async {
    mockInstalledInfo();
    final client = MockClient((request) async {
      if (request.url.path.endsWith('/releases/latest')) {
        return http.Response(jsonEncode(releaseResponse()), 200);
      }
      if (request.url.path.endsWith('/jarvis-update.json')) {
        return http.Response(
          jsonEncode(updateManifest(signer: _otherSigner)),
          200,
        );
      }
      fail('Unexpected release URL: ${request.url}');
    });
    final service = JarvisUpdateService(client: client);

    await expectLater(
      service.checkForUpdates(),
      throwsA(
        isA<JarvisUpdateException>().having(
          (error) => error.message,
          'message',
          contains('Signaturschlüssel stimmt nicht'),
        ),
      ),
    );
    service.dispose();
  });

  test('rejects a release manifest with an unsupported schema', () async {
    mockInstalledInfo();
    final client = MockClient((request) async {
      if (request.url.path.endsWith('/releases/latest')) {
        return http.Response(jsonEncode(releaseResponse()), 200);
      }
      if (request.url.path.endsWith('/jarvis-update.json')) {
        return http.Response(
          jsonEncode(<String, Object>{'schemaVersion': 99}),
          200,
        );
      }
      fail('Unexpected release URL: ${request.url}');
    });
    final service = JarvisUpdateService(client: client);

    await expectLater(
      service.checkForUpdates(),
      throwsA(isA<JarvisUpdateException>()),
    );
    service.dispose();
  });
}
