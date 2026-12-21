import 'package:flutter/foundation.dart';

import '../models/ai_live_models.dart';
import '../services/api_exceptions.dart';
import '../services/debug_log_store.dart';
import '../services/khemra_api_client.dart';

class SessionHistoryController extends ChangeNotifier {
  SessionHistoryController({
    required this._api,
    required this._debugLog,
  });

  static const List<String> statusFilters = [
    'ALL',
    'ACTIVE',
    'PENDING',
    'COMPLETED',
    'FAILED',
    'EXPIRED',
  ];

  static const int _pageSize = 10;

  final KhemraApiClient _api;
  final DebugLogStore _debugLog;

  final List<SessionSummary> _sessions = [];
  final Set<String> _endingSessionCodes = {};

  int _totalCount = 0;
  bool _hasMore = false;
  bool _isLoading = false;
  bool _isLoadingMore = false;
  String _selectedStatus = 'ALL';
  String? _errorMessage;

  List<SessionSummary> get sessions => List.unmodifiable(_sessions);
  int get totalCount => _totalCount;
  bool get hasMore => _hasMore;
  bool get isLoading => _isLoading;
  bool get isLoadingMore => _isLoadingMore;
  String get selectedStatus => _selectedStatus;
  String? get errorMessage => _errorMessage;

  bool isEndingSession(String sessionCode) =>
      _endingSessionCodes.contains(sessionCode);

  Future<void> loadInitial({required String languageCode}) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final response = await _api.listSessions(
        limit: _pageSize,
        offset: 0,
        languageCode: languageCode,
        statusCode: _selectedStatus,
      );
      _sessions
        ..clear()
        ..addAll(response.results);
      _totalCount = response.count;
      _hasMore = response.hasMore || _sessions.length < _totalCount;
    } on ApiException catch (e) {
      _errorMessage = e.displayMessage;
    } catch (e) {
      _errorMessage = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> loadMore({required String languageCode}) async {
    if (_isLoading || _isLoadingMore || !_hasMore) return;

    _isLoadingMore = true;
    notifyListeners();

    try {
      final response = await _api.listSessions(
        limit: _pageSize,
        offset: _sessions.length,
        languageCode: languageCode,
        statusCode: _selectedStatus,
      );
      _sessions.addAll(response.results);
      _totalCount = response.count;
      _hasMore = response.hasMore || _sessions.length < _totalCount;
    } on ApiException catch (e) {
      _errorMessage = e.displayMessage;
    } catch (e) {
      _errorMessage = e.toString();
    } finally {
      _isLoadingMore = false;
      notifyListeners();
    }
  }

  Future<void> setStatusFilter(
    String status, {
    required String languageCode,
  }) async {
    if (_selectedStatus == status) return;
    _selectedStatus = status;
    await loadInitial(languageCode: languageCode);
  }

  Future<bool> endSessionInline(
    String sessionCode, {
    required String languageCode,
  }) async {
    if (_endingSessionCodes.contains(sessionCode)) return false;
    _endingSessionCodes.add(sessionCode);
    _errorMessage = null;
    notifyListeners();

    try {
      final res = await _api.endAiLiveSession(
        sessionCode: sessionCode,
        endReason: 'user_ended',
        languageCode: languageCode,
      );
      _debugLog.info(
        'Ended session from history',
        detail: '${res.sessionCode} -> ${res.status}',
      );
      await loadInitial(languageCode: languageCode);
      return true;
    } on ApiException catch (e) {
      _errorMessage = e.displayMessage;
      return false;
    } catch (e) {
      _errorMessage = e.toString();
      return false;
    } finally {
      _endingSessionCodes.remove(sessionCode);
      notifyListeners();
    }
  }

  Future<SessionDetail> fetchDetail({
    required String sessionCode,
    required String languageCode,
  }) {
    return _api.getSessionDetail(
      sessionCode: sessionCode,
      languageCode: languageCode,
    );
  }

  void clear() {
    _sessions.clear();
    _totalCount = 0;
    _hasMore = false;
    _errorMessage = null;
    notifyListeners();
  }
}
