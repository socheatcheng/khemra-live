import 'package:flutter/foundation.dart';

import '../models/debug_log_entry.dart';

class DebugLogStore extends ChangeNotifier {
  static const int _maxEntries = 200;

  final List<DebugLogEntry> _entries = [];

  List<DebugLogEntry> get entries => List.unmodifiable(_entries);

  void add({
    required DebugLogCategory category,
    required String title,
    String? detail,
    int? statusCode,
  }) {
    _entries.insert(
      0,
      DebugLogEntry(
        timestamp: DateTime.now(),
        category: category,
        title: title,
        detail: detail,
        statusCode: statusCode,
      ),
    );
    if (_entries.length > _maxEntries) {
      _entries.removeRange(_maxEntries, _entries.length);
    }
    notifyListeners();
  }

  void http(String method, String path, int statusCode, {String? detail}) {
    add(
      category: statusCode >= 400
          ? DebugLogCategory.error
          : DebugLogCategory.http,
      title: '$method $path -> $statusCode',
      detail: detail,
      statusCode: statusCode,
    );
  }

  void livekit(String event, {String? detail}) {
    add(category: DebugLogCategory.livekit, title: event, detail: detail);
  }

  void transcription(String title, {String? detail}) {
    add(category: DebugLogCategory.transcription, title: title, detail: detail);
  }

  void error(String title, {String? detail, int? statusCode}) {
    add(
      category: DebugLogCategory.error,
      title: title,
      detail: detail,
      statusCode: statusCode,
    );
  }

  void info(String title, {String? detail}) {
    add(category: DebugLogCategory.info, title: title, detail: detail);
  }

  void clear() {
    _entries.clear();
    notifyListeners();
  }
}
