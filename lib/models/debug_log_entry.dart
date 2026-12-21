enum DebugLogCategory {
  http,
  livekit,
  transcription,
  error,
  info,
}

class DebugLogEntry {
  DebugLogEntry({
    required this.timestamp,
    required this.category,
    required this.title,
    this.detail,
    this.statusCode,
  });

  final DateTime timestamp;
  final DebugLogCategory category;
  final String title;
  final String? detail;
  final int? statusCode;

  String get formattedTime {
    final hh = timestamp.hour.toString().padLeft(2, '0');
    final mm = timestamp.minute.toString().padLeft(2, '0');
    final ss = timestamp.second.toString().padLeft(2, '0');
    return '$hh:$mm:$ss';
  }
}
