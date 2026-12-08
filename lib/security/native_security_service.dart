
import 'dart:async';
import 'package:flutter/services.dart';
import 'security_event.dart';

class NativeSecurityService {
  static const EventChannel _channel =
  EventChannel('device_security/events');

  Stream<SecurityEvent> get events {
    return _channel.receiveBroadcastStream().map((event) {
      return SecurityEvent.fromNative(
        Map<dynamic, dynamic>.from(event),
      );
    });
  }
}
