import 'package:flutter/material.dart';
import '../../generated/l10n/app_localizations.dart';
import '../../services/settings_service.dart';

class LanguageSelectionScreen extends StatefulWidget {
  const LanguageSelectionScreen({super.key});

  @override
  State<LanguageSelectionScreen> createState() =>
      _LanguageSelectionScreenState();
}

class _LanguageSelectionScreenState extends State<LanguageSelectionScreen> {
  String? _selected;

  static const _languages = <({String code, String flag, String name})>[
    (code: 'de', flag: '🇩🇪', name: 'Deutsch'),
    (code: 'en', flag: '🇬🇧', name: 'English'),
    (code: 'tr', flag: '🇹🇷', name: 'Türkçe'),
  ];

  Future<void> _continue() async {
    final language = _selected;
    if (language == null) return;
    await SettingsService.instance.setAppLanguage(language);
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: ListView(
              padding: const EdgeInsets.all(24),
              shrinkWrap: true,
              children: [
                const SizedBox(height: 24),
                Icon(
                  Icons.auto_awesome,
                  size: 52,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(height: 18),
                Text(
                  'J.A.R.V.I.S.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    letterSpacing: 2,
                  ),
                ),
                Text(
                  strings.dsaEdition,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 30),
                Text(
                  strings.chooseLanguage,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleLarge,
                ),
                const SizedBox(height: 16),
                for (final language in _languages)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Semantics(
                      button: true,
                      selected: _selected == language.code,
                      label: language.name,
                      child: Card(
                        clipBehavior: Clip.antiAlias,
                        color: _selected == language.code
                            ? theme.colorScheme.primaryContainer
                            : null,
                        child: InkWell(
                          onTap: () =>
                              setState(() => _selected = language.code),
                          child: Padding(
                            padding: const EdgeInsets.all(18),
                            child: Row(
                              children: [
                                Text(
                                  language.flag,
                                  style: const TextStyle(fontSize: 30),
                                ),
                                const SizedBox(width: 16),
                                Expanded(
                                  child: Text(
                                    language.name,
                                    style: theme.textTheme.titleMedium
                                        ?.copyWith(fontWeight: FontWeight.w700),
                                  ),
                                ),
                                if (_selected == language.code)
                                  Icon(
                                    Icons.check_circle,
                                    color: theme.colorScheme.primary,
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                const SizedBox(height: 8),
                FilledButton(
                  onPressed: _selected == null ? null : _continue,
                  child: Text(strings.continueLabel),
                ),
                const SizedBox(height: 24),
                Text(
                  strings.remadeBy,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
