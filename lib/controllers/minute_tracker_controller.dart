import 'package:flutter/foundation.dart';

import '../models/minute_tracker_models.dart';
import '../services/api_exceptions.dart';
import '../services/debug_log_store.dart';
import '../services/khemra_api_client.dart';

enum MeetingUploadStage {
  idle,
  requestingUrl,
  uploadingToS3,
  confirmingUpload,
  completed,
  failed,
}

class MinuteTrackerController extends ChangeNotifier {
  MinuteTrackerController({
    required this._api,
    required this._debugLog,
  });

  static const List<String> defaultStatusCodes = [
    'ALL',
    'UPLOADING',
    'QUEUED',
    'PROCESSING',
    'COMPLETED',
    'FAILED',
  ];

  static const int _pageSize = 20;

  final KhemraApiClient _api;
  final DebugLogStore _debugLog;

  final List<MeetingSummary> _meetings = [];
  final List<MeetingStatusItem> _meetingStatuses = [];
  final List<AiProcessingJobStatusItem> _jobStatuses = [];
  final Set<int> _retryingIds = {};
  final Set<int> _deletingIds = {};

  int _totalCount = 0;
  bool _hasMore = false;
  bool _isLoading = false;
  bool _isLoadingMore = false;
  String _selectedStatusCode = 'ALL';
  String _searchQuery = '';
  String? _errorMessage;

  MeetingUploadStage _uploadStage = MeetingUploadStage.idle;
  String? _uploadError;
  int? _lastUploadedMeetingId;

  KhemraApiClient get api => _api;
  DebugLogStore get debugLog => _debugLog;

  List<MeetingSummary> get meetings => List.unmodifiable(_meetings);
  List<MeetingStatusItem> get meetingStatuses =>
      List.unmodifiable(_meetingStatuses);
  List<AiProcessingJobStatusItem> get jobStatuses =>
      List.unmodifiable(_jobStatuses);
  int get totalCount => _totalCount;
  bool get hasMore => _hasMore;
  bool get isLoading => _isLoading;
  bool get isLoadingMore => _isLoadingMore;
  String get selectedStatusCode => _selectedStatusCode;
  String get searchQuery => _searchQuery;
  String? get errorMessage => _errorMessage;

  MeetingUploadStage get uploadStage => _uploadStage;
  bool get isUploading =>
      _uploadStage == MeetingUploadStage.requestingUrl ||
      _uploadStage == MeetingUploadStage.uploadingToS3 ||
      _uploadStage == MeetingUploadStage.confirmingUpload;
  String? get uploadError => _uploadError;
  int? get lastUploadedMeetingId => _lastUploadedMeetingId;

  bool isRetrying(int meetingId) => _retryingIds.contains(meetingId);
  bool isDeleting(int meetingId) => _deletingIds.contains(meetingId);

  String localizedStatusLabel(String code) {
    if (code == 'ALL') return 'All';
    for (final item in _meetingStatuses) {
      if (item.code == code && item.name.isNotEmpty) {
        return item.name;
      }
    }
    return code;
  }

  Future<void> loadReferenceStatuses({required String languageCode}) async {
    try {
      final results = await Future.wait([
        _api.listMeetingStatuses(languageCode: languageCode),
        _api.listAiProcessingJobStatuses(languageCode: languageCode),
      ]);
      _meetingStatuses
        ..clear()
        ..addAll(results[0] as List<MeetingStatusItem>);
      _jobStatuses
        ..clear()
        ..addAll(results[1] as List<AiProcessingJobStatusItem>);
      notifyListeners();
    } catch (e) {
      _debugLog.error(
        'Failed loading AI Minute Tracker status lists',
        detail: '$e',
      );
    }
  }

  Future<void> loadInitial({
    required String languageCode,
    bool loadStatuses = false,
  }) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    if (loadStatuses || _meetingStatuses.isEmpty) {
      // Load status references in parallel without blocking the list if it fails
      loadReferenceStatuses(languageCode: languageCode);
    }

    try {
      final response = await _api.listMeetings(
        limit: _pageSize,
        offset: 0,
        meetingStatusCode: _selectedStatusCode,
        search: _searchQuery,
        languageCode: languageCode,
      );
      _meetings
        ..clear()
        ..addAll(response.results);
      _totalCount = response.count;
      _hasMore = response.hasMore || _meetings.length < _totalCount;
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
      final response = await _api.listMeetings(
        limit: _pageSize,
        offset: _meetings.length,
        meetingStatusCode: _selectedStatusCode,
        search: _searchQuery,
        languageCode: languageCode,
      );
      _meetings.addAll(response.results);
      _totalCount = response.count;
      _hasMore = response.hasMore || _meetings.length < _totalCount;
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
    String statusCode, {
    required String languageCode,
  }) async {
    if (_selectedStatusCode == statusCode) return;
    _selectedStatusCode = statusCode;
    await loadInitial(languageCode: languageCode);
  }

  Future<void> setSearchQuery(
    String query, {
    required String languageCode,
  }) async {
    final trimmed = query.trim();
    if (_searchQuery == trimmed) return;
    _searchQuery = trimmed;
    await loadInitial(languageCode: languageCode);
  }

  void resetUploadState() {
    _uploadStage = MeetingUploadStage.idle;
    _uploadError = null;
    notifyListeners();
  }

  /// Runs the complete 3-step upload & AI queue pipeline:
  /// 1. `POST /api/v19/public/meeting/request-upload-url`
  /// 2. Direct `HTTP PUT <upload_url>` to S3 (NO JWT, exact Content-Type)
  /// 3. `POST /api/v19/public/meeting/confirm-upload` with `duration_seconds` & `waveform_peaks`
  ///
  /// Returns the created `meetingId` on success, or `null` if validation/upload failed.
  Future<int?> uploadAndQueueMeeting({
    required String title,
    required Uint8List audioBytes,
    required String audioMimeType,
    required int durationSeconds,
    List<int>? waveformPeaks,
    required String languageCode,
    String? outputLanguage,
  }) async {
    final cleanTitle = title.trim();
    if (cleanTitle.isEmpty) {
      _uploadStage = MeetingUploadStage.failed;
      _uploadError = 'Meeting title is required.';
      notifyListeners();
      return null;
    }
    if (cleanTitle.length > 255) {
      _uploadStage = MeetingUploadStage.failed;
      _uploadError = 'Meeting title must be 255 characters or fewer.';
      notifyListeners();
      return null;
    }
    if (!MinuteAudioRules.isMimeTypeAllowed(audioMimeType)) {
      _uploadStage = MeetingUploadStage.failed;
      _uploadError = 'Unsupported audio MIME type: $audioMimeType.';
      notifyListeners();
      return null;
    }
    if (audioBytes.isEmpty) {
      _uploadStage = MeetingUploadStage.failed;
      _uploadError = 'Audio file is empty.';
      notifyListeners();
      return null;
    }
    if (audioBytes.length > MinuteAudioRules.maxFileSizeBytes) {
      _uploadStage = MeetingUploadStage.failed;
      _uploadError =
          'Audio exceeds 500 MB limit (${MinuteAudioRules.formatBytes(audioBytes.length)}).';
      notifyListeners();
      return null;
    }

    _uploadError = null;
    _lastUploadedMeetingId = null;

    try {
      // Step 1: Request pre-signed S3 upload URL
      _uploadStage = MeetingUploadStage.requestingUrl;
      notifyListeners();

      final reqRes = await _api.requestMeetingUploadUrl(
        title: cleanTitle,
        audioMimeType: audioMimeType,
        audioFileSizeBytes: audioBytes.length,
      );
      _lastUploadedMeetingId = reqRes.meetingId;
      _debugLog.info(
        'Requested S3 upload URL for meeting #${reqRes.meetingId}',
        detail:
            'mime=${reqRes.audioMimeType}, expiresIn=${reqRes.expiresIn}s',
      );

      // Step 2: Direct HTTP PUT to S3 (exact Content-Type, NO Authorization header)
      _uploadStage = MeetingUploadStage.uploadingToS3;
      notifyListeners();

      await _api.uploadAudioToPresignedUrl(
        uploadUrl: reqRes.uploadUrl,
        audioBytes: audioBytes,
        audioMimeType: reqRes.audioMimeType,
      );

      // Step 3: Confirm upload & queue AI processing
      _uploadStage = MeetingUploadStage.confirmingUpload;
      notifyListeners();

      final normalizedPeaks = (waveformPeaks != null && waveformPeaks.isNotEmpty)
          ? MinuteAudioRules.normalizeWaveformPeaks(waveformPeaks)
          : MinuteAudioRules.synthesizeWaveformFromBytes(audioBytes);

      final confirmRes = await _api.confirmMeetingUpload(
        meetingId: reqRes.meetingId,
        title: cleanTitle,
        durationSeconds: durationSeconds < 0 ? 0 : durationSeconds,
        waveformPeaks: normalizedPeaks,
        outputLanguage: outputLanguage,
        languageCode: languageCode,
      );

      _debugLog.info(
        'Confirmed meeting #${confirmRes.meetingId} -> ${confirmRes.statusCode}',
        detail: 'job_id=${confirmRes.jobId}',
      );

      _uploadStage = MeetingUploadStage.completed;
      notifyListeners();

      // Refresh meetings list in background
      await loadInitial(languageCode: languageCode);
      return confirmRes.meetingId;
    } on ApiException catch (e) {
      _uploadStage = MeetingUploadStage.failed;
      _uploadError = e.displayMessage;
      notifyListeners();
      return null;
    } catch (e) {
      _uploadStage = MeetingUploadStage.failed;
      _uploadError = e.toString();
      notifyListeners();
      return null;
    }
  }

  /// Retries a FAILED meeting via `POST /public/meeting/confirm-upload` without re-uploading audio.
  Future<bool> retryMeeting(
    int meetingId, {
    required String languageCode,
  }) async {
    if (_retryingIds.contains(meetingId)) return false;
    _retryingIds.add(meetingId);
    _errorMessage = null;
    notifyListeners();

    try {
      final res = await _api.confirmMeetingUpload(meetingId: meetingId);
      _debugLog.info(
        'Retried meeting #$meetingId -> ${res.statusCode}',
        detail: 'job_id=${res.jobId}',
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
      _retryingIds.remove(meetingId);
      notifyListeners();
    }
  }

  Future<bool> deleteMeeting(int meetingId) async {
    if (_deletingIds.contains(meetingId)) return false;
    _deletingIds.add(meetingId);
    _errorMessage = null;
    notifyListeners();

    try {
      await _api.deleteMeeting(meetingId: meetingId);
      _meetings.removeWhere((m) => m.id == meetingId);
      if (_totalCount > 0) _totalCount--;
      _debugLog.info('Deleted meeting #$meetingId');
      return true;
    } on ApiException catch (e) {
      _errorMessage = e.displayMessage;
      return false;
    } catch (e) {
      _errorMessage = e.toString();
      return false;
    } finally {
      _deletingIds.remove(meetingId);
      notifyListeners();
    }
  }

  void clear() {
    _meetings.clear();
    _meetingStatuses.clear();
    _jobStatuses.clear();
    _totalCount = 0;
    _hasMore = false;
    _selectedStatusCode = 'ALL';
    _searchQuery = '';
    _errorMessage = null;
    _uploadStage = MeetingUploadStage.idle;
    _uploadError = null;
    _lastUploadedMeetingId = null;
    notifyListeners();
  }
}
