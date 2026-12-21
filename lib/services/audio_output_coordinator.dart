import 'voice_service.dart';

/// Ensures only one audible JARVIS reply plays at a time.
class AudioOutputCoordinator {
  AudioOutputCoordinator._();
  static final AudioOutputCoordinator instance = AudioOutputCoordinator._();

  int _generation = 0;
  String? _activeRequestId;

  String? get activeRequestId => _activeRequestId;
  int get generation => _generation;

  String beginRequest() {
    _generation += 1;
    _activeRequestId =
        'tts-$_generation-${DateTime.now().microsecondsSinceEpoch}';
    return _activeRequestId!;
  }

  bool isCurrent(String requestId) => _activeRequestId == requestId;

  Future<void> speak(String text) async {
    final requestId = beginRequest();
    await VoiceService.instance.stopSpeaking();
    if (!isCurrent(requestId)) return;
    await VoiceService.instance.speak(text, requestId: requestId);
  }

  Future<void> interrupt({String reason = 'interrupted'}) async {
    _generation += 1;
    _activeRequestId = null;
    await VoiceService.instance.stopSpeaking();
  }
}
