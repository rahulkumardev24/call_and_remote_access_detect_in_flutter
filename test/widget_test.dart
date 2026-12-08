import 'package:flutter_test/flutter_test.dart';

import 'package:call_and_remote_access_detect/security/security_event.dart';

void main() {
  test('SecurityEvent.fromNative parses a native warning', () {
    final event = SecurityEvent.fromNative({
      'type': 'screenshot',
      'level': 'warning',
      'title': 'Screenshot taken',
      'message': 'A screenshot was captured.',
      'detected': true,
      'source': 'native',
    });

    expect(event.type, SecurityEventType.screenshot);
    expect(event.level, SecurityLevel.warning);
    expect(event.detected, isTrue);
  });
}
