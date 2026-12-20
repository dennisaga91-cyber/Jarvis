import 'package:flutter_test/flutter_test.dart';
import 'package:private_agent/services/screen_automation_service.dart';

void main() {
  test('keeps installed, enabled and connected accessibility states distinct',
      () {
    final status = AccessibilityServiceStatus.fromMap({
      'registered': true,
      'enabled': true,
      'connected': false,
      'serviceName': 'J.A.R.V.I.S. Bildschirmsteuerung',
      'checkedAt': 1797790000000,
    });

    expect(status.registered, isTrue);
    expect(status.enabled, isTrue);
    expect(status.connected, isFalse);
    expect(status.serviceName, 'J.A.R.V.I.S. Bildschirmsteuerung');
    expect(status.checkedAt, isNotNull);
  });
}
