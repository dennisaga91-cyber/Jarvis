import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:permission_handler/permission_handler.dart';

import 'audio_output_coordinator.dart';
import 'edge_tts_service.dart';
import 'settings_service.dart';

enum VoiceServiceState {
  idle,
  permissionRequired,
  starting,
  listening,
  stopping,
  completed,
  error,
}

/// Voice interaction: native continuous speech-to-text for commands,
/// and high-quality studio text-to-speech for vocal responses.
class VoiceService with WidgetsBindingObserver {
  VoiceService._({
    MethodChannel? nativeSpeechChannel,
    Future<PermissionStatus> Function()? requestMicPermission,
    Future<PermissionStatus> Function()? checkMicPermission,
  })  : _nativeSpeechChannel =
            nativeSpeechChannel ?? const MethodChannel('com.privateagent/speech'),
        _requestMicPermission =
            requestMicPermission ?? (() => Permission.microphone.request()),
        _checkMicPermission =
            checkMicPermission ?? (() => Permission.microphone.status) {
    WidgetsBinding.instance.addObserver(this);
    _initNativeSpeechChannel();
  }
  static final VoiceService instance = VoiceService._();

  @visibleForTesting
  factory VoiceService.forTesting({
    required MethodChannel nativeSpeechChannel,
    required Future<PermissionStatus> Function() requestMicPermission,
    required Future<PermissionStatus> Function() checkMicPermission,
  }) =>
      VoiceService._(
        nativeSpeechChannel: nativeSpeechChannel,
        requestMicPermission: requestMicPermission,
        checkMicPermission: checkMicPermission,
      );

  final MethodChannel _nativeSpeechChannel;
  final Future<PermissionStatus> Function() _requestMicPermission;
  final Future<PermissionStatus> Function() _checkMicPermission;
  final FlutterTts _tts = FlutterTts();

  bool _speechReady = false;
  bool _ttsReady = false;
  bool _listening = false;
  bool _microphoneGranted = false;
  String? _ttsError;
  String? _speechError;
  Completer<void>? _speakCompleter;

  final ValueNotifier<VoiceServiceState> state =
      ValueNotifier<VoiceServiceState>(VoiceServiceState.idle);
  final ValueNotifier<bool> isSpeaking = ValueNotifier<bool>(false);
  final ValueNotifier<double> soundLevel = ValueNotifier<double>(0.0);
  final ValueNotifier<bool> listeningNotifier = ValueNotifier<bool>(false);

  void Function(bool isListening)? onListeningChanged;
  void Function(String status)? onSpeechStatus;
  void Function(String words, bool isFinal, List<String> candidates)? onSpeechResult;

  bool get isListening => _listening;
  bool get isAvailable => _speechReady;
  String? get ttsError => _ttsError;
  String? get speechError => _speechError;

  void _initNativeSpeechChannel() {
    _nativeSpeechChannel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'onSpeechResult':
          final args = call.arguments as Map?;
          final text = (args?['text'] ?? '').toString();
          final isFinal = args?['isFinal'] == true;
          final candidates = (args?['candidates'] as List?)
                  ?.map((e) => e.toString())
                  .toList() ??
              (text.isNotEmpty ? [text] : <String>[]);
          if (text.isNotEmpty || candidates.isNotEmpty) {
            onSpeechResult?.call(text, isFinal, candidates);
          }
          break;
        case 'onSpeechStatus':
          final status = call.arguments.toString();
          onSpeechStatus?.call(status);
          if (status == 'listening') {
            _setListening(true);
            _setState(VoiceServiceState.listening);
          } else if (status == 'starting') {
            _setState(VoiceServiceState.starting);
          } else if (status == 'stopping') {
            _setState(VoiceServiceState.stopping);
          } else if (status == 'completed') {
            _setListening(false);
            _setState(VoiceServiceState.completed);
          } else if (status == 'permission_required') {
            _speechReady = false;
            _microphoneGranted = false;
            _setListening(false);
            _setState(VoiceServiceState.permissionRequired);
          } else if (status.startsWith('error')) {
            _speechReady = false;
            _speechError = status;
            _setListening(false);
            _setState(VoiceServiceState.error);
          } else if (status == 'cancelled' || status == 'notListening') {
            _setListening(false);
            _setState(VoiceServiceState.idle);
          }
          break;
        case 'onSoundLevel':
          final level = (call.arguments as num?)?.toDouble() ?? 0.0;
          soundLevel.value = level;
          break;
      }
    });
  }

  void _setState(VoiceServiceState next) {
    if (state.value != next) state.value = next;
  }

  void _setListening(bool value) {
    _listening = value;
    listeningNotifier.value = value;
    onListeningChanged?.call(value);
  }

  Future<bool> _ensureMicPermission() async {
    var status = await _checkMicPermission();
    if (!status.isGranted) {
      status = await _requestMicPermission();
    }
    _microphoneGranted = status.isGranted;
    if (!_microphoneGranted) _setState(VoiceServiceState.permissionRequired);
    return _microphoneGranted;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState lifecycleState) {
    if (lifecycleState == AppLifecycleState.resumed) {
      unawaited(refreshPermissionStatus());
    }
  }

  Future<void> refreshPermissionStatus() async {
    try {
      final status = await _checkMicPermission();
      _microphoneGranted = status.isGranted;
      if (!_microphoneGranted) {
        _speechReady = false;
        if (_listening) await stopListening();
        _setState(VoiceServiceState.permissionRequired);
      } else if (state.value == VoiceServiceState.permissionRequired ||
          state.value == VoiceServiceState.error) {
        _speechReady = false;
        _speechError = null;
        _setState(VoiceServiceState.idle);
      }
    } catch (error) {
      _speechReady = false;
      _speechError = 'Could not refresh microphone permission status: $error';
      _setState(VoiceServiceState.error);
    }
  }

  Future<bool> initSpeech() async {
    if (_speechReady) return true;
    try {
      final available = await _nativeSpeechChannel
              .invokeMethod<bool>('isAvailable')
              .timeout(const Duration(seconds: 5)) ??
          false;
      _speechReady = available;
      if (!available) {
        _speechError = 'Speech recognition is unavailable on this device.';
        _setState(VoiceServiceState.error);
      }
    } on PlatformException catch (error) {
      _speechReady = false;
      _speechError = error.message ?? error.code;
      _setState(VoiceServiceState.error);
    } on TimeoutException {
      _speechReady = false;
      _speechError = 'Speech recognition availability check timed out.';
      _setState(VoiceServiceState.error);
    }
    return _speechReady;
  }

  Future<void> initTts({String? voiceProfile}) async {
    final settings = SettingsService.instance;
    final profile = voiceProfile ?? settings.jarvisVoice;
    try {
      await _tts.setLanguage(settings.speechLocale);
      final (pitch, rate) = switch (profile) {
        'friday' => (1.05, 0.52),
        'stark' => (0.95, 0.55),
        'kip' => (0.78, 0.48),
        'cortana' => (1.10, 0.52),
        _ => (0.86, 0.48),
      };
      await _tts.setPitch(pitch);
      await _tts.setSpeechRate(rate);
      final dynamic availableLanguages = await _tts.getLanguages;
      if (availableLanguages is List &&
          !availableLanguages.any((value) =>
              value.toString().toLowerCase() ==
              settings.speechLocale.toLowerCase())) {
        _ttsError =
            'The installed speech engine does not provide ${settings.speechLocale}. Install a matching offline voice in Android speech settings.';
        _ttsReady = false;
        return;
      }

      final dynamic voices = await _tts.getVoices;
      if (voices is List) {
        final preferFemale = profile == 'friday' || profile == 'de_female';
        Map<dynamic, dynamic>? fallbackVoice;
        for (final voice in voices.whereType<Map>()) {
          final locale = (voice['locale'] ?? '').toString().toLowerCase();
          if (locale != settings.speechLocale.toLowerCase() &&
              !locale.startsWith(settings.appLanguage)) {
            continue;
          }
          fallbackVoice ??= voice;
          final name = voice['name']?.toString().toLowerCase() ?? '';
          final isFemale = name.contains('female') ||
              name.contains('katja') ||
              name.contains('anna');
          final isMale = name.contains('male') ||
              name.contains('conrad') ||
              name.contains('stefan');
          if ((preferFemale && isFemale) || (!preferFemale && isMale)) {
            await _tts.setVoice({
              'name': voice['name'].toString(),
              'locale': voice['locale'].toString(),
            });
            fallbackVoice = null;
            break;
          }
        }
        if (fallbackVoice != null) {
          await _tts.setVoice({
            'name': fallbackVoice['name'].toString(),
            'locale': fallbackVoice['locale'].toString(),
          });
        }
      }

      await _tts.awaitSpeakCompletion(true);

      _tts.setStartHandler(() {
        isSpeaking.value = true;
      });
      _tts.setCompletionHandler(() {
        isSpeaking.value = false;
        if (_speakCompleter != null && !_speakCompleter!.isCompleted) {
          _speakCompleter!.complete();
        }
      });
      _tts.setErrorHandler((_) {
        isSpeaking.value = false;
        if (_speakCompleter != null && !_speakCompleter!.isCompleted) {
          _speakCompleter!.complete();
        }
      });
      _tts.setCancelHandler(() {
        isSpeaking.value = false;
        if (_speakCompleter != null && !_speakCompleter!.isCompleted) {
          _speakCompleter!.complete();
        }
      });

      _ttsReady = true;
      _ttsError = null;
    } catch (error) {
      _ttsError =
          'Speech engine could not initialize for ${settings.speechLocale}: $error';
      _ttsReady = false;
    }
  }

  /// Forces re-initialization of TTS with a new voice profile.
  Future<void> reconfigureVoice([String? profile]) async {
    _ttsReady = false;
    await initTts(voiceProfile: profile);
  }

  /// Starts native continuous speech recognition.
  /// [onResult] receives primary recognized words, isFinal, and N-best candidates.
  Future<bool> startListening({
    required void Function(String words, bool isFinal, List<String> candidates) onResult,
    bool continuous = true,
    bool manual = false,
  }) async {
    if (_listening && continuous && !manual) return true;
    _setState(VoiceServiceState.starting);
    try {
      if (!await _ensureMicPermission()) return false;
    } catch (error) {
      _speechReady = false;
      _speechError = 'Could not verify microphone permission: $error';
      _setState(VoiceServiceState.error);
      return false;
    }
    if (!await initSpeech()) return false;
    onSpeechResult = onResult;
    try {
      final started = await _nativeSpeechChannel.invokeMethod<bool>(
        'startListening',
        {
          'continuous': continuous,
          'manual': manual,
          'locale': SettingsService.instance.speechLocale,
        },
      ).timeout(const Duration(seconds: 10));
      if (started != true) {
        _speechReady = false;
        _speechError = 'Speech recognizer did not confirm that it started.';
        _setListening(false);
        _setState(VoiceServiceState.error);
        return false;
      }
      _setListening(true);
      _setState(VoiceServiceState.listening);
      return true;
    } on TimeoutException {
      _speechReady = false;
      _speechError = 'Speech recognizer start timed out.';
      _setListening(false);
      _setState(VoiceServiceState.error);
      return false;
    } on PlatformException catch (error) {
      _speechReady = false;
      _speechError = error.message ?? error.code;
      _setListening(false);
      _setState(error.code == 'MICROPHONE_PERMISSION_REQUIRED'
          ? VoiceServiceState.permissionRequired
          : VoiceServiceState.error);
      return false;
    } catch (error) {
      _speechReady = false;
      _speechError = error.toString();
      _setListening(false);
      _setState(VoiceServiceState.error);
      return false;
    }
  }

  /// Notifies the native audio engine that media/music playback has started
  /// so that speech recognition yields audio focus to YouTube/Spotify.
  Future<void> notifyMediaPlaybackStarted({Duration duration = const Duration(seconds: 45)}) async {
    try {
      await _nativeSpeechChannel.invokeMethod('notifyMediaStarted', {
        'durationMs': duration.inMilliseconds,
      });
    } catch (_) {}
  }

  /// Stops speech recognition immediately.
  Future<void> stopListening() async {
    _setState(VoiceServiceState.stopping);
    try {
      await _nativeSpeechChannel
          .invokeMethod<void>('stopListening')
          .timeout(const Duration(seconds: 5));
      _setListening(false);
      _setState(VoiceServiceState.idle);
    } on PlatformException catch (error) {
      _speechReady = false;
      _speechError = error.message ?? error.code;
      _setListening(false);
      _setState(VoiceServiceState.error);
    } on TimeoutException {
      _speechReady = false;
      _speechError = 'Speech recognizer stop timed out.';
      _setListening(false);
      _setState(VoiceServiceState.error);
    }
  }

  @visibleForTesting
  void disposeForTesting() {
    WidgetsBinding.instance.removeObserver(this);
    state.dispose();
    isSpeaking.dispose();
    soundLevel.dispose();
    listeningNotifier.dispose();
  }

  /// Sanitizes text so speech synthesizers pronounce acronyms like Jarvis naturally
  /// instead of spelling out letters like "J dot A dot R dot V dot I dot S".
  String sanitizeForSpeech(String text) {
    return text
        .replaceAll(RegExp(r'J\.A\.R\.V\.I\.S\.?', caseSensitive: false), 'Jarvis')
        .replaceAll(RegExp(r'\bJ\.A\.R\.V\.I\.S\b', caseSensitive: false), 'Jarvis')
        .replaceAll(RegExp(r'J\s*\.\s*A\s*\.\s*R\s*\.\s*V\s*\.\s*I\s*\.\s*S\.?', caseSensitive: false), 'Jarvis')
        .replaceAll(RegExp(r'\bJARVIS\b'), 'Jarvis')
        .replaceAll('*', '')
        .replaceAll('#', '')
        .replaceAll('`', '')
        .replaceAll(RegExp(r'[\r\n]+'), ' ')
        .trim();
  }

  Future<void> speak(String text, {String? requestId}) async {
    final clean = sanitizeForSpeech(text);
    if (clean.isEmpty) return;

    // Temporarily pause microphone while speaking to eliminate echo and feedback
    final wasListening = _listening;
    if (wasListening) {
      await stopListening();
    }

    await stopSpeaking();
    isSpeaking.value = true;
    final activeRequestId = requestId;

    try {
      // 1. Try Ultra-Realistic Studio Neural Voice if enabled
      if (SettingsService.instance.useNeuralVoice) {
        try {
          final played = await EdgeTtsService.instance.speak(clean);
          if (played) {
            return;
          }
        } catch (e) {
          debugPrint('[VoiceService] Neural voice error, falling back to local TTS: $e');
        }
      }

      // 2. Fall back to local FlutterTts (offline safe)
      await initTts();
      if (!_ttsReady) {
        return;
      }
      if (activeRequestId != null &&
          activeRequestId !=
              AudioOutputCoordinator.instance.activeRequestId) {
        return;
      }
      try {
        _speakCompleter = Completer<void>();
        await _tts.speak(clean);
        // Wait for audio synthesis and speaker playback to finish completely
        await _speakCompleter?.future;
      } catch (_) {
      } finally {
        _speakCompleter = null;
      }
    } finally {
      isSpeaking.value = false;
    }
  }

  Future<void> stopSpeaking() async {
    try {
      await EdgeTtsService.instance.stop();
      await _tts.stop();
      isSpeaking.value = false;
      if (_speakCompleter != null && !_speakCompleter!.isCompleted) {
        _speakCompleter!.complete();
      }
    } catch (_) {}
  }
}
