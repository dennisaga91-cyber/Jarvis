import 'capability_router.dart';
import 'module_registry.dart';
import 'studio_navigation.dart';

/// Result of a studio command handled before normal chat/agent processing.
class StudioHandleResult {
  const StudioHandleResult({required this.reply, required this.resolution});

  final String reply;
  final CapabilityResolution resolution;
}

/// Non-destructive hook used by Chat, Agent and JARVIS voice.
class StudioAssistantBridge {
  StudioAssistantBridge._();

  /// Returns `null` when [text] is not a studio/registry command.
  static Future<StudioHandleResult?> tryHandle(
    String text, {
    RoutingContext context = RoutingContext.deviceSession,
    bool navigate = true,
  }) async {
    ModuleRegistry.instance.ensureDefaultsRegistered();
    final resolution = CapabilityRouter.instance.resolve(
      text,
      context: context,
    );
    if (!resolution.isMatched) return null;

    if (navigate &&
        resolution.kind == CapabilityResolutionKind.available &&
        resolution.routeId != null) {
      await StudioNavigation.openRoute(resolution.routeId!);
    }

    return StudioHandleResult(
      reply: resolution.spokenGerman,
      resolution: resolution,
    );
  }
}
