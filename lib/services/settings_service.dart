import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Interaction mode of the home screen.
///
/// - [agent]: agent mode — tasks are executed on the device via the
///   observe → think → act loop (accessibility service required).
/// - [chat]: plain chatbot mode — messages get a conversational LLM reply,
///   no screen reading and no device actions.
/// - [jarvis]: JARVIS mode — hands-free voice-first autonomous agent & assistant
///   with live holographic Iron Man HUD animation, intelligent action/chat routing,
///   and full device control.
enum AppMode { agent, chat, jarvis }

/// Visual HUD display style for JARVIS mode.
///
/// - [arcReactor]: Arc Reactor (3D spherical consciousness core with gyroscopic armillary rings).
/// - [jarvis]: Jarvis (3D Iron Man hologram suit avatar with reactive telemetry).
enum JarvisScreenStyle { arcReactor, jarvis }

/// Transparent cost and privacy information for a selectable AI provider.
class AiProviderBillingInfo {
  final String subscription;
  final String usage;
  final String quota;
  final String privacy;
  final String pricingUrl;
  final bool requiresPaidConsent;
  final bool canAuthorizePaidUsage;
  final bool requiresFreeTierConfirmation;

  const AiProviderBillingInfo({
    required this.subscription,
    required this.usage,
    this.quota = '',
    this.privacy = '',
    this.pricingUrl = '',
    this.requiresPaidConsent = false,
    this.canAuthorizePaidUsage = true,
    this.requiresFreeTierConfirmation = false,
  });
}

/// Central, observable store for all user-configurable settings.
///
/// Backed by SharedPreferences. Access via [SettingsService.instance] after
/// calling [init] once at app start.
class SettingsService extends ChangeNotifier {
  SettingsService._();
  static final SettingsService instance = SettingsService._();

  SharedPreferences? _prefs;
  static const MethodChannel _secureStorageChannel = MethodChannel('com.privateagent/security');
  static const MethodChannel _localeChannel = MethodChannel('com.privateagent/locale');
  final Map<String, String> _secureSecrets = <String, String>{};
  bool _secureStorageReady = true;
  String? _secureStorageError;

  bool get isReady => _prefs != null;
  bool get secureStorageReady => _prefs != null && _secureStorageReady;
  String? get secureStorageError => _secureStorageError;

  /// Clears singleton caches between tests after SharedPreferences mock setup.
  /// This is not used by the production application lifecycle.
  @visibleForTesting
  void resetForTests() {
    _prefs = null;
    _secureSecrets.clear();
    _secureStorageReady = true;
    _secureStorageError = null;
  }

  Future<void> init() async {
    _prefs ??= await SharedPreferences.getInstance();

    if (!(_prefs?.getBool('jarvis_always_on_migration_v1') ?? false)) {
      await _prefs?.setBool('jarvis_always_on', false);
      await _prefs?.setBool('jarvis_always_on_migration_v1', true);
    }

    // Keep existing installations out of first-run setup while prompting new
    // installs to select a language before onboarding begins.
    if (_prefs?.getBool('language_selection_complete') == null) {
      await _prefs?.setBool(
        'language_selection_complete',
        _prefs?.getBool('onboarding_complete') ?? false,
      );
      await _prefs?.setString(
        'app_language',
        _prefs?.getString('app_language') ?? 'de',
      );
    }

    // Earlier app versions labelled 127.0.0.1 as an Ollama preset even when
    // no Ollama server was installed. Migrate that broken default to the
    // built-in on-device runtime introduced in this version.
    final previousProvider = _prefs?.getString('ai_provider');
    final previousBaseUrl = _prefs?.getString('ai_base_url');
    if (previousProvider == null ||
        (previousProvider == 'ollama' &&
            (previousBaseUrl == null ||
                previousBaseUrl == 'http://127.0.0.1:11434/v1'))) {
      await setProvider('on_device');
    } else if (previousProvider == 'openrouter') {
      // The old OpenRouter preset allowed arbitrary paid model IDs without
      // showing their live model price. Migrate safely to the free-only router.
      await setProvider('openrouter_free');
    } else if (previousProvider == 'nvidia') {
      // Keep the existing endpoint and model, but require manual cost review.
      await setProvider('custom');
    } else if (previousProvider == 'deepseek' &&
        (previousBaseUrl == null ||
            previousBaseUrl == 'https://api.deepseek.com/v1') &&
        (_prefs?.getString('ai_model') == null ||
            _prefs?.getString('ai_model') == 'deepseek-chat')) {
      // Upgrade the old default model/endpoint to the currently priced preset.
      await _prefs?.setString('ai_base_url', 'https://api.deepseek.com');
      await _prefs?.setString('ai_model', 'deepseek-flash');
    } else if (previousProvider == 'openai' &&
        (previousBaseUrl == null ||
            previousBaseUrl == 'https://api.openai.com/v1') &&
        (_prefs?.getString('ai_model') == null ||
            _prefs?.getString('ai_model') == 'gpt-4o-mini')) {
      await _prefs?.setString('ai_model', 'gpt-6-luna');
    } else if (previousProvider == 'gemini' &&
        (previousBaseUrl == null ||
            previousBaseUrl ==
                'https://generativelanguage.googleapis.com/v1beta/openai') &&
        (_prefs?.getString('ai_model') == null ||
            _prefs?.getString('ai_model') == 'gemini-2.0-flash')) {
      await _prefs?.setString('ai_model', 'gemini-3.8-flash');
    }

    // Migrate old plaintext values before services read credentials.
    await _loadSecureSecret('ai_api_key');
    await _loadSecureSecret('telegram_token');
    await _loadSecureSecret('smart_home_ha_token');
    await _migrateLegacyAiApiKey(
      targetProvider: previousProvider == null ? 'deepseek' : provider,
    );

    final trustedChats = telegramAllowedChats;
    if (trustedChats.isEmpty) {
      await _prefs?.remove('telegram_owner_chat');
    } else {
      await _prefs?.setString('telegram_owner_chat', trustedChats.first);
    }
    if (telegramEnabled && !telegramCanStart) {
      await _prefs?.setBool('telegram_enabled', false);
    }

    if (_prefs?.getBool('ai_use_system_prompt') != true) {
      await _prefs?.setBool('ai_use_system_prompt', true);
    }
  }

  Future<void> _loadSecureSecret(String key) async {
    final legacyValue = _prefs?.getString(key);
    try {
      var secureValue = await _secureStorageChannel.invokeMethod<String>(
        'readSecret',
        <String, Object>{'key': key},
      );
      if (secureValue == null && legacyValue != null && legacyValue.isNotEmpty) {
        final written = await _secureStorageChannel.invokeMethod<bool>(
          'writeSecret',
          <String, Object>{'key': key, 'value': legacyValue},
        );
        if (written != true) {
          throw StateError('The encrypted credential could not be written.');
        }
        secureValue = legacyValue;
      }
      if (legacyValue != null) {
        await _prefs?.remove(key);
      }
      _secureSecrets[key] = secureValue ?? '';
    } catch (error) {
      _secureStorageReady = false;
      final previous = _secureStorageError;
      _secureStorageError = [
        if (previous != null && previous.isNotEmpty) previous,
        '$key: $error',
      ].join('\n');
      // Fail closed: never load plaintext credentials into the active cache.
      _secureSecrets[key] = '';
      debugPrint('[SettingsService] Secure credential migration failed for $key: $error');
    }
  }

  Future<void> _storeSecureSecret(String key, String value) async {
    try {
      if (value.trim().isEmpty) {
        await _secureStorageChannel.invokeMethod<bool>(
          'deleteSecret',
          <String, Object>{'key': key},
        );
        _secureSecrets[key] = '';
      } else {
        final written = await _secureStorageChannel.invokeMethod<bool>(
          'writeSecret',
          <String, Object>{'key': key, 'value': value},
        );
        if (written != true) {
          throw StateError('The encrypted credential could not be written.');
        }
        _secureSecrets[key] = value;
      }
      await _prefs?.remove(key);
      notifyListeners();
    } catch (error) {
      _secureStorageReady = false;
      _secureStorageError = '$key could not be saved securely: $error';
      notifyListeners();
      rethrow;
    }
  }

  // ------------------------------------------------------------------
  // AI provider
  // ------------------------------------------------------------------

  /// Provider presets with a deliberately separated free and paid catalogue.
  /// Free tiers remain quota-limited and depend on the billing tier of the API key.
  static const Map<String, ({String label, String baseUrl, String model})>
  providers = {
    'on_device': (
      label: 'On-device AI · RAM-adaptives Profil',
      baseUrl: '',
      model: 'device-auto',
    ),
    'groq_free': (
      label: 'Groq · Free tier',
      baseUrl: 'https://api.groq.com/openai/v1',
      model: 'openai/gpt-oss-120b',
    ),
    'openrouter_free': (
      label: 'OpenRouter · Free models only',
      baseUrl: 'https://openrouter.ai/api/v1',
      model: 'openrouter/free',
    ),
    'gemini_free': (
      label: 'Google Gemini · Free tier',
      baseUrl: 'https://generativelanguage.googleapis.com/v1beta/openai',
      model: 'gemini-3.8-flash',
    ),
    'deepseek': (
      label: 'DeepSeek · pay as you go',
      baseUrl: 'https://api.deepseek.com',
      model: 'deepseek-flash',
    ),
    'openai': (
      label: 'OpenAI API · pay as you go',
      baseUrl: 'https://api.openai.com/v1',
      model: 'gpt-6-luna',
    ),
    'gemini': (
      label: 'Google Gemini · paid tier',
      baseUrl: 'https://generativelanguage.googleapis.com/v1beta/openai',
      model: 'gemini-3.8-flash',
    ),
    'groq_paid': (
      label: 'Groq Developer · usage billed',
      baseUrl: 'https://api.groq.com/openai/v1',
      model: 'openai/gpt-oss-120b',
    ),
    'ollama': (
      label: 'Ollama · local server',
      baseUrl: 'http://127.0.0.1:11434/v1',
      model: 'llama3.2',
    ),
    'custom': (
      label: 'Custom · pricing must be checked',
      baseUrl: '',
      model: '',
    ),
  };

  /// Prices and limits checked against official provider pages on 19.12.2026.
  /// API use is separate from consumer subscriptions such as ChatGPT Plus.
  static const String providerPricingCheckedAt = '20.12.2026';

  static const Map<String, AiProviderBillingInfo> providerBilling = {
    'on_device': AiProviderBillingInfo(
      subscription: 'Kein Abo.',
      usage: '0 € / 0 USD. Läuft lokal auf diesem Gerät.',
      quota: 'Nach einmaligem Modelldownload keine Cloud-Kontingente.',
      privacy: 'Prompts bleiben auf dem Gerät; Web-Werkzeuge benötigen weiterhin Internet.',
    ),
    'groq_free': AiProviderBillingInfo(
      subscription: 'Kein Monatsabo im Free-Tier.',
      usage: '0 USD pro Token im Free-Tier.',
      quota: 'GPT-OSS 120B: Basislimit 10 Anfragen/Minute, 100/Tag, 8.000 Token/Minute und 200.000 Token/Tag. Kontolimits können abweichen.',
      privacy: 'Cloud-Anbieter: Prompts verlassen das Gerät. Dieses API-Konto muss im Groq-Free-Tarif bleiben. Bei einem Tarifwechsel außerhalb von JARVIS können Gebühren anfallen; JARVIS kann den externen Kontostatus nicht prüfen.',
      pricingUrl: 'https://console.groq.com/docs/rate-limits',
      requiresFreeTierConfirmation: true,
    ),
    'openrouter_free': AiProviderBillingInfo(
      subscription: 'Free-Plan: 0 USD; kein Guthabenkauf für :free-Modelle erforderlich.',
      usage: 'Ausgewählte Free-Modelle: 0 USD Input und 0 USD Output pro 1 Mio. Token.',
      quota: 'Free-Varianten mit :free: 20 Anfragen/Minute und 50/Tag; nach mindestens USD 10 Guthabenkauf bis zu 1.000/Tag. openrouter/free wählt dynamisch ein kostenloses Modell; Verfügbarkeit und anbieterspezifische Limits variieren.',
      privacy: 'Cloud-Routing über OpenRouter und den jeweiligen Modellanbieter.',
      pricingUrl: 'https://openrouter.ai/collections/free-models',
    ),
    'gemini_free': AiProviderBillingInfo(
      subscription: 'Free-Tier: 0 USD; kein API-Monatsabo.',
      usage: 'Gemini 3.8 Flash: 0 USD Input und 0 USD Output im Free-Tier.',
      quota: 'Modell-, Konto- und regionsabhängige tägliche Anfragen-/Tokenlimits; genaue Limits stehen im eigenen Google AI Studio Projekt. Nicht jedes Konto/Projekt ist für Free Tier berechtigt. Bei 403/Limit nicht automatisch auf Paid hochstufen.',
      privacy: 'Wichtig: Das Google-Cloud-Projekt darf nicht auf einen abrechenbaren Tarif umgestellt sein. JARVIS kann die externe Billing-Konfiguration nicht prüfen. Google kann Inhalte im Free-Tier zur Produktverbesserung verwenden; keine sensiblen Daten senden.',
      pricingUrl: 'https://ai.google.dev/gemini-api/docs/pricing',
      requiresFreeTierConfirmation: true,
    ),
    'deepseek': AiProviderBillingInfo(
      subscription: 'Kein verpflichtendes Monatsabo; API wird nach Verbrauch abgerechnet.',
      usage: 'DeepSeek V4.1 Flash je 1 Mio. Token: Input USD 0,15 off-peak / USD 0,30 peak; Output USD 0,60 off-peak / USD 1,20 peak. Cache-Hit-Input USD 0,003 / USD 0,006. Suche/Fetch ggf. separat.',
      quota: 'Off-peak/peak-Preise unterscheiden sich nach UTC-Zeitfenster. Verbrauch wird vom Anbieter-Guthaben abgezogen.',
      privacy: 'Cloud-Anbieter: Prompts werden an DeepSeek übertragen.',
      pricingUrl: 'https://api-docs.deepseek.com/quick_start/pricing/',
      requiresPaidConsent: true,
    ),
    'openai': AiProviderBillingInfo(
      subscription: 'Kein API-Monatsabo. ChatGPT Plus/Pro-Abos enthalten keine API-Nutzung; diese wird separat abgerechnet.',
      usage: 'GPT-6 Luna je 1 Mio. Token: Input USD 0,10; Output USD 0,50; Cache-Input USD 0,01 (Standard, kurze Kontextlänge).',
      quota: 'Pay-as-you-go. Weitere Funktionen wie Audio, Bilder oder Tools können eigene Preise haben.',
      privacy: 'Cloud-Anbieter: Prompts werden an OpenAI übertragen; API-Abrechnung ist getrennt von ChatGPT.',
      pricingUrl: 'https://developers.openai.com/api/docs/pricing',
      requiresPaidConsent: true,
    ),
    'gemini': AiProviderBillingInfo(
      subscription: 'Kein API-Monatsabo; Nutzung nach Verbrauch. Nicht mit einem Google-One-/Gemini-App-Abo verwechseln.',
      usage: 'Gemini 3.8 Flash je 1 Mio. Token: bis 31.12.2026 Input USD 0,75 / Output USD 3,75; ab 01.01.2027 Input USD 1,50 / Output USD 7,50. Google-Search-Grounding: 5.000 Anfragen/Monat frei, danach USD 14 je 1.000 Anfragen.',
      quota: 'Thinking-Token werden als Output berechnet. Zusatzfunktionen wie Grounding können separat kosten.',
      privacy: 'Im Paid-Tier laut Google keine Verwendung der API-Inhalte zur Produktverbesserung.',
      pricingUrl: 'https://ai.google.dev/gemini-api/docs/pricing',
      requiresPaidConsent: true,
    ),
    'groq_paid': AiProviderBillingInfo(
      subscription: 'Kein verpflichtendes Monatsabo ausgewiesen; Developer-Tier mit nutzungsabhängiger Abrechnung.',
      usage: 'GPT-OSS 120B je 1 Mio. Token: Input USD 0,33; Output USD 0,71. Free-Plan-Limits gelten hier nicht.',
      quota: 'Rate-Limits sind tarif- und kontospezifisch.',
      privacy: 'Cloud-Anbieter: Prompts verlassen das Gerät.',
      pricingUrl: 'https://console.groq.com/docs/models',
      requiresPaidConsent: true,
    ),
    'ollama': AiProviderBillingInfo(
      subscription: 'Kein Abo von Jarvis.',
      usage: '0 € an Jarvis; lokale Rechen- und Stromkosten. Externer Server kann eigene Kosten verursachen.',
      quota: 'Abhängig von Gerät/Server und installiertem Modell.',
      privacy: 'Bei lokaler Ausführung bleiben Prompts auf dem lokalen Server.',
    ),
    'custom': AiProviderBillingInfo(
      subscription: 'Vom gewählten Drittanbieter abhängig; vor Nutzung selbst prüfen.',
      usage: 'Nicht verifiziert. Preis pro Input-/Output-Token, Bilder, Audio und Tools vor dem Speichern beim Anbieter prüfen. Kostenpflichtige Anfragen bleiben gesperrt, bis du sie ausdrücklich freigibst.',
      quota: 'Unbekannt; hängt vom konfigurierten Endpunkt ab.',
      privacy: 'Daten werden an die von dir eingetragene URL übertragen. Preis und Abrechnungsmodell sind unbekannt.',
      requiresPaidConsent: true,
      canAuthorizePaidUsage: false,
    ),
  };

  static const List<String> providerDisplayOrder = [
    'on_device',
    'groq_free',
    'openrouter_free',
    'gemini_free',
    'deepseek',
    'openai',
    'gemini',
    'groq_paid',
    'ollama',
    'custom',
  ];


  String get provider {
    final saved = _prefs?.getString('ai_provider') ?? 'on_device';
    return providers.containsKey(saved) ? saved : 'on_device';
  }

  bool get requiresPaidUsageConsent =>
      providerBilling[provider]?.requiresPaidConsent ?? true;

  bool get paidUsageAuthorized =>
      _prefs?.getString('ai_paid_usage_authorized_provider') == provider;

  Future<void> setPaidUsageAuthorized(bool value) async {
    final billing = providerBilling[provider];
    if (value && billing?.canAuthorizePaidUsage != true) {
      throw StateError('Paid usage is disabled until verifiable provider pricing is configured.');
    }
    if (value) {
      await _prefs?.setString('ai_paid_usage_authorized_provider', provider);
    } else {
      await _prefs?.remove('ai_paid_usage_authorized_provider');
    }
    notifyListeners();
  }

  bool get freeTierConfirmed =>
      _prefs?.getString('ai_free_tier_confirmed_provider') == provider;

  Future<void> setFreeTierConfirmed(bool value) async {
    if (value) {
      await _prefs?.setString('ai_free_tier_confirmed_provider', provider);
    } else {
      await _prefs?.remove('ai_free_tier_confirmed_provider');
    }
    notifyListeners();
  }

  /// Only local Ollama and a custom endpoint may be edited manually.
  /// Pre-priced provider presets stay pinned to the model/URL shown in the cost card.
  bool get providerEndpointEditable => provider == 'ollama' || provider == 'custom';

  Future<void> setProvider(String value) async {
    if (!providers.containsKey(value)) {
      throw ArgumentError.value(value, 'value', 'Unknown AI provider');
    }
    final previous = _prefs?.getString('ai_provider');
    if (previous != value) {
      // Consent/acknowledgement is bound to the exact provider.
      await _prefs?.remove('ai_paid_usage_authorized_provider');
      await _prefs?.remove('ai_free_tier_confirmed_provider');
    }
    await _prefs?.setString('ai_provider', value);
    final preset = providers[value];
    if (value != 'on_device') {
      // Selecting a cloud or custom provider must disable the local-only
      // privacy override, otherwise the AI gateway would omit its API key.
      await _prefs?.setBool('local_first_privacy_mode', false);
    }
    if (value == 'on_device') {
      await _prefs?.setString('ai_base_url', '');
      await _prefs?.setString('ai_model', preset?.model ?? 'gemma-4-E4B-it');
      await _prefs?.setBool('local_first_privacy_mode', true);
      // The local Android TTS engine is preferred in on-device mode so speech
      // is not sent to a remote neural-voice service.
      await _prefs?.setBool('jarvis_use_neural_voice', false);
    } else if (preset != null && preset.baseUrl.isNotEmpty) {
      await _prefs?.setString('ai_base_url', preset.baseUrl);
      await _prefs?.setString('ai_model', preset.model);
    }
    notifyListeners();
  }

  String get baseUrl => provider == 'on_device'
      ? ''
      : (_prefs?.getString('ai_base_url') ??
          providers[provider]?.baseUrl ??
          providers['deepseek']!.baseUrl);
  Future<void> setBaseUrl(String value) async {
    if (!providerEndpointEditable) {
      throw StateError('The endpoint is fixed for this priced provider preset.');
    }
    await _prefs?.setString('ai_base_url', value.trim());
    notifyListeners();
  }

  Future<void> _migrateLegacyAiApiKey({
    required String targetProvider,
  }) async {
    final legacyKey = _secureSecrets.remove('ai_api_key') ?? '';
    if (legacyKey.isEmpty) return;

    final scopedName = _apiKeySecretName(targetProvider);
    try {
      if ((_secureSecrets[scopedName] ?? '').isEmpty) {
        await _storeSecureSecret(scopedName, legacyKey);
      }
      await _secureStorageChannel.invokeMethod<bool>(
        'deleteSecret',
        <String, Object>{'key': 'ai_api_key'},
      );
    } catch (error) {
      // Keep the old encrypted duplicate on migration failure and fail closed.
      // Never reuse one provider's legacy key as a global fallback for others.
      _secureStorageReady = false;
      _secureStorageError = 'Legacy API key migration failed: $error';
      debugPrint('[SettingsService] Legacy API key migration failed: $error');
    }
  }

  String _apiKeySecretName(String forProvider) => 'ai_api_key_$forProvider';

  String get apiKey =>
      _secureSecrets[_apiKeySecretName(provider)] ?? '';
  Future<void> setApiKey(String value) async {
    await _storeSecureSecret(_apiKeySecretName(provider), value.trim());
  }

  String get model =>
      _prefs?.getString('ai_model') ??
      providers[provider]?.model ??
      'deepseek-flash';
  Future<void> setModel(String value) async {
    if (!providerEndpointEditable) {
      throw StateError('The model is fixed for this priced provider preset.');
    }
    await _prefs?.setString('ai_model', value.trim());
    notifyListeners();
  }

  /// Defaults to 2048 so reasoning models (which burn completion tokens on
  /// hidden thinking before answering) still have budget left for the reply.
  int get maxTokens => _prefs?.getInt('ai_max_tokens') ?? 2048;
  Future<void> setMaxTokens(int value) async {
    await _prefs?.setInt('ai_max_tokens', value.clamp(128, 16384));
    notifyListeners();
  }

  double get temperature => _prefs?.getDouble('ai_temperature') ?? 0.2;
  Future<void> setTemperature(double value) async {
    await _prefs?.setDouble('ai_temperature', value.clamp(0.0, 2.0));
    notifyListeners();
  }

  bool get useSystemPrompt => _prefs?.getBool('ai_use_system_prompt') ?? true;
  Future<void> setUseSystemPrompt(bool value) async {
    await _prefs?.setBool('ai_use_system_prompt', value);
    notifyListeners();
  }

  // ------------------------------------------------------------------
  // Agent loop
  // ------------------------------------------------------------------

  int get maxSteps => _prefs?.getInt('agent_max_steps') ?? 15;
  Future<void> setMaxSteps(int value) async {
    await _prefs?.setInt('agent_max_steps', value.clamp(3, 40));
    notifyListeners();
  }

  /// Delay between loop iterations, lets the UI settle after each action.
  int get stepDelayMs => _prefs?.getInt('agent_step_delay_ms') ?? 1200;
  Future<void> setStepDelayMs(int value) async {
    await _prefs?.setInt('agent_step_delay_ms', value.clamp(200, 10000));
    notifyListeners();
  }

  bool get skillsEnabled => _prefs?.getBool('agent_skills_enabled') ?? true;
  Future<void> setSkillsEnabled(bool value) async {
    await _prefs?.setBool('agent_skills_enabled', value);
    notifyListeners();
  }

  // ------------------------------------------------------------------
  // Telegram
  // ------------------------------------------------------------------

  bool get telegramEnabled => _prefs?.getBool('telegram_enabled') ?? false;
  Future<void> setTelegramEnabled(bool value) async {
    await _prefs?.setBool('telegram_enabled', value && telegramCanStart);
    notifyListeners();
  }

  String get telegramToken => _secureSecrets['telegram_token'] ?? '';
  Future<void> setTelegramToken(String value) async {
    await _storeSecureSecret('telegram_token', value.trim());
  }

  /// Only explicitly configured chat IDs may control the device.
  List<String> get telegramAllowedChats =>
      _prefs?.getStringList('telegram_allowed_chats') ?? const [];
  bool get telegramCanStart =>
      telegramToken.isNotEmpty && telegramAllowedChats.isNotEmpty;

  /// Automatic screen sharing to the trusted Telegram chat is opt-in only.
  bool get telegramShareTaskScreenshots =>
      _prefs?.getBool('telegram_share_task_screenshots') ?? false;
  Future<void> setTelegramShareTaskScreenshots(bool value) async {
    await _prefs?.setBool('telegram_share_task_screenshots', value);
    notifyListeners();
  }

  Future<void> setTelegramAllowedChats(List<String> value) async {
    final trusted = value.map((id) => id.trim()).where((id) => id.isNotEmpty).toSet().toList();
    await _prefs?.setStringList('telegram_allowed_chats', trusted);
    if (trusted.isEmpty) {
      await _prefs?.remove('telegram_owner_chat');
    } else {
      await _prefs?.setString('telegram_owner_chat', trusted.first);
    }
    if (telegramEnabled && !telegramCanStart) {
      await _prefs?.setBool('telegram_enabled', false);
    }
    notifyListeners();
  }

  /// Sentry notifications may only target the first explicitly trusted Chat ID.
  String get telegramOwnerChatId =>
      telegramAllowedChats.isEmpty ? '' : telegramAllowedChats.first;

  Future<void> setTelegramOwnerChatId(String value) async {
    final id = value.trim();
    if (id.isEmpty) {
      await setTelegramAllowedChats(<String>[]);
    } else if (telegramAllowedChats.contains(id)) {
      await _prefs?.setString('telegram_owner_chat', id);
      notifyListeners();
    }
  }

  int get telegramUpdateOffset => _prefs?.getInt('telegram_offset') ?? 0;
  Future<void> setTelegramUpdateOffset(int value) async {
    await _prefs?.setInt('telegram_offset', value);
  }

  // ------------------------------------------------------------------
  // ------------------------------------------------------------------
  // Interaction mode
  // ------------------------------------------------------------------

  /// Whether the home screen sends messages to the agent loop
  /// ([AppMode.agent]), treats them as plain conversation
  /// ([AppMode.chat]), or enters voice-first hands-free ([AppMode.jarvis]).
  AppMode get appMode {
    final raw = _prefs?.getString('ui_app_mode') ?? 'agent';
    if (raw == 'genie') return AppMode.agent;
    return AppMode.values.firstWhere(
      (m) => m.name == raw,
      orElse: () => AppMode.agent,
    );
  }

  Future<void> setAppMode(AppMode mode) async {
    await _prefs?.setString('ui_app_mode', mode.name);
    notifyListeners();
  }

  // Appearance, voice & onboarding
  // ------------------------------------------------------------------

  /// Visual HUD display style for JARVIS mode.
  /// Options: [JarvisScreenStyle.arcReactor] ("Arc Reactor"), [JarvisScreenStyle.jarvis] ("Jarvis").
  JarvisScreenStyle get jarvisScreenStyle {
    final raw = _prefs?.getString('jarvis_screen_style') ?? 'arcReactor';
    return JarvisScreenStyle.values.firstWhere(
      (s) => s.name == raw,
      orElse: () => JarvisScreenStyle.arcReactor,
    );
  }

  Future<void> setJarvisScreenStyle(JarvisScreenStyle value) async {
    await _prefs?.setString('jarvis_screen_style', value.name);
    notifyListeners();
  }

  /// Whether JARVIS listens continuously like Google Home without tapping.
  bool get jarvisAlwaysOn => _prefs?.getBool('jarvis_always_on') ?? false;
  Future<void> setJarvisAlwaysOn(bool value) async {
    await _prefs?.setBool('jarvis_always_on', value);
    notifyListeners();
  }

  /// Voice profile: 'de_male' / 'de_female' for German, plus legacy English ids.
  String get jarvisVoice =>
      _prefs?.getString('jarvis_voice') ??
      (appLanguage == 'de' ? 'de_male' : 'paul');
  Future<void> setJarvisVoice(String value) async {
    await _prefs?.setString('jarvis_voice', value);
    notifyListeners();
  }

  /// Studio Neural Voice (Edge-TTS) for ultra-realistic human speech.
  /// Defaults to en-GB-RyanNeural (Paul Bettany British JARVIS style).
  String get jarvisNeuralVoice =>
      _prefs?.getString('jarvis_neural_voice') ??
      switch (appLanguage) {
        'de' => jarvisVoice == 'de_female'
            ? 'de-DE-KatjaNeural'
            : 'de-DE-ConradNeural',
        'tr' => 'tr-TR-AhmetNeural',
        _ => 'en-GB-RyanNeural',
      };
  Future<void> setJarvisNeuralVoice(String value) async {
    await _prefs?.setString('jarvis_neural_voice', value);
    notifyListeners();
  }

  /// Whether to prioritize ultra-realistic neural human voices over offline TTS.
  bool get useNeuralVoice =>
      _prefs?.getBool('jarvis_use_neural_voice') ?? false;
  Future<void> setUseNeuralVoice(bool value) async {
    await _prefs?.setBool('jarvis_use_neural_voice', value);
    notifyListeners();
  }

  /// Self-evolving skills & workflows like Hermes Agent.
  bool get jarvisWorkflowsEnabled =>
      _prefs?.getBool('jarvis_workflows_enabled') ?? true;
  Future<void> setJarvisWorkflowsEnabled(bool value) async {
    await _prefs?.setBool('jarvis_workflows_enabled', value);
    notifyListeners();
  }

  /// Local-First Privacy Mode: forces on-device processing via local Ollama
  /// (127.0.0.1:11434) and offline voice synthesis, zero cloud data leakage.
  bool get localFirstPrivacyMode =>
      provider == 'on_device' ||
      (_prefs?.getBool('local_first_privacy_mode') ?? false);
  Future<void> setLocalFirstPrivacyMode(bool value) async {
    await _prefs?.setBool('local_first_privacy_mode', value);
    if (value) {
      await setProvider('on_device');
      await setUseNeuralVoice(false);
    }
    notifyListeners();
  }

  /// Permission system: prompts for explicit confirmation before high-risk operations
  /// (e.g. sending messages, placing calls, deleting data, purchases).
  // High-impact actions always require an on-device confirmation.
  bool get confirmRiskyActions => true;
  Future<void> setConfirmRiskyActions(bool value) async {
    await _prefs?.setBool('confirm_risky_actions', true);
    notifyListeners();
  }

  ThemeMode get themeMode {
    final raw = _prefs?.getString('ui_theme_mode') ?? 'system';
    return ThemeMode.values.firstWhere(
      (m) => m.name == raw,
      orElse: () => ThemeMode.system,
    );
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    await _prefs?.setString('ui_theme_mode', mode.name);
    notifyListeners();
  }

  bool get onboardingComplete =>
      _prefs?.getBool('onboarding_complete') ?? false;
  Future<void> setOnboardingComplete(bool value) async {
    await _prefs?.setBool('onboarding_complete', value);
    notifyListeners();
  }

  String get appLanguage {
    final value = _prefs?.getString('app_language') ?? 'de';
    return const {'de', 'en', 'tr'}.contains(value) ? value : 'de';
  }

  String get speechLocale => switch (appLanguage) {
        'en' => 'en-GB',
        'tr' => 'tr-TR',
        _ => 'de-DE',
      };

  bool get languageSelectionComplete =>
      _prefs?.getBool('language_selection_complete') ?? false;

  Future<void> setAppLanguage(String language) async {
    if (!const {'de', 'en', 'tr'}.contains(language)) {
      throw ArgumentError.value(language, 'language', 'Unsupported language');
    }
    await _prefs?.setString('app_language', language);
    await _prefs?.setBool('language_selection_complete', true);
    notifyListeners();
    try {
      await _localeChannel.invokeMethod<bool>(
        'setAppLocale',
        <String, String>{'language': language},
      );
    } on MissingPluginException {
      // Flutter widget tests and non-Android builds have no native locale bridge.
    } on PlatformException {
      // Flutter's selected locale remains active even when the OS has no
      // per-app locale support; resource labels then follow Android settings.
    }
  }

  /// Whether the assistant should speak results aloud via TTS.
  bool get voiceFeedback => _prefs?.getBool('voice_feedback') ?? false;
  Future<void> setVoiceFeedback(bool value) async {
    await _prefs?.setBool('voice_feedback', value);
    notifyListeners();
  }

  // ------------------------------------------------------------------
  // Advanced Features: Smart Home, Commute, Jarvis Eye, Macro Recorder
  // ------------------------------------------------------------------

  /// Smart Home / Home Assistant URL (e.g. http://192.168.1.100:8123)
  String get homeAssistantUrl =>
      _prefs?.getString('smart_home_ha_url') ?? 'http://homeassistant.local:8123';
  Future<void> setHomeAssistantUrl(String value) async {
    await _prefs?.setString('smart_home_ha_url', value.trim());
    notifyListeners();
  }

  /// Home Assistant Long-Lived Access Token
  String get homeAssistantToken => _secureSecrets['smart_home_ha_token'] ?? '';
  Future<void> setHomeAssistantToken(String value) async {
    await _storeSecureSecret('smart_home_ha_token', value.trim());
  }

  /// Whether Smart Home integration is enabled
  bool get smartHomeEnabled =>
      _prefs?.getBool('smart_home_enabled') ?? true;
  Future<void> setSmartHomeEnabled(bool value) async {
    await _prefs?.setBool('smart_home_enabled', value);
    notifyListeners();
  }

  /// Default Smart Home entity ID (e.g. light.living_room)
  String get smartHomeDefaultEntity =>
      _prefs?.getString('smart_home_default_entity') ?? 'light.living_room';
  Future<void> setSmartHomeDefaultEntity(String value) async {
    await _prefs?.setString('smart_home_default_entity', value.trim());
    notifyListeners();
  }

  /// Commute: Home address / origin
  String get commuteHomeAddress =>
      _prefs?.getString('commute_home_address') ?? 'Downtown';
  Future<void> setCommuteHomeAddress(String value) async {
    await _prefs?.setString('commute_home_address', value.trim());
    notifyListeners();
  }

  /// Commute: Work / standard destination address
  String get commuteWorkAddress =>
      _prefs?.getString('commute_work_address') ?? 'Tech Park';
  Future<void> setCommuteWorkAddress(String value) async {
    await _prefs?.setString('commute_work_address', value.trim());
    notifyListeners();
  }

  /// Commute travel mode: 'driving', 'transit', 'walking', 'cycling'
  String get commuteMode =>
      _prefs?.getString('commute_mode') ?? 'driving';
  Future<void> setCommuteMode(String value) async {
    await _prefs?.setString('commute_mode', value);
    notifyListeners();
  }

  /// Proactive Commute & Traffic warnings before meetings
  bool get proactiveCommuteEnabled =>
      _prefs?.getBool('proactive_commute_enabled') ?? true;
  Future<void> setProactiveCommuteEnabled(bool value) async {
    await _prefs?.setBool('proactive_commute_enabled', value);
    notifyListeners();
  }

  /// Jarvis Eye Multimodal Camera Perception
  bool get jarvisEyeEnabled =>
      _prefs?.getBool('jarvis_eye_enabled') ?? true;
  Future<void> setJarvisEyeEnabled(bool value) async {
    await _prefs?.setBool('jarvis_eye_enabled', value);
    notifyListeners();
  }

  /// Autonomous Macro Recorder
  bool get macroRecorderEnabled =>
      _prefs?.getBool('macro_recorder_enabled') ?? true;
  Future<void> setMacroRecorderEnabled(bool value) async {
    await _prefs?.setBool('macro_recorder_enabled', value);
    notifyListeners();
  }

  // ------------------------------------------------------------------
  // Autonomous Proactive Vocalization & Scheduled Nudges
  // ------------------------------------------------------------------

  /// Master switch: whether JARVIS can speak up proactively on its own
  bool get jarvisAutoSpeakEnabled =>
      _prefs?.getBool('jarvis_auto_speak_enabled') ?? true;
  Future<void> setJarvisAutoSpeakEnabled(bool value) async {
    await _prefs?.setBool('jarvis_auto_speak_enabled', value);
    notifyListeners();
  }

  /// Whether JARVIS automatically opens a hands-free confirmation window
  /// ("Yes" or "No") after asking a proactive question
  bool get proactiveVoiceConfirmationEnabled =>
      _prefs?.getBool('proactive_voice_confirmation_enabled') ?? true;
  Future<void> setProactiveVoiceConfirmationEnabled(bool value) async {
    await _prefs?.setBool('proactive_voice_confirmation_enabled', value);
    notifyListeners();
  }

  /// Proactive Bedtime / Night Mode prompt (around 9:30 PM - 11 PM)
  bool get proactiveNightModePrompt =>
      _prefs?.getBool('proactive_night_mode_prompt') ?? true;
  Future<void> setProactiveNightModePrompt(bool value) async {
    await _prefs?.setBool('proactive_night_mode_prompt', value);
    notifyListeners();
  }

  /// Proactive Morning Briefing prompt (around 7:30 AM - 9 AM)
  bool get proactiveMorningBriefingPrompt =>
      _prefs?.getBool('proactive_morning_briefing_prompt') ?? true;
  Future<void> setProactiveMorningBriefingPrompt(bool value) async {
    await _prefs?.setBool('proactive_morning_briefing_prompt', value);
    notifyListeners();
  }

  /// Proactive Study & Focus Protocol prompt (afternoon study session)
  bool get proactiveStudyPrompt =>
      _prefs?.getBool('proactive_study_prompt') ?? true;
  Future<void> setProactiveStudyPrompt(bool value) async {
    await _prefs?.setBool('proactive_study_prompt', value);
    notifyListeners();
  }

  /// Proactive Remaining Tasks Review (late afternoon agenda check)
  bool get proactiveTaskReminderPrompt =>
      _prefs?.getBool('proactive_task_reminder_prompt') ?? true;
  Future<void> setProactiveTaskReminderPrompt(bool value) async {
    await _prefs?.setBool('proactive_task_reminder_prompt', value);
    notifyListeners();
  }

  /// Proactive Upcoming Meeting Reminders (15-30m before calendar events)
  bool get proactiveMeetingReminders =>
      _prefs?.getBool('proactive_meeting_reminders') ?? true;
  Future<void> setProactiveMeetingReminders(bool value) async {
    await _prefs?.setBool('proactive_meeting_reminders', value);
    notifyListeners();
  }

  /// Proactive Low Battery Warning (< 20%)
  bool get proactiveBatteryAlert =>
      _prefs?.getBool('proactive_battery_alert') ?? true;
  Future<void> setProactiveBatteryAlert(bool value) async {
    await _prefs?.setBool('proactive_battery_alert', value);
    notifyListeners();
  }
}
