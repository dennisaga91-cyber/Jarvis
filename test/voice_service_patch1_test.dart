import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:private_agent/services/settings_service.dart';
import 'package:private_agent/services/voice_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('jarvis_test/speech');
  late VoiceService service;
  var startCalls = 0;
  var permission = PermissionStatus.granted;
  Object? startError;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    SettingsService.instance.resetForTests();
    await SettingsService.instance.init();
    startCalls = 0;
    permission = PermissionStatus.granted;
    startError = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case 'isAvailable':
          return true;
        case 'startListening':
          startCalls++;
          if (startError != null) throw startError!;
          return true;
        case 'stopListening':
          return true;
        default:
          throw MissingPluginException('Unexpected speech method: ${call.method}');
      }
    });
    service = VoiceService.forTesting(
      nativeSpeechChannel: channel,
      requestMicPermission: () async => permission,
      checkMicPermission: () async => permission,
    );
  });

  tearDown(() {
    service.disposeForTesting();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('does not start native speech when microphone permission is denied',
      () async {
    permission = PermissionStatus.denied;

    final started = await service.startListening(
      onResult: (_, __, ___) {},
      manual: true,
    );

    expect(started, isFalse);
    expect(startCalls, 0);
    expect(service.state.value, VoiceServiceState.permissionRequired);
  });

  test('reports native start failures instead of claiming listening', () async {
    startError = PlatformException(
      code: 'START_FAILED',
      message: 'Recognizer could not start',
    );

    final started = await service.startListening(
      onResult: (_, __, ___) {},
      manual: true,
    );

    expect(started, isFalse);
    expect(service.isListening, isFalse);
    expect(service.state.value, VoiceServiceState.error);
  });
}
