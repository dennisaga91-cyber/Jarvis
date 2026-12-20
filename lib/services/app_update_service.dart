import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

/// Checks official JARVIS GitHub Releases and hands verified APKs to Android.
///
/// Android's PackageInstaller still requires the user to confirm installation.
/// The native side rechecks package ID, version, SHA-256 and signing certificate.
class JarvisUpdateService {
  JarvisUpdateService({http.Client? client}) : _client = client ?? http.Client();

  static const String stablePackageName = 'com.privateagent.private_agent';
  static const String _repository = 'dennisaga91-cyber/Jarvis';
  static const String _latestReleaseApi =
      'https://api.github.com/repos/$_repository/releases/latest';
  static const MethodChannel _updateChannel =
      MethodChannel('com.privateagent/updates');

  final http.Client _client;

  Future<InstalledJarvisInfo> getInstalledInfo() async {
    final raw = await _updateChannel.invokeMapMethod<String, dynamic>(
      'getAppInfo',
    );
    if (raw == null) {
      throw const JarvisUpdateException(
        'Android hat keine JARVIS-Paketinformationen zurückgegeben.',
      );
    }
    final signers = (raw['signerSha256'] as List<dynamic>? ?? const [])
        .map((value) => value.toString().toLowerCase())
        .where((value) => RegExp(r'^[a-f0-9]{64}$').hasMatch(value))
        .toSet();

    return InstalledJarvisInfo(
      packageName: raw['packageName']?.toString() ?? '',
      versionName: raw['versionName']?.toString() ?? '',
      versionCode: (raw['versionCode'] as num?)?.toInt() ?? 0,
      signerSha256: signers,
      canRequestInstallPackages:
          raw['canRequestInstallPackages'] == true,
    );
  }

  Future<JarvisUpdateCheckResult> checkForUpdates() async {
    final installed = await getInstalledInfo();
    if (installed.packageName != stablePackageName) {
      return JarvisUpdateCheckResult(
        installed: installed,
        update: null,
        message: 'Diese Installation ist eine Preview-Version '
            '(${installed.packageName}). Sie kann nicht als Stable-Update '
            'aktualisiert werden. Installiere zuerst das erste Stable-Release.',
      );
    }

    final response = await _client
        .get(
          Uri.parse(_latestReleaseApi),
          headers: const {
            'Accept': 'application/vnd.github+json',
            'User-Agent': 'JARVIS-Android-Updater',
          },
        )
        .timeout(const Duration(seconds: 25));

    if (response.statusCode == 404) {
      return JarvisUpdateCheckResult(
        installed: installed,
        update: null,
        message: 'Es wurde noch kein offizielles Stable-Release veröffentlicht.',
      );
    }
    if (response.statusCode != 200) {
      throw JarvisUpdateException(
        'GitHub Release-Abfrage fehlgeschlagen (HTTP ${response.statusCode}).',
      );
    }

    final release = _decodeJsonObject(response.body, 'GitHub Release');
    final assets = release['assets'];
    if (assets is! List) {
      throw const JarvisUpdateException(
        'Die GitHub-Release-Antwort enthält keine Asset-Liste.',
      );
    }

    final assetMaps = assets.whereType<Map<String, dynamic>>().toList();
    final manifestAsset = assetMaps.firstWhere(
      (asset) => asset['name'] == 'jarvis-update.json',
      orElse: () => const <String, dynamic>{},
    );
    final manifestUrl = manifestAsset['browser_download_url']?.toString();
    if (manifestUrl == null || manifestUrl.isEmpty) {
      throw const JarvisUpdateException(
        'Das Release enthält kein jarvis-update.json. '
        'Der Release-Workflow ist möglicherweise noch nicht eingerichtet.',
      );
    }
    _validateGithubReleaseUrl(manifestUrl);

    final manifestResponse = await _client
        .get(
          Uri.parse(manifestUrl),
          headers: const {'User-Agent': 'JARVIS-Android-Updater'},
        )
        .timeout(const Duration(seconds: 25));
    if (manifestResponse.statusCode != 200) {
      throw JarvisUpdateException(
        'Das Update-Manifest konnte nicht geladen werden '
        '(HTTP ${manifestResponse.statusCode}).',
      );
    }

    final manifest = _decodeJsonObject(
      manifestResponse.body,
      'JARVIS Update-Manifest',
    );
    if (manifest['schemaVersion'] != 1) {
      throw const JarvisUpdateException(
        'Die Version des Update-Manifests wird nicht unterstützt.',
      );
    }

    final packageName = manifest['packageName']?.toString() ?? '';
    if (packageName != stablePackageName ||
        packageName != installed.packageName) {
      throw const JarvisUpdateException(
        'Das Update gehört nicht zur installierten JARVIS-Paket-ID.',
      );
    }

    final versionCode = (manifest['versionCode'] as num?)?.toInt() ?? 0;
    final versionName = manifest['versionName']?.toString() ?? '';
    final apkName = manifest['apkAsset']?.toString() ?? '';
    final apkSha256 = manifest['apkSha256']?.toString().toLowerCase() ?? '';
    final signerSha256 =
        manifest['signerCertificateSha256']?.toString().toLowerCase() ?? '';
    final changelog = manifest['changelog']?.toString() ?? '';

    if (versionCode <= 0 ||
        versionName.isEmpty ||
        apkName.isEmpty ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(apkSha256) ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(signerSha256)) {
      throw const JarvisUpdateException(
        'Das Update-Manifest enthält unvollständige Versions- oder Prüfdaten.',
      );
    }

    if (!installed.signerSha256.contains(signerSha256)) {
      throw const JarvisUpdateException(
        'Der Release-Signaturschlüssel stimmt nicht mit der installierten '
        'JARVIS-Version überein. Das Update wird aus Sicherheitsgründen blockiert.',
      );
    }

    final apkAsset = assetMaps.firstWhere(
      (asset) => asset['name'] == apkName,
      orElse: () => const <String, dynamic>{},
    );
    final apkUrl = apkAsset['browser_download_url']?.toString() ?? '';
    if (apkUrl.isEmpty) {
      throw const JarvisUpdateException(
        'Die im Manifest angegebene APK fehlt im GitHub-Release.',
      );
    }
    _validateGithubReleaseUrl(apkUrl);

    final update = JarvisUpdateInfo(
      versionName: versionName,
      versionCode: versionCode,
      apkName: apkName,
      apkUrl: apkUrl,
      apkSha256: apkSha256,
      signerSha256: signerSha256,
      changelog: changelog,
    );

    if (versionCode <= installed.versionCode) {
      return JarvisUpdateCheckResult(
        installed: installed,
        update: null,
        message: 'JARVIS ist aktuell (${installed.versionName}, '
            'Build ${installed.versionCode}).',
      );
    }

    return JarvisUpdateCheckResult(
      installed: installed,
      update: update,
      message: 'Eine neue Version ist verfügbar.',
    );
  }

  Future<String> downloadAndInstall(JarvisUpdateInfo update) async {
    _validateGithubReleaseUrl(update.apkUrl);
    final cache = await getTemporaryDirectory();
    final updateDirectory = Directory(
      '${cache.path}${Platform.pathSeparator}jarvis-updates',
    );
    await updateDirectory.create(recursive: true);

    final safeName = update.apkName.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final apkFile = File(
      '${updateDirectory.path}${Platform.pathSeparator}$safeName',
    );
    if (await apkFile.exists()) {
      await apkFile.delete();
    }

    final request = http.Request('GET', Uri.parse(update.apkUrl))
      ..headers['User-Agent'] = 'JARVIS-Android-Updater';
    final streamed = await _client
        .send(request)
        .timeout(const Duration(minutes: 2));
    if (streamed.statusCode != 200) {
      throw JarvisUpdateException(
        'APK-Download fehlgeschlagen (HTTP ${streamed.statusCode}).',
      );
    }
    const maximumApkBytes = 512 * 1024 * 1024;
    final contentLength = streamed.contentLength;
    if (contentLength != null && contentLength > maximumApkBytes) {
      throw const JarvisUpdateException(
        'Die Update-APK überschreitet 512 MiB. Download wurde abgebrochen.',
      );
    }

    final sink = apkFile.openWrite();
    var downloadedBytes = 0;
    try {
      await for (final chunk in streamed.stream.timeout(
        const Duration(minutes: 3),
      )) {
        downloadedBytes += chunk.length;
        if (downloadedBytes > maximumApkBytes) {
          throw const JarvisUpdateException(
            'Die Update-APK überschreitet 512 MiB. Download wurde abgebrochen.',
          );
        }
        sink.add(chunk);
      }
      await sink.flush();
      if (contentLength != null && downloadedBytes != contentLength) {
        throw const JarvisUpdateException(
          'Der APK-Download wurde unvollständig übertragen.',
        );
      }
    } catch (_) {
      await sink.close();
      if (await apkFile.exists()) await apkFile.delete();
      rethrow;
    }
    await sink.close();

    if (downloadedBytes <= 0 ||
        !await apkFile.exists() ||
        await apkFile.length() != downloadedBytes) {
      if (await apkFile.exists()) await apkFile.delete();
      throw const JarvisUpdateException(
        'Die heruntergeladene APK ist leer oder unvollständig.',
      );
    }

    final actualSha256 =
        (await sha256.bind(apkFile.openRead()).first).toString().toLowerCase();
    if (actualSha256 != update.apkSha256) {
      await apkFile.delete();
      throw const JarvisUpdateException(
        'SHA-256-Prüfung fehlgeschlagen. Die APK wurde gelöscht.',
      );
    }

    final result = await _updateChannel.invokeMapMethod<String, dynamic>(
      'installVerifiedApk',
      <String, Object>{
        'path': apkFile.path,
        'sha256': update.apkSha256,
        'packageName': stablePackageName,
        'versionCode': update.versionCode,
        'signerSha256': update.signerSha256,
      },
    );
    final status = result?['status']?.toString() ?? '';
    if (status != 'permission_required' && status != 'installer_launched') {
      throw const JarvisUpdateException(
        'Android hat den Installationsdialog nicht geöffnet.',
      );
    }
    return status;
  }

  Map<String, dynamic> _decodeJsonObject(String body, String label) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) return decoded;
    } on FormatException {
      // Replaced with a safe, user-facing message below.
    }
    throw JarvisUpdateException('$label ist kein gültiges JSON-Objekt.');
  }

  void _validateGithubReleaseUrl(String value) {
    final uri = Uri.tryParse(value);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host != 'github.com' ||
        uri.userInfo.isNotEmpty) {
      throw const JarvisUpdateException(
        'Das Release enthält eine nicht erlaubte Download-Adresse.',
      );
    }
  }

  void dispose() {
    _client.close();
  }
}

class InstalledJarvisInfo {
  const InstalledJarvisInfo({
    required this.packageName,
    required this.versionName,
    required this.versionCode,
    required this.signerSha256,
    required this.canRequestInstallPackages,
  });

  final String packageName;
  final String versionName;
  final int versionCode;
  final Set<String> signerSha256;
  final bool canRequestInstallPackages;
}

class JarvisUpdateInfo {
  const JarvisUpdateInfo({
    required this.versionName,
    required this.versionCode,
    required this.apkName,
    required this.apkUrl,
    required this.apkSha256,
    required this.signerSha256,
    required this.changelog,
  });

  final String versionName;
  final int versionCode;
  final String apkName;
  final String apkUrl;
  final String apkSha256;
  final String signerSha256;
  final String changelog;
}

class JarvisUpdateCheckResult {
  const JarvisUpdateCheckResult({
    required this.installed,
    required this.update,
    required this.message,
  });

  final InstalledJarvisInfo installed;
  final JarvisUpdateInfo? update;
  final String message;
}

class JarvisUpdateException implements Exception {
  const JarvisUpdateException(this.message);
  final String message;

  @override
  String toString() => message;
}
