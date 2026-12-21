import 'package:flutter/material.dart';

import '../app.dart';
import '../screens/settings/jarvis_settings_screen.dart';
import '../screens/settings/settings_screen.dart';
import '../screens/settings/system_diagnostics_screen.dart';
import '../screens/studio/studio_home_screen.dart';
import '../services/settings_service.dart';
import 'studio_catalog.dart';

/// Navigates to existing JARVIS surfaces. Planned modules never launch here.
class StudioNavigation {
  StudioNavigation._();

  static Future<void> openRoute(String routeId, {BuildContext? context}) async {
    final nav = _navigator(context);
    if (nav == null) return;

    switch (routeId) {
      case StudioRouteIds.studioHome:
        await nav.push(
          MaterialPageRoute<void>(builder: (_) => const StudioHomeScreen()),
        );
        return;
      case StudioRouteIds.chat:
        await _openHome(nav, AppMode.chat);
        return;
      case StudioRouteIds.agent:
        await _openHome(nav, AppMode.agent);
        return;
      case StudioRouteIds.voice:
        await nav.push(
          MaterialPageRoute<void>(builder: (_) => const JarvisSettingsScreen()),
        );
        return;
      case StudioRouteIds.settings:
        await nav.push(
          MaterialPageRoute<void>(builder: (_) => const SettingsScreen()),
        );
        return;
      case StudioRouteIds.diagnostics:
        await nav.push(
          MaterialPageRoute<void>(
            builder: (_) => const SystemDiagnosticsScreen(),
          ),
        );
        return;
    }
  }

  static Future<void> openStudio({BuildContext? context}) {
    return openRoute(StudioRouteIds.studioHome, context: context);
  }

  static NavigatorState? _navigator(BuildContext? context) {
    if (context != null && context.mounted) {
      return Navigator.of(context);
    }
    return PrivateAgentApp.navigatorKey.currentState;
  }

  static Future<void> _openHome(NavigatorState nav, AppMode mode) async {
    await SettingsService.instance.setAppMode(mode);
    if (!nav.mounted) return;
    if (nav.canPop()) {
      nav.popUntil((route) => route.isFirst);
    }
  }
}
