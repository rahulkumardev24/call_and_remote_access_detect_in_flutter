
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:device_safety_info/device_safety_info.dart';
import 'package:permission_handler/permission_handler.dart';

import 'security_event.dart';
import 'native_security_service.dart';

class DeviceSecurityMonitor {
  DeviceSecurityMonitor._();

  static final DeviceSecurityMonitor instance =
  DeviceSecurityMonitor._();

  final _controller =
  StreamController<SecurityEvent>.broadcast();

  final _native = NativeSecurityService();

  Stream<SecurityEvent> get events => _controller.stream;

  StreamSubscription? _callSubscription;
  StreamSubscription? _threatSubscription;
  StreamSubscription? _nativeSubscription;

  bool _started = false;

  void _emit({
    required SecurityEventType type,
    required SecurityLevel level,
    required String title,
    required String message,
    required bool detected,
    required String source,
  }) {
    if (_controller.isClosed) return;

    _controller.add(SecurityEvent(
      type: type,
      level: level,
      title: title,
      message: message,
      timestamp: DateTime.now(),
      detected: detected,
      source: source,
    ));
  }

  Future<void> start() async {
    if (_started) return;
    _started = true;

    // Android phone-state permission.
    if (defaultTargetPlatform == TargetPlatform.android) {
      final permission = await Permission.phone.request();

      if (!permission.isGranted) {
        _emit(
          type: SecurityEventType.call,
          level: SecurityLevel.info,
          title: 'Call permission unavailable',
          message: 'SIM call monitoring permission was not granted.',
          detected: false,
          source: 'permission',
        );
      }
    }

    await _runSecurityChecks();

    // Real-time call monitoring (SIM + VoIP).
    _callSubscription = DeviceSafetyInfo.onCallActivityChanged.listen(
      (event) {
        if (event.state == CallActivityState.started) {
          _emit(
            type: SecurityEventType.call,
            level: SecurityLevel.warning,
            title: 'Possible active call',
            message: 'A phone or supported VoIP call is active.',
            detected: true,
            source: 'device_safety_info',
          );
        } else {
          _emit(
            type: SecurityEventType.call,
            level: SecurityLevel.info,
            title: 'Call ended',
            message: 'No active call was reported.',
            detected: false,
            source: 'device_safety_info',
          );
        }
      },
      onError: (Object e) => debugPrint('Call activity stream error: $e'),
    );

    // Overlay / tapjacking attacks (Android only; throws on iOS).
    if (defaultTargetPlatform == TargetPlatform.android) {
      _threatSubscription = DeviceSafetyInfo.onOverlayAttackDetected.listen(
        (_) {
          _emit(
            type: SecurityEventType.deviceSecurity,
            level: SecurityLevel.high,
            title: 'Overlay attack detected',
            message: 'Another app is drawing over this screen.',
            detected: true,
            source: 'device_safety_info',
          );
        },
        onError: (Object e) => debugPrint('Overlay stream error: $e'),
      );
    }

    // Native Android / iOS events.
    _nativeSubscription = _native.events.listen(
      (event) {
        if (!_controller.isClosed) {
          _controller.add(event);
        }
      },
      onError: (Object e) => debugPrint('Native event stream error: $e'),
    );

    // Check the current call state once.
    final active = await DeviceSafetyInfo.isCallActive;

    _emit(
      type: SecurityEventType.call,
      level: active ? SecurityLevel.warning : SecurityLevel.info,
      title: active ? 'Call already active' : 'No active call',
      message: active
          ? 'A call was active when monitoring started.'
          : 'No phone or VoIP call is in progress.',
      detected: active,
      source: 'device_safety_info',
    );
  }

  /// Known remote-support / screen-sharing apps. Each one must also be
  /// declared in `<queries>` in AndroidManifest.xml, or Android 11+ hides it.
  static const List<String> remoteAccessPackages = [
    'com.anydesk.anydeskandroid',
    'com.teamviewer.teamviewer.market.mobile',
    'com.teamviewer.quicksupport.market',
    'com.teamviewer.host.market',
    'com.rsupport.mvagent',
    'com.airdroid.android.remotesupport',
    'com.sand.airdroid',
    'com.sand.airdroidbiz',
    'com.splashtop.remote.pad.v2',
    'com.splashtop.sos',
    'com.realvnc.viewer.android',
    'com.microsoft.rdc.androidx',
    'com.google.chromeremotedesktop',
    'com.zoho.assist.agent',
    'com.rustdesk.rustdesk',
  ];

  bool get _isAndroid => defaultTargetPlatform == TargetPlatform.android;

  Future<void> _runSecurityChecks() async {
    // Remote access apps (Android only).
    if (_isAndroid) {
      final remote =
          await MalwarePackageDetector.scanKnownMalware(remoteAccessPackages);
      _emit(
        type: SecurityEventType.remoteAccess,
        level: remote.isEmpty ? SecurityLevel.info : SecurityLevel.warning,
        title: remote.isEmpty
            ? 'No remote access apps'
            : 'Remote access app detected',
        message: remote.isEmpty
            ? 'None of the known remote-support apps are installed.'
            : 'Installed: ${remote.join(', ')}',
        detected: remote.isNotEmpty,
        source: 'device_safety_info',
      );

      // Accessibility services (Android only).
      final accessibility =
          await DeviceSafetyInfo.enabledAccessibilityServices;
      _emit(
        type: SecurityEventType.accessibility,
        level:
            accessibility.isEmpty ? SecurityLevel.info : SecurityLevel.warning,
        title: accessibility.isEmpty
            ? 'No accessibility services'
            : 'Accessibility service enabled',
        message: accessibility.isEmpty
            ? 'No accessibility service can read or control the screen.'
            : accessibility.join(', '),
        detected: accessibility.isNotEmpty,
        source: 'device_safety_info',
      );
    } else {
      _emit(
        type: SecurityEventType.remoteAccess,
        level: SecurityLevel.info,
        title: 'Not available on iOS',
        message: 'iOS does not allow checking for other installed apps.',
        detected: false,
        source: 'platform',
      );
      _emit(
        type: SecurityEventType.accessibility,
        level: SecurityLevel.info,
        title: 'Not available on iOS',
        message: 'iOS does not expose enabled accessibility services.',
        detected: false,
        source: 'platform',
      );
    }

    // Root / jailbreak and hooking frameworks.
    final rooted = await DeviceSafetyInfo.isRootedDevice;
    final hooked = await DeviceSafetyInfo.isHooked;

    if (rooted) {
      _emit(
        type: SecurityEventType.deviceSecurity,
        level: SecurityLevel.high,
        title: 'Rooted / jailbroken device',
        message: 'This device appears to be rooted or jailbroken.',
        detected: true,
        source: 'device_safety_info',
      );
    }

    if (hooked) {
      _emit(
        type: SecurityEventType.deviceSecurity,
        level: SecurityLevel.high,
        title: 'Hooking framework detected',
        message: 'A hooking framework such as Frida or Xposed was detected.',
        detected: true,
        source: 'device_safety_info',
      );
    }

    if (!rooted && !hooked) {
      _emit(
        type: SecurityEventType.deviceSecurity,
        level: SecurityLevel.info,
        title: 'Device integrity OK',
        message: 'No root, jailbreak or hooking framework found.',
        detected: false,
        source: 'device_safety_info',
      );
    }
  }

  Future<void> refresh() async {
    await _runSecurityChecks();
  }

  Future<void> stop() async {
    if (!_started) return;

    await _callSubscription?.cancel();
    await _threatSubscription?.cancel();
    await _nativeSubscription?.cancel();

    _callSubscription = null;
    _threatSubscription = null;
    _nativeSubscription = null;

    _started = false;
  }

  Future<void> dispose() async {
    await stop();
    await _controller.close();
  }
}
