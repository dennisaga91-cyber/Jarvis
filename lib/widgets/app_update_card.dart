import 'package:flutter/material.dart';

import '../services/app_update_service.dart';

class AppUpdateCard extends StatefulWidget {
  const AppUpdateCard({super.key});

  @override
  State<AppUpdateCard> createState() => _AppUpdateCardState();
}

class _AppUpdateCardState extends State<AppUpdateCard> {
  final JarvisUpdateService _service = JarvisUpdateService();
  InstalledJarvisInfo? _installed;
  JarvisUpdateInfo? _update;
  String _message = 'Lade installierte JARVIS-Version …';
  bool _checking = false;
  bool _installing = false;

  @override
  void initState() {
    super.initState();
    _loadInstalledInfo();
  }

  Future<void> _loadInstalledInfo() async {
    try {
      final info = await _service.getInstalledInfo();
      if (!mounted) return;
      setState(() {
        _installed = info;
        _message = info.packageName.endsWith('.preview')
            ? 'Preview-Build erkannt. Preview- und Stable-Pakete werden '
                'getrennt gehalten; ein Stable-Update kann diese Preview-App '
                'nicht überschreiben.'
            : 'Installiert: ${info.versionName} (Build ${info.versionCode}).';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _message = 'Installierte Version konnte nicht gelesen werden: $error';
      });
    }
  }

  Future<void> _checkForUpdates() async {
    setState(() {
      _checking = true;
      _update = null;
      _message = 'Prüfe das neueste offizielle JARVIS-Release …';
    });
    try {
      final result = await _service.checkForUpdates();
      if (!mounted) return;
      setState(() {
        _installed = result.installed;
        _update = result.update;
        _message = result.message;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _message = 'Update-Prüfung fehlgeschlagen: $error');
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _downloadAndInstall() async {
    final update = _update;
    if (update == null) return;
    setState(() {
      _installing = true;
      _message = 'Lade JARVIS ${update.versionName} herunter und prüfe die Datei …';
    });
    try {
      final status = await _service.downloadAndInstall(update);
      if (!mounted) return;
      setState(() {
        if (status == 'permission_required') {
          _message = 'Android hat die Einstellung „Apps aus dieser Quelle '
              'installieren“ geöffnet. Erlaube Termux/JARVIS die APK-Installation, '
              'kehre hierher zurück und tippe erneut auf „Installieren“.';
        } else {
          _message = 'Der Android-Installationsdialog wurde geöffnet. '
              'Bestätige dort das Update. Deine App-Daten bleiben bei einer '
              'gültigen Signatur erhalten.';
        }
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _message = 'Update konnte nicht installiert werden: $error');
    } finally {
      if (mounted) setState(() => _installing = false);
    }
  }

  @override
  void dispose() {
    _service.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final update = _update;
    return Card(
      elevation: 0,
      color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.48),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: theme.colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.system_update_alt_rounded,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'JARVIS Software-Updates',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (_checking || _installing)
                  const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
              ],
            ),
            if (_installed != null) ...[
              const SizedBox(height: 8),
              Text(
                'Installiert: ${_installed!.versionName} · Build ${_installed!.versionCode}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 10),
            Text(
              _message,
              style: theme.textTheme.bodyMedium,
            ),
            if (update != null) ...[
              const SizedBox(height: 12),
              Text(
                'Verfügbar: JARVIS ${update.versionName} · Build ${update.versionCode}',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: theme.colorScheme.primary,
                ),
              ),
              if (update.changelog.trim().isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(update.changelog, style: theme.textTheme.bodySmall),
              ],
            ],
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: _checking || _installing ? null : _checkForUpdates,
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Nach Updates suchen'),
                ),
                if (update != null)
                  FilledButton.icon(
                    onPressed: _checking || _installing
                        ? null
                        : _downloadAndInstall,
                    icon: const Icon(Icons.download_rounded),
                    label: const Text('Herunterladen & installieren'),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Sicherheitsprüfung: HTTPS-Release, SHA-256, Paket-ID, '
              'Versionscode und identischer Signaturschlüssel. Android fragt '
              'vor der Installation nach deiner Bestätigung. Updates werden '
              'nicht still im Hintergrund installiert.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
