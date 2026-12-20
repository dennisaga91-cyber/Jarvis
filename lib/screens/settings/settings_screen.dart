import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../services/ai_service.dart';
import '../../services/app_update_service.dart';
import '../../services/personality_service.dart';
import '../../services/settings_service.dart';
import '../../services/telegram_service.dart';
import '../../widgets/glass_widgets.dart';
import 'jarvis_settings_screen.dart';
import 'permissions_screen.dart';

/// Next-Generation Liquid Glass Settings Screen.
/// Clean, executive grouped hierarchy with frosted glass translucency and modern controls.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _settings = SettingsService.instance;
  final _telegram = TelegramService.instance;
  late final JarvisAppUpdateService _appUpdater;

  bool _appUpdateChecking = false;
  bool _appUpdateDownloading = false;
  JarvisUpdateCheck? _availableAppUpdate;
  String? _appUpdateStatus;

  late final TextEditingController _baseUrlController;
  late final TextEditingController _apiKeyController;
  late final TextEditingController _modelController;
  late final TextEditingController _tokenController;
  late final TextEditingController _chatsController;

  bool _obscureKey = true;
  bool _obscureToken = true;

  String _lastSyncedProvider = '';
  StreamSubscription<dynamic>? _onDeviceProgressSubscription;
  bool _onDeviceDownloading = false;
  bool _onDeviceModelSwitching = false;
  bool _onDeviceModelInstalled = false;
  bool _onDeviceModelLoaded = false;
  String _onDeviceSelectedModelId = 'gemma4_e4b';
  String _onDeviceDeviceProfile = '';
  String _onDeviceRecommendedModelId = '';
  List<Map<String, dynamic>> _onDeviceModels = [];
  int _onDeviceDownloadedBytes = 0;
  int _onDeviceTotalBytes = -1;
  double? _onDeviceProgress;
  String? _onDeviceStatusMessage;

  @override
  void initState() {
    super.initState();
    _appUpdater = JarvisAppUpdateService();
    _baseUrlController = TextEditingController(text: _settings.baseUrl);
    _apiKeyController = TextEditingController(text: _settings.apiKey);
    _modelController = TextEditingController(text: _settings.model);
    _tokenController = TextEditingController(text: _settings.telegramToken);
    _chatsController =
        TextEditingController(text: _settings.telegramAllowedChats.join(', '));
    _lastSyncedProvider = _settings.provider;

    _onDeviceProgressSubscription = AiService.instance.onDeviceEvents.listen(
      (event) {
        if (!mounted || event is! Map) return;
        final state = event['state']?.toString() ?? '';
        setState(() {
          _onDeviceDownloading = state == 'starting' ||
              state == 'downloading' ||
              state == 'verifying';
          _onDeviceDownloadedBytes =
              (event['downloadedBytes'] as num?)?.toInt() ?? _onDeviceDownloadedBytes;
          _onDeviceTotalBytes =
              (event['totalBytes'] as num?)?.toInt() ?? _onDeviceTotalBytes;
          final progress = (event['progress'] as num?)?.toDouble() ?? -1.0;
          _onDeviceProgress = progress >= 0 ? progress : null;
          if (state == 'error') {
            _onDeviceStatusMessage = event['error']?.toString();
          } else if (state == 'verifying') {
            _onDeviceStatusMessage = 'Download complete. Verifying model integrity…';
          } else if (state == 'complete') {
            _onDeviceStatusMessage = 'Lokales Modell heruntergeladen und geprüft.';
          } else if (state == 'downloading') {
            _onDeviceStatusMessage = 'Lokales Modell wird heruntergeladen…';
          }
        });
        if (state == 'complete') {
          unawaited(_refreshOnDeviceStatus());
        }
      },
      onError: (Object error) {
        if (mounted) setState(() => _onDeviceStatusMessage = error.toString());
      },
    );
    unawaited(_refreshOnDeviceStatus());

    PersonalityService.instance.init().then((_) {
      if (mounted) setState(() {});
    });

    for (final c in [
      _baseUrlController,
      _apiKeyController,
      _modelController,
    ]) {
      c.addListener(_onAiFieldChanged);
    }
    for (final c in [
      _tokenController,
      _chatsController,
    ]) {
      c.addListener(_onTelegramFieldChanged);
    }
    _settings.addListener(_onSettingsChanged);
    _telegram.addListener(_onTelegramChanged);
    PersonalityService.instance.addListener(_onServiceChanged);
  }

  @override
  void dispose() {
    _appUpdater.close();
    unawaited(_onDeviceProgressSubscription?.cancel());
    _settings.removeListener(_onSettingsChanged);
    _telegram.removeListener(_onTelegramChanged);
    PersonalityService.instance.removeListener(_onServiceChanged);
    for (final c in [
      _baseUrlController,
      _apiKeyController,
      _modelController,
    ]) {
      c.removeListener(_onAiFieldChanged);
    }
    for (final c in [
      _tokenController,
      _chatsController,
    ]) {
      c.removeListener(_onTelegramFieldChanged);
    }
    _baseUrlController.dispose();
    _apiKeyController.dispose();
    _modelController.dispose();
    _tokenController.dispose();
    _chatsController.dispose();
    super.dispose();
  }

  void _onSettingsChanged() {
    if (!mounted) return;
    if (_settings.provider != _lastSyncedProvider) {
      _lastSyncedProvider = _settings.provider;
      _baseUrlController.text = _settings.baseUrl;
      _modelController.text = _settings.model;
      _apiKeyController.text = _settings.apiKey;
    }
    setState(() {});
    if (_settings.provider == 'on_device') {
      unawaited(_refreshOnDeviceStatus());
    }
  }

  Future<void> _refreshOnDeviceStatus() async {
    try {
      final status = await AiService.instance.getOnDeviceStatus();
      if (!mounted) return;
      setState(() {
        _onDeviceSelectedModelId =
            status['selectedModelId']?.toString() ?? _onDeviceSelectedModelId;
        _onDeviceDeviceProfile = status['deviceProfileName']?.toString() ?? '';
        _onDeviceRecommendedModelId = status['recommendedModelId']?.toString() ?? '';
        final rawModels = status['modelOptions'];
        if (rawModels is List) {
          _onDeviceModels = rawModels
              .whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item))
              .toList();
        }
        _onDeviceModelInstalled = status['modelInstalled'] == true;
        _onDeviceModelLoaded = status['modelLoaded'] == true;
        if (!_onDeviceDownloading) {
          _onDeviceDownloadedBytes =
              (status['modelSizeBytes'] as num?)?.toInt() ?? 0;
          _onDeviceStatusMessage = status['lastError']?.toString();
        }
      });
    } catch (error) {
      if (mounted) {
        setState(() => _onDeviceStatusMessage = error.toString());
      }
    }
  }

  Future<void> _selectOnDeviceModel(String modelId) async {
    if (_onDeviceDownloading || _onDeviceModelSwitching ||
        modelId == _onDeviceSelectedModelId) {
      return;
    }
    setState(() {
      _onDeviceModelSwitching = true;
      _onDeviceStatusMessage = 'Switching local model…';
    });
    try {
      await AiService.instance.selectOnDeviceModel(modelId);
      await _refreshOnDeviceStatus();
      if (!mounted) return;
      setState(() {
        _onDeviceStatusMessage =
            'Model selected. Previously downloaded model files are kept on this device.';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _onDeviceStatusMessage = error.toString());
    } finally {
      if (mounted) setState(() => _onDeviceModelSwitching = false);
    }
  }

  Future<void> _downloadOnDeviceModel() async {
    if (_onDeviceDownloading || _onDeviceModelSwitching) return;
    setState(() {
      _onDeviceDownloading = true;
      _onDeviceDownloadedBytes = 0;
      _onDeviceTotalBytes = -1;
      _onDeviceProgress = null;
      _onDeviceStatusMessage = 'Preparing model download…';
    });
    try {
      await AiService.instance.downloadOnDeviceModel();
      await _refreshOnDeviceStatus();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Lokales Modell wurde heruntergeladen und geprüft.')),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _onDeviceDownloading = false;
        _onDeviceStatusMessage = error.toString();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Model download failed: $error')),
      );
    } finally {
      if (mounted) setState(() => _onDeviceDownloading = false);
    }
  }

  Future<void> _deleteOnDeviceModel() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove local AI model?'),
        content: const Text(
          'This removes the downloaded Gemma 4 model from Jarvis storage. '
          'You can download it again later.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove model'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await AiService.instance.deleteOnDeviceModel();
      await _refreshOnDeviceStatus();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Local model removed.')),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not remove model: $error')),
        );
      }
    }
  }

  String _formatModelBytes(int bytes) {
    if (bytes <= 0) return '0 MB';
    if (bytes >= 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GiB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(0)} MiB';
  }

  Future<void> _checkForAppUpdates() async {
    if (_appUpdateChecking || _appUpdateDownloading) return;
    setState(() {
      _appUpdateChecking = true;
      _appUpdateStatus = 'Suche nach einer stabilen JARVIS-Version …';
      _availableAppUpdate = null;
    });
    try {
      final result = await _appUpdater.checkForUpdate();
      if (!mounted) return;
      setState(() {
        _availableAppUpdate = result?.updateAvailable == true ? result : null;
        _appUpdateStatus = result == null
            ? 'Noch wurde kein stabiles JARVIS-Release veröffentlicht.'
            : result.updateAvailable
                ? 'Version ${result.manifest.versionName} ist verfügbar.'
                : 'Du verwendest bereits die aktuelle Version ${result.installed.versionName}.';
      });
    } catch (error) {
      if (mounted) {
        setState(() => _appUpdateStatus = 'Update-Prüfung fehlgeschlagen: $error');
      }
    } finally {
      if (mounted) setState(() => _appUpdateChecking = false);
    }
  }

  Future<void> _downloadAndInstallAppUpdate() async {
    final update = _availableAppUpdate;
    if (update == null || _appUpdateDownloading) return;
    setState(() {
      _appUpdateDownloading = true;
      _appUpdateStatus = 'APK wird heruntergeladen und geprüft …';
    });
    try {
      await _appUpdater.downloadAndInstall(update);
      if (!mounted) return;
      setState(() {
        _appUpdateStatus =
            'Die geprüfte APK wurde an Android übergeben. Bitte bestätige die Installation im Systemdialog.';
      });
    } on InstallPermissionRequiredException catch (error) {
      if (mounted) {
        setState(() => _appUpdateStatus = error.toString());
      }
    } catch (error) {
      if (mounted) {
        setState(() => _appUpdateStatus = 'Update konnte nicht installiert werden: $error');
      }
    } finally {
      if (mounted) setState(() => _appUpdateDownloading = false);
    }
  }

  void _onTelegramChanged() {
    if (mounted) setState(() {});
  }

  void _onServiceChanged() {
    if (mounted) setState(() {});
  }

  void _onAiFieldChanged() {
    if (mounted) setState(() {});
  }

  void _onTelegramFieldChanged() {
    if (mounted) setState(() {});
  }

  bool get _aiDirty =>
      _baseUrlController.text.trim() != _settings.baseUrl ||
      _apiKeyController.text.trim() != _settings.apiKey ||
      _modelController.text.trim() != _settings.model;

  bool get _telegramDirty =>
      _tokenController.text.trim() != _settings.telegramToken ||
      _chatsController.text.trim() != _settings.telegramAllowedChats.join(', ');

  Future<void> _saveTelegramSettings() async {
    try {
      await _settings.setTelegramToken(_tokenController.text.trim());
      await _settings.setTelegramAllowedChats(
        _chatsController.text
            .split(RegExp(r'[,\\s]+'))
            .where((value) => value.isNotEmpty)
            .toList(),
      );
      if (_settings.telegramEnabled && _settings.telegramCanStart) {
        await _telegram.restart();
      } else {
        _telegram.stop();
      }
      if (!mounted) return;
      setState(() {});
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: const Row(
              children: [
                Icon(Icons.check_circle_outline, color: Colors.greenAccent, size: 20),
                SizedBox(width: 10),
                Text('Telegram settings saved; only listed Chat IDs are trusted'),
              ],
            ),
            duration: const Duration(seconds: 2),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
        );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Secure save failed: $error')),
      );
    }
  }

  Future<void> _saveAiSettings() async {
    try {
      if (_settings.providerEndpointEditable) {
        await _settings.setBaseUrl(_baseUrlController.text);
        await _settings.setModel(_modelController.text);
      }
      await _settings.setApiKey(_apiKeyController.text);
      if (!mounted) return;
      setState(() {});
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: const Row(
              children: [
                Icon(Icons.check_circle_outline, color: Colors.greenAccent, size: 20),
                SizedBox(width: 10),
                Text('AI provider settings saved securely'),
              ],
            ),
            duration: const Duration(seconds: 2),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
        );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Secure save failed: $error')),
      );
    }
  }

  Future<void> _testAiConnection() async {
    if (_aiDirty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Save the AI settings before testing the connection.')),
      );
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Testing AI connection…'),
        duration: Duration(seconds: 15),
      ),
    );
    final result = await AiService.instance.testConnection();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(result),
          duration: const Duration(seconds: 8),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: const Text(
          'Settings',
          style: TextStyle(fontWeight: FontWeight.w700, letterSpacing: 0.3),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        flexibleSpace: ClipRect(
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
            child: Container(
              color: Theme.of(context).brightness == Brightness.dark
                  ? const Color(0x60090E17)
                  : const Color(0x60F1F5F9),
            ),
          ),
        ),
      ),
      body: Stack(
        children: [
          // Ambient background glow
          Positioned(
            top: 40,
            right: -40,
            child: Container(
              width: 250,
              height: 250,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    const Color(0xFF6366F1).withValues(alpha: 0.12),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            bottom: 100,
            left: -50,
            child: Container(
              width: 280,
              height: 280,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    const Color(0xFF00E5FF).withValues(alpha: 0.08),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
          SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
              children: [
                if (_settings.secureStorageError != null) ...[
                  _secureStorageWarningCard(),
                  const SizedBox(height: 18),
                ],
                _sectionHeader(
                  icon: Icons.psychology_rounded,
                  title: 'AI Intelligence Engine',
                  color: const Color(0xFF818CF8),
                ),
                _aiProviderCard(),
                if (_settings.provider == 'on_device') ...[
                  const SizedBox(height: 12),
                  _onDeviceAiCard(),
                ],
                const SizedBox(height: 12),
                _mediaGenerationToolsCard(),
                const SizedBox(height: 22),

                _sectionHeader(
                  icon: Icons.shield_rounded,
                  title: 'Autonomous J.A.R.V.I.S. Core',
                  color: const Color(0xFF00E5FF),
                ),
                _jarvisCard(),
                const SizedBox(height: 22),

                _sectionHeader(
                  icon: Icons.security_rounded,
                  title: 'Permissions & Telemetry Inboxes',
                  color: const Color(0xFF38BDF8),
                ),
                _permissionsCard(),
                const SizedBox(height: 22),

                _sectionHeader(
                  icon: Icons.smart_toy_rounded,
                  title: 'Device Automation Agent',
                  color: const Color(0xFFA78BFA),
                ),
                _agentCard(),
                const SizedBox(height: 22),

                _sectionHeader(
                  icon: Icons.send_rounded,
                  title: 'Telegram Remote Bridge',
                  color: const Color(0xFF0EA5E9),
                ),
                _telegramCard(),
                const SizedBox(height: 22),

                _sectionHeader(
                  icon: Icons.palette_outlined,
                  title: 'Appearance & Visual Theme',
                  color: const Color(0xFFF472B6),
                ),
                _appearanceCard(),
                const SizedBox(height: 22),
                _sectionHeader(
                  icon: Icons.system_update_alt_rounded,
                  title: 'JARVIS App Updates',
                  color: const Color(0xFF34D399),
                ),
                _appUpdateCard(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _appUpdateCard() {
    final update = _availableAppUpdate;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.verified_user_outlined, color: Color(0xFF34D399)),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Sichere Versionsprüfung',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'JARVIS prüft öffentliche GitHub-Releases, lädt die vollständige APK '
              'herunter und kontrolliert deren SHA-256-Prüfsumme. Android zeigt '
              'anschließend den Installationsdialog. Deine App-Daten bleiben bei '
              'gleicher Paket-ID und gleichem Release-Schlüssel erhalten.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (update != null) ...[
              const SizedBox(height: 12),
              Text(
                'Verfügbar: ${update.manifest.versionName} (Build ${update.manifest.versionCode})',
                style: const TextStyle(
                  color: Color(0xFF34D399),
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (update.manifest.releaseNotes.trim().isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(update.manifest.releaseNotes),
              ],
            ],
            if (_appUpdateStatus != null) ...[
              const SizedBox(height: 10),
              Text(
                _appUpdateStatus!,
                style: TextStyle(
                  fontSize: 12,
                  color: _appUpdateStatus!.contains('fehlgeschlagen') ||
                          _appUpdateStatus!.contains('nicht installiert')
                      ? Theme.of(context).colorScheme.error
                      : Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: _appUpdateChecking || _appUpdateDownloading
                      ? null
                      : _checkForAppUpdates,
                  icon: _appUpdateChecking
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.refresh_rounded, size: 18),
                  label: Text(_appUpdateChecking ? 'Prüfe …' : 'Nach Updates suchen'),
                ),
                if (update != null)
                  FilledButton.icon(
                    onPressed: _appUpdateChecking || _appUpdateDownloading
                        ? null
                        : _downloadAndInstallAppUpdate,
                    icon: _appUpdateDownloading
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2)
                        )
                        : const Icon(Icons.download_rounded, size: 18),
                    label: Text(
                      _appUpdateDownloading
                          ? 'Lade herunter …'
                          : 'Herunterladen und installieren',
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _secureStorageWarningCard() {
    return Card(
      color: Theme.of(context).colorScheme.errorContainer,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.lock_open_rounded,
                    color: Theme.of(context).colorScheme.onErrorContainer),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Secure credential storage unavailable',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          color: Theme.of(context).colorScheme.onErrorContainer,
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Jarvis has disabled API, Telegram and Smart Home credentials because Android Keystore storage could not be verified. Do not enter credentials until this warning is resolved.\n\n${_settings.secureStorageError}',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onErrorContainer,
                  ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionHeader({
    required IconData icon,
    required String title,
    required Color color,
  }) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 0, 6, 10),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 15, color: color),
          ),
          const SizedBox(width: 8),
          Text(
            title.toUpperCase(),
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.2,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _togglePaidUsage(
    bool enabled,
    AiProviderBillingInfo billing,
  ) async {
    if (!enabled) {
      await _settings.setPaidUsageAuthorized(false);
      if (mounted) setState(() {});
      return;
    }
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Kostenpflichtige KI-Nutzung freigeben?'),
        content: Text(
          'Du erlaubst JARVIS, Anfragen an diesen Anbieter kostenpflichtig zu senden.\n\n'
          'Abo: ${billing.subscription}\n\n'
          'Usage: ${billing.usage}\n\n'
          'Die Kosten werden direkt vom Anbieter abgerechnet. JARVIS kann das externe Anbieter-Konto nicht selbst begrenzen.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Kostenpflichtige Nutzung erlauben'),
          ),
        ],
      ),
    );
    if (accepted == true) {
      await _settings.setPaidUsageAuthorized(true);
    }
    if (mounted) setState(() {});
  }

  Future<void> _toggleFreeTierConfirmation(bool enabled) async {
    await _settings.setFreeTierConfirmed(enabled);
    if (mounted) setState(() {});
  }

  Widget _providerBillingCard(AiProviderBillingInfo billing) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.25),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Kosten & Kontingent', style: TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text(
            'Preisstand: ${SettingsService.providerPricingCheckedAt}. Vor Verwendung bitte den offiziellen Tariflink prüfen.',
            style: TextStyle(
              fontSize: 10.5,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          _billingLine('Abo', billing.subscription),
          const SizedBox(height: 6),
          _billingLine('Usage', billing.usage),
          if (billing.quota.isNotEmpty) ...[
            const SizedBox(height: 6),
            _billingLine('Kontingent', billing.quota),
          ],
          if (billing.privacy.isNotEmpty) ...[
            const SizedBox(height: 6),
            _billingLine('Datenschutz', billing.privacy),
          ],
          if (billing.pricingUrl.isNotEmpty)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => launchUrl(
                  Uri.parse(billing.pricingUrl),
                  mode: LaunchMode.externalApplication,
                ),
                icon: const Icon(Icons.open_in_new_rounded, size: 15),
                label: const Text('Offizielle Preise & Limits öffnen'),
              ),
            ),
          if (billing.requiresFreeTierConfirmation) ...[
            const Divider(height: 18),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'Externes Konto bleibt im Gratis-Tarif',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
              ),
              subtitle: const Text(
                'Ich bestätige, dass für dieses Konto/Projekt keine kostenpflichtige Abrechnung aktiviert ist. JARVIS kann spätere Tarifänderungen beim Anbieter nicht erkennen.',
                style: TextStyle(fontSize: 11.5),
              ),
              value: _settings.freeTierConfirmed,
              onChanged: _toggleFreeTierConfirmation,
            ),
          ],
          if (billing.requiresPaidConsent && billing.canAuthorizePaidUsage) ...[
            const Divider(height: 18),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'Kostenpflichtige API-Anfragen erlauben',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
              ),
              subtitle: Text(
                _settings.paidUsageAuthorized
                    ? 'Für diesen Anbieter ausdrücklich freigegeben.'
                    : 'Gesperrt. Erst nach deiner ausdrücklichen Bestätigung können kostenpflichtige Anfragen gesendet werden.',
                style: const TextStyle(fontSize: 11.5),
              ),
              value: _settings.paidUsageAuthorized,
              onChanged: (value) => _togglePaidUsage(value, billing),
            ),
          ],
          if (!billing.canAuthorizePaidUsage) ...[
            const Divider(height: 18),
            const Text(
              'Gesperrt: Für diesen eigenen Endpunkt sind Preis und Abrechnung nicht verifiziert. Hinterlege erst bestätigte Kosteninformationen, bevor kostenpflichtige Nutzung freigegeben werden kann.',
              style: TextStyle(fontSize: 11.5, color: Colors.amber),
            ),
          ],
        ],
      ),
    );
  }

  Widget _billingLine(String title, String value) {
    return RichText(
      text: TextSpan(
        style: TextStyle(
          fontSize: 11.5,
          height: 1.35,
          color: Theme.of(context).colorScheme.onSurface,
        ),
        children: [
          TextSpan(text: '$title: ', style: const TextStyle(fontWeight: FontWeight.w800)),
          TextSpan(text: value),
        ],
      ),
    );
  }

  Widget _aiProviderCard() {
    final localProvider = _settings.provider == 'on_device';
    final billing = SettingsService.providerBilling[_settings.provider];
    return GlassCard(
      borderRadius: 22,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Model Provider Preset',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final key in SettingsService.providerDisplayOrder)
                if (SettingsService.providers.containsKey(key))
                  GlassPill(
                  label: SettingsService.providers[key]!.label,
                  isSelected: _settings.provider == key,
                  onTap: () async {
                    await _settings.setProvider(key);
                    _lastSyncedProvider = _settings.provider;
                    _baseUrlController.text = _settings.baseUrl;
                    _modelController.text = _settings.model;
                    _apiKeyController.text = _settings.apiKey;
                    if (mounted) setState(() {});
                  },
                ),
            ],
          ),
          if (billing != null) _providerBillingCard(billing),
          if (!localProvider) ...[

            const SizedBox(height: 18),
            if (_settings.providerEndpointEditable)
              GlassTextField(
                controller: _baseUrlController,
                labelText: 'Base URL',
                hintText: 'https://api.example.com/v1',
                prefixIcon: const Icon(Icons.link_rounded, size: 20),
                keyboardType: TextInputType.url,
              )
            else
              _billingLine('Fester API-Endpunkt', _settings.baseUrl),
            if (_settings.provider == 'ollama') ...[
              const SizedBox(height: 8),
              const Text(
                'Ollama must already be running. 127.0.0.1 means this phone; if Ollama runs on another device, enter that device’s reachable LAN address.',
                style: TextStyle(fontSize: 11.5, color: Colors.amber),
              ),
            ],
            const SizedBox(height: 12),
            GlassTextField(
              controller: _apiKeyController,
              labelText: 'API key',
              obscureText: _obscureKey,
              prefixIcon: const Icon(Icons.vpn_key_outlined, size: 20),
              suffixIcon: IconButton(
                icon: Icon(
                  _obscureKey ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                  size: 20,
                ),
                onPressed: () => setState(() => _obscureKey = !_obscureKey),
              ),
            ),
            const SizedBox(height: 12),
            if (_settings.providerEndpointEditable)
              GlassTextField(
                controller: _modelController,
                labelText: 'Model',
                hintText: 'Model-ID des gewählten Anbieters',
                prefixIcon: const Icon(Icons.psychology_outlined, size: 20),
              )
            else
              _billingLine('Festes Modell', _settings.model),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton.icon(
                onPressed: _aiDirty ? _saveAiSettings : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: _aiDirty
                      ? const Color(0xFF6366F1)
                      : Theme.of(context).colorScheme.surfaceContainerHighest,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  elevation: _aiDirty ? 4 : 0,
                ),
                icon: Icon(
                  _aiDirty ? Icons.save_rounded : Icons.check_circle_outline,
                  size: 18,
                ),
                label: Text(
                  _aiDirty ? 'Save changes' : 'Saved',
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                ),
              ),
            ),
            if (_aiDirty)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Center(
                  child: Text(
                    'Unsaved changes — tap Save to persist your API key and model.',
                    style: TextStyle(fontSize: 11.5, color: Colors.amber),
                  ),
                ),
              ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              height: 44,
              child: OutlinedButton.icon(
                onPressed: _aiDirty ? null : _testAiConnection,
                icon: const Icon(Icons.network_check_rounded, size: 18),
                label: const Text('Test AI connection and model'),
              ),
            ),
          ] else ...[
            const SizedBox(height: 14),
            const Text(
              'Jarvis runs the language model directly on this phone. No API key, Ollama installation, or local server is required.',
              style: TextStyle(fontSize: 12.5),
            ),
          ],
          const SizedBox(height: 14),
          const Divider(height: 1),
          const SizedBox(height: 10),
          GlassSwitchTile(
            title: 'Send system prompt',
            subtitle: 'Recommended — teaches the model Jarvis’ response and action format',
            icon: Icons.code_rounded,
            value: _settings.useSystemPrompt,
            onChanged: (v) => _settings.setUseSystemPrompt(v),
          ),
          const SizedBox(height: 6),
          GlassSliderRow(
            label: 'Temperature (Creativity)',
            value: _settings.temperature,
            min: 0,
            max: 2,
            divisions: 20,
            displayValue: _settings.temperature.toStringAsFixed(1),
            onChanged: (v) => _settings.setTemperature(v),
          ),
          GlassSliderRow(
            label: 'Max Response Tokens',
            value: _settings.maxTokens.toDouble(),
            min: 256,
            max: 4096,
            divisions: 15,
            displayValue: _settings.maxTokens.toString(),
            onChanged: (v) => _settings.setMaxTokens(v.round()),
          ),
        ],
      ),
    );
  }

  Widget _mediaGenerationToolsCard() {
    return GlassCard(
      borderRadius: 22,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.movie_creation_outlined, color: Color(0xFF00D4FF)),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Bild- & Videoerstellung',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Optionale externe Generatoren. Sie öffnen im Browser und werden nicht automatisch von JARVIS aufgerufen oder abgerechnet.',
            style: TextStyle(fontSize: 11.5),
          ),
          const SizedBox(height: 10),
          _mediaToolTile(
            icon: Icons.image_outlined,
            title: 'Perchance · AI Image Generator',
            subtitle: 'Kostenloser Text-zu-Bild-Generator. Externer Dienst; keine API-Kosten über JARVIS.',
            url: 'https://perchance.org/ai-text-to-image-generator',
          ),
          const Divider(height: 1),
          _mediaToolTile(
            icon: Icons.video_library_outlined,
            title: 'Google Vids · Gemini Omni 1.2',
            subtitle: 'Gratis mit Google-Konto: bis zu 3 Clips/Monat à 15 s (Omni 1.2). AI Plus €4,99/Monat (400 GB, 60 s Video/Monat); Pro €21,99/Monat (500 s); Ultra €99,99/Monat (2.500 s) oder €219,99/Monat (10.000 s). Kontolimits/Funktionen können abweichen.',
            url: 'https://vids.new',
            pricingUrl: 'https://gemini.google/de/subscriptions/',
          ),
          const Divider(height: 1),
          _mediaToolTile(
            icon: Icons.movie_filter_outlined,
            title: 'Digen AI · MiniMax H3',
            subtitle: 'Free: nur 360p/5 s mit begrenztem Zugriff. H3: 30 Credits/5 s bzw. 50 Credits/10 s. Ultra: USD 9,99/Monat oder USD 4,99/Monat jährlich; Ultra Pro: USD 19,99/Monat oder USD 9,99/Monat jährlich; Ultra Max: USD 39,99/Monat oder USD 19,99/Monat jährlich. Credits werden bei jeder Generierung abgezogen.',
            url: 'https://digen.ai/minimax',
            pricingUrl: 'https://space.digen.ai/de/subscription',
          ),
          const Divider(height: 1),
          _mediaToolTile(
            icon: Icons.travel_explore_outlined,
            title: 'There’s An AI For That',
            subtitle: 'Verzeichnis zum Finden weiterer Bild- und Video-KIs, kein eigener Generator.',
            url: 'https://theresanaiforthat.com',
          ),
          const SizedBox(height: 8),
          Text(
            'Datenschutz: Prompts und hochgeladene Medien können an externe Anbieter übertragen werden. Keine privaten oder sensiblen Inhalte hochladen, bevor du deren Bedingungen geprüft hast.',
            style: TextStyle(
              fontSize: 11,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _mediaToolTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required String url,
    String? pricingUrl,
  }) {
    return Column(
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(icon, size: 23, color: const Color(0xFF00D4FF)),
          title: Text(
            title,
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
          ),
          subtitle: Text(
            subtitle,
            style: const TextStyle(fontSize: 11.2, height: 1.35),
          ),
          trailing: IconButton(
            tooltip: 'Externen Dienst öffnen',
            visualDensity: VisualDensity.compact,
            onPressed: () => launchUrl(
              Uri.parse(url),
              mode: LaunchMode.externalApplication,
            ),
            icon: const Icon(Icons.open_in_new_rounded, size: 18),
          ),
        ),
        if (pricingUrl != null)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () => launchUrl(
                Uri.parse(pricingUrl),
                mode: LaunchMode.externalApplication,
              ),
              icon: const Icon(Icons.open_in_new_rounded, size: 14),
              label: const Text('Offizielle Abo-Preise', style: TextStyle(fontSize: 10.5)),
            ),
          ),
      ],
    );
  }

  Widget _onDeviceAiCard() {
    final statusColor = _onDeviceModelInstalled
        ? Colors.greenAccent
        : Theme.of(context).colorScheme.onSurfaceVariant;
    final progress = _onDeviceProgress;
    final selectedModel = _onDeviceModels.firstWhere(
      (model) => model['id'] == _onDeviceSelectedModelId,
      orElse: () => <String, dynamic>{},
    );
    final selectedModelName =
        selectedModel['name']?.toString() ?? 'Lokales Modell';
    final selectedModelDescription =
        selectedModel['description']?.toString() ??
            'Automatisch passend zum verfügbaren Arbeitsspeicher';
    final selectedModelSize =
        selectedModel['downloadSizeLabel']?.toString() ?? 'unbekannt';
    final requiredFreeBytes =
        (selectedModel['requiredFreeBytes'] as num?)?.toInt() ??
            700_000_000;
    final supportsVision = selectedModel['supportsVision'] == true;
    final supportsAudio = selectedModel['supportsAudio'] == true;
    return GlassCard(
      borderRadius: 22,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.memory_rounded, color: Color(0xFF00D4FF)),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Lokale KI · Geräteprofil',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                ),
              ),
              Icon(
                _onDeviceModelInstalled ? Icons.check_circle : Icons.download_for_offline,
                color: statusColor,
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (_onDeviceDeviceProfile.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                'Erkanntes Geräteprofil: $_onDeviceDeviceProfile. '
                'Empfohlenes Modell: $_onDeviceRecommendedModelId.',
                style: TextStyle(
                  fontSize: 11.5,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          Text(
            _onDeviceModelLoaded
                ? '$selectedModelName is loaded locally and ready.'
                : _onDeviceModelInstalled
                    ? '$selectedModelName is installed. Jarvis loads it locally when you send the first message.'
                    : '$selectedModelName is not installed yet. Select Download below to install it on this phone.',
            style: const TextStyle(fontSize: 12.5),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            value: _onDeviceModels.any(
              (model) => model['id'] == _onDeviceSelectedModelId,
            )
                ? _onDeviceSelectedModelId
                : null,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Local model',
              border: OutlineInputBorder(),
              isDense: true,
            ),
            items: _onDeviceModels.map((model) {
              final id = model['id']?.toString() ?? '';
              final name = model['name']?.toString() ?? id;
              final size = model['downloadSizeLabel']?.toString() ?? '';
              final compatible = model['compatibleWithDevice'] != false;
              return DropdownMenuItem<String>(
                value: id,
                enabled: compatible,
                child: Text(
                  compatible
                      ? '$name · $size'
                      : '$name · nicht für dieses RAM-Profil',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              );
            }).toList(),
            onChanged: _onDeviceDownloading || _onDeviceModelSwitching
                ? null
                : (value) {
                    if (value != null) {
                      _selectOnDeviceModel(value);
                    }
                  },
          ),
          const SizedBox(height: 8),
          Text(
            '$selectedModelDescription. Download: $selectedModelSize. '
            'Keep at least ${(requiredFreeBytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GiB free. '
            'After installation, model replies run locally; web tools still need internet. '
            'No API key or Ollama app is required.',
            style: const TextStyle(fontSize: 11.5, color: Colors.amber),
          ),
          if (!supportsVision || !supportsAudio)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text(
                'Dieses RAM-sparende Modell verarbeitet Text. Für lokale Bild- und Audioanalyse wird Gemma 4 E2B/E4B benötigt; auf Geräten mit wenig RAM ist das nicht empfohlen.',
                style: TextStyle(fontSize: 11.5, color: Colors.amber),
              ),
            ),
          if (_onDeviceDownloading) ...[
            const SizedBox(height: 14),
            LinearProgressIndicator(value: progress),
            const SizedBox(height: 6),
            Text(
              progress != null
                  ? '${(progress * 100).toStringAsFixed(0)}% · '
                      '${_formatModelBytes(_onDeviceDownloadedBytes)} of '
                      '${_formatModelBytes(_onDeviceTotalBytes)}'
                  : 'Downloaded ${_formatModelBytes(_onDeviceDownloadedBytes)}',
              style: const TextStyle(fontSize: 11.5),
            ),
          ],
          if (_onDeviceStatusMessage != null &&
              _onDeviceStatusMessage!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              _onDeviceStatusMessage!,
              style: TextStyle(
                fontSize: 11.5,
                color: _onDeviceStatusMessage!.toLowerCase().contains('fail') ||
                        _onDeviceStatusMessage!.toLowerCase().contains('error')
                    ? Theme.of(context).colorScheme.error
                    : Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _onDeviceDownloading || _onDeviceModelSwitching
                  ? null
                  : _onDeviceModelInstalled
                      ? _testAiConnection
                      : _downloadOnDeviceModel,
              icon: Icon(
                _onDeviceDownloading
                    ? Icons.downloading
                    : _onDeviceModelSwitching
                        ? Icons.sync
                        : _onDeviceModelInstalled
                            ? Icons.network_check
                            : Icons.download,
              ),
              label: Text(
                _onDeviceDownloading
                    ? 'Downloading model…'
                    : _onDeviceModelSwitching
                        ? 'Switching model…'
                        : _onDeviceModelInstalled
                            ? 'Check local AI'
                            : 'Download and install $selectedModelName',
              ),
            ),
          ),
          if (_onDeviceModelInstalled) ...[
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: TextButton.icon(
                onPressed: _onDeviceDownloading || _onDeviceModelSwitching
                    ? null
                    : _deleteOnDeviceModel,
                icon: const Icon(Icons.delete_outline),
                label: const Text('Remove downloaded model'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _jarvisCard() {
    final theme = Theme.of(context);
    final isAlwaysOn = _settings.jarvisAlwaysOn;
    final persona = PersonalityService.instance.archetype.name.toUpperCase();
    final voice = _settings.jarvisNeuralVoice.split('-').length > 2
        ? _settings.jarvisNeuralVoice.split('-')[2].replaceAll('Neural', '')
        : 'Ryan';

    return GlassCard(
      borderRadius: 22,
      padding: EdgeInsets.zero,
      borderColor: const Color(0xFF00E5FF).withValues(alpha: 0.35),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: () {
          Navigator.of(context)
              .push(
                MaterialPageRoute(builder: (_) => const JarvisSettingsScreen()),
              )
              .then((_) => setState(() {}));
        },
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        colors: [
                          const Color(0xFF00E5FF).withValues(alpha: 0.35),
                          const Color(0xFF00E5FF).withValues(alpha: 0.08),
                        ],
                      ),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: const Color(0xFF00E5FF).withValues(alpha: 0.7),
                        width: 1.5,
                      ),
                    ),
                    child: const Icon(
                      Icons.shield_outlined,
                      color: Color(0xFF00E5FF),
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Text(
                              'J.A.R.V.I.S.',
                              style: TextStyle(
                                fontSize: 16.5,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 1.4,
                                fontFamily: 'monospace',
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2.5,
                              ),
                              decoration: BoxDecoration(
                                color: isAlwaysOn
                                    ? const Color(0xFF00E5FF).withValues(alpha: 0.18)
                                    : theme.colorScheme.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: isAlwaysOn
                                      ? const Color(0xFF00E5FF).withValues(alpha: 0.6)
                                      : theme.colorScheme.outline.withValues(alpha: 0.3),
                                  width: 0.8,
                                ),
                              ),
                              child: Text(
                                isAlwaysOn ? 'ALWAYS-ON ACTIVE' : 'STANDBY',
                                style: TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.8,
                                  color: isAlwaysOn
                                      ? const Color(0xFF00E5FF)
                                      : theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          'Always-on ears, studio neural voice, personality, workflows & memory',
                          style: TextStyle(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  const Icon(
                    Icons.arrow_forward_ios_rounded,
                    size: 16,
                    color: Color(0xFF00E5FF),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  GlassPill(
                    icon: const Icon(Icons.mic_rounded, size: 13, color: Color(0xFF00E5FF)),
                    label: isAlwaysOn ? 'Hands-Free Receptors' : 'Tap to Talk',
                    color: const Color(0xFF00E5FF),
                  ),
                  GlassPill(
                    icon: const Icon(Icons.record_voice_over_rounded, size: 13, color: Color(0xFFFFD700)),
                    label: '$voice Studio Voice',
                    color: const Color(0xFFFFD700),
                  ),
                  GlassPill(
                    icon: const Icon(Icons.psychology_outlined, size: 13, color: Color(0xFFBA68C8)),
                    label: '$persona Tone',
                    color: const Color(0xFFBA68C8),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _permissionsCard() {
    return GlassCard(
      borderRadius: 22,
      padding: EdgeInsets.zero,
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const PermissionsScreen()),
          );
        },
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: const Color(0xFF38BDF8).withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: const Color(0xFF38BDF8).withValues(alpha: 0.4),
                      ),
                    ),
                    child: const Icon(
                      Icons.lock_open_rounded,
                      color: Color(0xFF38BDF8),
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'App Permissions & Inboxes',
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          'Microphone, SMS stream, Email inbox & Accessibility service',
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(
                    Icons.arrow_forward_ios_rounded,
                    size: 16,
                    color: Theme.of(context).colorScheme.onSurfaceVariant.withValues(alpha: 0.6),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              const Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  GlassPill(
                    icon: Icon(Icons.sms_outlined, size: 13, color: Colors.blueAccent),
                    label: 'SMS Inbox',
                    color: Colors.blueAccent,
                  ),
                  GlassPill(
                    icon: Icon(Icons.mark_email_unread_outlined, size: 13, color: Colors.amber),
                    label: 'Email Stream',
                    color: Colors.amber,
                  ),
                  GlassPill(
                    icon: Icon(Icons.mic_rounded, size: 13, color: Color(0xFF00E5FF)),
                    label: 'Mic Receptor',
                    color: Color(0xFF00E5FF),
                  ),
                  GlassPill(
                    icon: Icon(Icons.accessibility_new_rounded, size: 13, color: Color(0xFF818CF8)),
                    label: 'Screen Touch',
                    color: Color(0xFF818CF8),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _agentCard() {
    return GlassCard(
      borderRadius: 22,
      padding: const EdgeInsets.all(18),
      child: Column(
        children: [
          GlassSliderRow(
            label: 'Maximum Task Steps',
            value: _settings.maxSteps.toDouble(),
            min: 3,
            max: 40,
            divisions: 37,
            displayValue: '${_settings.maxSteps} steps',
            onChanged: (v) => _settings.setMaxSteps(v.round()),
          ),
          GlassSliderRow(
            label: 'Step Delay Buffer',
            value: _settings.stepDelayMs.toDouble(),
            min: 200,
            max: 5000,
            divisions: 24,
            displayValue: '${(_settings.stepDelayMs / 1000).toStringAsFixed(1)}s',
            onChanged: (v) => _settings.setStepDelayMs(v.round()),
          ),
          const SizedBox(height: 4),
          GlassSwitchTile(
            title: 'Skill Memory (Macro Fast Replay)',
            subtitle: 'Replay known sequences without invoking AI model',
            icon: Icons.auto_awesome_rounded,
            value: _settings.skillsEnabled,
            onChanged: (v) => _settings.setSkillsEnabled(v),
          ),
          GlassSwitchTile(
            title: 'Spoken Voice Feedback',
            subtitle: 'Vocalize automation progress and task results aloud',
            icon: Icons.record_voice_over_rounded,
            value: _settings.voiceFeedback,
            onChanged: (v) => _settings.setVoiceFeedback(v),
          ),
        ],
      ),
    );
  }

  Widget _telegramCard() {
    final running = _telegram.isRunning;
    final owner = _settings.telegramOwnerChatId;

    return GlassCard(
      borderRadius: 22,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GlassSwitchTile(
            title: 'Enable Telegram Remote Bridge',
            subtitle: running ? 'Bot actively polling for commands' : 'Bot service stopped',
            icon: Icons.send_rounded,
            value: _settings.telegramEnabled,
            onChanged: (v) async {
              if (v && !_settings.telegramCanStart) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Enter a Bot Token and at least one trusted Telegram Chat ID first.'),
                  ),
                );
                return;
              }
              await _settings.setTelegramEnabled(v);
              if (v) {
                await _telegram.start();
              } else {
                _telegram.stop();
              }
            },
          ),
          const SizedBox(height: 12),
          GlassSwitchTile(
            title: 'Share task screenshots automatically',
            subtitle: _settings.telegramShareTaskScreenshots
                ? 'Final screen images are sent to trusted Telegram Chat IDs after remote tasks'
                : 'Off by default; manual /screenshot commands require on-device approval',
            icon: Icons.screenshot_monitor_rounded,
            value: _settings.telegramShareTaskScreenshots,
            onChanged: (value) async {
              await _settings.setTelegramShareTaskScreenshots(value);
            },
          ),
          const SizedBox(height: 12),
          GlassTextField(
            controller: _tokenController,
            labelText: 'Telegram Bot Token (from @BotFather)',
            obscureText: _obscureToken,
            prefixIcon: const Icon(Icons.key_outlined, size: 20),
            suffixIcon: IconButton(
              icon: Icon(
                _obscureToken ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                size: 20,
              ),
              onPressed: () => setState(() => _obscureToken = !_obscureToken),
            ),
          ),
          const SizedBox(height: 12),
          GlassTextField(
            controller: _chatsController,
            labelText: 'Allowed Chat IDs',
            hintText: 'Required; comma-separated Chat IDs',
            prefixIcon: const Icon(Icons.group_outlined, size: 20),
          ),
          const SizedBox(height: 6),
          const Text(
            'Only these Chat IDs can control Jarvis. Unknown chats are ignored; automatic first-contact pairing is disabled.',
            style: TextStyle(fontSize: 11.5, color: Colors.white60),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton.icon(
              onPressed: _telegramDirty ? _saveTelegramSettings : null,
              style: ElevatedButton.styleFrom(
                backgroundColor: _telegramDirty
                    ? const Color(0xFF0EA5E9)
                    : Theme.of(context).colorScheme.surfaceContainerHighest,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                elevation: _telegramDirty ? 4 : 0,
              ),
              icon: Icon(
                _telegramDirty ? Icons.save_rounded : Icons.check_circle_outline,
                size: 18,
              ),
              label: Text(
                _telegramDirty ? 'Save Telegram settings' : 'Telegram saved',
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
              ),
            ),
          ),
          const SizedBox(height: 14),
          if (owner.isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.greenAccent.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.greenAccent.withValues(alpha: 0.35)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.verified_user_rounded, size: 18, color: Colors.greenAccent),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Paired Owner Device',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: Colors.greenAccent,
                          ),
                        ),
                        Text(
                          'Chat ID: $owner',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      foregroundColor: Colors.redAccent,
                      backgroundColor: Colors.redAccent.withValues(alpha: 0.12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    ),
                    icon: const Icon(Icons.link_off_rounded, size: 15),
                    label: const Text('Unpair', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
                    onPressed: () async {
                      await _settings.setTelegramOwnerChatId('');
                      await _settings.setTelegramEnabled(false);
                      _telegram.stop();
                      if (!mounted) return;
                      setState(() {});
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: const Text('Telegram owner pairing unlinked'),
                          duration: const Duration(seconds: 2),
                          behavior: SnackBarBehavior.floating,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                      );
                    },
                  ),
                ],
              ),
            )
          else
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.amberAccent.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.amberAccent.withValues(alpha: 0.25)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.link_outlined, size: 18, color: Colors.amberAccent),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Status: Unpaired',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: Colors.amberAccent,
                          ),
                        ),
                        Text(
                          'Enter one or more trusted Telegram Chat IDs above and save. Other accounts cannot control this device.',
                          style: TextStyle(
                            fontSize: 11,
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _appearanceCard() {
    return GlassCard(
      borderRadius: 22,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Theme Preference',
            style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _themeOption(
                  mode: ThemeMode.system,
                  label: 'System',
                  icon: Icons.brightness_auto_rounded,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _themeOption(
                  mode: ThemeMode.light,
                  label: 'Light',
                  icon: Icons.light_mode_rounded,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _themeOption(
                  mode: ThemeMode.dark,
                  label: 'Dark',
                  icon: Icons.dark_mode_rounded,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _themeOption({
    required ThemeMode mode,
    required String label,
    required IconData icon,
  }) {
    final isSelected = _settings.themeMode == mode;
    final theme = Theme.of(context);

    return GestureDetector(
      onTap: () => _settings.setThemeMode(mode),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: isSelected
              ? theme.colorScheme.primary.withValues(alpha: 0.20)
              : Colors.white.withValues(alpha: 0.04),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected
                ? theme.colorScheme.primary.withValues(alpha: 0.6)
                : Colors.white.withValues(alpha: 0.10),
            width: isSelected ? 1.4 : 1.0,
          ),
        ),
        child: Column(
          children: [
            Icon(
              icon,
              size: 20,
              color: isSelected ? theme.colorScheme.primary : theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                color: isSelected ? theme.colorScheme.primary : theme.colorScheme.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
