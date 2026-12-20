import 'package:flutter_test/flutter_test.dart';
import '../lib/services/app_update_service.dart';

void main() {
  const validManifest = <String, dynamic>{
    'packageName': 'com.privateagent.private_agent',
    'versionName': '1.2.1',
    'versionCode': 4,
    'apkAssetName': 'Jarvis-1.2.1.apk',
    'sha256': '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
    'releaseNotes': 'Update test',
  };

  group('JarvisUpdateManifest', () {
    test('parses a valid stable release manifest', () {
      final manifest = JarvisUpdateManifest.fromJson(validManifest);

      expect(manifest.packageName, 'com.privateagent.private_agent');
      expect(manifest.versionName, '1.2.1');
      expect(manifest.versionCode, 4);
      expect(manifest.apkAssetName, 'Jarvis-1.2.1.apk');
      expect(manifest.sha256, validManifest['sha256']);
      expect(manifest.releaseNotes, 'Update test');
    });

    test('rejects preview or unrelated package IDs', () {
      final json = Map<String, dynamic>.from(validManifest)
        ..['packageName'] = 'com.privateagent.private_agent.preview';

      expect(
        () => JarvisUpdateManifest.fromJson(json),
        throwsA(isA<FormatException>()),
      );
    });

    test('rejects invalid SHA-256 values', () {
      final json = Map<String, dynamic>.from(validManifest)
        ..['sha256'] = 'not-a-hash';

      expect(
        () => JarvisUpdateManifest.fromJson(json),
        throwsA(isA<FormatException>()),
      );
    });

    test('rejects APK names outside the expected release naming scheme', () {
      final json = Map<String, dynamic>.from(validManifest)
        ..['apkAssetName'] = '../other-app.apk';

      expect(
        () => JarvisUpdateManifest.fromJson(json),
        throwsA(isA<FormatException>()),
      );
    });

    test('rejects missing or non-numeric version codes', () {
      final json = Map<String, dynamic>.from(validManifest)
        ..['versionCode'] = '5';

      expect(
        () => JarvisUpdateManifest.fromJson(json),
        throwsA(isA<FormatException>()),
      );
    });
  });
}
