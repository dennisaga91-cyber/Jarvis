import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:private_agent/generated/l10n/app_localizations.dart';

/// MaterialApp configured like the production app (localization delegates and
/// supported locales) so widgets calling `AppLocalizations.of` work in tests.
Widget localizedTestApp(Widget home, {Locale locale = const Locale('en')}) {
  return MaterialApp(
    locale: locale,
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    home: home,
  );
}

/// Mocks host-platform channels that do not exist in Flutter tests.
///
/// This replaces missing Android implementations only for tests. The secure
/// credential channel is intentionally not mocked here, so tests that need it
/// install an explicit handler and production fail-closed behavior stays
/// untouched.
void installPlatformChannelMocks() {
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  messenger.setMockMethodCallHandler(
    const MethodChannel('com.privateagent/speech'),
    (call) async => null,
  );

  messenger.setMockMethodCallHandler(
    const MethodChannel('com.privateagent/accessibility'),
    (call) async {
      if (call.method == 'getAccessibilityStatus') {
        return <String, Object?>{
          'registered': false,
          'enabled': false,
          'connected': false,
          'serviceName': 'J.A.R.V.I.S. Screen Control',
          'checkedAt': 0,
          'lastError': null,
        };
      }
      throw MissingPluginException('No test mock for ${call.method}.');
    },
  );

  messenger.setMockMethodCallHandler(
    const MethodChannel('plugins.flutter.io/path_provider'),
    (call) async => Directory.systemTemp.path,
  );
}
