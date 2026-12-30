import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/minute_tracker_models.dart';
import '../services/api_exceptions.dart';
import '../services/debug_log_store.dart';
import '../services/khemra_api_client.dart';

enum MeetingTaskFilter { all, open, completed }

class MeetingDetailController extends ChangeNotifier {
  MeetingDetailController({
    required this._api,
    required this._debugLog,
    required this.meetingId,
    required this.languageCode,
    this.pollInterval = const Duration(seconds: 4),
  });

  static const int _transcriptPageSize = 50;

  final KhemraApiClient _api;
  final DebugLogStore _debugLog;
  final int meetingId;
  final String languageCode;
  final Duration pollInterval;

  MeetingDetail? _detail;
  MeetingStatusPollResponse? _lastPoll;
  bool _isLoadingDetail = false;
  bool _isSavingMeeting = false;
  bool _isRetrying = false;
  String? _errorMessage;
  String? _infoMessage;

  Timer? _pollTimer;
  bool _isPollingRequestInFlight = false;
  bool _isDisposed = false;

  // Tab 1: Transcript & Speakers
  final List<TranscriptSegment> _transcripts = [];
  int _transcriptTotalCount = 0;
  bool _transcriptHasMore = false;
  bool _isLoadingTranscripts = false;
  bool _isLoadingMoreTranscripts = false;
  String _transcriptSearch = '';
  int? _selectedSpeakerId;

  // Tab 2: Tasks
  final List<MeetingTask> _tasks = [];
  bool _isLoadingTasks = false;
  MeetingTaskFilter _taskFilter = MeetingTaskFilter.all;

  // Tab 3: Notes
  final List<MeetingNote> _notes = [];
  bool _isLoadingNotes = false;
  final Set<int> _exportingNoteIds = {};

  // Tab 4: Next Meeting
  NextMeeting? _nextMeeting;
  bool _isLoadingNextMeeting = false;
  bool _hasLoadedNextMeeting = false;
  bool _isSavingNextMeeting = false;

  // On-screen minutes translation state
  String? _activeContentLanguage;
  bool _isTranslating = false;
  String? _translatingTargetLanguage;
  bool _isTranslatingUncached = false;
  bool _hasPendingTranslationDelta = false;
  String? _lastFailedTranslateLanguage;

  // Getters
  MeetingDetail? get detail => _detail;
  MeetingStatusPollResponse? get lastPoll => _lastPoll;
  bool get isLoadingDetail => _isLoadingDetail;
  bool get isSavingMeeting => _isSavingMeeting;
  bool get isRetrying => _isRetrying;
  bool get isPolling => _pollTimer != null;
  String? get errorMessage => _errorMessage;
  String? get infoMessage => _infoMessage;

  List<TranscriptSegment> get transcripts => List.unmodifiable(_transcripts);
  int get transcriptTotalCount => _transcriptTotalCount;
  bool get transcriptHasMore => _transcriptHasMore;
  bool get isLoadingTranscripts => _isLoadingTranscripts;
  bool get isLoadingMoreTranscripts => _isLoadingMoreTranscripts;
  String get transcriptSearch => _transcriptSearch;
  int? get selectedSpeakerId => _selectedSpeakerId;

  List<MeetingTask> get tasks => List.unmodifiable(_tasks);
  bool get isLoadingTasks => _isLoadingTasks;
  MeetingTaskFilter get taskFilter => _taskFilter;

  List<MeetingNote> get notes => List.unmodifiable(_notes);
  bool get isLoadingNotes => _isLoadingNotes;
  bool isExportingNote(int noteId) => _exportingNoteIds.contains(noteId);

  NextMeeting? get nextMeeting => _nextMeeting;
  bool get isLoadingNextMeeting => _isLoadingNextMeeting;
  bool get hasLoadedNextMeeting => _hasLoadedNextMeeting;
  bool get isSavingNextMeeting => _isSavingNextMeeting;

  MeetingLanguageInfo? get languageInfo => _detail?.languageInfo;
  String get activeContentLanguage =>
      _activeContentLanguage ??
      _detail?.languageInfo?.activeLanguage ??
      MeetingLanguageInfo.normalizeContentLanguage(languageCode);
  bool get isViewingTranslation => _detail?.languageInfo?.isTranslated ?? false;
  bool get isTranslating => _isTranslating;
  String? get translatingTargetLanguage => _translatingTargetLanguage;
  bool get isTranslatingUncached => _isTranslating && _isTranslatingUncached;
  bool get hasPendingTranslationDelta => _hasPendingTranslationDelta;
  String? get lastFailedTranslateLanguage => _lastFailedTranslateLanguage;

  /// Content language query/body param passed on read-only overlay requests
  /// and Khemra Notes exports whenever the user is viewing a translated view.
  String? get _contentLanguageParam {
    final active = _activeContentLanguage;
    if (active == null || active.isEmpty) return null;
    final defaultLang = _detail?.languageInfo?.defaultLanguage;
    if (defaultLang != null && active == defaultLang && !isViewingTranslation) {
      return null;
    }
    return active;
  }

  void clearBannerMessages() {
    _errorMessage = null;
    _infoMessage = null;
    _lastFailedTranslateLanguage = null;
    _safeNotify();
  }

  Future<void> initialize() async {
    await loadDetail(loadTabsIfCompleted: true);
  }

  Future<void> loadDetail({bool loadTabsIfCompleted = true}) async {
    _isLoadingDetail = true;
    _errorMessage = null;
    _safeNotify();

    try {
      final fetched = await _api.getMeetingDetail(
        meetingId: meetingId,
        languageCode: languageCode,
        contentLanguage: _contentLanguageParam,
      );
      _detail = fetched;
      if (fetched.languageInfo != null) {
        _activeContentLanguage = fetched.languageInfo!.activeLanguage;
      }

      if (fetched.isInProgress) {
        _startPolling();
      } else {
        _stopPolling();
        if (loadTabsIfCompleted && fetched.isCompleted) {
          await loadAllTabs();
        }
      }
    } on ApiException catch (e) {
      _errorMessage = e.displayMessage;
    } catch (e) {
      _errorMessage = e.toString();
    } finally {
      _isLoadingDetail = false;
      _safeNotify();
    }
  }

  Future<void> loadAllTabs() async {
    await Future.wait([
      loadTranscripts(reset: true),
      loadTasks(),
      loadNotes(),
      loadNextMeeting(),
    ]);
  }

  /// Refreshes the pre-signed S3 `audio_playback_url` (valid for 1 hour)
  /// when the audio player encounters an HTTP 403 expiry error.
  Future<String?> refreshPlaybackUrl() async {
    try {
      final fetched = await _api.getMeetingDetail(
        meetingId: meetingId,
        languageCode: languageCode,
        contentLanguage: _contentLanguageParam,
      );
      _detail = fetched;
      _debugLog.info('Refreshed pre-signed audio playback URL for #$meetingId');
      _safeNotify();
      return fetched.audioPlaybackUrl;
    } catch (e) {
      _debugLog.error('Failed to refresh playback URL', detail: '$e');
      return null;
    }
  }

  // ---------------------------------------------------------------------------
  // Minutes Language Translation (POST /api/v19/public/meeting/translate)
  // ---------------------------------------------------------------------------

  /// Switches or translates AI-generated minutes (`summary`, `tasks`, `notes`,
  /// `next_meeting`) into [targetLanguage] (`KH`, `EN`, `ZH`) in a single
  /// round-trip. Transcript segments remain in their original spoken languages.
  Future<bool> translateToLanguage(
    String targetLanguage, {
    bool forceRefresh = false,
  }) async {
    final normalized = MeetingLanguageInfo.normalizeContentLanguage(
      targetLanguage,
    );
    if (_detail == null || !_detail!.isCompleted) {
      _errorMessage = 'Translation is available once AI processing completes.';
      _safeNotify();
      return false;
    }
    if (_isTranslating) return false;

    final currentInfo = _detail!.languageInfo;
    if (!forceRefresh &&
        !_hasPendingTranslationDelta &&
        currentInfo != null &&
        currentInfo.activeLanguage == normalized) {
      return true;
    }

    final isUncached =
        forceRefresh ||
        _hasPendingTranslationDelta ||
        !(currentInfo?.isCached(normalized) ?? false);

    _isTranslating = true;
    _translatingTargetLanguage = normalized;
    _isTranslatingUncached = isUncached;
    _errorMessage = null;
    _lastFailedTranslateLanguage = null;
    _safeNotify();

    try {
      final res = await _api.translateMeeting(
        meetingId: meetingId,
        targetLanguage: normalized,
        languageCode: languageCode,
      );

      _activeContentLanguage = res.languageInfo.activeLanguage;
      _hasPendingTranslationDelta = false;

      if (_detail != null) {
        _detail = _detail!.copyWith(
          summary: res.summary,
          clearSummary: res.summary == null,
          languageInfo: res.languageInfo,
          counts: _detail!.counts.copyWith(
            tasks: res.tasks.length,
            notes: res.notes.length,
            hasNextMeeting: res.nextMeeting != null,
          ),
        );
      }

      final filteredTasks = switch (_taskFilter) {
        MeetingTaskFilter.all => res.tasks,
        MeetingTaskFilter.open =>
          res.tasks.where((t) => !t.isCompleted).toList(),
        MeetingTaskFilter.completed =>
          res.tasks.where((t) => t.isCompleted).toList(),
      };
      _tasks
        ..clear()
        ..addAll(filteredTasks);

      _notes
        ..clear()
        ..addAll(res.notes);

      _nextMeeting = res.nextMeeting;
      _hasLoadedNextMeeting = true;

      final label = MeetingLanguageInfo.displayNameFor(
        res.languageInfo.activeLanguage,
      );
      if (res.languageInfo.isTranslated) {
        _infoMessage = res.cached
            ? 'Switched minutes to $label.'
            : 'Translated minutes to $label.';
      } else {
        _infoMessage = 'Showing original minutes ($label).';
      }

      _debugLog.info(
        'Meeting #$meetingId minutes -> ${res.languageInfo.activeLanguage}',
        detail:
            'cached=${res.cached}, tasks=${res.tasks.length}, notes=${res.notes.length}',
      );
      return true;
    } on ApiException catch (e) {
      if (e.isAiGatewayQuotaExceeded) {
        _errorMessage =
            'AI translation quota limit reached. ${e.displayMessage}';
      } else if (e.isAiGatewayRateLimited) {
        _lastFailedTranslateLanguage = normalized;
        _errorMessage =
            'AI translation rate limit reached. Please retry shortly.';
      } else if (e.isAiGatewayError || e.statusCode == 0) {
        _lastFailedTranslateLanguage = normalized;
        _errorMessage = e.displayMessage;
      } else {
        _errorMessage = e.displayMessage;
      }
      return false;
    } catch (e) {
      _lastFailedTranslateLanguage = normalized;
      _errorMessage = e.toString();
      return false;
    } finally {
      _isTranslating = false;
      _translatingTargetLanguage = null;
      _isTranslatingUncached = false;
      _safeNotify();
    }
  }

  // ---------------------------------------------------------------------------
  // Polling (GET /api/v19/public/meeting/get-status every 3-5s)
  // ---------------------------------------------------------------------------

  void _startPolling() {
    if (_pollTimer != null || _isDisposed) return;
    _debugLog.info(
      'Started status polling for meeting #$meetingId',
      detail: 'every ${pollInterval.inSeconds}s',
    );
    _pollTimer = Timer.periodic(pollInterval, (_) {
      pollStatusOnce();
    });
    _safeNotify();
  }

  void _stopPolling() {
    if (_pollTimer != null) {
      _pollTimer!.cancel();
      _pollTimer = null;
      _safeNotify();
    }
  }

  Future<MeetingStatusPollResponse?> pollStatusOnce() async {
    if (_isDisposed || _isPollingRequestInFlight) return null;
    _isPollingRequestInFlight = true;
    try {
      final status = await _api.getMeetingStatus(
        meetingId: meetingId,
        languageCode: languageCode,
      );
      _lastPoll = status;
      if (_detail != null) {
        _detail = _detail!.copyWith(
          statusCode: status.statusCode,
          statusName: status.statusCode == _detail!.statusCode
              ? _detail!.statusName
              : status.statusCode,
          latestJob: status.job ?? _detail!.latestJob,
        );
      }
      _safeNotify();

      if (status.isCompleted) {
        _stopPolling();
        _debugLog.info('Meeting #$meetingId processing COMPLETED');
        await loadDetail(loadTabsIfCompleted: true);
      } else if (status.isFailed) {
        _stopPolling();
        _debugLog.error(
          'Meeting #$meetingId processing FAILED',
          detail: status.job?.errorMessage,
        );
        await loadDetail(loadTabsIfCompleted: false);
      }
      return status;
    } on ApiException catch (e) {
      _debugLog.error('Status poll failed for #$meetingId', detail: e.displayMessage);
      return null;
    } catch (e) {
      _debugLog.error('Status poll error for #$meetingId', detail: '$e');
      return null;
    } finally {
      _isPollingRequestInFlight = false;
    }
  }

  // ---------------------------------------------------------------------------
  // Retry / Update / Delete Meeting
  // ---------------------------------------------------------------------------

  Future<bool> retryProcessing() async {
    if (_isRetrying) return false;
    _isRetrying = true;
    _errorMessage = null;
    _infoMessage = null;
    _safeNotify();

    try {
      final res = await _api.confirmMeetingUpload(meetingId: meetingId);
      _infoMessage = 'Re-queued for AI processing (job #${res.jobId}).';
      if (_detail != null) {
        _detail = _detail!.copyWith(
          statusCode: res.statusCode,
          statusName: res.statusCode,
        );
      }
      _startPolling();
      await loadDetail(loadTabsIfCompleted: false);
      return true;
    } on ApiException catch (e) {
      _errorMessage = e.displayMessage;
      return false;
    } catch (e) {
      _errorMessage = e.toString();
      return false;
    } finally {
      _isRetrying = false;
      _safeNotify();
    }
  }

  Future<bool> updateMeetingInfo({
    String? title,
    String? summary,
  }) async {
    _isSavingMeeting = true;
    _errorMessage = null;
    _safeNotify();

    try {
      final previousLangInfo = _detail?.languageInfo;
      final wasTranslated = isViewingTranslation;
      final updated = await _api.updateMeeting(
        meetingId: meetingId,
        title: title,
        summary: summary,
      );
      _detail = updated.languageInfo == null && previousLangInfo != null
          ? updated.copyWith(languageInfo: previousLangInfo)
          : updated;
      if (wasTranslated) {
        _hasPendingTranslationDelta = true;
      }
      _infoMessage = 'Meeting details updated.';
      return true;
    } on ApiException catch (e) {
      _errorMessage = e.displayMessage;
      return false;
    } catch (e) {
      _errorMessage = e.toString();
      return false;
    } finally {
      _isSavingMeeting = false;
      _safeNotify();
    }
  }

  Future<bool> deleteMeeting() async {
    try {
      _stopPolling();
      await _api.deleteMeeting(meetingId: meetingId);
      return true;
    } on ApiException catch (e) {
      _errorMessage = e.displayMessage;
      _safeNotify();
      return false;
    } catch (e) {
      _errorMessage = e.toString();
      _safeNotify();
      return false;
    }
  }

  // ---------------------------------------------------------------------------
  // Tab 1: Transcript & Speakers
  // ---------------------------------------------------------------------------

  Future<void> loadTranscripts({bool reset = true}) async {
    if (reset) {
      _isLoadingTranscripts = true;
    } else {
      if (_isLoadingTranscripts ||
          _isLoadingMoreTranscripts ||
          !_transcriptHasMore) {
        return;
      }
      _isLoadingMoreTranscripts = true;
    }
    _safeNotify();

    try {
      final offset = reset ? 0 : _transcripts.length;
      final res = await _api.listMeetingTranscripts(
        meetingId: meetingId,
        search: _transcriptSearch,
        speakerId: _selectedSpeakerId,
        limit: _transcriptPageSize,
        offset: offset,
      );
      if (reset) {
        _transcripts
          ..clear()
          ..addAll(res.results);
      } else {
        _transcripts.addAll(res.results);
      }
      _transcriptTotalCount = res.count;
      _transcriptHasMore =
          res.hasMore || _transcripts.length < _transcriptTotalCount;
    } on ApiException catch (e) {
      _errorMessage = e.displayMessage;
    } catch (e) {
      _errorMessage = e.toString();
    } finally {
      _isLoadingTranscripts = false;
      _isLoadingMoreTranscripts = false;
      _safeNotify();
    }
  }

  Future<void> setTranscriptSearch(String query) async {
    final trimmed = query.trim();
    if (_transcriptSearch == trimmed) return;
    _transcriptSearch = trimmed;
    await loadTranscripts(reset: true);
  }

  Future<void> setSelectedSpeaker(int? speakerId) async {
    if (_selectedSpeakerId == speakerId) return;
    _selectedSpeakerId = speakerId;
    await loadTranscripts(reset: true);
  }

  Future<bool> updateSpeaker({
    required int speakerId,
    required String displayName,
    int? linkedUserId,
    bool includeLinkedUserId = false,
  }) async {
    _errorMessage = null;
    try {
      final updated = await _api.updateMeetingSpeaker(
        speakerId: speakerId,
        displayName: displayName,
        linkedUserId: linkedUserId,
        includeLinkedUserId: includeLinkedUserId,
      );

      if (_detail != null) {
        final nextSpeakers = _detail!.speakers
            .map((s) => s.id == updated.id ? updated : s)
            .toList();
        _detail = _detail!.copyWith(speakers: nextSpeakers);
      }

      for (var i = 0; i < _transcripts.length; i++) {
        if (_transcripts[i].speaker?.id == updated.id) {
          _transcripts[i] = _transcripts[i].copyWith(speaker: updated);
        }
      }

      _infoMessage = 'Speaker updated to "${updated.effectiveName}".';
      _safeNotify();
      return true;
    } on ApiException catch (e) {
      _errorMessage = e.displayMessage;
      _safeNotify();
      return false;
    } catch (e) {
      _errorMessage = e.toString();
      _safeNotify();
      return false;
    }
  }

  // ---------------------------------------------------------------------------
  // Tab 2: Tasks
  // ---------------------------------------------------------------------------

  Future<void> loadTasks() async {
    _isLoadingTasks = true;
    _safeNotify();

    try {
      final isCompletedParam = switch (_taskFilter) {
        MeetingTaskFilter.all => null,
        MeetingTaskFilter.open => false,
        MeetingTaskFilter.completed => true,
      };
      final results = await _api.listMeetingTasks(
        meetingId: meetingId,
        isCompleted: isCompletedParam,
        contentLanguage: _contentLanguageParam,
      );
      _tasks
        ..clear()
        ..addAll(results);
      if (_taskFilter == MeetingTaskFilter.all && _detail != null) {
        _detail = _detail!.copyWith(
          counts: _detail!.counts.copyWith(tasks: _tasks.length),
        );
      }
    } on ApiException catch (e) {
      _errorMessage = e.displayMessage;
    } catch (e) {
      _errorMessage = e.toString();
    } finally {
      _isLoadingTasks = false;
      _safeNotify();
    }
  }

  Future<void> setTaskFilter(MeetingTaskFilter filter) async {
    if (_taskFilter == filter) return;
    _taskFilter = filter;
    await loadTasks();
  }

  Future<bool> toggleTaskCompletion(MeetingTask task) async {
    try {
      final updated = await _api.updateMeetingTask(
        taskId: task.id,
        isCompleted: !task.isCompleted,
      );
      final idx = _tasks.indexWhere((t) => t.id == task.id);
      if (idx != -1) {
        if ((_taskFilter == MeetingTaskFilter.open && updated.isCompleted) ||
            (_taskFilter == MeetingTaskFilter.completed &&
                !updated.isCompleted)) {
          _tasks.removeAt(idx);
        } else {
          // Preserve translated task text when toggling completion in a translated view.
          _tasks[idx] = isViewingTranslation
              ? _tasks[idx].copyWith(isCompleted: updated.isCompleted)
              : updated;
        }
      }
      _safeNotify();
      return true;
    } on ApiException catch (e) {
      _errorMessage = e.displayMessage;
      _safeNotify();
      return false;
    } catch (e) {
      _errorMessage = e.toString();
      _safeNotify();
      return false;
    }
  }

  Future<bool> addTask({
    required String title,
    int? assigneeSpeakerId,
    String? assigneeNameRaw,
    String? dueDateText,
    String? dueAt,
  }) async {
    try {
      final created = await _api.addMeetingTask(
        meetingId: meetingId,
        title: title,
        assigneeSpeakerId: assigneeSpeakerId,
        assigneeNameRaw: assigneeNameRaw,
        dueDateText: dueDateText,
        dueAt: dueAt,
        sortOrder: _tasks.length,
      );
      if (_taskFilter != MeetingTaskFilter.completed) {
        _tasks.add(created);
      }
      if (_detail != null) {
        _detail = _detail!.copyWith(
          counts: _detail!.counts.copyWith(tasks: _detail!.counts.tasks + 1),
        );
      }
      if (isViewingTranslation) {
        _hasPendingTranslationDelta = true;
      }
      _infoMessage = 'Task added.';
      _safeNotify();
      return true;
    } on ApiException catch (e) {
      _errorMessage = e.displayMessage;
      _safeNotify();
      return false;
    } catch (e) {
      _errorMessage = e.toString();
      _safeNotify();
      return false;
    }
  }

  Future<bool> updateTask({
    required int taskId,
    required String title,
    int? assigneeSpeakerId,
    bool clearAssigneeSpeaker = false,
    String? assigneeNameRaw,
    String? dueDateText,
    String? dueAt,
  }) async {
    try {
      final updated = await _api.updateMeetingTask(
        taskId: taskId,
        title: title,
        assigneeSpeakerId: assigneeSpeakerId,
        clearAssigneeSpeaker: clearAssigneeSpeaker,
        assigneeNameRaw: assigneeNameRaw,
        dueDateText: dueDateText,
        dueAt: dueAt,
      );
      final idx = _tasks.indexWhere((t) => t.id == taskId);
      if (idx != -1) {
        _tasks[idx] = updated;
      }
      if (isViewingTranslation) {
        _hasPendingTranslationDelta = true;
      }
      _infoMessage = 'Task updated.';
      _safeNotify();
      return true;
    } on ApiException catch (e) {
      _errorMessage = e.displayMessage;
      _safeNotify();
      return false;
    } catch (e) {
      _errorMessage = e.toString();
      _safeNotify();
      return false;
    }
  }

  Future<bool> deleteTask(int taskId) async {
    try {
      await _api.deleteMeetingTask(taskId: taskId);
      _tasks.removeWhere((t) => t.id == taskId);
      if (_detail != null && _detail!.counts.tasks > 0) {
        _detail = _detail!.copyWith(
          counts: _detail!.counts.copyWith(tasks: _detail!.counts.tasks - 1),
        );
      }
      _safeNotify();
      return true;
    } on ApiException catch (e) {
      _errorMessage = e.displayMessage;
      _safeNotify();
      return false;
    } catch (e) {
      _errorMessage = e.toString();
      _safeNotify();
      return false;
    }
  }

  // ---------------------------------------------------------------------------
  // Tab 3: Notes & Export to Khemra Notes
  // ---------------------------------------------------------------------------

  Future<void> loadNotes() async {
    _isLoadingNotes = true;
    _safeNotify();

    try {
      final results = await _api.listMeetingNotes(
        meetingId: meetingId,
        contentLanguage: _contentLanguageParam,
      );
      _notes
        ..clear()
        ..addAll(results);
      if (_detail != null) {
        _detail = _detail!.copyWith(
          counts: _detail!.counts.copyWith(notes: _notes.length),
        );
      }
    } on ApiException catch (e) {
      _errorMessage = e.displayMessage;
    } catch (e) {
      _errorMessage = e.toString();
    } finally {
      _isLoadingNotes = false;
      _safeNotify();
    }
  }

  Future<bool> addNote(String content) async {
    try {
      final created = await _api.addMeetingNote(
        meetingId: meetingId,
        content: content,
        sortOrder: _notes.length,
      );
      _notes.add(created);
      if (_detail != null) {
        _detail = _detail!.copyWith(
          counts: _detail!.counts.copyWith(notes: _notes.length),
        );
      }
      if (isViewingTranslation) {
        _hasPendingTranslationDelta = true;
      }
      _infoMessage = 'Note added.';
      _safeNotify();
      return true;
    } on ApiException catch (e) {
      _errorMessage = e.displayMessage;
      _safeNotify();
      return false;
    } catch (e) {
      _errorMessage = e.toString();
      _safeNotify();
      return false;
    }
  }

  Future<bool> updateNote({
    required int noteId,
    required String content,
    int? sortOrder,
  }) async {
    try {
      final updated = await _api.updateMeetingNote(
        noteId: noteId,
        content: content,
        sortOrder: sortOrder,
      );
      final idx = _notes.indexWhere((n) => n.id == noteId);
      if (idx != -1) {
        _notes[idx] = updated;
      }
      if (isViewingTranslation) {
        _hasPendingTranslationDelta = true;
      }
      _infoMessage = 'Note updated.';
      _safeNotify();
      return true;
    } on ApiException catch (e) {
      _errorMessage = e.displayMessage;
      _safeNotify();
      return false;
    } catch (e) {
      _errorMessage = e.toString();
      _safeNotify();
      return false;
    }
  }

  Future<bool> deleteNote(int noteId) async {
    try {
      await _api.deleteMeetingNote(noteId: noteId);
      _notes.removeWhere((n) => n.id == noteId);
      if (_detail != null) {
        _detail = _detail!.copyWith(
          counts: _detail!.counts.copyWith(notes: _notes.length),
        );
      }
      _safeNotify();
      return true;
    } on ApiException catch (e) {
      _errorMessage = e.displayMessage;
      _safeNotify();
      return false;
    } catch (e) {
      _errorMessage = e.toString();
      _safeNotify();
      return false;
    }
  }

  Future<ExportNoteResponse?> exportNoteToKhemra(int noteId) async {
    if (_exportingNoteIds.contains(noteId)) return null;
    _exportingNoteIds.add(noteId);
    _errorMessage = null;
    _safeNotify();

    try {
      final res = await _api.exportMeetingNoteToKhemra(
        noteId: noteId,
        contentLanguage: _contentLanguageParam,
      );
      final idx = _notes.indexWhere((n) => n.id == noteId);
      if (idx != -1) {
        _notes[idx] = _notes[idx].copyWith(
          isExportedToKhemraNotes: res.isExportedToKhemraNotes,
        );
      }
      final langSuffix = res.exportedLanguage != null
          ? ' • ${res.exportedLanguage}'
          : '';
      _infoMessage =
          'Exported to Khemra Notes (Note #${res.khemraNoteId}$langSuffix).';
      return res;
    } on ApiException catch (e) {
      _errorMessage = e.displayMessage;
      return null;
    } catch (e) {
      _errorMessage = e.toString();
      return null;
    } finally {
      _exportingNoteIds.remove(noteId);
      _safeNotify();
    }
  }

  // ---------------------------------------------------------------------------
  // Tab 4: Next Meeting
  // ---------------------------------------------------------------------------

  Future<void> loadNextMeeting() async {
    _isLoadingNextMeeting = true;
    _safeNotify();

    try {
      _nextMeeting = await _api.getNextMeetingDetail(
        meetingId: meetingId,
        contentLanguage: _contentLanguageParam,
      );
      _hasLoadedNextMeeting = true;
      if (_detail != null) {
        _detail = _detail!.copyWith(
          counts: _detail!.counts.copyWith(
            hasNextMeeting: _nextMeeting != null,
          ),
        );
      }
    } on ApiException catch (e) {
      _errorMessage = e.displayMessage;
    } catch (e) {
      _errorMessage = e.toString();
    } finally {
      _isLoadingNextMeeting = false;
      _safeNotify();
    }
  }

  Future<bool> saveNextMeeting({
    required String title,
    String? scheduledAt,
    String? scheduledText,
    String? location,
    required List<String> agenda,
  }) async {
    _isSavingNextMeeting = true;
    _errorMessage = null;
    _safeNotify();

    try {
      _nextMeeting = await _api.upsertNextMeeting(
        meetingId: meetingId,
        title: title,
        scheduledAt: scheduledAt,
        scheduledText: scheduledText,
        location: location,
        agenda: agenda,
      );
      _hasLoadedNextMeeting = true;
      if (_detail != null) {
        _detail = _detail!.copyWith(
          counts: _detail!.counts.copyWith(hasNextMeeting: true),
        );
      }
      if (isViewingTranslation) {
        _hasPendingTranslationDelta = true;
      }
      _infoMessage = 'Next meeting saved.';
      return true;
    } on ApiException catch (e) {
      _errorMessage = e.displayMessage;
      return false;
    } catch (e) {
      _errorMessage = e.toString();
      return false;
    } finally {
      _isSavingNextMeeting = false;
      _safeNotify();
    }
  }

  void _safeNotify() {
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    _pollTimer?.cancel();
    _pollTimer = null;
    super.dispose();
  }
}
