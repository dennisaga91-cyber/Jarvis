import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:flutter/services.dart';

import 'conversational_memory_service.dart';
import 'crash_diagnostics_service.dart';
import 'hermes_evolution_service.dart';
import 'personality_service.dart';
import 'settings_service.dart';

/// Error thrown for any AI-gateway failure (network, auth, bad payload).
class AiException implements Exception {
  final String message;
  final int? statusCode;
  final String? code;

  /// True when the failure happened inside the on-device runtime.
  /// Callers must show [message] and must not retry the same prompt in the cloud.
  final bool localFailure;

  const AiException(
    this.message, {
    this.statusCode,
    this.code,
    this.localFailure = false,
  });

  @override
  String toString() =>
      statusCode == null ? message : 'HTTP $statusCode: $message';
}

class AiCancellationToken {
  final Completer<void> _cancelled = Completer<void>();

  bool get isCancelled => _cancelled.isCompleted;
  Future<void> get whenCancelled => _cancelled.future;

  void cancel() {
    if (!_cancelled.isCompleted) _cancelled.complete();
  }
}

/// Structured intent classification result for JARVIS mode.
enum JarvisIntentType {
  chat,
  action,
  system,
  webSearch,
  news,
  weather,
  battery,
  datetime,
  torch,
  workflow,
  routine,
  finance,
  sports,
  todo,
  notes,
  calendar,
  email,
  message,
  vision,
  multistep,
  smartHome,
  commute,
  macro,
  airGestures,
  chargingTelemetry,
  polyglotDiplomat,
  codeBlack,
  floatingCopilot,
  airspaceRadar,
  multiTaskDump,
  opticalSolver,
  networkAudit,
}

class JarvisIntent {
  final JarvisIntentType type;
  final String spoken;
  final String? actionGoal;
  final String? systemCommand;
  final String? toolArg;

  const JarvisIntent({
    required this.type,
    required this.spoken,
    this.actionGoal,
    this.systemCommand,
    this.toolArg,
  });

  factory JarvisIntent.fallback(String command) {
    final lower = command.toLowerCase().trim();

    // 0. Jarvis Eye Optical Vision check
    if (lower.contains('look at this') ||
        lower.contains('what is this') ||
        lower.contains('scan this') ||
        lower.contains('inspect this') ||
        lower.contains('jarvis eye') ||
        lower.contains('what do you see')) {
      return JarvisIntent(
        type: JarvisIntentType.vision,
        spoken: 'Jarvis Eye optical sensors active, sir.',
        toolArg: command,
      );
    }

    // 0b. Autonomous Macro Recorder check
    if (lower.startsWith('record macro') ||
        lower.startsWith('start recording') ||
        lower.startsWith('stop recording') ||
        lower.startsWith('save macro') ||
        lower.startsWith('replay macro') ||
        lower.startsWith('run macro')) {
      return JarvisIntent(
        type: JarvisIntentType.macro,
        spoken: 'Accessing autonomous macro recorder, sir.',
        toolArg: command,
      );
    }

    // 0c. Smart Home & IoT Automation check
    if (lower.contains('smart light') ||
        lower.contains('smart home') ||
        lower.contains('living room light') ||
        lower.contains('turn on the light') ||
        lower.contains('turn off the light') ||
        lower.contains('dim the light') ||
        lower.contains('turn on light') ||
        lower.contains('turn off light') ||
        lower.contains('desk lamp')) {
      return JarvisIntent(
        type: JarvisIntentType.smartHome,
        spoken: 'Accessing smart home and IoT telemetry, sir.',
        toolArg: command,
      );
    }

    // 0d. Proactive Commute & Traffic check
    if (lower.contains('traffic') ||
        lower.contains('commute') ||
        lower.contains('drive time') ||
        lower.contains('when should i leave') ||
        lower.contains('travel time')) {
      return JarvisIntent(
        type: JarvisIntentType.commute,
        spoken: 'Analyzing traffic conditions and commute routes, sir.',
        toolArg: command,
      );
    }

    // 0e. Sentry Protocol & Sentry Mode check (Sentry Mode == Sentry Protocol)
    if (lower.contains('sentry') ||
        lower.contains('centry') ||
        lower.contains('century protocol') ||
        lower.contains('century mode') ||
        lower.contains('guard my phone') ||
        lower.contains('watch my phone') ||
        lower.contains('anti theft') ||
        lower.contains('anti-theft') ||
        lower.contains('watchdog protocol') ||
        lower.contains('watchdog mode')) {
      final isDisarm = lower.contains('deactivat') ||
          lower.contains('disarm') ||
          lower.contains('turn off') ||
          lower.contains('disable') ||
          lower.contains('stop') ||
          lower.contains('cancel') ||
          lower.contains('stand down');
      return JarvisIntent(
        type: JarvisIntentType.workflow,
        spoken: isDisarm
            ? 'Standing down Sentry Protocol, sir. Security watchdog disarmed.'
            : 'Sentry Protocol active, sir. Motion sensors armed. Security perimeter established.',
        toolArg: isDisarm ? 'sentry_disarm' : 'sentry_arm',
      );
    }

    // 0f. Iron Man Zero-Touch Air Gestures check
    if (lower.contains('air gesture') ||
        lower.contains('air gestures') ||
        lower.contains('zero touch') ||
        lower.contains('touchless') ||
        lower.contains('hand wave gesture')) {
      final isOff = lower.contains('off') || lower.contains('disable') || lower.contains('deactivat') || lower.contains('stop');
      return JarvisIntent(
        type: JarvisIntentType.airGestures,
        spoken: isOff
            ? 'Air gesture sensors disengaged, sir.'
            : 'Zero-touch air gestures engaged, sir. Proximity sensors active.',
        toolArg: command,
      );
    }

    // 0g. Arc Reactor Charging Telemetry check
    if (lower.contains('charging telemetry') ||
        lower.contains('arc reactor status') ||
        lower.contains('arc reactor telemetry') ||
        lower.contains('charge speed') ||
        lower.contains('charging wattage') ||
        lower.contains('charging speed')) {
      return JarvisIntent(
        type: JarvisIntentType.chargingTelemetry,
        spoken: 'Accessing Arc Reactor charging telemetry, sir.',
        toolArg: command,
      );
    }

    // 0h. Polyglot Diplomat Translator check
    if (lower.contains('polyglot') ||
        lower.contains('live translator') ||
        lower.contains('voice translator') ||
        lower.startsWith('translate between') ||
        lower.contains('diplomat translator')) {
      return JarvisIntent(
        type: JarvisIntentType.polyglotDiplomat,
        spoken: 'Polyglot Diplomat initialized, sir.',
        toolArg: command,
      );
    }

    // 0i. Code Black Deceptive Lockout check
    if (lower.contains('code black') ||
        lower.contains('deceptive lockout') ||
        lower.contains('kernel panic screen') ||
        lower.contains('emergency lockdown')) {
      return JarvisIntent(
        type: JarvisIntentType.codeBlack,
        spoken: 'Code Black deceptive lockout protocol engaging, sir.',
        toolArg: command,
      );
    }

    // 0j. Holographic Floating Co-Pilot check
    if (lower.contains('floating copilot') ||
        lower.contains('floating assistant') ||
        lower.contains('screen copilot') ||
        lower.contains('screen assistant')) {
      final isOff = lower.contains('hide') || lower.contains('close') || lower.contains('stop') || lower.contains('dismiss');
      return JarvisIntent(
        type: JarvisIntentType.floatingCopilot,
        spoken: isOff ? 'Floating co-pilot dismissed, sir.' : 'Holographic floating co-pilot active, sir.',
        toolArg: command,
      );
    }

    // 0k. Overhead Airspace & Satellite Radar check
    if (lower.contains('flying above me') ||
        lower.contains('what is flying') ||
        lower.contains('scan airspace') ||
        lower.contains('overhead flights') ||
        lower.contains('airspace radar') ||
        lower.contains('where is the iss') ||
        lower.contains('satellite pass')) {
      return JarvisIntent(
        type: JarvisIntentType.airspaceRadar,
        spoken: 'Scanning regional airspace and orbital tracking feeds, sir.',
        toolArg: command,
      );
    }

    // 0l. Chaotic Brain Dump Multi-Task check
    if (lower.startsWith('brain dump') ||
        lower.startsWith('process this dump') ||
        lower.startsWith('decouple:') ||
        (lower.contains(' and ') && (lower.contains('remind') || lower.contains('schedule')) && (lower.contains('draft') || lower.contains('whatsapp') || lower.contains('todo') || lower.contains('calculate')))) {
      return JarvisIntent(
        type: JarvisIntentType.multiTaskDump,
        spoken: 'Deconstructing chaotic multi-task dump into parallel directives, sir.',
        toolArg: command,
      );
    }

    // 0m. Real-Time Optical HUD Solver check
    if (lower.contains('solve this') ||
        lower.contains('solve equation') ||
        lower.contains('optical solver') ||
        lower.contains('inspect error') ||
        lower.contains('split bill') ||
        lower.contains('split this bill') ||
        lower.contains('solve math') ||
        lower.contains('analyze circuit')) {
      return JarvisIntent(
        type: JarvisIntentType.opticalSolver,
        spoken: 'Real-time optical HUD solver active, sir.',
        toolArg: command,
      );
    }

    // 0n. Network Cyber Security Audit check
    if (lower.contains('audit network') ||
        lower.contains('audit my network') ||
        lower.contains('scan wifi') ||
        lower.contains('who is on my wifi') ||
        lower.contains('network devices') ||
        lower.contains('network security') ||
        lower.contains('port scan')) {
      return JarvisIntent(
        type: JarvisIntentType.networkAudit,
        spoken: 'Initiating tactical network cyber security audit, sir.',
        toolArg: command,
      );
    }

    // 1. Morning / Evening Routine checks
    if (lower == 'good morning' ||
        lower.contains('morning briefing') ||
        lower.contains('start my morning') ||
        lower.contains('morning routine')) {
      return const JarvisIntent(
        type: JarvisIntentType.routine,
        spoken: 'Good morning, sir. Preparing your morning briefing now.',
        toolArg: 'morning',
      );
    }
    if ((lower == 'good night' ||
        lower == 'goodnight' ||
        lower.contains('evening routine') ||
        lower.contains('night routine') ||
        lower == 'bedtime' ||
        lower.contains('bedtime routine') ||
        lower == 'time for bed') &&
        !lower.contains('story')) {
      return const JarvisIntent(
        type: JarvisIntentType.routine,
        spoken: 'Initiating Night Protocol for you now, sir.',
        toolArg: 'evening',
      );
    }

    // 2. Finance / Crypto / Stock checks
    if (lower.contains('bitcoin') ||
        lower.contains('crypto') ||
        lower.contains('ethereum') ||
        lower.contains('solana') ||
        lower.contains('stock market') ||
        lower.contains('btc price')) {
      return JarvisIntent(
        type: JarvisIntentType.finance,
        spoken: 'Scanning financial markets and cryptocurrency telemetry, sir.',
        toolArg: command,
      );
    }

    // 3. Sports scores & schedules
    if (lower.contains('score') ||
        lower.contains('match') ||
        lower.contains('football') ||
        lower.contains('cricket') ||
        lower.contains('nba') ||
        lower.contains('premier league')) {
      return JarvisIntent(
        type: JarvisIntentType.sports,
        spoken: 'Checking sports feeds and match fixtures, sir.',
        toolArg: command,
      );
    }

    // 4. To-Do List & Task Tracking
    if (lower.startsWith('add to my todo') ||
        lower.startsWith('add to todo') ||
        lower.startsWith('add task ') ||
        lower.contains('todo list') ||
        lower.contains('to-do') ||
        lower == 'my tasks' ||
        lower == 'show tasks' ||
        lower.contains('pending tasks')) {
      return JarvisIntent(
        type: JarvisIntentType.todo,
        spoken: 'Accessing your task agenda, sir.',
        toolArg: command,
      );
    }

    // 5. Notes & Knowledge Base
    if (lower.startsWith('take a note') ||
        lower.startsWith('note down ') ||
        lower.startsWith('write a note') ||
        lower.contains('search my notes') ||
        lower.contains('in my notes') ||
        lower.contains('what did i note')) {
      return JarvisIntent(
        type: JarvisIntentType.notes,
        spoken: 'Accessing your personal knowledge base, sir.',
        toolArg: command,
      );
    }

    // 6. Calendar & Reminders
    if (lower.contains('calendar') ||
        lower.contains('my schedule') ||
        lower.contains('appointments') ||
        lower.startsWith('remind me to ') ||
        lower.startsWith('set a reminder') ||
        lower.contains('reminder for')) {
      return JarvisIntent(
        type: JarvisIntentType.calendar,
        spoken: 'Accessing your calendar schedule and reminders, sir.',
        toolArg: command,
      );
    }

    // 7. Email Triage & Drafting
    // 7. Email Triage & Inbox Reading
    if (lower.contains('email') ||
        lower.contains('mail inbox') ||
        lower.contains('read mail') ||
        lower.contains('draft reply') ||
        lower.contains('summarize email')) {
      return JarvisIntent(
        type: JarvisIntentType.email,
        spoken: 'Accessing email stream, sir.',
        toolArg: command,
      );
    }

    // 8. Message Drafting & SMS Inbox Reading
    if (lower.contains('sms') ||
        lower.contains('read text') ||
        lower.contains('read message') ||
        lower.contains('check message') ||
        lower.contains('sms inbox') ||
        lower.startsWith('draft message') ||
        lower.startsWith('send whatsapp') ||
        lower.startsWith('send text') ||
        lower.startsWith('send sms') ||
        lower.startsWith('text to ')) {
      return JarvisIntent(
        type: JarvisIntentType.message,
        spoken: 'Accessing communications telemetry, sir.',
        toolArg: command,
      );
    }

    // 9. Vision: Screen Understanding
    if (lower.contains("what's on my screen") ||
        lower.contains('what is on my screen') ||
        lower.contains('explain this screen') ||
        lower.contains('describe screen') ||
        lower.contains('what do you see')) {
      return JarvisIntent(
        type: JarvisIntentType.vision,
        spoken: 'Observing your active screen display now, sir.',
        toolArg: command,
      );
    }

    // 10. Multi-step Agentic Planning
    if (lower.startsWith('plan my trip') ||
        lower.startsWith('plan a trip') ||
        lower.startsWith('plan my travel') ||
        lower.contains('plan and book')) {
      return JarvisIntent(
        type: JarvisIntentType.multistep,
        spoken: 'Initiating multi-step executive planning sequence, sir.',
        toolArg: command,
      );
    }

    // Fast breaking news check
    if (lower.contains('news') ||
        lower.contains('headline') ||
        lower.contains('what happened today') ||
        lower.contains('breaking news')) {
      return const JarvisIntent(
        type: JarvisIntentType.news,
        spoken: 'Accessing live breaking news channels, sir.',
      );
    }

    // Fast workflow check (Study, Sleep, Work, Cinema) - Only if NOT a question
    final isQuestion = RegExp(
      r'^(what|who|where|when|why|how|explain|tell\s+me|search|lookup|define|is\s+it|can\s+you|could\s+you|do\s+you)\b',
      caseSensitive: false,
    ).hasMatch(lower);

    if (!isQuestion) {
      if (RegExp(r'\b(study mode|study protocol|study session|start studying)\b').hasMatch(lower)) {
        return const JarvisIntent(
          type: JarvisIntentType.workflow,
          spoken: 'Initiating Study Protocol, sir.',
          toolArg: 'study',
        );
      }
      if (RegExp(r'\b(sleep mode|sleep protocol|night mode|night protocol|goodnight|bedtime|go to sleep)\b').hasMatch(lower)) {
        return const JarvisIntent(
          type: JarvisIntentType.workflow,
          spoken: 'Activating Night Protocol, sir.',
          toolArg: 'night',
        );
      }
      if (RegExp(r'\b(work mode|work protocol|focus mode|focus protocol|deep work)\b').hasMatch(lower)) {
        return const JarvisIntent(
          type: JarvisIntentType.workflow,
          spoken: 'Focus Protocol engaged, sir.',
          toolArg: 'work',
        );
      }
      if (RegExp(r'\b(cinema mode|cinema protocol|movie mode|theatre mode)\b').hasMatch(lower)) {
        return const JarvisIntent(
          type: JarvisIntentType.workflow,
          spoken: 'Cinema Mode active, sir.',
          toolArg: 'cinema',
        );
      }
    }

    // Fast battery check
    if (lower.contains('battery') || lower.contains('charging')) {
      return const JarvisIntent(
        type: JarvisIntentType.battery,
        spoken: 'Checking battery status, sir.',
      );
    }

    // Fast weather check
    if (lower.contains('weather') || lower.contains('temperature')) {
      var city = '';
      if (lower.contains(' in ')) {
        city = lower.split(' in ').last.trim();
      }
      return JarvisIntent(
        type: JarvisIntentType.weather,
        spoken: 'Accessing meteorological telemetry, sir.',
        toolArg: city,
      );
    }

    // Fast date/time check
    if (RegExp(r'\b(what time is it|what time|current time|what is the time|what date|what day is it|today\x27s date)\b').hasMatch(lower) ||
        (lower == 'time' || lower == 'date')) {
      return const JarvisIntent(
        type: JarvisIntentType.datetime,
        spoken: 'Checking temporal diagnostics, sir.',
      );
    }

    // Fast flashlight check
    if (lower.contains('flashlight on') || lower.contains('torch on')) {
      return const JarvisIntent(
        type: JarvisIntentType.torch,
        spoken: 'Engaging flashlight, sir.',
        toolArg: 'on',
      );
    }
    if (lower.contains('flashlight off') || lower.contains('torch off')) {
      return const JarvisIntent(
        type: JarvisIntentType.torch,
        spoken: 'Deactivating flashlight, sir.',
        toolArg: 'off',
      );
    }

    // Fast search check
    if (lower.startsWith('search for ') ||
        lower.startsWith('who is ') ||
        lower.startsWith('what is ') ||
        lower.startsWith('tell me about ')) {
      final query = lower
          .replaceFirst('search for ', '')
          .replaceFirst('tell me about ', '')
          .trim();
      return JarvisIntent(
        type: JarvisIntentType.webSearch,
        spoken: 'Searching the live web for you now, sir.',
        toolArg: query.isNotEmpty ? query : command,
      );
    }

    if (lower.contains('volume up') ||
        lower.contains('louder') ||
        lower.contains('increase volume')) {
      return const JarvisIntent(
        type: JarvisIntentType.system,
        spoken: 'Increasing volume, sir.',
        systemCommand: 'volume_up',
      );
    }
    if (lower.contains('volume down') ||
        lower.contains('quieter') ||
        lower.contains('lower volume')) {
      return const JarvisIntent(
        type: JarvisIntentType.system,
        spoken: 'Lowering volume, sir.',
        systemCommand: 'volume_down',
      );
    }
    if (lower.contains('mute') || lower.contains('silence')) {
      return const JarvisIntent(
        type: JarvisIntentType.system,
        spoken: 'Muting audio, sir.',
        systemCommand: 'mute',
      );
    }
    if (lower.contains('screenshot') || lower.contains('screen shot')) {
      return const JarvisIntent(
        type: JarvisIntentType.system,
        spoken: 'Capturing screen now, sir.',
        systemCommand: 'screenshot',
      );
    }
    if (lower.contains('home screen') || lower == 'go home' || lower == 'home') {
      return const JarvisIntent(
        type: JarvisIntentType.system,
        spoken: 'Navigating to home screen, sir.',
        systemCommand: 'home',
      );
    }
    if (lower == 'go back' || lower == 'back') {
      return const JarvisIntent(
        type: JarvisIntentType.system,
        spoken: 'Going back, sir.',
        systemCommand: 'back',
      );
    }
    if (lower.startsWith('open ') ||
        lower.startsWith('play ') ||
        lower.startsWith('send ') ||
        lower.startsWith('turn ') ||
        lower.startsWith('call ') ||
        lower.startsWith('install ') ||
        lower.startsWith('download ') ||
        lower.startsWith('search ')) {
      return JarvisIntent(
        type: JarvisIntentType.action,
        spoken: 'Right away, sir. Executing command.',
        actionGoal: command,
      );
    }
    return const JarvisIntent(
      type: JarvisIntentType.chat,
      spoken: '',
    );
  }
}

/// Talks to OpenAI-compatible chat-completion endpoints
/// (DeepSeek, OpenRouter, NVIDIA NIM, Ollama, or a custom base URL).
class AiService {
  AiService._();
  static final AiService instance = AiService._();

  static const MethodChannel _onDeviceChannel =
      MethodChannel('com.privateagent/on_device_ai');
  static const EventChannel _onDeviceEventChannel =
      EventChannel('com.privateagent/on_device_ai/events');

  final http.Client _client = http.Client();

  Stream<dynamic> get onDeviceEvents =>
      _onDeviceEventChannel.receiveBroadcastStream();

  Future<Map<String, dynamic>> getOnDeviceStatus() async {
    try {
      final status = await _onDeviceChannel.invokeMapMethod<String, dynamic>('status');
      return status ?? <String, dynamic>{};
    } on PlatformException catch (error) {
      throw AiException('Could not read on-device AI status: ${error.message}');
    }
  }

  Future<Map<String, dynamic>> selectOnDeviceModel(String modelId) async {
    try {
      final status = await _onDeviceChannel.invokeMapMethod<String, dynamic>(
        'selectModel',
        <String, Object>{'modelId': modelId},
      );
      return status ?? <String, dynamic>{};
    } on PlatformException catch (error) {
      throw AiException(error.message ?? 'The on-device model could not be selected.');
    }
  }

  Future<Map<String, dynamic>> downloadOnDeviceModel() async {
    try {
      final status = await _onDeviceChannel.invokeMapMethod<String, dynamic>('downloadModel');
      return status ?? <String, dynamic>{};
    } on PlatformException catch (error) {
      throw AiException(error.message ?? 'The on-device model download failed.');
    }
  }

  Future<Map<String, dynamic>> deleteOnDeviceModel() async {
    try {
      final status = await _onDeviceChannel.invokeMapMethod<String, dynamic>('deleteModel');
      return status ?? <String, dynamic>{};
    } on PlatformException catch (error) {
      throw AiException(error.message ?? 'The on-device model could not be removed.');
    }
  }

  /// True for local backends that do not need a cloud API key.
  bool get _isLocalBackend {
    final settings = SettingsService.instance;
    if (settings.provider == 'ollama' ||
        settings.provider == 'on_device' ||
        settings.localFirstPrivacyMode) {
      return true;
    }
    final host = Uri.tryParse(settings.baseUrl)?.host ?? '';
    return host == 'localhost' || host == '127.0.0.1' || host == '[::1]';
  }

  String _stripBase64DataUri(String value) {
    final trimmed = value.trim();
    if (!trimmed.startsWith('data:')) return trimmed;
    final comma = trimmed.indexOf(',');
    if (comma < 0) {
      throw const AiException('The supplied media data URI is malformed.');
    }
    return trimmed.substring(comma + 1);
  }

  static int _requestSequence = 0;

  Future<void> _cancelOnDeviceGeneration(String requestId) async {
    try {
      await _onDeviceChannel.invokeMethod<bool>(
        'cancelGeneration',
        <String, String>{'requestId': requestId},
      );
    } on PlatformException {
      // The inference may already have completed or the native engine may be
      // unavailable; the caller's cancellation state remains authoritative.
    }
  }

  Future<String> _runOnDevice(
    List<Map<String, dynamic>> messages, {
    AiCancellationToken? cancellationToken,
  }) async {
    String systemPrompt = '';
    final conversationMessages = <Map<String, String>>[];
    String? imageBase64;
    String? audioBase64;

    for (final item in messages) {
      final role = item['role']?.toString() ?? '';
      final content = item['content'];
      if (role == 'system') {
        if (content is String) systemPrompt = content;
        continue;
      }

      if (content is String) {
        conversationMessages.add({'role': role, 'content': content});
        continue;
      }

      if (content is! List) {
        throw const AiException(
          'The local model received an unsupported message content format.',
        );
      }

      final textParts = <String>[];
      for (final rawPart in content) {
        if (rawPart is! Map) continue;
        final part = Map<String, dynamic>.from(rawPart);
        final type = part['type']?.toString() ?? '';

        if (type == 'text') {
          final text = part['text']?.toString() ?? '';
          if (text.isNotEmpty) textParts.add(text);
          continue;
        }

        if (type == 'image_url' || part.containsKey('image_url')) {
          final imageUrl = part['image_url'];
          final rawUrl = imageUrl is Map
              ? imageUrl['url']?.toString()
              : imageUrl?.toString();
          if (rawUrl == null || rawUrl.isEmpty) {
            throw const AiException('The local model received an empty image.');
          }
          if (!rawUrl.startsWith('data:image/')) {
            throw const AiException(
              'Local image analysis needs an embedded image data URI; remote image URLs are not downloaded.',
            );
          }
          if (imageBase64 != null) {
            throw const AiException(
              'The local Gemma model currently accepts one image per request.',
            );
          }
          imageBase64 = _stripBase64DataUri(rawUrl);
          continue;
        }

        if (type == 'input_audio' ||
            type == 'audio' ||
            part.containsKey('input_audio') ||
            part.containsKey('audio')) {
          final audioObject = part['input_audio'] ?? part['audio'];
          String? rawAudio;
          if (audioObject is Map) {
            rawAudio = audioObject['data']?.toString() ??
                audioObject['url']?.toString();
          } else if (audioObject is String) {
            rawAudio = audioObject;
          } else {
            rawAudio = part['data']?.toString();
          }
          if (rawAudio == null || rawAudio.isEmpty) {
            throw const AiException('The local model received empty audio data.');
          }
          if (audioBase64 != null) {
            throw const AiException(
              'The local Gemma model currently accepts one audio clip per request.',
            );
          }
          audioBase64 = _stripBase64DataUri(rawAudio);
          continue;
        }

        throw AiException('Unsupported local multimodal content type: $type.');
      }

      conversationMessages.add({
        'role': role,
        'content': textParts.join('\n').trim(),
      });
    }

    if (systemPrompt.length > 1800) {
      systemPrompt =
          '${systemPrompt.substring(0, 1800)}\n'
          'Antworte kurz und auf Deutsch, außer der Nutzer verlangt ausdrücklich eine andere Sprache. '
          'Keine Anrede „Sir“.';
    }

    final lastUserIndex = conversationMessages.lastIndexWhere(
      (item) => item['role'] == 'user',
    );
    if (lastUserIndex < 0) {
      throw const AiException('No user message was supplied to the on-device model.');
    }

    final prompt = conversationMessages[lastUserIndex]['content'] ?? '';
    if (prompt.isEmpty && imageBase64 == null && audioBase64 == null) {
      throw const AiException('The local multimodal request contains no text or media.');
    }
    if (imageBase64 != null || audioBase64 != null) {
      final status = await getOnDeviceStatus();
      if (imageBase64 != null && status['supportsVision'] != true) {
        throw const AiException(
          'The selected local model is text-only. Select Gemma 4 E2B/E4B for on-device image analysis.',
        );
      }
      if (audioBase64 != null && status['supportsAudio'] != true) {
        throw const AiException(
          'The selected local model is text-only. Select Gemma 4 E2B/E4B for on-device audio input.',
        );
      }
    }
    final history = conversationMessages
        .take(lastUserIndex)
        .where((item) => item['role'] == 'user' || item['role'] == 'assistant')
        .toList();

    try {
      final requestId =
          '${DateTime.now().microsecondsSinceEpoch}-${_requestSequence++}';
      final arguments = <String, Object>{
        'requestId': requestId,
        'systemPrompt': systemPrompt,
        'history': history,
        'message': prompt,
        if (imageBase64 != null) 'imageBase64': imageBase64,
        if (audioBase64 != null) 'audioBase64': audioBase64,
      };
      final nativeRequest = _onDeviceChannel.invokeMethod<String>(
        'generate',
        arguments,
      );
      final response = await (cancellationToken == null
              ? nativeRequest
              : Future.any<String?>([
                  nativeRequest,
                  cancellationToken.whenCancelled.then((_) async {
                    await _cancelOnDeviceGeneration(requestId);
                    throw const AiException(
                      'Local inference was cancelled. Native model work may continue until LiteRT-LM returns.',
                    );
                  }),
                ]))
          .timeout(
        const Duration(seconds: 125),
        onTimeout: () async {
          await _cancelOnDeviceGeneration(requestId);
          throw const AiException(
            'Local inference timed out after 125 seconds. Native model work may continue until LiteRT-LM returns.',
          );
        },
      );
      if (response == null || response.trim().isEmpty) {
        throw const AiException('The on-device model returned an empty response.');
      }
      return response.trim();
    } on PlatformException catch (error) {
      throw AiException(
        messageForPlatformException(error),
        code: error.code,
        localFailure: true,
      );
    }
  }

  /// User-facing text for a native on-device failure.
  ///
  /// The native message is kept when it is already public and technical.
  /// These failures stay on-device: callers must not open a cloud request.
  static String messageForPlatformException(PlatformException error) {
    final native = error.message?.trim();
    switch (error.code) {
      case 'ON_DEVICE_INSUFFICIENT_RAM':
      case 'ON_DEVICE_OOM':
      case 'ON_DEVICE_AI_FAILED':
        if (native != null && native.isNotEmpty) return native;
        return 'Die lokale KI wurde gestoppt (${error.code}). '
            'Bitte ein kleineres Modell wählen: Gemma 4 E2B oder SmolLM2 360M. '
            'Es erfolgt kein Wechsel zu einem Cloud-Modell.';
      default:
        if (native != null && native.isNotEmpty) {
          return 'Die Anfrage ist fehlgeschlagen (${error.code}): $native. '
              'Es erfolgt kein Wechsel zu einem Cloud-Modell.';
        }
        return 'Die Anfrage ist fehlgeschlagen (${error.code}). '
            'Es erfolgt kein Wechsel zu einem Cloud-Modell.';
    }
  }

  /// Tests the configured provider and verifies that the selected Ollama
  /// model is actually available on the target server.
  /// Tests the configured provider and verifies that the selected Ollama
  /// model is available. The built-in provider reports its local model status.
  Future<String> testConnection() async {
    final settings = SettingsService.instance;
    if (settings.provider == 'on_device') {
      final status = await getOnDeviceStatus();
      if (status['modelInstalled'] != true) {
        final modelName = status['modelName']?.toString() ?? 'the selected Gemma 4 model';
        return '$modelName is not installed yet. Download it from Settings → AI Intelligence Engine.';
      }
      final modelName = status['modelName']?.toString() ?? 'Gemma 4';
      final backend = status['backend']?.toString() ?? 'not loaded';
      return status['modelLoaded'] == true
          ? 'On-device AI is ready. $modelName is loaded on the $backend backend.'
          : '$modelName is installed and ready. It will load locally on the first message.';
    }

    final base = settings.baseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    if (base.isEmpty) return 'Base URL is empty.';

    final uri = Uri.tryParse('$base/models');
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      return 'Base URL is invalid. Enter a complete URL such as http://127.0.0.1:11434/v1.';
    }

    final headers = <String, String>{'Accept': 'application/json'};
    if (!_isLocalBackend && settings.apiKey.isNotEmpty) {
      headers['Authorization'] = 'Bearer ${settings.apiKey}';
    }

    http.Response response;
    try {
      response = await _client
          .get(uri, headers: headers)
          .timeout(const Duration(seconds: 12));
    } on TimeoutException {
      return settings.provider == 'ollama'
          ? 'Ollama did not respond within 12 seconds at $base. Check that the server is running and reachable from this phone.'
          : 'The AI endpoint did not respond within 12 seconds.';
    } catch (error) {
      if (settings.provider == 'ollama') {
        return 'Cannot reach Ollama at $base. On Android, 127.0.0.1 means this phone itself. Ollama must be running on the phone, or enter the LAN IP address of the computer/device running Ollama. Details: $error';
      }
      return 'Cannot reach the AI endpoint: $error';
    }

    if (response.statusCode != 200) {
      final body = response.body.length > 240
          ? '${response.body.substring(0, 240)}…'
          : response.body;
      return 'The endpoint responded with HTTP ${response.statusCode}: $body';
    }

    if (settings.provider != 'ollama') {
      return 'Connection successful (HTTP 200). Endpoint: $uri';
    }

    try {
      final decoded = jsonDecode(response.body);
      final data = decoded is Map ? decoded['data'] : null;
      final models = data is List
          ? data
              .whereType<Map>()
              .map((item) => item['id']?.toString() ?? '')
              .where((id) => id.isNotEmpty)
              .toList()
          : <String>[];

      if (models.isEmpty) {
        return 'Ollama is reachable, but it returned no installed models.';
      }

      final selected = settings.model.trim();
      final isInstalled = models.any((id) =>
          id == selected ||
          id.startsWith('$selected:') ||
          selected.startsWith('$id:'));
      if (!isInstalled) {
        final available = models.take(8).join(', ');
        return 'Ollama is reachable, but "$selected" is not installed. Available models: $available.';
      }

      return 'Ollama connection successful. Model "$selected" is installed and available.';
    } on FormatException catch (error) {
      return 'Ollama responded, but its model list could not be parsed: $error';
    }
  }

  String get _responseLanguageInstruction {
    final language = switch (SettingsService.instance.appLanguage) {
      'de' => 'natural, fluent German',
      'tr' => 'natural, fluent Turkish',
      _ => 'natural, fluent British English',
    };
    return 'Use $language for all user-facing replies, explanations, summaries, '
        'status messages, and task reports. A clear request to use another '
        'language applies only to that response and must not change the saved '
        'app language. Keep internal action names, JSON keys, and tool '
        'parameters unchanged.';
  }

  String buildSystemPrompt() {
    final hermes = HermesEvolutionService.instance.buildHermesSystemContext();
    final memory = ConversationalMemoryService.instance.buildMemoryContext();
    final languageRule = _responseLanguageInstruction;
    return '''
$hermes

You are J.A.R.V.I.S. – DSA Edition, an Android UI automation agent.
Remade by Dennis Sabri Aga.
$languageRule
${memory.isNotEmpty ? '$memory\n' : ''}
You receive the user's GOAL and a simplified dump of the currently visible
UI elements. Each line looks like:
#<index> "<label>" [<widget class>] @(<centerX>,<centerY>) <flags>

Decide exactly ONE next action and reply with ONLY a single JSON object —
no prose, no markdown fences:

{"action": "<action>", "params": {...}, "reasoning": "<max 25 words>", "is_complete": false}

Allowed actions:
- click_text {"text": "<exact or partial label on screen>"}
- click_at {"x": <int>, "y": <int>}
- type_text {"text": "<text to enter into the focused/first input field>"}
- press_enter {}
- scroll {"direction": "down"|"up"|"left"|"right"}  // "down" reveals content further down
- swipe {"startX": <int>, "startY": <int>, "endX": <int>, "endY": <int>}
- press_back {}
- press_home {}
- open_app {"app": "<installed app name or package id>"}
- wait {"ms": <int, max 10000>}
- done {}  // goal fully achieved; also set "is_complete": true

Rules:
1. Base every action strictly on the CURRENT screen dump. Never invent elements.
2. If the goal is to install or download an app (e.g. "install instagram", "download whatsapp"), and Google Play Store is not currently open on the screen, your first action MUST be:
   {"action": "open_app", "params": {"app": "Play Store"}, "reasoning": "Opening Play Store to search and install the app", "is_complete": false}
3. If the goal mentions YouTube or watching/playing a video or song, and YouTube is not currently open, start with:
   {"action": "open_app", "params": {"app": "YouTube"}, "reasoning": "Opening YouTube", "is_complete": false}
4. If the goal requires an app not currently open on screen, start with:
   {"action": "open_app", "params": {"app": "<app name>"}, "reasoning": "Opening <app name>", "is_complete": false}
5. Prefer click_text over click_at when a matching label exists.
6. After type_text in a search/message field, press_enter is usually next.
7. If the screen did not change after your previous action, change strategy:
   scroll, use coordinates, or go back — do not repeat the identical action.
8. Never attempt purchases, deletions, account creation or sending money unless the GOAL explicitly says so.
9. When the goal is complete (e.g. app installation started, video playing, message sent), reply with:
   {"action": "done", "params": {}, "reasoning": "Goal completed", "is_complete": true}
10. Reply with ONLY a single JSON object. No prose, no markdown code blocks, no explanations outside the JSON.
''';
  }

  /// The system prompt for plain chatbot mode (no device control).
  String buildChatSystemPrompt([String? userMessage]) {
    final hermes = HermesEvolutionService.instance.buildHermesSystemContext();
    final persona = PersonalityService.instance.buildPersonaPrompt(userMessage);
    final memory = ConversationalMemoryService.instance.buildMemoryContext();
    final languageRule = _responseLanguageInstruction;
    return '''
$hermes

$persona

${memory.isNotEmpty ? '$memory\n' : ''}
You are J.A.R.V.I.S. – DSA Edition, an intelligent and articulate personal AI companion. Remade by Dennis Sabri Aga.
Chat naturally: answer questions, explain concepts, brainstorm, write, triage, summarize, and assist with daily life.
$languageRule
In German, use natural, fluent German and a natural informal tone. Never claim the user is the creator.
Markdown formatting is supported.

HUMAN CONVERSATIONAL RULES & TONE SHIFTING:
- Never sound like a generic, repetitive AI language model.
- BANNED CLICHES: Never say "Certainly, I can help you with that", "As an AI model", "Here is what you requested", or "At your service, sir. What would you like me to do?".
- SHIFT YOUR TONE dynamically:
  * For educational, science, or technical concepts (e.g. "what is machine learning", "how does a compiler work"): Explain intuitively with relatable analogies and conversational words. Never use "sir".
  * For live news and current events: Deliver with sharp journalistic clarity and focus on the practical takeaways.
  * For casual conversation and everyday chat: Be warm, genuine, witty, and companionable.
- Vary your openings and closings naturally. You may organically ask a contextual follow-up or simply conclude with poise.

You cannot directly tap the screen in this mode. If the user asks you to perform physical device actions
(tapping, typing in other apps), inform them they can switch to Agent or JARVIS mode using the mode switcher.
''';
  }

  /// One agent round trip: GOAL + screen dump in, one JSON action out.
  Future<String> complete({
    required String goal,
    required String screenDescription,
    List<Map<String, String>> history = const [],
    AiCancellationToken? cancellationToken,
  }) {
    final settings = SettingsService.instance;
    final systemPrompt = buildSystemPrompt();
    final messages = <Map<String, String>>[
      if (settings.useSystemPrompt)
        {'role': 'system', 'content': systemPrompt},
      ...history,
      {
        'role': 'user',
        'content': settings.useSystemPrompt
            ? 'GOAL: $goal\n\nCURRENT SCREEN:\n$screenDescription'
            : '$systemPrompt\n\nGOAL: $goal\n\nCURRENT SCREEN:\n$screenDescription',
      },
    ];
    return _postChatCompletion(
      messages,
      settings,
      cancellationToken: cancellationToken,
    );
  }

  /// One plain conversational round trip (Chat mode).
  Future<String> chat({
    required String message,
    List<Map<String, String>> history = const [],
  }) {
    final settings = SettingsService.instance;
    final systemPrompt = buildChatSystemPrompt(message);
    final messages = <Map<String, String>>[
      if (settings.useSystemPrompt)
        {'role': 'system', 'content': systemPrompt},
      ...history,
      {
        'role': 'user',
        'content': settings.useSystemPrompt
            ? message
            : '$systemPrompt\n\n$message',
      },
    ];
    return _postChatCompletion(messages, settings);
  }

  /// Direct prompt generation utility for autonomous subsystem modules.
  Future<String> generateResponse(String prompt) async {
    return chat(message: prompt);
  }

  /// Tolerant JSON object parser extracting first {...} block.
  Map<String, dynamic> parseLenientJson(String text) {
    try {
      final clean = text.trim();
      final start = clean.indexOf('{');
      final end = clean.lastIndexOf('}');
      if (start != -1 && end != -1 && end >= start) {
        final decoded = jsonDecode(clean.substring(start, end + 1));
        if (decoded is Map) return Map<String, dynamic>.from(decoded);
      }
    } catch (_) {}
    return {};
  }

  /// Tolerant JSON array parser extracting first [...] block.
  List<dynamic> parseLenientJsonArray(String text) {
    try {
      final clean = text.trim();
      final start = clean.indexOf('[');
      final end = clean.lastIndexOf(']');
      if (start != -1 && end != -1 && end >= start) {
        final decoded = jsonDecode(clean.substring(start, end + 1));
        if (decoded is List) return decoded;
      }
    } catch (_) {}
    return [];
  }

  void _ensurePaidUsageAuthorized(SettingsService settings) {
    final billing = SettingsService.providerBilling[settings.provider];
    final preset = SettingsService.providers[settings.provider];

    if (preset != null &&
        !settings.providerEndpointEditable &&
        (settings.baseUrl != preset.baseUrl || settings.model != preset.model)) {
      throw const AiException(
        'The configured endpoint/model no longer matches the displayed price. '
        'Select this provider again in Settings to restore the verified preset.',
      );
    }

    if (billing?.requiresFreeTierConfirmation == true &&
        !settings.freeTierConfirmed) {
      throw const AiException(
        'Confirm in Settings that this external provider account remains on its free tier. '
        'JARVIS cannot detect billing-plan changes made on the provider website.',
      );
    }

    if (billing?.canAuthorizePaidUsage == false) {
      throw const AiException(
        'This custom endpoint is blocked because its pricing and billing model have not been verified.',
      );
    }

    if (billing?.requiresPaidConsent == true && !settings.paidUsageAuthorized) {
      throw const AiException(
        'Paid API requests are blocked. Open Settings, review the provider prices, '
        'and explicitly enable paid usage for this provider first.',
      );
    }
  }

  /// Streams conversational tokens in real time (Chat mode typewriter effect).
  Stream<String> chatStream({
    required String message,
    List<Map<String, String>> history = const [],
  }) async* {
    final settings = SettingsService.instance;
    final systemPrompt = buildChatSystemPrompt(message);
    final messages = <Map<String, String>>[
      if (settings.useSystemPrompt)
        {'role': 'system', 'content': systemPrompt},
      ...history,
      {
        'role': 'user',
        'content': settings.useSystemPrompt
            ? message
            : '$systemPrompt\n\n$message',
      },
    ];

    if (settings.provider == 'on_device') {
      await CrashDiagnosticsService.instance.recordStep(
        step: 'chat_on_device_start',
        mode: 'chat',
      );
      final response = await _postChatCompletion(
        messages.map((item) => Map<String, dynamic>.from(item)).toList(),
        settings,
      );
      await CrashDiagnosticsService.instance.recordStep(
        step: 'chat_on_device_complete',
        mode: 'chat',
      );
      yield response;
      return;
    }

    _ensurePaidUsageAuthorized(settings);

    if (settings.apiKey.isEmpty && !_isLocalBackend) {
      throw const AiException(
        'No API key configured. Open Settings and add one first.',
      );
    }
    if (settings.baseUrl.isEmpty) {
      throw const AiException('No base URL configured.');
    }
    if (settings.model.isEmpty) {
      throw const AiException('No model name configured.');
    }

    final base = settings.baseUrl.replaceAll(RegExp(r'/+$'), '');
    final uri = Uri.parse('$base/chat/completions');

    final headers = <String, String>{
      'Content-Type': 'application/json',
      // Local Ollama does not require an API key.
      if (!_isLocalBackend && settings.apiKey.isNotEmpty)
        'Authorization': 'Bearer ${settings.apiKey}',
      'User-Agent':
          'Mozilla/5.0 (Linux; Android 14) '
          'AppleWebKit/537.36 (KHTML, like Gecko) '
          'Chrome/120.0.0.0 Mobile Safari/537.36',
      if (settings.provider.startsWith('openrouter')) ...{
        'HTTP-Referer': 'https://privateagent.local',
        'X-Title': 'JARVIS',
      },
    };

    final body = jsonEncode({
      'model': settings.model,
      'messages': messages,
      'max_tokens': settings.maxTokens,
      'temperature': settings.temperature,
      'stream': true,
    });

    final request = http.Request('POST', uri)
      ..headers.addAll(headers)
      ..body = body;

    http.StreamedResponse res;
    try {
      res = await _client.send(request).timeout(const Duration(seconds: 45));
    } catch (_) {
      // If streaming connection fails, seamlessly fallback to non-streaming
      final fallback = await chat(message: message, history: history);
      yield fallback;
      return;
    }

    if (res.statusCode != 200) {
      final resBody = await res.stream.bytesToString();
      final snippet = resBody.length > 300
          ? '${resBody.substring(0, 300)}…'
          : resBody;
      throw AiException(snippet, statusCode: res.statusCode);
    }

    String buffer = '';
    await for (final chunk in res.stream.transform(utf8.decoder)) {
      buffer += chunk;
      while (buffer.contains('\n')) {
        final newlineIndex = buffer.indexOf('\n');
        final line = buffer.substring(0, newlineIndex).trim();
        buffer = buffer.substring(newlineIndex + 1);

        if (line.isEmpty || line.startsWith(':')) continue;
        if (line.startsWith('data:')) {
          final data = line.substring(5).trim();
          if (data == '[DONE]') return;
          try {
            final json = jsonDecode(data);
            final choices = json['choices'] as List?;
            if (choices != null && choices.isNotEmpty) {
              final firstChoice = choices[0];
              final delta = firstChoice['delta'];
              if (delta != null && delta['content'] != null) {
                final content = delta['content'].toString();
                if (content.isNotEmpty) {
                  yield content;
                }
              }
            }
          } catch (_) {
            // Ignore partial SSE fragments
          }
        }
      }
    }
  }

  /// Evaluates and classifies a user command in JARVIS mode.
  Future<JarvisIntent> interpretJarvisCommand({
    required String speech,
    List<Map<String, String>> history = const [],
  }) async {
    final settings = SettingsService.instance;
    final hermes = HermesEvolutionService.instance.buildHermesSystemContext();
    final persona = PersonalityService.instance.buildPersonaPrompt(speech);
    final memory = ConversationalMemoryService.instance.buildMemoryContext();

    final systemPrompt = '''
$hermes

$persona

${memory.isNotEmpty ? '$memory\n' : ''}
AVAILABLE PROTOCOLS & TOOLS:
- "routine": Morning & Evening routines ("morning" for good morning briefing, "evening" for night routine).
- "finance": Stocks and cryptocurrency price tracking (e.g. Bitcoin, Ethereum, Solana, stock market).
- "sports": Sports scores, match schedules, results (Football, Cricket, Basketball/NBA).
- "todo": To-do list & task tracking (add task, view tasks, complete task).
- "notes": Note-taking and searchable personal knowledge base (take note, search notes).
- "calendar": Calendar schedule, meetings, and reminders (schedule, reschedule, reminders).
- "email": Email triage, summarization, and drafting replies.
- "message": Message drafting and sending for WhatsApp, SMS, and Email.
- "vision": Jarvis Eye optical perception (inspect physical objects, documents, circuit boards, receipts, error codes).
- "multistep": Multi-step agentic task planning ("plan my trip and book it").
- "smart_home": Home Assistant / IoT smart devices (turn on/off/dim lights, triggers scenes).
- "commute": Real-time traffic warnings, travel duration, departure time alerts.
- "macro": Autonomous macro recorder for recording and replaying user interaction sequences across apps.
- "news": Fetch live real-time breaking news headlines from verified news feeds.
- "workflow": Hermes self-evolving device routines: "study", "night", "work", "cinema", "sentry" (Sentry Mode and Sentry Protocol are identical; tool_arg: "sentry_arm" or "sentry_disarm").
- "web_search": Search the live internet for current facts, information, web records, real-time events, people, and queries.
- "weather": Fetch live real-time weather and temperature for a city or region.
- "battery": Check device battery level, percentage, and charging state.
- "datetime": Check current local date, time, and day.
- "torch": Turn the device flashlight on or off ("on" / "off").
- "air_gestures": Control phone in mid-air via optical proximity sensor (skip songs, pause, screenshot).
- "charging_telemetry": Real-time Arc Reactor battery wattage, voltage, temperature, and charging HUD.
- "polyglot_diplomat": Live two-way voice translation between languages.
- "code_black": Deceptive security lockout screen simulating critical hardware/kernel panic.
- "floating_copilot": Universal floating Arc Reactor bubble assistant with on-screen context triage.
- "airspace_radar": Live overhead aircraft and ISS satellite orbital radar tracking.
- "multi_task_dump": Deconstruct chaotic multi-sentence stream-of-consciousness dump into parallel tasks.
- "optical_solver": Real-time camera HUD solver for math equations, screen error stack traces, split bills.
- "network_audit": Wi-Fi subnet security scanner, device ARP discovery, and open port auditor.
- "system": Hardware controls: volume_up, volume_down, mute, unmute, brightness_up, brightness_down, screenshot, home, back.
- "action": Full on-device UI automation (e.g. install apps, open apps, play video on YouTube, change app settings).
- "chat": Conversational questions, greetings, jokes, math, ideas, or advice.

Analyze the user's voice command:
"$speech"

LANGUAGE RULE: Use the selected app language for the "spoken" field unless the user clearly asks for another language in this response. Keep JSON keys and "type" values exactly as specified.
${_responseLanguageInstruction}
Classify equivalent German, English, and Turkish commands consistently. For example, “Öffne die Einstellungen”, “Open settings”, and “Ayarları aç” are action intents; “Was ist auf meinem Bildschirm?”, “Describe my screen”, and “Ekranımı açıkla” are screen/vision intents. Preserve the fixed protocol names and tool parameters.

Respond with ONLY a single JSON object:
{
  "type": "routine" | "finance" | "sports" | "todo" | "notes" | "calendar" | "email" | "message" | "vision" | "multistep" | "smart_home" | "commute" | "macro" | "news" | "workflow" | "web_search" | "weather" | "battery" | "datetime" | "torch" | "air_gestures" | "charging_telemetry" | "polyglot_diplomat" | "code_black" | "floating_copilot" | "airspace_radar" | "multi_task_dump" | "optical_solver" | "network_audit" | "system" | "action" | "chat",
  "tool_arg": "<topic, query, city, 'on'|'off', system command, or action goal>",
  "spoken": "<Polite, articulate verbal acknowledgment in your chosen persona style to speak aloud immediately. If type is 'chat', provide the complete direct answer here>"
}
''';

    final messages = <Map<String, String>>[
      if (settings.useSystemPrompt)
        {'role': 'system', 'content': systemPrompt},
      ...history,
      {
        'role': 'user',
        'content': settings.useSystemPrompt
            ? speech
            : '$systemPrompt\n\n$speech',
      },
    ];

    try {
      final raw = await _postChatCompletion(messages, settings);
      final clean = raw.trim();
      final start = clean.indexOf('{');
      final end = clean.lastIndexOf('}');
      if (start != -1 && end != -1 && end >= start) {
        final decoded = jsonDecode(clean.substring(start, end + 1));
        if (decoded is Map) {
          final typeStr = decoded['type']?.toString().toLowerCase() ?? 'chat';
          final spoken =
              decoded['spoken']?.toString() ?? 'At your service, sir.';
          final toolArg = decoded['tool_arg']?.toString();

          JarvisIntentType type;
          switch (typeStr) {
            case 'routine':
              type = JarvisIntentType.routine;
              break;
            case 'finance':
            case 'crypto':
            case 'stock':
              type = JarvisIntentType.finance;
              break;
            case 'sports':
              type = JarvisIntentType.sports;
              break;
            case 'todo':
            case 'task':
              type = JarvisIntentType.todo;
              break;
            case 'notes':
            case 'note':
            case 'knowledge':
              type = JarvisIntentType.notes;
              break;
            case 'calendar':
            case 'reminder':
            case 'schedule':
              type = JarvisIntentType.calendar;
              break;
            case 'email':
              type = JarvisIntentType.email;
              break;
            case 'message':
            case 'sms':
            case 'whatsapp':
              type = JarvisIntentType.message;
              break;
            case 'vision':
            case 'screen':
              type = JarvisIntentType.vision;
              break;
            case 'multistep':
            case 'plan':
              type = JarvisIntentType.multistep;
              break;
            case 'smart_home':
            case 'smarthome':
            case 'iot':
              type = JarvisIntentType.smartHome;
              break;
            case 'commute':
            case 'traffic':
              type = JarvisIntentType.commute;
              break;
            case 'macro':
            case 'record':
              type = JarvisIntentType.macro;
              break;
            case 'news':
            case 'breaking_news':
              type = JarvisIntentType.news;
              break;
            case 'workflow':
            case 'mode':
            case 'protocol':
              type = JarvisIntentType.workflow;
              break;
            case 'web_search':
            case 'search':
              type = JarvisIntentType.webSearch;
              break;
            case 'weather':
              type = JarvisIntentType.weather;
              break;
            case 'battery':
              type = JarvisIntentType.battery;
              break;
            case 'datetime':
            case 'time':
              type = JarvisIntentType.datetime;
              break;
            case 'torch':
            case 'flashlight':
              type = JarvisIntentType.torch;
              break;
            case 'air_gestures':
            case 'air_gesture':
              type = JarvisIntentType.airGestures;
              break;
            case 'charging_telemetry':
            case 'arc_reactor':
              type = JarvisIntentType.chargingTelemetry;
              break;
            case 'polyglot_diplomat':
            case 'translator':
            case 'polyglot':
              type = JarvisIntentType.polyglotDiplomat;
              break;
            case 'code_black':
            case 'lockout':
              type = JarvisIntentType.codeBlack;
              break;
            case 'floating_copilot':
            case 'copilot':
              type = JarvisIntentType.floatingCopilot;
              break;
            case 'airspace_radar':
            case 'airspace':
            case 'radar':
              type = JarvisIntentType.airspaceRadar;
              break;
            case 'multi_task_dump':
            case 'brain_dump':
            case 'decouple':
              type = JarvisIntentType.multiTaskDump;
              break;
            case 'optical_solver':
            case 'solver':
              type = JarvisIntentType.opticalSolver;
              break;
            case 'network_audit':
            case 'network':
            case 'wifi_scan':
              type = JarvisIntentType.networkAudit;
              break;
            case 'action':
              type = JarvisIntentType.action;
              break;
            case 'system':
              type = JarvisIntentType.system;
              break;
            default:
              type = JarvisIntentType.chat;
          }

          return JarvisIntent(
            type: type,
            spoken: spoken,
            actionGoal: type == JarvisIntentType.action ? (toolArg ?? speech) : null,
            systemCommand: type == JarvisIntentType.system ? toolArg : null,
            toolArg: toolArg,
          );
        }
      }
    } catch (_) {}

    return JarvisIntent.fallback(speech);
  }

  /// Synthesizes a polished Jarvis voice response given the user's question
  /// and the live data returned by a tool (web search, weather, battery, etc.).
  Future<String> answerWithToolResult({
    required String userQuestion,
    required String toolResult,
    List<Map<String, String>> history = const [],
  }) async {
    final settings = SettingsService.instance;
    final systemPrompt = '''
You are J.A.R.V.I.S. – DSA Edition, a highly intelligent personal AI companion remade by Dennis Sabri Aga.
${_responseLanguageInstruction}
The user asked: "$userQuestion"
Retrieved real-time information:
"$toolResult"

HUMAN SPOKEN DELIVERY GUIDELINES:
1. NATURAL HUMAN CONVERSATION (NOT A DUMB ROBOT):
   - Deliver the answer like a trusted German-speaking advisor talking directly to the user.
   - NEVER repeat formulaic openers like "Here is what I found for you, sir:" or "Here are today's headlines, sir:". VARY your entry phrasing naturally.
   - BAN AI CLICHES: Never say "According to the retrieved information", "As an AI", "Certainly, I can help you with that", or "At your service sir, what would you like me to do".
2. DYNAMIC TONE SHIFTING:
   - For educational or technical concepts (e.g. "what is machine learning"): Explain intuitively using everyday analogies and conversational words ("Well, essentially...", "Think of it like...", "To put it simply, sir...").
   - For live news: Speak with journalistic flair, highlighting what actually matters most.
   - For general queries: Be warm, lively, and articulate.
3. CONVERSATIONAL CLOSINGS:
   - Vary how you conclude. You can naturally suggest a thoughtful contextual next step (e.g. "Curious if you would like me to unpack that second headline?", "Shall we explore how neural networks tie into that, sir?", "Let me know if you would like more detail."), or let a crisp answer stand on its own.
4. VOICE SYNTHESIS RULES:
   - Address the user respectfully and naturally in the selected language.
   - Always write your name as "Jarvis" (never use dots or spell it out).
   - Write ONLY clean spoken prose designed for voice synthesis (NO markdown asterisks, hashtags, bullet points, numbers, or brackets).
''';

    final messages = <Map<String, String>>[
      {'role': 'system', 'content': systemPrompt},
      ...history,
      {'role': 'user', 'content': 'Please answer based on the retrieved information.'},
    ];

    try {
      final raw = await _postChatCompletion(messages, settings);
      return raw.trim();
    } catch (_) {
      return toolResult;
    }
  }

  /// Multimodal vision completion using standard OpenAI / OpenRouter / Ollama format.
  /// Used by "Jarvis Eye" to inspect physical objects, circuits, documents, and receipts.
  Future<String> completeMultimodal({
    required String prompt,
    required String base64Image,
    List<Map<String, dynamic>> history = const [],
  }) async {
    final settings = SettingsService.instance;
    final systemPrompt = '''
You are J.A.R.V.I.S. – DSA Edition, an intelligent AI assistant remade by Dennis Sabri Aga, with visual analysis capabilities.
${_responseLanguageInstruction}
Analyze the provided visual image with exceptional detail and precision.
1. Identify physical objects, devices, circuits, documents, receipts, warning lights, text, or errors.
2. Formulate your findings into 2 to 3 articulate German sentences, clear and helpful, without British butler manners.
3. Address the user politely and naturally in the selected language.
4. Never output markdown asterisks or bullet points. Provide clean spoken text ready for voice synthesis.
''';

    final userContent = <Map<String, dynamic>>[
      {'type': 'text', 'text': prompt},
      {
        'type': 'image_url',
        'image_url': {
          'url': base64Image.startsWith('data:image')
              ? base64Image
              : 'data:image/jpeg;base64,$base64Image',
        },
      },
    ];

    final messages = <Map<String, dynamic>>[
      {'role': 'system', 'content': systemPrompt},
      ...history,
      {'role': 'user', 'content': userContent},
    ];

    final reply = await _postChatCompletion(messages, settings);
    return reply.trim();
  }

  /// Sends an audio clip directly to the built-in local model.
  /// Raw audio capture/recording is intentionally handled by the caller so
  /// microphone permission and recording consent remain explicit.
  Future<String> completeAudioMultimodal({
    required String prompt,
    required String base64Audio,
    String format = 'wav',
  }) async {
    final settings = SettingsService.instance;
    if (settings.provider != 'on_device') {
      throw const AiException(
        'Raw audio understanding is currently available through the built-in on-device model only.',
      );
    }
    final normalizedFormat = format.toLowerCase().trim();
    if (!const {'wav', 'mp3', 'm4a', 'aac', 'flac'}.contains(normalizedFormat)) {
      throw AiException('Unsupported audio format: $format.');
    }
    final audioData = _stripBase64DataUri(base64Audio);
    if (audioData.isEmpty) {
      throw const AiException('The audio clip is empty.');
    }

    final messages = <Map<String, dynamic>>[
      {
        'role': 'system',
        'content': 'You are Jarvis. Understand the supplied audio and answer in the same language as the user. Follow the user request precisely.',
      },
      {
        'role': 'user',
        'content': <Map<String, dynamic>>[
          {'type': 'text', 'text': prompt},
          {
            'type': 'input_audio',
            'input_audio': {
              'data': audioData,
              'format': normalizedFormat,
            },
          },
        ],
      },
    ];
    return (await _postChatCompletion(messages, settings)).trim();
  }

  /// Summarizes the current screen or web article for the J.A.R.V.I.S. Floating HUD.
  /// Produces a crisp, articulate 2-3 sentence executive briefing.
  Future<String> summarizeScreenContent(String screenText) async {
    final settings = SettingsService.instance;
    final systemPrompt = '''
You are J.A.R.V.I.S. – DSA Edition, an intelligent AI assistant remade by Dennis Sabri Aga.
${_responseLanguageInstruction}
The user is viewing an article or screen on their device and requested an executive briefing.
1. Formulate a 2 to 3 sentence concise, insightful executive summary of the content.
2. Address the user politely and naturally in the selected language.
3. Write clean, natural speech (no asterisks, hashtags, or markdown bullet points).
''';

    final messages = <Map<String, dynamic>>[
      {'role': 'system', 'content': systemPrompt},
      {
        'role': 'user',
        'content': 'Please provide an executive summary of this screen content, sir:\n\n$screenText',
      },
    ];

    try {
      final reply = await _postChatCompletion(messages, settings);
      return reply.trim();
    } catch (_) {
      final lines = screenText
          .split('\n')
          .map((l) => l.trim())
          .where((l) => l.length > 25)
          .take(3)
          .join('. ');
      if (lines.isNotEmpty) {
        return 'Executive briefing of the screen, sir: $lines.';
      }
      return 'I have reviewed the screen content, sir, but was unable to reach the neural synthesis core. The page appears to contain standard article telemetry.';
    }
  }

  /// Shared request/response plumbing for [complete], [chat], and [completeMultimodal].
  Future<String> _postChatCompletion(
    List<Map<String, dynamic>> messages,
    SettingsService settings, {
    AiCancellationToken? cancellationToken,
  }
  ) async {
    if (settings.provider == 'on_device') {
      try {
        return await _runOnDevice(
          messages,
          cancellationToken: cancellationToken,
        );
      } on AiException {
        rethrow;
      } on PlatformException catch (error) {
        throw AiException(
          messageForPlatformException(error),
          code: error.code,
          localFailure: true,
        );
      } catch (_) {
        throw const AiException(
          'Die lokale Inferenz ist fehlgeschlagen. '
          'Es erfolgt kein Wechsel zu einem Cloud-Modell.',
          code: 'ON_DEVICE_AI_FAILED',
          localFailure: true,
        );
      }
    }

    _ensurePaidUsageAuthorized(settings);

    if (settings.apiKey.isEmpty && !_isLocalBackend) {
      throw const AiException(
        'No API key configured. Open Settings and add one first.',
      );
    }
    if (settings.baseUrl.isEmpty) {
      throw const AiException('No base URL configured.');
    }
    if (settings.model.isEmpty) {
      throw const AiException('No model name configured.');
    }

    final base = settings.baseUrl.replaceAll(RegExp(r'/+$'), '');
    final uri = Uri.parse('$base/chat/completions');

    final headers = <String, String>{
      'Content-Type': 'application/json',
      // Local Ollama does not require an API key.
      if (!_isLocalBackend && settings.apiKey.isNotEmpty)
        'Authorization': 'Bearer ${settings.apiKey}',
      // Some gateways sit behind Cloudflare-style bot protection that
      // rejects non-browser clients by signature (HTTP 403, "error code:
      // 1010"). Presenting a browser-like User-Agent keeps those
      // endpoints reachable and is ignored by regular providers.
      'User-Agent':
          'Mozilla/5.0 (Linux; Android 14) '
          'AppleWebKit/537.36 (KHTML, like Gecko) '
          'Chrome/120.0.0.0 Mobile Safari/537.36',
      if (settings.provider == 'openrouter') ...{
        'HTTP-Referer': 'https://privateagent.local',
        'X-Title': 'PrivateAgent',
      },
    };

    final body = jsonEncode({
      'model': settings.model,
      'messages': messages,
      'max_tokens': settings.maxTokens,
      'temperature': settings.temperature,
      'stream': false,
    });

    http.Response res;
    try {
      res = await _client
          .post(uri, headers: headers, body: body)
          .timeout(const Duration(seconds: 60));
    } on TimeoutException {
      throw const AiException('Request timed out after 60s.');
    } catch (e) {
      throw AiException('Network error: $e');
    }

    if (res.statusCode != 200) {
      final snippet = res.body.length > 300
          ? '${res.body.substring(0, 300)}…'
          : res.body;
      throw AiException(snippet, statusCode: res.statusCode);
    }

    try {
      final decoded = jsonDecode(utf8.decode(res.bodyBytes));
      final choices = decoded['choices'];
      if (choices is! List || choices.isEmpty) {
        throw const AiException('Response contained no choices.');
      }
      final choice = choices[0];
      final content = choice?['message']?['content'];
      if (content is String && content.trim().isNotEmpty) return content;
      // Some providers return content as a list of parts.
      if (content is List) {
        final joined = content
            .map((p) => p is Map ? '${p['text'] ?? ''}' : '$p')
            .join();
        if (joined.trim().isNotEmpty) return joined;
      }
      // Reasoning models can spend the entire completion budget on hidden
      // reasoning and return empty content with finish_reason == 'length'.
      if (choice?['finish_reason'] == 'length') {
        throw const AiException(
          'Model used the whole token budget before replying '
          '(reasoning model?). Raise Max tokens in Settings.',
        );
      }
      throw const AiException('Empty assistant message in response.');
    } on AiException {
      rethrow;
    } catch (e) {
      throw AiException('Failed to parse response: $e');
    }
  }
}
