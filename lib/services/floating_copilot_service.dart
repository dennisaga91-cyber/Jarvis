import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_overlay_window/flutter_overlay_window.dart';
import 'ai_service.dart';
import 'edge_tts_service.dart';
import 'screen_automation_service.dart';

/// Structured analysis of on-screen content performed by Holographic Floating Co-Pilot.
class ScreenContextAnalysis {
  final String appName;
  final String category; // 'chat', 'shopping', 'security', 'article', 'general'
  final String summary;
  final List<String> quickReplies;
  final String? warningOrScamAlert;
  final String? bestPriceOrDeal;

  ScreenContextAnalysis({
    required this.appName,
    required this.category,
    required this.summary,
    required this.quickReplies,
    this.warningOrScamAlert,
    this.bestPriceOrDeal,
  });
}

/// 👁️ Holographic Floating Co-Pilot (Universal Screen Assistant)
///
/// An omnipresent floating Arc Reactor co-pilot that hovers above other apps
/// (WhatsApp, Chrome, Amazon) to provide live screen triage, contextual auto-drafting,
/// and instant scam/price auditing.
class FloatingCopilotService extends ChangeNotifier {
  FloatingCopilotService._({
    Future<bool> Function()? permissionGranted,
    Future<bool?> Function()? requestPermission,
    Future<void> Function()? showOverlay,
    Future<bool> Function()? overlayIsActive,
  })  : _permissionGranted =
            permissionGranted ?? FlutterOverlayWindow.isPermissionGranted,
        _requestPermission =
            requestPermission ?? FlutterOverlayWindow.requestPermission,
        _showOverlay = showOverlay ?? _showConfiguredOverlay,
        _overlayIsActive = overlayIsActive ?? FlutterOverlayWindow.isActive;
  static final FloatingCopilotService instance = FloatingCopilotService._();

  @visibleForTesting
  factory FloatingCopilotService.forTesting({
    required Future<bool> Function() permissionGranted,
    required Future<bool?> Function() requestPermission,
    required Future<void> Function() showOverlay,
    required Future<bool> Function() overlayIsActive,
  }) =>
      FloatingCopilotService._(
        permissionGranted: permissionGranted,
        requestPermission: requestPermission,
        showOverlay: showOverlay,
        overlayIsActive: overlayIsActive,
      );

  final Future<bool> Function() _permissionGranted;
  final Future<bool?> Function() _requestPermission;
  final Future<void> Function() _showOverlay;
  final Future<bool> Function() _overlayIsActive;

  static Future<void> _showConfiguredOverlay() =>
      FlutterOverlayWindow.showOverlay(
        enableDrag: true,
        overlayTitle: 'J.A.R.V.I.S. Floating Co-Pilot',
        overlayContent: 'Universal Screen Assistant Active',
        alignment: OverlayAlignment.centerRight,
        visibility: NotificationVisibility.visibilityPublic,
        positionGravity: PositionGravity.auto,
        height: 120,
        width: 120,
      );

  bool _isActive = false;
  ScreenContextAnalysis? _lastAnalysis;
  bool _isAnalyzing = false;
  String? _lastError;

  bool get isActive => _isActive;
  ScreenContextAnalysis? get lastAnalysis => _lastAnalysis;
  bool get isAnalyzing => _isAnalyzing;
  String? get lastError => _lastError;

  /// Activates the floating co-pilot overlay window.
  Future<bool> activateOverlay() async {
    _isActive = false;
    _lastError = null;
    try {
      final isPermitted = await _permissionGranted();
      if (!isPermitted) {
        final granted = await _requestPermission();
        if (granted != true || !await _permissionGranted()) {
          _lastError = 'Overlay permission was not granted.';
          notifyListeners();
          return false;
        }
      }

      await _showOverlay();
      _isActive = await _overlayIsActive();
      if (!_isActive) {
        _lastError = 'Android did not confirm that the floating overlay started.';
        notifyListeners();
        return false;
      }

      notifyListeners();
      unawaited(EdgeTtsService.instance.speak(
        'Holographic floating co-pilot active, sir. Standing by over active displays.',
      ));
      return true;
    } catch (error) {
      _isActive = false;
      _lastError = error.toString();
      notifyListeners();
      return false;
    }
  }

  /// Closes the floating overlay.
  Future<void> hideOverlay() async {
    try {
      await FlutterOverlayWindow.closeOverlay();
      _isActive = await FlutterOverlayWindow.isActive();
      if (!_isActive) _lastError = null;
    } catch (error) {
      _lastError = error.toString();
    }
    notifyListeners();
    if (!_isActive) {
      unawaited(EdgeTtsService.instance.speak('Floating co-pilot dismissed, sir.'));
    }
  }

  /// Performs deep contextual triage of whatever is currently on the screen.
  Future<ScreenContextAnalysis> analyzeCurrentScreen() async {
    _isAnalyzing = true;
    _lastAnalysis = null;
    _lastError = null;
    notifyListeners();

    try {
      final nodes = await ScreenAutomationService.instance.dumpScreen();
      if (nodes.isEmpty) {
        throw StateError('Android returned no screen content to analyze.');
      }
      final textNodes = nodes.where((n) => n.text.trim().isNotEmpty).map((n) => n.text).toList();
      final screenText = textNodes.take(40).join(' | ');

      final prompt = '''
You are the Holographic Floating Co-Pilot module of J.A.R.V.I.S.
Analyze the following on-screen content captured from the active Android foreground app.

On-Screen Text Dump:
"""$screenText"""

Categorize the screen into one of: 'chat', 'shopping', 'security', 'article', 'general'.
Provide:
1. Short 1-sentence summary of the active screen context.
2. If chat: provide 3 crisp, witty, or polite suggested quick replies.
3. If shopping: analyze whether the deal or pricing looks reasonable.
4. If security/suspicious: flag any scam, phishing, or OTP risk.

Format response as JSON:
{
  "appName": "WhatsApp / Chrome / Amazon / Unknown",
  "category": "chat",
  "summary": "...",
  "quickReplies": ["Sure, see you at 5!", "Can we reschedule?", "On my way!"],
  "warningOrScamAlert": null,
  "bestPriceOrDeal": null
}
''';

      final res = await AiService.instance.generateResponse(prompt);
      final json = AiService.instance.parseLenientJson(res);
      final summary = json['summary']?.toString().trim() ?? '';
      if (summary.isEmpty) {
        throw const FormatException('The screen analysis response had no summary.');
      }

      _lastAnalysis = ScreenContextAnalysis(
        appName: (json['appName'] ?? 'Active Application').toString(),
        category: (json['category'] ?? 'general').toString(),
        summary: summary,
        quickReplies: (json['quickReplies'] as List?)?.map((e) => e.toString()).toList() ?? [],
        warningOrScamAlert: json['warningOrScamAlert']?.toString(),
        bestPriceOrDeal: json['bestPriceOrDeal']?.toString(),
      );

      _lastError = null;
      return _lastAnalysis!;
    } catch (error) {
      _lastError = error.toString();
      rethrow;
    } finally {
      _isAnalyzing = false;
      notifyListeners();
    }
  }
}
