import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:private_agent/generated/l10n/app_localizations.dart';
import 'package:private_agent/services/settings_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('first-run language resources exist for all supported locales', () async {
    for (final locale in AppLocalizations.supportedLocales) {
      final strings = await AppLocalizations.delegate.load(locale);
      expect(strings.chooseLanguage, isNotEmpty);
      expect(strings.diagnosticsTitle, isNotEmpty);
      expect(strings.diagnosticsPrivacy, isNotEmpty);
    }
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SettingsService.instance.resetForTests();
  });

  test('new installation requires a language choice and persists its locale',
      () async {
    final settings = SettingsService.instance;
    await settings.init();

    expect(settings.languageSelectionComplete, isFalse);
    expect(settings.appLanguage, 'de');
    expect(settings.speechLocale, 'de-DE');

    await settings.setAppLanguage('tr');

    expect(settings.languageSelectionComplete, isTrue);
    expect(settings.appLanguage, 'tr');
    expect(settings.speechLocale, 'tr-TR');

    await settings.setAppLanguage('en');
    expect(settings.speechLocale, 'en-GB');
  });

  test('always-on listening defaults off and migrates a saved enabled value',
      () async {
    final settings = SettingsService.instance;
    await settings.init();
    expect(settings.jarvisAlwaysOn, isFalse);

    SharedPreferences.setMockInitialValues({
      'jarvis_always_on': true,
      'jarvis_always_on_migration_v1': false,
    });
    settings.resetForTests();
    await settings.init();

    expect(settings.jarvisAlwaysOn, isFalse);
    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getBool('jarvis_always_on_migration_v1'), isTrue);

    await settings.setJarvisAlwaysOn(true);
    settings.resetForTests();
    await settings.init();
    expect(settings.jarvisAlwaysOn, isTrue);
  });

  test('existing onboarded installations are not returned to first-run setup',
      () async {
    SharedPreferences.setMockInitialValues({'onboarding_complete': true});
    SettingsService.instance.resetForTests();

    final settings = SettingsService.instance;
    await settings.init();

    expect(settings.languageSelectionComplete, isTrue);
    expect(settings.appLanguage, 'de');
  });

  test('unsupported language codes are rejected without changing preference',
      () async {
    final settings = SettingsService.instance;
    await settings.init();

    await expectLater(
      settings.setAppLanguage('fr'),
      throwsArgumentError,
    );
    expect(settings.appLanguage, 'de');
  });
}
