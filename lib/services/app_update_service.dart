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
  JarvisUpdateService({
    http.Client? client,
    Future<Directory> Function()? temporaryDirectoryProvider,
    int maxApkBytes = _maximumApkBytes,
  }) : _client = client ?? http.Client(),
       _temporaryDirectoryProvider =
           temporaryDirectoryProvider ?? getTemporaryDirectory,
       _maxApkBytes = maxApkBytes {
    if (maxApkBytes <= 0 || maxApkBytes > _maximumApkBytes) {
      throw ArgumentError.value(
        maxApkBytes,
        'maxApkBytes',
        'Must be between 1 and $_maximumApkBytes bytes.',
      );
    }
  }

  static const String stablePackageName = 'com.privateagent.private_agent';
  static const int _maximumApkBytes = 512 * 1024 * 1024;
  static const String _repository = 'dennisaga91-cyber/Jarvis';
  static const String _releasesApi =
      'https://api.github.com/repos/$_repository/releases?per_page=100';
  static const MethodChannel _updateChannel = MethodChannel(
    'com.privateagent/updates',
  );

  final http.Client _client;
  final Future<Directory> Function() _temporaryDirectoryProvider;
  final int _maxApkBytes;
  bool _downloadInProgress = false;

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
      canRequestInstallPackages: raw['canRequestInstallPackages'] == true,
    );
  }

  Future<JarvisUpdateCheckResult> checkForUpdates() async {
    await _cleanIncompleteDownloads();
    final installed = await getInstalledInfo();
    if (installed.packageName != stablePackageName) {
      return JarvisUpdateCheckResult(
        installed: installed,
        update: null,
        message:
            'Diese Installation ist eine Preview-Version '
            '(${installed.packageName}). Sie kann nicht als Stable-Update '
            'aktualisiert werden. Installiere zuerst das erste Stable-Release.',
      );
    }

    final response = await _client
        .get(
          Uri.parse(_releasesApi),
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
        message:
            'Es wurde noch kein offizielles Stable-Release veröffentlicht.',
      );
    }
    if (response.statusCode != 200) {
      throw JarvisUpdateException(
        'GitHub Release-Abfrage fehlgeschlagen (HTTP ${response.statusCode}).',
      );
    }

    final decodedReleases = _decodeJsonList(response.body, 'GitHub Releases');
    Map<String, dynamic>? release;
    for (final candidate in decodedReleases.whereType<Map<String, dynamic>>()) {
      if (candidate['prerelease'] != true &&
          RegExp(
            r'^v\d+\.\d+\.\d+$',
          ).hasMatch(candidate['tag_name']?.toString() ?? '')) {
        release = candidate;
        break;
      }
    }
    if (release == null) {
      return JarvisUpdateCheckResult(
        installed: installed,
        update: null,
        message:
            'Es wurde noch kein offizielles Stable-Release veröffentlicht.',
      );
    }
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
    if (manifest['schemaVersion'] is! int || manifest['schemaVersion'] != 1) {
      throw const JarvisUpdateException(
        'Die Version des Update-Manifests wird nicht unterstützt.',
      );
    }

    final tagName = release['tag_name']?.toString() ?? '';
    final packageName = manifest['packageName']?.toString() ?? '';
    if (packageName != stablePackageName ||
        packageName != installed.packageName) {
      throw const JarvisUpdateException(
        'Das Update gehört nicht zur installierten JARVIS-Paket-ID.',
      );
    }

    final rawVersionCode = manifest['versionCode'];
    final versionCode = rawVersionCode is int ? rawVersionCode : 0;
    final versionName = manifest['versionName']?.toString() ?? '';
    final apkName = manifest['apkAsset']?.toString() ?? '';
    final apkSha256 = manifest['apkSha256']?.toString().toLowerCase() ?? '';
    final signerSha256 =
        manifest['signerCertificateSha256']?.toString().toLowerCase() ?? '';
    final changelog = manifest['changelog']?.toString() ?? '';

    if (versionCode <= 0 ||
        !RegExp(r'^\d+\.\d+\.\d+(?:-[0-9A-Za-z.-]+)?$').hasMatch(versionName) ||
        tagName != 'v$versionName' ||
        apkName != 'JARVIS-$versionName-$versionCode.apk' ||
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
      packageName: packageName,
      installedVersionName: installed.versionName,
      installedVersionCode: installed.versionCode,
      installedSignerSha256: Set.unmodifiable(installed.signerSha256),
    );

    if (versionCode <= installed.versionCode) {
      return JarvisUpdateCheckResult(
        installed: installed,
        update: null,
        message:
            'JARVIS ist aktuell (${installed.versionName}, '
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
    if (_downloadInProgress) {
      throw const JarvisUpdateException(
        'Ein JARVIS-Update wird bereits heruntergeladen.',
      );
    }
    _downloadInProgress = true;
    try {
      return await _downloadAndInstall(update);
    } finally {
      _downloadInProgress = false;
    }
  }

  Future<String> _downloadAndInstall(JarvisUpdateInfo update) async {
    final installedBeforeDownload = await getInstalledInfo();
    _requireUnchangedInstall(update, installedBeforeDownload);
    _validateGithubReleaseUrl(update.apkUrl);
    final cache = await _temporaryDirectoryProvider();
    final updateDirectory = Directory(
      '${cache.path}${Platform.pathSeparator}jarvis-updates',
    );
    await updateDirectory.create(recursive: true);
    await _cleanIncompleteDownloads(updateDirectory);

    final safeName = update.apkName.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final apkFile = File(
      '${updateDirectory.path}${Platform.pathSeparator}$safeName',
    );
    final partialFile = File('${apkFile.path}.part');
    try {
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

      final contentLength = streamed.contentLength;
      if (contentLength != null && contentLength > _maxApkBytes) {
        throw const JarvisUpdateException(
          'Die Update-APK überschreitet 512 MiB. Download wurde abgebrochen.',
        );
      }

      var downloadedBytes = 0;
      final sink = partialFile.openWrite();
      try {
        await for (final chunk in streamed.stream.timeout(
          const Duration(minutes: 3),
        )) {
          downloadedBytes += chunk.length;
          if (downloadedBytes > _maxApkBytes) {
            throw const JarvisUpdateException(
              'Die Update-APK überschreitet 512 MiB. Download wurde abgebrochen.',
            );
          }
          sink.add(chunk);
        }
        await sink.flush();
      } finally {
        await sink.close();
      }

      final actualFileLength = await partialFile.length();
      if (downloadedBytes <= 0 || actualFileLength != downloadedBytes) {
        throw const JarvisUpdateException(
          'Die heruntergeladene APK ist leer oder unvollständig.',
        );
      }
      if (contentLength != null && downloadedBytes != contentLength) {
        throw const JarvisUpdateException(
          'Der APK-Download wurde unvollständig übertragen.',
        );
      }

      final actualSha256 = (await sha256.bind(partialFile.openRead()).first)
          .toString()
          .toLowerCase();
      if (actualSha256 != update.apkSha256) {
        throw const JarvisUpdateException(
          'SHA-256-Prüfung fehlgeschlagen. Die APK wurde gelöscht.',
        );
      }

      final installedBeforeHandoff = await getInstalledInfo();
      _requireUnchangedInstall(update, installedBeforeHandoff);

      await partialFile.rename(apkFile.path);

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
    } catch (_) {
      if (await partialFile.exists()) {
        await partialFile.delete();
      }
      rethrow;
    }
  }

  Future<void> _cleanIncompleteDownloads([Directory? updateDirectory]) async {
    final directory =
        updateDirectory ??
        Directory(
          '${(await _temporaryDirectoryProvider()).path}'
          '${Platform.pathSeparator}jarvis-updates',
        );
    if (!await directory.exists()) return;

    await for (final entry in directory.list(followLinks: false)) {
      if (entry is File && entry.path.endsWith('.apk.part')) {
        await entry.delete();
      }
    }
  }

  void _requireUnchangedInstall(
    JarvisUpdateInfo update,
    InstalledJarvisInfo current,
  ) {
    final sameSigners =
        current.signerSha256.length == update.installedSignerSha256.length &&
        current.signerSha256.containsAll(update.installedSignerSha256);
    if (current.packageName != stablePackageName ||
        current.packageName != update.packageName ||
        current.versionName != update.installedVersionName ||
        current.versionCode != update.installedVersionCode ||
        !sameSigners ||
        !current.signerSha256.contains(update.signerSha256) ||
        update.versionCode <= current.versionCode) {
      throw const JarvisUpdateException(
        'Die installierte JARVIS-Version oder Signatur hat sich seit der '
        'Update-Prüfung geändert. Bitte erneut nach Updates suchen.',
      );
    }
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

  List<dynamic> _decodeJsonList(String body, String label) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is List<dynamic>) return decoded;
    } on FormatException {
      // Replaced with a safe, user-facing message below.
    }
    throw JarvisUpdateException('$label ist keine gültige JSON-Liste.');
  }

  void _validateGithubReleaseUrl(String value) {
    final uri = Uri.tryParse(value);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host != 'github.com' ||
        uri.userInfo.isNotEmpty ||
        !uri.path.startsWith('/$_repository/releases/download/')) {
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
    required this.packageName,
    required this.installedVersionName,
    required this.installedVersionCode,
    required this.installedSignerSha256,
  });

  final String versionName;
  final int versionCode;
  final String apkName;
  final String apkUrl;
  final String apkSha256;
  final String signerSha256;
  final String changelog;
  final String packageName;
  final String installedVersionName;
  final int installedVersionCode;
  final Set<String> installedSignerSha256;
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
