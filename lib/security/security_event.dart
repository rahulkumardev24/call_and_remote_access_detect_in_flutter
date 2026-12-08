
enum SecurityEventType {
  call,
  remoteAccess,
  accessibility,
  screenCapture,
  screenshot,
  deviceSecurity,
}

enum SecurityLevel {
  info,
  warning,
  high,
}

class SecurityEvent {
  final SecurityEventType type;
  final SecurityLevel level;
  final String title;
  final String message;
  final DateTime timestamp;
  final bool detected;
  final String source;

  const SecurityEvent({
    required this.type,
    required this.level,
    required this.title,
    required this.message,
    required this.timestamp,
    required this.detected,
    required this.source,
  });

  Map<String, dynamic> toJson() => {
    'type': type.name,
    'level': level.name,
    'title': title,
    'message': message,
    'timestamp': timestamp.toIso8601String(),
    'detected': detected,
    'source': source,
  };

  factory SecurityEvent.fromNative(Map<dynamic, dynamic> map) {
    return SecurityEvent(
      type: SecurityEventType.values.firstWhere(
            (e) => e.name == map['type'],
        orElse: () => SecurityEventType.deviceSecurity,
      ),
      level: SecurityLevel.values.firstWhere(
            (e) => e.name == map['level'],
        orElse: () => SecurityLevel.info,
      ),
      title: map['title']?.toString() ?? 'Security event',
      message: map['message']?.toString() ?? '',
      timestamp: DateTime.now(),
      detected: map['detected'] == true,
      source: map['source']?.toString() ?? 'native',
    );
  }
}
