import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../app.dart';
import 'settings_service.dart';
import 'telegram_service.dart';

enum RiskLevel {
  low,
  medium,
  high,
}

class SecurityAssessment {
  final RiskLevel riskLevel;
  final String reason;
  final bool requiresConfirmation;

  const SecurityAssessment({
    required this.riskLevel,
    required this.reason,
    required this.requiresConfirmation,
  });
}

/// Security monitoring & risk assessment engine:
/// - Classifies actions by risk level before execution.
/// - Requires user confirmation before high-risk operations (sending messages, calls, purchases, data deletion).
/// - Monitors battery levels and dispatches emergency alerts via Telegram when enabled.
class SecurityAlertService extends ChangeNotifier {
  SecurityAlertService._();
  static final SecurityAlertService instance = SecurityAlertService._();

  /// Shows an on-device confirmation dialog. If the app is not in the foreground,
  /// the operation fails closed instead of silently running in the background.
  Future<bool> confirmAction(String description, {bool force = false}) async {
    final assessment = evaluateActionRisk(description);
    if (!force && !assessment.requiresConfirmation) return true;

    final context = PrivateAgentApp.navigatorKey.currentContext;
    if (context == null) return false;

    final approved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Bestätigung erforderlich'),
        content: Text(
          'Jarvis möchte eine sensible Aktion ausführen:\\n\\n'
          '$description\\n\\n'
          '${assessment.reason}\\n\\n'
          'Soll diese Aktion jetzt ausgeführt werden?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Ausführen'),
          ),
        ],
      ),
    );
    return approved == true;
  }

  /// Evaluates risk for an action before executing on the device.
  SecurityAssessment evaluateActionRisk(String actionGoal) {
    final lower = actionGoal.toLowerCase();
    final highRisk = RegExp(
      r'\\b(send(?:ing)?|share|publish|post|delete|remove|uninstall|factory reset|reset device|transfer|pay|purchase|buy|checkout|call|submit|place order|upload)\\b',
      caseSensitive: false,
    ).hasMatch(lower);

    if (highRisk) {
      return SecurityAssessment(
        riskLevel: RiskLevel.high,
        reason: 'Sensitive operation: sends data, changes external content, makes calls, or affects money or device data.',
        requiresConfirmation: true,
      );
    }

    // Medium risk: settings changes, launching third party apps
    if (lower.contains('settings') ||
        lower.contains('permission') ||
        lower.contains('bluetooth') ||
        lower.contains('wifi')) {
      return const SecurityAssessment(
        riskLevel: RiskLevel.medium,
        reason: 'Device configuration adjustment.',
        requiresConfirmation: false,
      );
    }

    // Low risk: reading information, weather, playback, searching
    return const SecurityAssessment(
      riskLevel: RiskLevel.low,
      reason: 'Standard safe operation.',
      requiresConfirmation: false,
    );
  }

  /// Sends a security alert message to the owner via Telegram if configured.
  Future<void> dispatchSecurityAlert(String alertMessage) async {
    final telegram = TelegramService.instance;
    final settings = SettingsService.instance;
    final ownerChatId = settings.telegramOwnerChatId;
    if (telegram.isRunning && ownerChatId.isNotEmpty) {
      try {
        await telegram.sendMessage(
          ownerChatId,
          '🚨 JARVIS SECURITY ALERT:\n$alertMessage',
        );
      } catch (_) {}
    }
  }
}
