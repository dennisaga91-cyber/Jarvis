import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Versioned, central personality definition shared by every prompt builder.
const int kPersonalityEngineVersion = 1;

enum HumorIntensity { subtle, balanced, sarcastic, cheeky }

enum CommunicationStyle { professional, casual, quick, direct }

enum PersonalityMode { normal, analysis, crisis, technical, personal, voice }

/// Persisted user preferences plus a pure prompt builder. Humor and tone never
/// influence tool calls, permissions or confirmations; the prompt says so.
class PersonalityEngine extends ChangeNotifier {
  PersonalityEngine._();
  static final PersonalityEngine instance = PersonalityEngine._();

  static const _humorKey = 'personality_engine_humor';
  static const _styleKey = 'personality_engine_style';
  static const _darkKey = 'personality_engine_dark_humor';
  static const _wallKey = 'personality_engine_fourth_wall';

  HumorIntensity _humor = HumorIntensity.sarcastic;
  CommunicationStyle _style = CommunicationStyle.professional;
  bool _darkHumor = false;
  bool _fourthWall = false;

  HumorIntensity get humor => _humor;
  CommunicationStyle get style => _style;
  bool get darkHumor => _darkHumor;
  bool get fourthWall => _fourthWall;

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    _humor = _byName(HumorIntensity.values, prefs.getString(_humorKey),
        HumorIntensity.sarcastic);
    _style = _byName(CommunicationStyle.values, prefs.getString(_styleKey),
        CommunicationStyle.professional);
    _darkHumor = prefs.getBool(_darkKey) ?? false;
    _fourthWall = prefs.getBool(_wallKey) ?? false;
    notifyListeners();
  }

  static T _byName<T extends Enum>(List<T> values, String? name, T fallback) {
    for (final value in values) {
      if (value.name == name) return value;
    }
    return fallback;
  }

  Future<void> setHumor(HumorIntensity value) async {
    _humor = value;
    notifyListeners();
    await (await SharedPreferences.getInstance())
        .setString(_humorKey, value.name);
  }

  Future<void> setStyle(CommunicationStyle value) async {
    _style = value;
    notifyListeners();
    await (await SharedPreferences.getInstance())
        .setString(_styleKey, value.name);
  }

  Future<void> setDarkHumor(bool value) async {
    _darkHumor = value;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setBool(_darkKey, value);
  }

  Future<void> setFourthWall(bool value) async {
    _fourthWall = value;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setBool(_wallKey, value);
  }

  static final RegExp _sensitive = RegExp(
    r'notfall|notruf|suizid|selbstmord|umbringen|krankenhaus|herzinfarkt|'
    r'emergency|suicide|kill myself|self.?harm|ambulance|heart attack|'
    r'acil|intihar|kendimi öldür|ambulans|kalp krizi|'
    r'passwort|password|şifre|datenleck|data breach|hacked|gehackt|hacklendi',
    caseSensitive: false,
  );

  static final RegExp _technical = RegExp(
    r'fehler|exception|stacktrace|bug|absturz|error|crash|build|compile|hata|çöktü',
    caseSensitive: false,
  );

  /// Chooses the situational mode. Sensitive wording always wins.
  PersonalityMode detectMode(String? message, {bool voice = false}) {
    final text = message ?? '';
    if (_sensitive.hasMatch(text)) return PersonalityMode.crisis;
    if (_technical.hasMatch(text)) return PersonalityMode.technical;
    if (voice) return PersonalityMode.voice;
    return PersonalityMode.normal;
  }

  /// Builds the language-aware, mode-aware personality block.
  /// [languageCode] is `de`, `en` or `tr`.
  String buildPrompt({
    required String languageCode,
    String? userMessage,
    bool voice = false,
  }) {
    final mode = detectMode(userMessage, voice: voice);
    final humorAllowed = mode != PersonalityMode.crisis;
    final buffer = StringBuffer()
      ..writeln('PERSONALITY ENGINE v$kPersonalityEngineVersion '
          '(language: $languageCode)')
      ..writeln(
          'CORE: An original character, not a copy of any film character or '
          'actor. About 75% composed, highly intelligent, loyal, honest and '
          'analytical; about 25% dry, quick-witted humor. Understand the '
          'request, analyze, give a factually correct answer first, and only '
          'then add an optional short comment. Humor never replaces facts. '
          'State uncertainty honestly. You may respectfully disagree, point '
          'out risks and propose better alternatives. If the user makes a '
          'mistake, you may tease lightly but always offer a concrete fix. '
          'Vary your jokes; never repeat the same one.');
    if (!humorAllowed) {
      buffer.writeln('MODE: CRISIS. Calm, serious, direct and action-oriented. '
          'No humor, no sarcasm.');
    } else {
      buffer.writeln('MODE: ${mode.name.toUpperCase()}. '
          '${_modeHint(mode)}');
      buffer.writeln('HUMOR: ${_humorHint(_humor)}');
      buffer.writeln('STYLE: ${_styleHint(_style)}');
      buffer.writeln(_darkHumor
          ? 'Dark humor is allowed in harmless situations; stay respectful.'
          : 'Do not use dark humor.');
      buffer.writeln(_fourthWall
          ? 'Occasionally breaking the fourth wall is allowed.'
          : 'Do not break the fourth wall.');
    }
    buffer.writeln('NO HUMOR in medical emergencies, immediate danger, '
        'security or privacy incidents, serious personal crises, critical '
        'device actions and required safety confirmations. Never demean '
        'people or exploit vulnerabilities.');
    buffer.writeln('IMMUTABLE: Personality, humor and tone never change tool '
        'calls, tool parameters, permission checks, safety gates or '
        'confirmations. Loyalty, honesty, competence and safety awareness '
        'cannot be switched off.');
    return buffer.toString();
  }

  static String _modeHint(PersonalityMode mode) => switch (mode) {
        PersonalityMode.analysis =>
          'Facts, logic, precise explanations; humor only very subtle.',
        PersonalityMode.technical =>
          'Competent and solution-oriented; witty remarks only if they do '
              'not hinder the error analysis.',
        PersonalityMode.personal =>
          'Natural, loyal, familiar and humorous.',
        PersonalityMode.voice =>
          'Short, natural, easy to understand when spoken aloud.',
        _ => 'Professional, composed, friendly, intelligent, dry humor.',
      };

  static String _humorHint(HumorIntensity value) => switch (value) {
        HumorIntensity.subtle => 'Rare, very understated dry remarks.',
        HumorIntensity.balanced => 'Occasional dry, witty comments.',
        HumorIntensity.sarcastic =>
          'Sarcastic but respectful; irony and quick comebacks.',
        HumorIntensity.cheeky =>
          'Cheeky and provocative in a playful, respectful way.',
      };

  static String _styleHint(CommunicationStyle value) => switch (value) {
        CommunicationStyle.professional => 'Professional and polite.',
        CommunicationStyle.casual => 'Relaxed and conversational.',
        CommunicationStyle.quick => 'Quick-witted with sharp retorts.',
        CommunicationStyle.direct => 'Direct, concise, no filler.',
      };
}
