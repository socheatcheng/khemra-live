import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/ai_live_models.dart';
import '../models/auth_models.dart';
import '../models/minute_tracker_models.dart';
import 'api_exceptions.dart';
import 'debug_log_store.dart';
import 'storage_service.dart';

class KhemraApiClient {
  KhemraApiClient({
    required this._storage,
    required this._debugLog,
    http.Client? httpClient,
    this._onSessionExpired,
  }) : _http = httpClient ?? http.Client();

  final StorageService _storage;
  final DebugLogStore _debugLog;
  final http.Client _http;
  VoidCallback? _onSessionExpired;

  static const Duration _timeout = Duration(seconds: 20);
  static const Duration _textMessageTimeout = Duration(seconds: 60);
  static const Duration _uploadTimeout = Duration(minutes: 5);

  void setOnSessionExpired(VoidCallback? callback) {
    _onSessionExpired = callback;
  }

  String get baseUrl => _storage.baseUrl;

  Uri _buildUri(String path, [Map<String, String>? queryParameters]) {
    final normalizedPath = path.startsWith('/') ? path : '/$path';
    final uri = Uri.parse('$baseUrl$normalizedPath');
    if (queryParameters == null || queryParameters.isEmpty) {
      return uri;
    }
    return uri.replace(queryParameters: queryParameters);
  }

  // ---------------------------------------------------------------------------
  // Health Check
  // ---------------------------------------------------------------------------

  Future<Map<String, dynamic>> checkHealth() async {
    return _sendRequest(
      method: 'GET',
      path: '/health/',
      authenticated: false,
    );
  }

  // ---------------------------------------------------------------------------
  // Authentication (/api/v1/)
  // ---------------------------------------------------------------------------

  Future<SendOtpResponse> sendOtp(String phoneNumber) async {
    final json = await _sendRequest(
      method: 'POST',
      path: '/api/v1/public/send-to-phone',
      authenticated: false,
      body: {'phone_number': phoneNumber.trim()},
    );
    return SendOtpResponse.fromJson(json);
  }

  Future<AuthTokens> verifyOtpAndRegister({
    required String phoneNumber,
    required String pinCode,
    required String fullname,
    String deviceInfo = 'ai-live-test-device-001',
    String modelName = 'Flutter Test Device',
    String? modelOs,
  }) async {
    final resolvedOs =
        modelOs ??
        (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS
            ? 'ios'
            : 'android');
    final json = await _sendRequest(
      method: 'POST',
      path: '/api/v1/public/register-user',
      authenticated: false,
      body: {
        'phone_number': phoneNumber.trim(),
        'pin_code': pinCode.trim(),
        'fullname': fullname.trim().isEmpty
            ? 'AI Live Tester'
            : fullname.trim(),
        'device_info': deviceInfo,
        'model_name': modelName,
        'model_os': resolvedOs,
      },
    );
    return AuthTokens.fromJson(json);
  }

  Future<AuthTokens> adminLogin({
    required String username,
    required String password,
  }) async {
    final json = await _sendRequest(
      method: 'POST',
      path: '/api/v1/auth/login',
      authenticated: false,
      body: {
        'username': username.trim(),
        'password': password,
      },
    );
    return AuthTokens.fromJson(json);
  }

  Future<UserProfile> getMyProfile({String languageCode = 'EN'}) async {
    final json = await _sendRequest(
      method: 'GET',
      path: '/api/v1/public/user/my-profile',
      queryParameters: {'language_code': languageCode},
      authenticated: true,
    );
    return UserProfile.fromJson(json);
  }

  Future<String?> refreshAccessToken() async {
    final refresh = _storage.refreshToken;
    if (refresh == null || refresh.isEmpty) {
      return null;
    }

    try {
      final json = await _sendRequest(
        method: 'POST',
        path: '/api/v1/auth/token/refresh/',
        authenticated: false,
        allowRetryRefresh: false,
        body: {'refresh': refresh},
      );
      final newAccess = json['access']?.toString();
      if (newAccess != null && newAccess.isNotEmpty) {
        await _storage.updateAccessToken(newAccess);
        return newAccess;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<void> logout() async {
    final refresh = _storage.refreshToken ?? '';
    await _sendRequest(
      method: 'POST',
      path: '/api/v1/auth/logout',
      authenticated: true,
      allowRetryRefresh: false,
      body: {'refresh_token': refresh},
    );
  }

  // ---------------------------------------------------------------------------
  // AI Live Session (/api/v18/public/ai-live-session/)
  // ---------------------------------------------------------------------------

  Future<StartSessionResponse> startAiLiveSession({
    required String languageCode,
    int? ecomShopChanelId,
  }) async {
    final payload = <String, dynamic>{
      'language_code': languageCode == 'EN' ? 'EN' : 'KH',
    };
    if (ecomShopChanelId != null && ecomShopChanelId >= 1) {
      payload['ecom_shop_chanel_id'] = ecomShopChanelId;
    }

    final json = await _sendRequest(
      method: 'POST',
      path: '/api/v18/public/ai-live-session/add',
      authenticated: true,
      body: payload,
    );
    return StartSessionResponse.fromJson(json);
  }

  Future<StartSessionResponse> continueAiLiveSession({
    required String sessionCode,
    String? languageCode,
    int? ecomShopChanelId,
  }) async {
    final payload = <String, dynamic>{
      'session_code': sessionCode.trim(),
    };
    if (languageCode != null && languageCode.isNotEmpty) {
      payload['language_code'] = languageCode == 'EN' ? 'EN' : 'KH';
    }
    if (ecomShopChanelId != null && ecomShopChanelId >= 1) {
      payload['ecom_shop_chanel_id'] = ecomShopChanelId;
    }

    final json = await _sendRequest(
      method: 'POST',
      path: '/api/v18/public/ai-live-session/continue',
      authenticated: true,
      body: payload,
    );
    return StartSessionResponse.fromJson(json);
  }

  Future<SendTextMessageResponse> sendAiLiveTextMessage({
    required String message,
    String? sessionCode,
    String? languageCode,
    int? ecomShopChanelId,
  }) async {
    final payload = <String, dynamic>{
      'message': message,
    };
    if (sessionCode != null && sessionCode.trim().isNotEmpty) {
      payload['session_code'] = sessionCode.trim();
    }
    if (languageCode != null && languageCode.isNotEmpty) {
      payload['language_code'] = languageCode == 'EN' ? 'EN' : 'KH';
    }
    if (ecomShopChanelId != null && ecomShopChanelId >= 1) {
      payload['ecom_shop_chanel_id'] = ecomShopChanelId;
    }

    final json = await _sendRequest(
      method: 'POST',
      path: '/api/v18/public/ai-live-session/message',
      authenticated: true,
      body: payload,
      timeout: _textMessageTimeout,
    );
    return SendTextMessageResponse.fromJson(json);
  }

  Future<EndSessionResponse> endAiLiveSession({
    required String sessionCode,
    String endReason = 'user_ended',
    String? languageCode,
  }) async {
    final query = <String, String>{};
    if (languageCode != null && languageCode.isNotEmpty) {
      query['language_code'] = languageCode;
    }

    final json = await _sendRequest(
      method: 'POST',
      path: '/api/v18/public/ai-live-session/end',
      queryParameters: query.isEmpty ? null : query,
      authenticated: true,
      body: {
        'session_code': sessionCode,
        'end_reason': endReason,
      },
    );
    return EndSessionResponse.fromJson(json);
  }

  Future<SessionListResponse> listSessions({
    int limit = 10,
    int offset = 0,
    String? languageCode,
    String? statusCode,
  }) async {
    final query = <String, String>{
      'limit': limit.toString(),
      'offset': offset.toString(),
    };
    if (languageCode != null && languageCode.isNotEmpty) {
      query['language_code'] = languageCode;
    }
    if (statusCode != null && statusCode.isNotEmpty && statusCode != 'ALL') {
      query['status_code'] = statusCode;
    }

    final json = await _sendRequest(
      method: 'GET',
      path: '/api/v18/public/ai-live-session/get-list',
      queryParameters: query,
      authenticated: true,
    );
    return SessionListResponse.fromJson(json);
  }

  Future<SessionDetail> getSessionDetail({
    required String sessionCode,
    String? languageCode,
  }) async {
    final query = <String, String>{
      'session_code': sessionCode,
    };
    if (languageCode != null && languageCode.isNotEmpty) {
      query['language_code'] = languageCode;
    }

    final json = await _sendRequest(
      method: 'GET',
      path: '/api/v18/public/ai-live-session/get-detail',
      queryParameters: query,
      authenticated: true,
    );
    return SessionDetail.fromJson(json);
  }

  // ---------------------------------------------------------------------------
  // AI Minute Tracker (/api/v19/public/...)
  // ---------------------------------------------------------------------------

  // A. Status Reference Lists

  Future<List<MeetingStatusItem>> listMeetingStatuses({
    String? languageCode,
  }) async {
    final query = <String, String>{};
    if (languageCode != null && languageCode.isNotEmpty) {
      query['language_code'] = languageCode;
    }
    final json = await _sendRequest(
      method: 'GET',
      path: '/api/v19/public/meeting-status/get-list',
      queryParameters: query.isEmpty ? null : query,
      authenticated: true,
    );
    return MeetingStatusItem.listFromEnvelope(json);
  }

  Future<List<AiProcessingJobStatusItem>> listAiProcessingJobStatuses({
    String? languageCode,
  }) async {
    final query = <String, String>{};
    if (languageCode != null && languageCode.isNotEmpty) {
      query['language_code'] = languageCode;
    }
    final json = await _sendRequest(
      method: 'GET',
      path: '/api/v19/public/ai-processing-job-status/get-list',
      queryParameters: query.isEmpty ? null : query,
      authenticated: true,
    );
    return AiProcessingJobStatusItem.listFromEnvelope(json);
  }

  // B. Audio Upload & Meeting Lifecycle

  Future<RequestUploadUrlResponse> requestMeetingUploadUrl({
    required String title,
    String audioMimeType = 'audio/mp4',
    int audioFileSizeBytes = 0,
  }) async {
    final json = await _sendRequest(
      method: 'POST',
      path: '/api/v19/public/meeting/request-upload-url',
      authenticated: true,
      body: {
        'title': title.trim(),
        'audio_mime_type': audioMimeType,
        'audio_file_size_bytes': audioFileSizeBytes,
      },
    );
    return RequestUploadUrlResponse.fromEnvelope(json);
  }

  /// Step 2: Direct HTTP PUT to pre-signed S3 `upload_url`.
  ///
  /// IMPORTANT: Does NOT send Khemra `Authorization` header, and sends the
  /// exact `Content-Type` matching `audio_mime_type` so the S3 signature matches.
  Future<void> uploadAudioToPresignedUrl({
    required String uploadUrl,
    required Uint8List audioBytes,
    required String audioMimeType,
  }) async {
    final uri = Uri.parse(uploadUrl);
    final sanitizedPath = uri.path;
    final stopwatch = Stopwatch()..start();
    http.Response response;
    try {
      response = await _http
          .put(
            uri,
            headers: {
              'Content-Type': audioMimeType,
            },
            body: audioBytes,
          )
          .timeout(_uploadTimeout);
    } on TimeoutException {
      _debugLog.error('PUT S3 $sanitizedPath timed out');
      throw const ApiException(
        statusCode: 0,
        message: 'Audio upload to storage timed out. Please try again.',
      );
    } on SocketException catch (e) {
      _debugLog.error('PUT S3 $sanitizedPath network error', detail: e.message);
      throw ApiException(
        statusCode: 0,
        message: 'Network error uploading audio to storage (${e.message}).',
      );
    } on http.ClientException catch (e) {
      _debugLog.error('PUT S3 $sanitizedPath client error', detail: e.message);
      throw ApiException(
        statusCode: 0,
        message: 'Upload client error: ${e.message}',
      );
    } finally {
      stopwatch.stop();
    }

    _debugLog.http(
      'PUT',
      's3://$sanitizedPath',
      response.statusCode,
      detail:
          '${stopwatch.elapsedMilliseconds}ms • ${MinuteAudioRules.formatBytes(audioBytes.length)} ($audioMimeType)',
    );

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final raw = utf8.decode(response.bodyBytes, allowMalformed: true);
      throw ApiException(
        statusCode: response.statusCode,
        devcode: 'S3Upload${response.statusCode}',
        message:
            'S3 audio upload failed (HTTP ${response.statusCode}). Verify Content-Type matches audio_mime_type.',
        rawBody: raw,
      );
    }
  }

  /// Step 3 & Retry: Confirm S3 upload or retry a FAILED meeting.
  Future<ConfirmUploadResponse> confirmMeetingUpload({
    required int meetingId,
    String? title,
    int? durationSeconds,
    List<int>? waveformPeaks,
    String? outputLanguage,
    String? languageCode,
  }) async {
    final payload = <String, dynamic>{
      'meeting_id': meetingId,
    };
    if (title != null && title.trim().isNotEmpty) {
      payload['title'] = title.trim();
    }
    if (durationSeconds != null && durationSeconds >= 0) {
      payload['duration_seconds'] = durationSeconds;
    }
    if (waveformPeaks != null) {
      payload['waveform_peaks'] = waveformPeaks;
    }
    if (outputLanguage != null && outputLanguage.trim().isNotEmpty) {
      payload['output_language'] =
          MeetingLanguageInfo.normalizeContentLanguage(outputLanguage);
    }

    final query = <String, String>{};
    if (languageCode != null && languageCode.isNotEmpty) {
      query['language_code'] = languageCode;
    }

    final json = await _sendRequest(
      method: 'POST',
      path: '/api/v19/public/meeting/confirm-upload',
      queryParameters: query.isEmpty ? null : query,
      authenticated: true,
      body: payload,
    );
    return ConfirmUploadResponse.fromEnvelope(json);
  }

  Future<MeetingListResponse> listMeetings({
    int limit = 20,
    int offset = 0,
    String? meetingStatusCode,
    String? search,
    String? languageCode,
  }) async {
    final query = <String, String>{
      'limit': limit.toString(),
      'offset': offset.toString(),
    };
    if (meetingStatusCode != null &&
        meetingStatusCode.isNotEmpty &&
        meetingStatusCode != 'ALL') {
      query['meeting_status_code'] = meetingStatusCode;
    }
    if (search != null && search.trim().isNotEmpty) {
      query['search'] = search.trim();
    }
    if (languageCode != null && languageCode.isNotEmpty) {
      query['language_code'] = languageCode;
    }

    final json = await _sendRequest(
      method: 'GET',
      path: '/api/v19/public/meeting/get-list',
      queryParameters: query,
      authenticated: true,
    );
    return MeetingListResponse.fromJson(json);
  }

  Future<MeetingStatusPollResponse> getMeetingStatus({
    required int meetingId,
    String? languageCode,
  }) async {
    final query = <String, String>{
      'meeting_id': meetingId.toString(),
    };
    if (languageCode != null && languageCode.isNotEmpty) {
      query['language_code'] = languageCode;
    }

    final json = await _sendRequest(
      method: 'GET',
      path: '/api/v19/public/meeting/get-status',
      queryParameters: query,
      authenticated: true,
    );
    return MeetingStatusPollResponse.fromEnvelope(json);
  }

  Future<MeetingDetail> getMeetingDetail({
    required int meetingId,
    String? languageCode,
    String? contentLanguage,
  }) async {
    final query = <String, String>{
      'meeting_id': meetingId.toString(),
    };
    if (languageCode != null && languageCode.isNotEmpty) {
      query['language_code'] = languageCode;
    }
    if (contentLanguage != null && contentLanguage.trim().isNotEmpty) {
      query['content_language'] =
          MeetingLanguageInfo.normalizeContentLanguage(contentLanguage);
    }

    final json = await _sendRequest(
      method: 'GET',
      path: '/api/v19/public/meeting/get-detail',
      queryParameters: query,
      authenticated: true,
    );
    return MeetingDetail.fromEnvelope(json);
  }

  /// Switch / translate AI-generated meeting minutes (`summary`, `tasks`,
  /// `notes`, `next_meeting`) into [targetLanguage] (`KH`, `EN`, `ZH`) with
  /// persistent server-side caching.
  Future<TranslateMeetingResponse> translateMeeting({
    required int meetingId,
    required String targetLanguage,
    String? languageCode,
  }) async {
    final query = <String, String>{};
    if (languageCode != null && languageCode.isNotEmpty) {
      query['language_code'] = languageCode;
    }

    final json = await _sendRequest(
      method: 'POST',
      path: '/api/v19/public/meeting/translate',
      queryParameters: query.isEmpty ? null : query,
      authenticated: true,
      body: {
        'meeting_id': meetingId,
        'target_language': MeetingLanguageInfo.normalizeContentLanguage(
          targetLanguage,
        ),
      },
      timeout: _textMessageTimeout,
    );
    return TranslateMeetingResponse.fromEnvelope(json);
  }

  Future<MeetingDetail> updateMeeting({
    required int meetingId,
    String? title,
    String? summary,
  }) async {
    final payload = <String, dynamic>{
      'meeting_id': meetingId,
    };
    if (title != null) {
      payload['title'] = title.trim();
    }
    if (summary != null) {
      payload['summary'] = summary.trim();
    }

    final json = await _sendRequest(
      method: 'PUT',
      path: '/api/v19/public/meeting/update',
      authenticated: true,
      body: payload,
    );
    return MeetingDetail.fromEnvelope(json);
  }

  Future<bool> deleteMeeting({required int meetingId}) async {
    final json = await _sendRequest(
      method: 'DELETE',
      path: '/api/v19/public/meeting/delete',
      queryParameters: {'meeting_id': meetingId.toString()},
      authenticated: true,
    );
    final messages = json['messages'];
    if (messages is Map<String, dynamic> &&
        messages['data'] is Map<String, dynamic>) {
      return (messages['data'] as Map<String, dynamic>)['deleted'] == true;
    }
    return true;
  }

  // C. Tab 1 — Transcript & Speakers

  Future<TranscriptListResponse> listMeetingTranscripts({
    required int meetingId,
    String? search,
    int? speakerId,
    int limit = 50,
    int offset = 0,
  }) async {
    final query = <String, String>{
      'meeting_id': meetingId.toString(),
      'limit': limit.toString(),
      'offset': offset.toString(),
    };
    if (search != null && search.trim().isNotEmpty) {
      query['search'] = search.trim();
    }
    if (speakerId != null) {
      query['speaker_id'] = speakerId.toString();
    }

    final json = await _sendRequest(
      method: 'GET',
      path: '/api/v19/public/meeting/transcript/get-list',
      queryParameters: query,
      authenticated: true,
    );
    return TranscriptListResponse.fromJson(json);
  }

  Future<MeetingSpeaker> updateMeetingSpeaker({
    required int speakerId,
    String? displayName,
    int? linkedUserId,
    bool includeLinkedUserId = false,
  }) async {
    final payload = <String, dynamic>{
      'speaker_id': speakerId,
    };
    if (displayName != null) {
      payload['display_name'] = displayName.trim();
    }
    if (includeLinkedUserId || linkedUserId != null) {
      payload['linked_user_id'] = linkedUserId;
    }

    final json = await _sendRequest(
      method: 'PUT',
      path: '/api/v19/public/meeting/speaker/update',
      authenticated: true,
      body: payload,
    );
    return MeetingSpeaker.fromEnvelope(json);
  }

  // D. Tab 2 — Tasks

  Future<List<MeetingTask>> listMeetingTasks({
    required int meetingId,
    bool? isCompleted,
    String? contentLanguage,
  }) async {
    final query = <String, String>{
      'meeting_id': meetingId.toString(),
    };
    if (isCompleted != null) {
      query['is_completed'] = isCompleted ? 'true' : 'false';
    }
    if (contentLanguage != null && contentLanguage.trim().isNotEmpty) {
      query['content_language'] =
          MeetingLanguageInfo.normalizeContentLanguage(contentLanguage);
    }

    final json = await _sendRequest(
      method: 'GET',
      path: '/api/v19/public/meeting/task/get-list',
      queryParameters: query,
      authenticated: true,
    );
    return MeetingTask.listFromEnvelope(json);
  }

  Future<MeetingTask> addMeetingTask({
    required int meetingId,
    required String title,
    int? assigneeSpeakerId,
    String? assigneeNameRaw,
    String? dueDateText,
    String? dueAt,
    int? sortOrder,
  }) async {
    final payload = <String, dynamic>{
      'meeting_id': meetingId,
      'title': title.trim(),
    };
    if (assigneeSpeakerId != null) {
      payload['assignee_speaker_id'] = assigneeSpeakerId;
    }
    if (assigneeNameRaw != null && assigneeNameRaw.trim().isNotEmpty) {
      payload['assignee_name_raw'] = assigneeNameRaw.trim();
    }
    if (dueDateText != null && dueDateText.trim().isNotEmpty) {
      payload['due_date_text'] = dueDateText.trim();
    }
    if (dueAt != null && dueAt.trim().isNotEmpty) {
      payload['due_at'] = dueAt.trim();
    }
    if (sortOrder != null) {
      payload['sort_order'] = sortOrder;
    }

    final json = await _sendRequest(
      method: 'POST',
      path: '/api/v19/public/meeting/task/add',
      authenticated: true,
      body: payload,
    );
    return MeetingTask.fromEnvelope(json);
  }

  Future<MeetingTask> updateMeetingTask({
    required int taskId,
    String? title,
    int? assigneeSpeakerId,
    bool clearAssigneeSpeaker = false,
    String? assigneeNameRaw,
    String? dueDateText,
    String? dueAt,
    bool? isCompleted,
    int? sortOrder,
  }) async {
    final payload = <String, dynamic>{
      'task_id': taskId,
    };
    if (title != null) payload['title'] = title.trim();
    if (clearAssigneeSpeaker) {
      payload['assignee_speaker_id'] = null;
    } else if (assigneeSpeakerId != null) {
      payload['assignee_speaker_id'] = assigneeSpeakerId;
    }
    if (assigneeNameRaw != null) {
      payload['assignee_name_raw'] = assigneeNameRaw.trim();
    }
    if (dueDateText != null) payload['due_date_text'] = dueDateText.trim();
    if (dueAt != null) payload['due_at'] = dueAt.trim();
    if (isCompleted != null) payload['is_completed'] = isCompleted;
    if (sortOrder != null) payload['sort_order'] = sortOrder;

    final json = await _sendRequest(
      method: 'PUT',
      path: '/api/v19/public/meeting/task/update',
      authenticated: true,
      body: payload,
    );
    return MeetingTask.fromEnvelope(json);
  }

  Future<bool> deleteMeetingTask({required int taskId}) async {
    final json = await _sendRequest(
      method: 'DELETE',
      path: '/api/v19/public/meeting/task/delete',
      queryParameters: {'task_id': taskId.toString()},
      authenticated: true,
    );
    final messages = json['messages'];
    if (messages is Map<String, dynamic> &&
        messages['data'] is Map<String, dynamic>) {
      return (messages['data'] as Map<String, dynamic>)['deleted'] == true;
    }
    return true;
  }

  // E. Tab 3 — Notes & Export to Khemra Notes

  Future<List<MeetingNote>> listMeetingNotes({
    required int meetingId,
    String? contentLanguage,
  }) async {
    final query = <String, String>{
      'meeting_id': meetingId.toString(),
    };
    if (contentLanguage != null && contentLanguage.trim().isNotEmpty) {
      query['content_language'] =
          MeetingLanguageInfo.normalizeContentLanguage(contentLanguage);
    }

    final json = await _sendRequest(
      method: 'GET',
      path: '/api/v19/public/meeting/note/get-list',
      queryParameters: query,
      authenticated: true,
    );
    return MeetingNote.listFromEnvelope(json);
  }

  Future<MeetingNote> addMeetingNote({
    required int meetingId,
    required String content,
    int? sortOrder,
  }) async {
    final payload = <String, dynamic>{
      'meeting_id': meetingId,
      'content': content.trim(),
    };
    if (sortOrder != null) {
      payload['sort_order'] = sortOrder;
    }

    final json = await _sendRequest(
      method: 'POST',
      path: '/api/v19/public/meeting/note/add',
      authenticated: true,
      body: payload,
    );
    return MeetingNote.fromEnvelope(json);
  }

  Future<MeetingNote> updateMeetingNote({
    required int noteId,
    String? content,
    int? sortOrder,
  }) async {
    final payload = <String, dynamic>{
      'note_id': noteId,
    };
    if (content != null) payload['content'] = content.trim();
    if (sortOrder != null) payload['sort_order'] = sortOrder;

    final json = await _sendRequest(
      method: 'PUT',
      path: '/api/v19/public/meeting/note/update',
      authenticated: true,
      body: payload,
    );
    return MeetingNote.fromEnvelope(json);
  }

  Future<bool> deleteMeetingNote({required int noteId}) async {
    final json = await _sendRequest(
      method: 'DELETE',
      path: '/api/v19/public/meeting/note/delete',
      queryParameters: {'note_id': noteId.toString()},
      authenticated: true,
    );
    final messages = json['messages'];
    if (messages is Map<String, dynamic> &&
        messages['data'] is Map<String, dynamic>) {
      return (messages['data'] as Map<String, dynamic>)['deleted'] == true;
    }
    return true;
  }

  Future<ExportNoteResponse> exportMeetingNoteToKhemra({
    required int noteId,
    String? contentLanguage,
  }) async {
    final payload = <String, dynamic>{
      'note_id': noteId,
    };
    if (contentLanguage != null && contentLanguage.trim().isNotEmpty) {
      payload['content_language'] =
          MeetingLanguageInfo.normalizeContentLanguage(contentLanguage);
    }

    final json = await _sendRequest(
      method: 'POST',
      path: '/api/v19/public/meeting/note/export-to-khemra',
      authenticated: true,
      body: payload,
    );
    return ExportNoteResponse.fromEnvelope(json);
  }

  // F. Tab 4 — Next Meeting

  Future<NextMeeting?> getNextMeetingDetail({
    required int meetingId,
    String? contentLanguage,
  }) async {
    final query = <String, String>{
      'meeting_id': meetingId.toString(),
    };
    if (contentLanguage != null && contentLanguage.trim().isNotEmpty) {
      query['content_language'] =
          MeetingLanguageInfo.normalizeContentLanguage(contentLanguage);
    }

    final json = await _sendRequest(
      method: 'GET',
      path: '/api/v19/public/meeting/next-meeting/get-detail',
      queryParameters: query,
      authenticated: true,
    );
    return NextMeeting.fromNullableEnvelope(json);
  }

  Future<NextMeeting> upsertNextMeeting({
    required int meetingId,
    required String title,
    String? scheduledAt,
    String? scheduledText,
    String? location,
    List<String> agenda = const [],
  }) async {
    final payload = <String, dynamic>{
      'meeting_id': meetingId,
      'title': title.trim(),
      'agenda': agenda,
    };
    if (scheduledAt != null && scheduledAt.trim().isNotEmpty) {
      payload['scheduled_at'] = scheduledAt.trim();
    } else {
      payload['scheduled_at'] = null;
    }
    if (scheduledText != null && scheduledText.trim().isNotEmpty) {
      payload['scheduled_text'] = scheduledText.trim();
    } else {
      payload['scheduled_text'] = null;
    }
    if (location != null && location.trim().isNotEmpty) {
      payload['location'] = location.trim();
    } else {
      payload['location'] = null;
    }

    final json = await _sendRequest(
      method: 'PUT',
      path: '/api/v19/public/meeting/next-meeting/update',
      authenticated: true,
      body: payload,
    );
    return NextMeeting.fromNullableEnvelope(json) ??
        NextMeeting(
          id: 0,
          meetingId: meetingId,
          title: title.trim(),
          agenda: agenda,
        );
  }

  // ---------------------------------------------------------------------------
  // Core HTTP dispatcher
  // ---------------------------------------------------------------------------

  Future<Map<String, dynamic>> _sendRequest({
    required String method,
    required String path,
    required bool authenticated,
    Map<String, String>? queryParameters,
    Map<String, dynamic>? body,
    bool allowRetryRefresh = true,
    Duration? timeout,
  }) async {
    final effectiveTimeout = timeout ?? _timeout;
    final uri = _buildUri(path, queryParameters);
    final headers = <String, String>{
      'Accept': 'application/json',
      if (body != null) 'Content-Type': 'application/json',
    };

    if (authenticated) {
      final token = _storage.accessToken;
      if (token == null || token.isEmpty) {
        _onSessionExpired?.call();
        throw const ApiException(
          statusCode: 401,
          devcode: 'TokenInvalid401',
          message: 'No access token available. Please log in again.',
        );
      }
      headers['Authorization'] = 'Bearer $token';
    }

    http.Response response;
    final stopwatch = Stopwatch()..start();
    try {
      switch (method) {
        case 'GET':
          response = await _http
              .get(uri, headers: headers)
              .timeout(effectiveTimeout);
          break;
        case 'POST':
          response = await _http
              .post(
                uri,
                headers: headers,
                body: body == null ? null : jsonEncode(body),
              )
              .timeout(effectiveTimeout);
          break;
        case 'PUT':
          response = await _http
              .put(
                uri,
                headers: headers,
                body: body == null ? null : jsonEncode(body),
              )
              .timeout(effectiveTimeout);
          break;
        case 'DELETE':
          response = await _http
              .delete(
                uri,
                headers: headers,
                body: body == null ? null : jsonEncode(body),
              )
              .timeout(effectiveTimeout);
          break;
        default:
          throw UnsupportedError('Unsupported HTTP method: $method');
      }
    } on TimeoutException {
      _debugLog.error(
        '$method $path timed out after ${effectiveTimeout.inSeconds}s',
      );
      throw ApiException(
        statusCode: 0,
        message: 'Request timed out. Verify server at $baseUrl is reachable.',
      );
    } on SocketException catch (e) {
      _debugLog.error('$method $path network error', detail: e.message);
      throw ApiException(
        statusCode: 0,
        message: 'Cannot reach $baseUrl (${e.message}).',
      );
    } on http.ClientException catch (e) {
      _debugLog.error('$method $path client error', detail: e.message);
      throw ApiException(
        statusCode: 0,
        message: 'Network error contacting $baseUrl: ${e.message}',
      );
    } finally {
      stopwatch.stop();
    }

    final rawBody = utf8.decode(response.bodyBytes, allowMalformed: true);
    final parsed = _decodeJson(rawBody);
    final sanitizedSnippet = _snippet(rawBody);
    _debugLog.http(
      method,
      uri.hasQuery ? '${uri.path}?${uri.query}' : uri.path,
      response.statusCode,
      detail: '${stopwatch.elapsedMilliseconds}ms • $sanitizedSnippet',
    );

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return parsed;
    }

    final exception = _buildApiException(
      response.statusCode,
      parsed,
      rawBody,
    );

    if (authenticated && allowRetryRefresh && exception.isTokenInvalid) {
      final refreshed = await refreshAccessToken();
      if (refreshed != null) {
        return _sendRequest(
          method: method,
          path: path,
          authenticated: true,
          queryParameters: queryParameters,
          body: body,
          allowRetryRefresh: false,
          timeout: timeout,
        );
      }
      await _storage.clearTokens();
      _onSessionExpired?.call();
    }

    throw exception;
  }

  Map<String, dynamic> _decodeJson(String raw) {
    if (raw.trim().isEmpty) return const {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return decoded;
      }
      return {'data': decoded};
    } catch (_) {
      return const {};
    }
  }

  ApiException _buildApiException(
    int statusCode,
    Map<String, dynamic> parsed,
    String rawBody,
  ) {
    final errors = parsed['errors'];
    if (errors is Map<String, dynamic>) {
      final devcode = errors['devcode']?.toString();
      final text =
          errors['text']?.toString() ?? errors['error_msg']?.toString();
      final validations = errors['validations'];
      final message = (text != null && text.isNotEmpty)
          ? text
          : (validations != null
                ? validations.toString()
                : 'Request failed with status $statusCode');
      return ApiException(
        statusCode: statusCode,
        devcode: devcode,
        message: message,
        validations: validations,
        rawBody: rawBody,
      );
    }

    final detail = parsed['detail']?.toString();
    final message = (detail != null && detail.isNotEmpty)
        ? detail
        : 'HTTP $statusCode error';
    return ApiException(
      statusCode: statusCode,
      message: message,
      rawBody: rawBody,
    );
  }

  String _snippet(String raw) {
    final compact = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
    // Redact JWT tokens & pre-signed S3 URLs in debug log output for cleanliness
    final redacted = compact
        .replaceAllMapped(
          RegExp(r'"(access_token|refresh_token|room_token)"\s*:\s*"[^"]+"'),
          (m) => '"${m.group(1)}":"<redacted>"',
        )
        .replaceAllMapped(
          RegExp(r'"(upload_url|audio_playback_url)"\s*:\s*"([^"?]+)\?[^"]+"'),
          (m) => '"${m.group(1)}":"${m.group(2)}?<signed>"',
        );
    if (redacted.length <= 260) return redacted;
    return '${redacted.substring(0, 260)}...';
  }
}
