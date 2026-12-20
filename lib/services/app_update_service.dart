import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

const _updateChannel = MethodChannel('com.privateagent/app_update');
const _releaseApi =
    'https://api.github.com/repos/dennisaga91-cyber/Jarvis/releases/latest';

class InstalledJarvisVersion {
  const InstalledJarvisVersion({
    required this.packageName,
    required this.versionName,
    required this.versionCode,
  });

  final String packageName;
  final String versionName;
  final int versionCode;
}

class JarvisUpdateManifest {
  const JarvisUpdateManifest({
    required this.packageName,
    required this.versionName,
    required this.versionCode,
    required this.apkAssetName,
    required this.sha256,
    required this.releaseNotes,
  });

  final String packageName;
  final String versionName;
  final int versionCode;
  final String apkAssetName;
  final String sha256;
  final String releaseNotes;

  factory JarvisUpdateManifest.fromJson(Map<String, dynamic> json) {
    final packageName = json['packageName']?.toString().trim() ?? '';
    final versionName = json['versionName']?.toString().trim() ?? '';
    final versionCode = json['versionCode'];
    final apkAssetName = json['apkAssetName']?.toString().trim() ?? '';
    final sha256 = json['sha256']?.toString().trim().toLowerCase() ?? '';

    if (packageName != 'com.privateagent.private_agent') {
      throw const FormatException(
        'Das Update gehört nicht zur stabilen JARVIS-App-Paket-ID.',
      );
    }
    if (versionName.isEmpty || versionName.length > 64) {
      throw const FormatException('Ungültige JARVIS-Versionsnummer.');
    }
    if (versionCode is! int || versionCode < 1) {
      throw const FormatException('Ungültiger JARVIS-Versioncode.');
    }
    if (!RegExp(r'^Jarvis-[A-Za-z0-9._-]+\.apk$').hasMatch(apkAssetName)) {
      throw const FormatException('Ungültiger APK-Dateiname im Update-Manifest.');
    }
    if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(sha256)) {
      throw const FormatException('Ungültiger SHA-256-Prüfwert im Update-Manifest.');
    }

    return JarvisUpdateManifest(
      packageName: packageName,
      versionName: versionName,
      versionCode: versionCode,
      apkAssetName: apkAssetName,
      sha256: sha256,
      releaseNotes: json['releaseNotes']?.toString() ?? '',
    );
  }
}

class JarvisUpdateCheck {
  const JarvisUpdateCheck({
    required this.installed,
    required this.manifest,
    required this.apkDownloadUrl,
    required this.releasePageUrl,
  });

  final InstalledJarvisVersion installed;
  final JarvisUpdateManifest manifest;
  final String apkDownloadUrl;
  final String releasePageUrl;

  bool get updateAvailable => manifest.versionCode > installed.versionCode;
}

class InstallPermissionRequiredException implements Exception {
  const InstallPermissionRequiredException();

  @override
  String toString() =>
      'Android hat die Berechtigung zur App-Installation geöffnet. '
      'Erlaube JARVIS dort die Installation und tippe danach erneut auf „Installieren“.';
}

class JarvisAppUpdateService {
  JarvisAppUpdateService({http.Client? client})
      : _client = client ?? http.Client();

  final http.Client _client;

  Future<InstalledJarvisVersion> getInstalledVersion() async {
    final result =
        await _updateChannel.invokeMapMethod<String, dynamic>('getAppInfo');
    if (result == null) {
      throw StateError('Android hat keine JARVIS-App-Version zurückgegeben.');
    }
    return InstalledJarvisVersion(
      packageName: result['packageName']?.toString() ?? '',
      versionName: result['versionName']?.toString() ?? '',
      versionCode: (result['versionCode'] as num?)?.toInt() ?? 0,
    );
  }

  Future<JarvisUpdateCheck?> checkForUpdate() async {
    final installed = await getInstalledVersion();
    final releaseResponse = await _client.get(
      Uri.parse(_releaseApi),
      headers: const {
        'Accept': 'application/vnd.github+json',
        'X-GitHub-Api-Version': '2022-11-28',
        'User-Agent': 'JARVIS-Android-Updater',
      },
    ).timeout(const Duration(seconds: 25));

    if (releaseResponse.statusCode == 404) {
      return null;
    }
    if (releaseResponse.statusCode != 200) {
      throw HttpException(
        'GitHub Release-Abfrage fehlgeschlagen (HTTP ' +
            releaseResponse.statusCode.toString() + ').',
      );
    }

    final release = jsonDecode(releaseResponse.body);
    if (release is! Map<String, dynamic>) {
      throw const FormatException('Ungültige GitHub-Release-Antwort.');
    }
    final assets = release['assets'];
    if (assets is! List) {
      throw const FormatException('GitHub Release enthält keine Assets.');
    }

    final updateAsset = assets.whereType<Map<String, dynamic>>().where(
          (asset) => asset['name'] == 'jarvis-update.json',
        ).firstOrNull;
    if (updateAsset == null) {
      throw const FormatException(
        'Das Release enthält noch kein jarvis-update.json.',
      );
    }
    final manifestUrl =
        _validatedGithubAssetUrl(updateAsset['browser_download_url']);
    final manifestResponse = await _client.get(manifestUrl).timeout(
          const Duration(seconds: 25),
        );
    if (manifestResponse.statusCode != 200) {
      throw HttpException(
        'Update-Manifest konnte nicht geladen werden (HTTP ' +
            manifestResponse.statusCode.toString() + ').',
      );
    }

    final decodedManifest = jsonDecode(manifestResponse.body);
    if (decodedManifest is! Map<String, dynamic>) {
      throw const FormatException('Ungültiges Update-Manifest.');
    }
    final manifest = JarvisUpdateManifest.fromJson(decodedManifest);

    if (manifest.packageName != installed.packageName) {
      throw StateError(
        'Diese Installation ist nicht die stabile JARVIS-App. '
        'Preview-Installationen werden nicht in die Produktions-App umgewandelt.',
      );
    }

    final apkAsset = assets.whereType<Map<String, dynamic>>().where(
          (asset) => asset['name'] == manifest.apkAssetName,
        ).firstOrNull;
    if (apkAsset == null) {
      throw const FormatException('Die im Manifest angegebene APK fehlt im Release.');
    }

    final apkUrl =
        _validatedGithubAssetUrl(apkAsset['browser_download_url']);
    final releasePageUrl = release['html_url']?.toString() ?? '';
    return JarvisUpdateCheck(
      installed: installed,
      manifest: manifest,
      apkDownloadUrl: apkUrl.toString(),
      releasePageUrl: releasePageUrl,
    );
  }

  Future<void> downloadAndInstall(JarvisUpdateCheck update) async {
    if (!update.updateAvailable) {
      throw StateError('Es ist kein neueres JARVIS-Update verfügbar.');
    }

    final current = await getInstalledVersion();
    if (current.packageName != update.manifest.packageName ||
        current.versionCode != update.installed.versionCode) {
      throw StateError(
        'Die installierte JARVIS-Version hat sich seit der Update-Prüfung geändert. '
        'Bitte erneut nach Updates suchen.',
      );
    }

    final canInstall =
        await _updateChannel.invokeMethod<bool>('canInstallPackages') ?? false;
    if (!canInstall) {
      await _updateChannel.invokeMethod<bool>('openInstallPermissionSettings');
      throw const InstallPermissionRequiredException();
    }

    final uri = Uri.parse(update.apkDownloadUrl);
    _validatedGithubAssetUrl(uri.toString());

    final request = http.Request('GET', uri)
      ..headers['User-Agent'] = 'JARVIS-Android-Updater'
      ..headers['Accept'] = 'application/vnd.android.package-archive';
    final response = await _client.send(request).timeout(
          const Duration(minutes: 5),
        );
    if (response.statusCode != 200) {
      throw HttpException(
        'APK-Download fehlgeschlagen (HTTP ' +
            response.statusCode.toString() + ').',
      );
    }

    final temporaryDirectory = await getTemporaryDirectory();
    final updateDirectory = Directory(
      temporaryDirectory.path + Platform.pathSeparator + 'updates',
    );
    await updateDirectory.create(recursive: true);

    final safeName = update.manifest.apkAssetName.replaceAll(
      RegExp(r'[^A-Za-z0-9._-]'),
      '_',
    );
    final apkFile = File(
      updateDirectory.path + Platform.pathSeparator + safeName,
    );
    final partialFile = File(apkFile.path + '.part');

    try {
      const maximumApkBytes = 512 * 1024 * 1024;
      if (response.contentLength != null &&
          response.contentLength! > maximumApkBytes) {
        throw const FormatException('Die APK überschreitet die erlaubte Downloadgröße von 512 MiB.');
      }

      final sink = partialFile.openWrite();
      var downloadedLength = 0;
      try {
        await for (final chunk in response.stream) {
          downloadedLength += chunk.length;
          if (downloadedLength > maximumApkBytes) {
            throw const FormatException('Die APK überschreitet die erlaubte Downloadgröße von 512 MiB.');
          }
          sink.add(chunk);
        }
        await sink.flush();
        await sink.close();
      } catch (_) {
        await sink.close();
        rethrow;
      }

      if (downloadedLength <= 0) {
        throw const FormatException('Die heruntergeladene APK ist leer.');
      }
      if (response.contentLength != null &&
          downloadedLength != response.contentLength) {
        throw const FormatException('Der APK-Download wurde unvollständig übertragen.');
      }

      if (await apkFile.exists()) {
        await apkFile.delete();
      }
      await partialFile.rename(apkFile.path);

      await _updateChannel.invokeMethod<bool>(
        'verifyApkAndInstall',
        {
          'path': apkFile.path,
          'sha256': update.manifest.sha256,
        },
      );
    } catch (_) {
      if (await partialFile.exists()) {
        await partialFile.delete();
      }
      if (await apkFile.exists()) {
        await apkFile.delete();
      }
      rethrow;
    }
  }

  Uri _validatedGithubAssetUrl(Object? rawUrl) {
    final uri = rawUrl is Uri
        ? rawUrl
        : Uri.tryParse(rawUrl?.toString() ?? '');
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host != 'github.com' ||
        uri.userInfo.isNotEmpty) {
      throw const FormatException(
        'Das Update verweist nicht auf eine gültige HTTPS-GitHub-Release-Datei.',
      );
    }
    return uri;
  }

  void close() => _client.close();
}

extension _FirstOrNull<T> on Iterable<T> {
  T? get firstOrNull {
    final iterator = this.iterator;
    return iterator.moveNext() ? iterator.current : null;
  }
}
