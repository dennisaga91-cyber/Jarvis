import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:private_agent/services/app_update_service.dart';

const _channel = MethodChannel('com.privateagent/updates');
const _signer =
    'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
const _otherSigner =
    'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory temporaryDirectory;

  setUp(() async {
    temporaryDirectory = await Directory.systemTemp.createTemp(
      'jarvis-update-test-',
    );
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, null);
    if (await temporaryDirectory.exists()) {
      await temporaryDirectory.delete(recursive: true);
    }
  });

  void mockInstalledInfo({
    String packageName = JarvisUpdateService.stablePackageName,
    int versionCode = 3,
    String versionName = '1.2.0',
    String signer = _signer,
    List<Map<String, Object>>? snapshots,
    void Function(Map<String, Object> arguments)? onInstall,
  }) {
    var snapshotIndex = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async {
          if (call.method == 'getAppInfo') {
            if (snapshots != null && snapshots.isNotEmpty) {
              final index = snapshotIndex < snapshots.length
                  ? snapshotIndex
                  : snapshots.length - 1;
              snapshotIndex++;
              return snapshots[index];
            }
            return <String, Object>{
              'packageName': packageName,
              'versionName': versionName,
              'versionCode': versionCode,
              'signerSha256': <String>[signer],
              'canRequestInstallPackages': true,
            };
          }
          if (call.method == 'installVerifiedApk') {
            onInstall?.call(
              Map<String, Object>.from(
                (call.arguments as Map).cast<String, Object>(),
              ),
            );
            return <String, Object>{'status': 'installer_launched'};
          }
          return null;
        });
  }

  JarvisUpdateService createService(http.Client client, {int? maxApkBytes}) {
    if (maxApkBytes == null) {
      return JarvisUpdateService(
        client: client,
        temporaryDirectoryProvider: () async => temporaryDirectory,
      );
    }
    return JarvisUpdateService(
      client: client,
      temporaryDirectoryProvider: () async => temporaryDirectory,
      maxApkBytes: maxApkBytes,
    );
  }

  Future<(JarvisUpdateService, JarvisUpdateInfo)> prepareUpdate(
    http.Client client, {
    int? maxApkBytes,
  }) async {
    mockInstalledInfo();
    final service = createService(client, maxApkBytes: maxApkBytes);
    final result = await service.checkForUpdates();
    return (service, result.update!);
  }

  http.StreamedResponse responseFor(
    List<int> bytes, {
    int statusCode = 200,
    int? contentLength,
  }) => http.StreamedResponse(
    Stream<List<int>>.value(bytes),
    statusCode,
    contentLength: contentLength,
  );

  Map<String, Object> releaseResponse({
    String versionName = '1.2.1',
    int versionCode = 4,
  }) => <String, Object>{
    'tag_name': 'v$versionName',
    'prerelease': false,
    'assets': <Map<String, Object>>[
      <String, Object>{
        'name': 'jarvis-update.json',
        'browser_download_url':
            'https://github.com/dennisaga91-cyber/Jarvis/releases/download/v1.2.1/jarvis-update.json',
      },
      <String, Object>{
        'name': 'JARVIS-$versionName-$versionCode.apk',
        'browser_download_url':
            'https://github.com/dennisaga91-cyber/Jarvis/releases/download/v$versionName/JARVIS-$versionName-$versionCode.apk',
      },
    ],
  };

  Map<String, Object> updateManifest({
    String signer = _signer,
    String packageName = JarvisUpdateService.stablePackageName,
    String versionName = '1.2.1',
    Object versionCode = 4,
    String? sha256Hash,
  }) => <String, Object>{
    'schemaVersion': 1,
    'packageName': packageName,
    'versionName': versionName,
    'versionCode': versionCode,
    'apkAsset': 'JARVIS-$versionName-$versionCode.apk',
    'apkSha256':
        sha256Hash ??
        'cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc',
    'signerCertificateSha256': signer,
    'changelog': 'Sicherheits- und Qualitätsverbesserungen.',
  };

  Future<http.StreamedResponse> updateResponse(
    http.BaseRequest request, {
    required List<int> apkBytes,
    required String apkSha256,
    int? contentLength,
    int maxStatusCode = 200,
  }) async {
    if (request.url.path.endsWith('/releases')) {
      return responseFor(
        utf8.encode(jsonEncode(<Map<String, Object>>[releaseResponse()])),
        contentLength: null,
      );
    }
    if (request.url.path.endsWith('/jarvis-update.json')) {
      return responseFor(
        utf8.encode(jsonEncode(updateManifest(sha256Hash: apkSha256))),
      );
    }
    if (request.url.path.endsWith('.apk')) {
      return responseFor(
        apkBytes,
        statusCode: maxStatusCode,
        contentLength: contentLength,
      );
    }
    throw StateError('Unexpected update URL: ${request.url}');
  }

  test('does not offer a stable update for the preview package', () async {
    mockInstalledInfo(packageName: 'com.privateagent.private_agent.preview');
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

  test(
    'ignores Termux and preview releases when selecting the app release',
    () async {
      mockInstalledInfo();
      final client = MockClient((request) async {
        if (request.url.path.endsWith('/releases')) {
          return http.Response(
            jsonEncode(<Map<String, Object>>[
              <String, Object>{
                'tag_name': 'termux-widget-hub-v1.0.0',
                'prerelease': false,
                'assets': <Object>[],
              },
              <String, Object>{
                ...releaseResponse(versionName: '9.0.0-preview'),
                'prerelease': false,
              },
              <String, Object>{
                ...releaseResponse(),
                'tag_name': 'v9.0.0-preview',
                'prerelease': true,
              },
              releaseResponse(),
            ]),
            200,
          );
        }
        if (request.url.path.endsWith('/jarvis-update.json')) {
          return http.Response(jsonEncode(updateManifest()), 200);
        }
        fail('Unexpected release URL: ${request.url}');
      });
      final service = createService(client);

      final result = await service.checkForUpdates();

      expect(result.update?.versionName, '1.2.1');
      service.dispose();
    },
  );

  test('recognizes a newer release signed with the installed key', () async {
    mockInstalledInfo();
    final client = MockClient((request) async {
      if (request.url.path.endsWith('/releases')) {
        return http.Response(
          jsonEncode(<Map<String, Object>>[releaseResponse()]),
          200,
        );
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
    expect(
      result.update!.apkSha256,
      'cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc',
    );
    service.dispose();
  });

  test('blocks a release signed with a different certificate', () async {
    mockInstalledInfo();
    final client = MockClient((request) async {
      if (request.url.path.endsWith('/releases')) {
        return http.Response(
          jsonEncode(<Map<String, Object>>[releaseResponse()]),
          200,
        );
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

  test('rejects a manifest for another Android package ID', () async {
    mockInstalledInfo();
    final client = MockClient((request) async {
      if (request.url.path.endsWith('/releases')) {
        return http.Response(
          jsonEncode(<Map<String, Object>>[releaseResponse()]),
          200,
        );
      }
      if (request.url.path.endsWith('/jarvis-update.json')) {
        return http.Response(
          jsonEncode(
            updateManifest(
              packageName: 'com.privateagent.private_agent.preview',
            ),
          ),
          200,
        );
      }
      fail('Unexpected release URL: ${request.url}');
    });
    final service = createService(client);

    await expectLater(
      service.checkForUpdates(),
      throwsA(
        isA<JarvisUpdateException>().having(
          (error) => error.message,
          'message',
          contains('Paket-ID'),
        ),
      ),
    );
    service.dispose();
  });

  test(
    'rejects a manifest version inconsistent with its release tag',
    () async {
      mockInstalledInfo();
      final client = MockClient((request) async {
        if (request.url.path.endsWith('/releases')) {
          return http.Response(
            jsonEncode(<Map<String, Object>>[releaseResponse()]),
            200,
          );
        }
        if (request.url.path.endsWith('/jarvis-update.json')) {
          return http.Response(
            jsonEncode(updateManifest(versionName: '1.2.2')),
            200,
          );
        }
        fail('Unexpected release URL: ${request.url}');
      });
      final service = createService(client);

      await expectLater(
        service.checkForUpdates(),
        throwsA(isA<JarvisUpdateException>()),
      );
      service.dispose();
    },
  );

  test('rejects a release manifest with an unsupported schema', () async {
    mockInstalledInfo();
    final client = MockClient((request) async {
      if (request.url.path.endsWith('/releases')) {
        return http.Response(
          jsonEncode(<Map<String, Object>>[releaseResponse()]),
          200,
        );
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

  test(
    'removes a partial APK after the download stream is interrupted',
    () async {
      final apkBytes = <int>[1, 2, 3, 4];
      final apkHash = sha256.convert(apkBytes).toString();
      final client = _InterruptedDownloadClient(
        (request) => updateResponse(
          request,
          apkBytes: apkBytes,
          apkSha256: apkHash,
          contentLength: apkBytes.length,
        ),
      );
      final (service, update) = await prepareUpdate(client);
      final partial = File(
        '${temporaryDirectory.path}${Platform.pathSeparator}jarvis-updates'
        '${Platform.pathSeparator}${update.apkName}.part',
      );

      await expectLater(
        service.downloadAndInstall(update),
        throwsA(isA<IOException>()),
      );

      expect(await partial.exists(), isFalse);
      service.dispose();
    },
  );

  test('downloads and verifies an APK without Content-Length', () async {
    final apkBytes = <int>[1, 3, 5, 7];
    final apkHash = sha256.convert(apkBytes).toString();
    var installCalled = false;
    mockInstalledInfo(onInstall: (_) => installCalled = true);
    final client = _CallbackClient(
      (request) =>
          updateResponse(request, apkBytes: apkBytes, apkSha256: apkHash),
    );
    final service = createService(client);
    final update = (await service.checkForUpdates()).update!;

    expect(await service.downloadAndInstall(update), 'installer_launched');
    expect(installCalled, isTrue);
    service.dispose();
  });

  test('rejects a streamed APK larger than the configured maximum', () async {
    final apkBytes = <int>[1, 2, 3, 4, 5];
    final apkHash = sha256.convert(apkBytes).toString();
    mockInstalledInfo();
    final client = _CallbackClient(
      (request) =>
          updateResponse(request, apkBytes: apkBytes, apkSha256: apkHash),
    );
    final service = createService(client, maxApkBytes: 4);
    final update = (await service.checkForUpdates()).update!;
    final partial = File(
      '${temporaryDirectory.path}${Platform.pathSeparator}jarvis-updates'
      '${Platform.pathSeparator}${update.apkName}.part',
    );

    await expectLater(
      service.downloadAndInstall(update),
      throwsA(isA<JarvisUpdateException>()),
    );

    expect(await partial.exists(), isFalse);
    service.dispose();
  });

  test('rejects an APK with an incorrect SHA-256 hash', () async {
    final apkBytes = <int>[1, 2, 3, 4];
    mockInstalledInfo();
    final client = _CallbackClient(
      (request) => updateResponse(
        request,
        apkBytes: apkBytes,
        apkSha256:
            'dddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddd',
        contentLength: apkBytes.length,
      ),
    );
    final service = createService(client);
    final update = (await service.checkForUpdates()).update!;
    final apkFile = File(
      '${temporaryDirectory.path}${Platform.pathSeparator}jarvis-updates'
      '${Platform.pathSeparator}${update.apkName}',
    );

    await expectLater(
      service.downloadAndInstall(update),
      throwsA(isA<JarvisUpdateException>()),
    );

    expect(await apkFile.exists(), isFalse);
    service.dispose();
  });

  test('cleans damaged partial files while checking for updates', () async {
    final updateDirectory = Directory(
      '${temporaryDirectory.path}${Platform.pathSeparator}jarvis-updates',
    )..createSync();
    final damaged = File(
      '${updateDirectory.path}${Platform.pathSeparator}damaged.apk.part',
    )..writeAsStringSync('truncated');
    final apkBytes = <int>[2, 4, 6, 8];
    final apkHash = sha256.convert(apkBytes).toString();
    final client = _CallbackClient(
      (request) =>
          updateResponse(request, apkBytes: apkBytes, apkSha256: apkHash),
    );
    mockInstalledInfo();
    final service = createService(client);

    await service.checkForUpdates();

    expect(await damaged.exists(), isFalse);
    service.dispose();
  });

  test(
    'rechecks installed package state immediately before installer handoff',
    () async {
      final apkBytes = <int>[3, 6, 9];
      final apkHash = sha256.convert(apkBytes).toString();
      final changedInstall = <String, Object>{
        'packageName': 'com.privateagent.private_agent.preview',
        'versionName': '1.2.0',
        'versionCode': 3,
        'signerSha256': <String>[_signer],
        'canRequestInstallPackages': true,
      };
      mockInstalledInfo(
        snapshots: [
          <String, Object>{
            'packageName': JarvisUpdateService.stablePackageName,
            'versionName': '1.2.0',
            'versionCode': 3,
            'signerSha256': <String>[_signer],
            'canRequestInstallPackages': true,
          },
          <String, Object>{
            'packageName': JarvisUpdateService.stablePackageName,
            'versionName': '1.2.0',
            'versionCode': 3,
            'signerSha256': <String>[_signer],
            'canRequestInstallPackages': true,
          },
          changedInstall,
        ],
      );
      var installCalled = false;
      final client = _CallbackClient(
        (request) => updateResponse(
          request,
          apkBytes: apkBytes,
          apkSha256: apkHash,
          contentLength: apkBytes.length,
        ),
      );
      final service = createService(client);
      final update = (await service.checkForUpdates()).update!;

      await expectLater(
        service.downloadAndInstall(update),
        throwsA(isA<JarvisUpdateException>()),
      );

      expect(installCalled, isFalse);
      service.dispose();
    },
  );
}

class _CallbackClient extends http.BaseClient {
  _CallbackClient(this._callback);

  final Future<http.StreamedResponse> Function(http.BaseRequest) _callback;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) =>
      _callback(request);
}

class _InterruptedDownloadClient extends _CallbackClient {
  _InterruptedDownloadClient(
    Future<http.StreamedResponse> Function(http.BaseRequest) callback,
  ) : super(callback);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (request.url.path.endsWith('.apk')) {
      final stream = Stream<List<int>>.multi((controller) {
        controller.add(<int>[1, 2]);
        controller.addError(
          const SocketException('simulated interrupted stream'),
        );
        controller.close();
      });
      return http.StreamedResponse(stream, 200);
    }
    return super.send(request);
  }
}
