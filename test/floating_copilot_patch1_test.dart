import 'package:flutter_test/flutter_test.dart';
import 'package:private_agent/services/floating_copilot_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('failed overlay activation stays inactive and reports the error',
      () async {
    final service = FloatingCopilotService.forTesting(
      permissionGranted: () async => true,
      requestPermission: () async => null,
      showOverlay: () async => throw StateError('Overlay launch failed'),
      overlayIsActive: () async => true,
    );
    addTearDown(service.dispose);

    final activated = await service.activateOverlay();

    expect(activated, isFalse);
    expect(service.isActive, isFalse);
    expect(service.lastError, contains('Overlay launch failed'));
  });
}
