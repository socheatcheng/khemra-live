import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:permission_handler/permission_handler.dart';

import '../models/ai_live_models.dart';
import '../services/api_exceptions.dart';
import '../services/debug_log_store.dart';
import '../services/khemra_api_client.dart';

enum AiLiveCallState {
  idle,
  requestingPermission,
  startingSession,
  connectingRoom,
  connected,
  agentJoined,
  ending,
}

typedef MicPermissionRequester = Future<bool> Function();
typedef CallEndedCallback = void Function(String sessionCode);
typedef LiveTextSender = Future<void> Function(String text, String topic);
typedef RestMessageCompletedCallback =
    void Function(SendTextMessageResponse response);
typedef DeepLinkRpcHandler =
    Future<DeepLinkRpcResult> Function(DeepLinkRpcRequest request);
typedef MicEnabledSetter = Future<void> Function(bool enabled);
typedef RemoteAudioMuteSetter = Future<void> Function(bool muted);

class AiLiveController extends ChangeNotifier {
  AiLiveController({
    required this._api,
    required this._debugLog,
    this._micPermissionRequester,
    this._liveTextSender,
    this._micEnabledSetter,
    this._remoteAudioMuteSetter,
  });

  final KhemraApiClient _api;
  final DebugLogStore _debugLog;
  final MicPermissionRequester? _micPermissionRequester;
  final LiveTextSender? _liveTextSender;
  final MicEnabledSetter? _micEnabledSetter;
  final RemoteAudioMuteSetter? _remoteAudioMuteSetter;

  AiLiveCallState _callState = AiLiveCallState.idle;
  StartSessionResponse? _activeSession;
  EndSessionResponse? _lastEndResponse;
  bool _isMicMuted = false;
  bool _isSpeakerOn = true;
  bool _isUserSpeaking = false;
  bool _isAgentSpeaking = false;
  String? _agentIdentity;
  int _elapsedSeconds = 0;
  int _remainingSeconds = 0;
  bool _hasSessionConflict = false;
  bool _isRecoveringConflict = false;
  String? _conflictContinueSessionCode;
  bool _isResumingCall = false;
  String? _errorMessage;
  String? _lastCompletedSessionCode;
  String? _currentSessionCode;
  String? _currentSessionTitle;
  String? _currentSessionLanguageCode;
  int? _currentDefaultShopId;
  List<AiLiveShop> _currentShops = const [];
  bool _isSendingText = false;
  TextInputRejectedEvent? _lastTextRejection;
  bool _isMicAutoMutedForVideo = false;
  bool _wasMicMutedBeforeVideo = false;
  bool _hasKnownShopContext = false;

  static const String uiDataTopic = 'ai_live.ui';
  static const String chatTextTopic = 'lk.chat';
  static const String openDeepLinkRpcMethod = 'open_deep_link';
  static const int liveTextInputMaxChars = 500;
  static const int restTextChatMaxChars = 1000;

  final List<LiveCaption> _captions = [];
  final List<AiLiveChart> _charts = [];
  final List<AiLiveSourcesBundle> _sourcesBundles = [];
  final List<_FeedEntry> _feedEntries = [];
  final Map<String, String> _activeStreamIdBySegment = {};

  Room? _room;
  EventsListener<RoomEvent>? _roomListener;
  Timer? _countdownTimer;
  bool _endingManually = false;
  CallEndedCallback? onCallEnded;
  RestMessageCompletedCallback? onRestMessageCompleted;
  DeepLinkRpcHandler? onOpenDeepLinkRpc;

  AiLiveCallState get callState => _callState;
  bool get isInCall => _callState != AiLiveCallState.idle;
  bool get isConnecting =>
      _callState == AiLiveCallState.requestingPermission ||
      _callState == AiLiveCallState.startingSession ||
      _callState == AiLiveCallState.connectingRoom;
  bool get isLiveConnected =>
      _callState == AiLiveCallState.connected ||
      _callState == AiLiveCallState.agentJoined;
  bool get isResumingCall => _isResumingCall;
  bool get isSendingText => _isSendingText;
  StartSessionResponse? get activeSession => _activeSession;
  EndSessionResponse? get lastEndResponse => _lastEndResponse;
  bool get isMicMuted => _isMicMuted;
  bool get isMicAutoMutedForVideo => _isMicAutoMutedForVideo;
  bool get hasKnownShopContext => _activeSession != null || _hasKnownShopContext;
  bool get isSpeakerOn => _isSpeakerOn;
  bool get isUserSpeaking => _isUserSpeaking;
  bool get isAgentSpeaking => _isAgentSpeaking;
  String? get agentIdentity => _agentIdentity;
  int get elapsedSeconds => _elapsedSeconds;
  int get remainingSeconds => _remainingSeconds;
  bool get hasSessionConflict => _hasSessionConflict;
  bool get isRecoveringConflict => _isRecoveringConflict;
  String? get errorMessage => _errorMessage;
  TextInputRejectedEvent? get lastTextRejection => _lastTextRejection;
  String? get lastCompletedSessionCode => _lastCompletedSessionCode;
  String? get currentSessionCode =>
      _activeSession?.sessionCode ?? _currentSessionCode;
  String? get currentSessionTitle =>
      _activeSession?.title ?? _currentSessionTitle;
  String? get currentSessionLanguageCode =>
      _activeSession?.languageCode ?? _currentSessionLanguageCode;
  int? get currentDefaultShopId =>
      _activeSession?.defaultShopId ?? _currentDefaultShopId;
  List<AiLiveShop> get currentShops =>
      _activeSession?.shops ?? _currentShops;
  bool get hasConversationContext =>
      isInCall ||
      _feedEntries.isNotEmpty ||
      _lastEndResponse != null ||
      _currentSessionCode != null;
  List<LiveCaption> get captions => List.unmodifiable(_captions);
  List<AiLiveChart> get charts => List.unmodifiable(_charts);
  List<AiLiveSourcesBundle> get sourcesBundles =>
      List.unmodifiable(_sourcesBundles);

  List<LiveConversationItem> get feedItems {
    final items = <LiveConversationItem>[];
    for (final entry in _feedEntries) {
      switch (entry.kind) {
        case _FeedEntryKind.chart:
          final idx = _charts.indexWhere((c) => c.chartId == entry.key);
          if (idx != -1) {
            items.add(LiveConversationItem.chart(_charts[idx]));
          }
        case _FeedEntryKind.sources:
          final idx = _sourcesBundles.indexWhere(
            (b) => b.bundleId == entry.key,
          );
          if (idx != -1) {
            items.add(LiveConversationItem.sources(_sourcesBundles[idx]));
          }
        case _FeedEntryKind.caption:
          final idx = _captions.indexWhere(
            (c) => '${c.speaker}::${c.segmentId}' == entry.key,
          );
          if (idx != -1) {
            items.add(LiveConversationItem.caption(_captions[idx]));
          }
      }
    }
    return List.unmodifiable(items);
  }

  String get formattedElapsed => _formatDuration(_elapsedSeconds);
  String get formattedRemaining => _formatDuration(_remainingSeconds);

  void clearError() {
    _errorMessage = null;
    _hasSessionConflict = false;
    _conflictContinueSessionCode = null;
    _lastTextRejection = null;
    notifyListeners();
  }

  void clearTextRejection() {
    if (_lastTextRejection == null) return;
    _lastTextRejection = null;
    notifyListeners();
  }

  void resetConversationView() {
    if (isInCall) return;
    _captions.clear();
    _charts.clear();
    _sourcesBundles.clear();
    _feedEntries.clear();
    _activeStreamIdBySegment.clear();
    _lastEndResponse = null;
    _lastCompletedSessionCode = null;
    _currentSessionCode = null;
    _currentSessionTitle = null;
    _currentSessionLanguageCode = null;
    _currentDefaultShopId = null;
    _currentShops = const [];
    _hasKnownShopContext = false;
    _errorMessage = null;
    _lastTextRejection = null;
    _hasSessionConflict = false;
    _conflictContinueSessionCode = null;
    notifyListeners();
  }

  /// Loads a finished session's persisted transcripts & charts into the main
  /// conversation view so the user can continue chatting by text (`POST /message`)
  /// or seamlessly launch Direct Mode voice continuation (`POST /continue`).
  void loadSessionForContinuation(SessionDetail detail) {
    if (isInCall) return;
    _seedFeedFromDetail(detail);
    _lastEndResponse = null;
    _errorMessage = null;
    _lastTextRejection = null;
    _hasSessionConflict = false;
    _conflictContinueSessionCode = null;
    notifyListeners();
  }

  void _seedFeedFromDetail(SessionDetail detail) {
    _captions.clear();
    _charts.clear();
    _sourcesBundles.clear();
    _feedEntries.clear();
    _activeStreamIdBySegment.clear();

    _currentSessionCode = detail.summary.sessionCode;
    _currentSessionTitle = detail.summary.title;
    _currentSessionLanguageCode = detail.summary.languageCode;
    _lastCompletedSessionCode = detail.summary.sessionCode;

    for (final turn in detail.transcripts) {
      final speaker = turn.isUser ? 'user' : 'assistant';
      final segId = 'hist-seq-${turn.sequenceNo}-${turn.id}';
      _captions.add(
        LiveCaption(
          segmentId: segId,
          speaker: speaker,
          text: turn.text,
          isFinal: true,
          timestamp: turn.createdAt ?? DateTime.now(),
          sequenceNo: turn.sequenceNo,
        ),
      );
      _feedEntries.add(_FeedEntry.caption('$speaker::$segId'));

      for (final chart in turn.charts) {
        final chartKey = chart.chartId.isNotEmpty
            ? chart.chartId
            : 'hist-chart-${turn.sequenceNo}-${_charts.length}';
        final resolvedChart = chart.chartId.isNotEmpty
            ? chart
            : AiLiveChart(
                chartId: chartKey,
                intentName: chart.intentName,
                chartType: chart.chartType,
                title: chart.title,
                subtitle: chart.subtitle,
                currency: chart.currency,
                languageCode: chart.languageCode,
                library: chart.library,
                option: chart.option,
                timestampMs: chart.timestampMs,
              );
        final existingIdx = _charts.indexWhere(
          (c) => c.chartId == resolvedChart.chartId,
        );
        if (existingIdx != -1) {
          _charts[existingIdx] = resolvedChart;
        } else {
          _charts.add(resolvedChart);
          _feedEntries.add(_FeedEntry.chart(resolvedChart.chartId));
        }
      }

      if (turn.hasSources) {
        final bundle = AiLiveSourcesBundle(
          bundleId: 'hist-sources-${turn.sequenceNo}-${turn.id}',
          sessionCode: detail.summary.sessionCode,
          timestampMs: turn.timestampMs,
          sources: turn.sources,
        );
        _upsertSourcesBundle(bundle);
      }
    }
  }

  Future<bool> startCall({
    required String languageCode,
    int? shopId,
  }) async {
    if (isInCall) return false;

    _errorMessage = null;
    _lastTextRejection = null;
    _hasSessionConflict = false;
    _conflictContinueSessionCode = null;
    _isResumingCall = false;
    _lastEndResponse = null;
    _lastCompletedSessionCode = null;
    _currentSessionCode = null;
    _currentSessionTitle = null;
    _currentSessionLanguageCode = null;
    _currentDefaultShopId = null;
    _currentShops = const [];
    _hasKnownShopContext = false;
    _captions.clear();
    _charts.clear();
    _sourcesBundles.clear();
    _feedEntries.clear();
    _activeStreamIdBySegment.clear();
    _agentIdentity = null;
    _isUserSpeaking = false;
    _isAgentSpeaking = false;
    _isMicMuted = false;
    _isMicAutoMutedForVideo = false;
    _wasMicMutedBeforeVideo = false;
    _isSpeakerOn = true;
    _elapsedSeconds = 0;

    // 1. Request microphone permission before POST /add (§5.2 step 1)
    _callState = AiLiveCallState.requestingPermission;
    notifyListeners();

    final hasMicPermission = await _ensureMicrophonePermission();
    if (!hasMicPermission) {
      _callState = AiLiveCallState.idle;
      _errorMessage =
          'Microphone permission is required for AI Live voice calls.';
      _debugLog.error('Microphone permission denied');
      notifyListeners();
      return false;
    }

    // 2. Call POST /api/v18/public/ai-live-session/add (§5.2 step 2)
    _callState = AiLiveCallState.startingSession;
    notifyListeners();

    StartSessionResponse session;
    try {
      session = await _api.startAiLiveSession(
        languageCode: languageCode,
        ecomShopChanelId: shopId,
      );
    } on ApiException catch (e) {
      _callState = AiLiveCallState.idle;
      if (e.isSessionConflict) {
        _hasSessionConflict = true;
        _conflictContinueSessionCode = null;
        _errorMessage =
            'An open AI Live session already exists (409 AiLiveSessionConflict409). Recover it below to start a new call.';
      } else if (e.isShopAccessDenied) {
        _errorMessage =
            'Shop access denied (403 AiLiveShopAccessDenied403): ${e.message}';
      } else if (e.isProviderUnavailable) {
        _errorMessage =
            'Live voice provider unavailable (${e.statusCode}): ${e.message}. Please retry.';
      } else {
        _errorMessage = e.displayMessage;
      }
      notifyListeners();
      return false;
    } catch (e) {
      _callState = AiLiveCallState.idle;
      _errorMessage = 'Failed to start AI Live session: $e';
      _debugLog.error('Start session exception', detail: '$e');
      notifyListeners();
      return false;
    }

    return _connectLiveKitRoom(session);
  }

  /// Continues a finished (`COMPLETED` or `EXPIRED`) AI Live session in Direct Mode
  /// (`POST /api/v18/public/ai-live-session/continue`), keeping prior transcripts
  /// visible and connecting to the fresh segment LiveKit room.
  Future<bool> continueCall({
    required String sessionCode,
    String? languageCode,
    int? shopId,
    SessionDetail? priorDetail,
  }) async {
    if (isInCall) return false;
    final trimmedCode = sessionCode.trim();
    if (trimmedCode.isEmpty) return false;

    _errorMessage = null;
    _lastTextRejection = null;
    _hasSessionConflict = false;
    _conflictContinueSessionCode = null;
    _isResumingCall = true;
    _lastEndResponse = null;
    _agentIdentity = null;
    _isUserSpeaking = false;
    _isAgentSpeaking = false;
    _isMicMuted = false;
    _isMicAutoMutedForVideo = false;
    _wasMicMutedBeforeVideo = false;
    _isSpeakerOn = true;
    _elapsedSeconds = 0;

    if (priorDetail != null) {
      _seedFeedFromDetail(priorDetail);
    } else if (_currentSessionCode != trimmedCode) {
      _captions.clear();
      _charts.clear();
      _sourcesBundles.clear();
      _feedEntries.clear();
      _activeStreamIdBySegment.clear();
      _currentSessionCode = trimmedCode;
    }

    // 1. Request microphone permission
    _callState = AiLiveCallState.requestingPermission;
    notifyListeners();

    final hasMicPermission = await _ensureMicrophonePermission();
    if (!hasMicPermission) {
      _callState = AiLiveCallState.idle;
      _isResumingCall = false;
      _errorMessage =
          'Microphone permission is required for AI Live voice calls.';
      _debugLog.error('Microphone permission denied');
      notifyListeners();
      return false;
    }

    // 2. Best-effort preload of prior transcripts if not already in view
    _callState = AiLiveCallState.startingSession;
    notifyListeners();

    if (priorDetail == null && _feedEntries.isEmpty) {
      try {
        final fetched = await _api.getSessionDetail(
          sessionCode: trimmedCode,
          languageCode: languageCode,
        );
        _seedFeedFromDetail(fetched);
        notifyListeners();
      } catch (e) {
        _debugLog.info(
          'Skipped preloading detail before /continue',
          detail: '$e',
        );
      }
    }

    // 3. Call POST /api/v18/public/ai-live-session/continue
    StartSessionResponse session;
    try {
      session = await _api.continueAiLiveSession(
        sessionCode: trimmedCode,
        languageCode: languageCode,
        ecomShopChanelId: shopId,
      );
    } on ApiException catch (e) {
      _callState = AiLiveCallState.idle;
      _isResumingCall = false;
      if (e.isSessionConflict) {
        _hasSessionConflict = true;
        _conflictContinueSessionCode = trimmedCode;
        _errorMessage =
            'An open AI Live session already exists (409 AiLiveSessionConflict409). Recover it below to continue this session.';
      } else if (e.isSessionNotResumable) {
        _errorMessage =
            'This session cannot be continued (only COMPLETED or EXPIRED sessions are resumable): ${e.message}';
      } else if (e.isContinueUnsupportedMode) {
        _errorMessage =
            'Continue session requires Direct Mode on the backend: ${e.message}';
      } else if (e.isShopAccessDenied) {
        _errorMessage =
            'Shop access denied (403 AiLiveShopAccessDenied403): ${e.message}';
      } else if (e.isProviderUnavailable) {
        _errorMessage =
            'Live voice provider unavailable (${e.statusCode}): ${e.message}. Please retry.';
      } else {
        _errorMessage = e.displayMessage;
      }
      notifyListeners();
      return false;
    } catch (e) {
      _callState = AiLiveCallState.idle;
      _isResumingCall = false;
      _errorMessage = 'Failed to continue AI Live session: $e';
      _debugLog.error('Continue session exception', detail: '$e');
      notifyListeners();
      return false;
    }

    return _connectLiveKitRoom(session);
  }

  Future<bool> _connectLiveKitRoom(StartSessionResponse session) async {
    _activeSession = session;
    _currentSessionCode = session.sessionCode;
    if (session.hasTitle) {
      _currentSessionTitle = session.title;
    }
    _currentSessionLanguageCode = session.languageCode;
    _currentDefaultShopId = session.defaultShopId;
    _currentShops = session.shops;
    _hasKnownShopContext = true;
    _remainingSeconds = session.maxDurationSeconds;
    _callState = AiLiveCallState.connectingRoom;
    notifyListeners();

    // Create & connect LiveKit Room (§5.2 step 3)
    try {
      final room = Room(
        roomOptions: const RoomOptions(
          adaptiveStream: false,
          dynacast: false,
          defaultAudioCaptureOptions: AudioCaptureOptions(
            echoCancellation: true,
            noiseSuppression: true,
            autoGainControl: true,
          ),
          defaultAudioPublishOptions: AudioPublishOptions(
            dtx: true,
          ),
        ),
      );
      _room = room;

      // Register live caption text stream handler & RPC method BEFORE connect
      room.registerTextStreamHandler(
        'lk.transcription',
        _handleTranscriptionStream,
      );
      room.registerRpcMethod(
        openDeepLinkRpcMethod,
        (data) => handleOpenDeepLinkRpcPayload(
          data.payload,
          callerIdentity: data.callerIdentity,
          requestId: data.requestId,
        ),
      );
      _attachRoomListeners(room);

      _debugLog.livekit(
        session.isResumed
            ? 'Connecting to resumed LiveKit room (r${session.segmentNo ?? 2})'
            : 'Connecting to LiveKit room',
        detail: '${session.roomName} @ ${session.livekitUrl}',
      );

      await room.connect(
        session.livekitUrl,
        session.roomToken,
        fastConnectOptions: FastConnectOptions(
          microphone: const TrackOption(enabled: true),
          camera: const TrackOption(enabled: false),
        ),
      );

      await _applySpeakerphone(_isSpeakerOn);

      // Ensure microphone track is published (no camera)
      await room.localParticipant?.setMicrophoneEnabled(true);
      _isMicMuted = false;

      if (room.remoteParticipants.isNotEmpty) {
        final firstRemote = room.remoteParticipants.values.first;
        _agentIdentity = firstRemote.identity;
        _callState = AiLiveCallState.agentJoined;
        _debugLog.livekit(
          'Remote AI agent already in room',
          detail: firstRemote.identity,
        );
      } else {
        _callState = AiLiveCallState.connected;
        _debugLog.livekit('Connected to LiveKit room; waiting for AI agent...');
      }

      _isResumingCall = false;
      _startCountdownTimer();
      notifyListeners();
      return true;
    } catch (e) {
      _debugLog.error('LiveKit connect failed', detail: '$e');
      await _cleanupRoom();
      // Best-effort close the newly created/resumed session so user is not stuck in 409
      try {
        await _api.endAiLiveSession(
          sessionCode: session.sessionCode,
          endReason: 'client_connect_failed',
          languageCode: session.languageCode,
        );
      } catch (endErr) {
        _debugLog.error(
          'Cleanup /end failed after connect error',
          detail: '$endErr',
        );
      }
      _activeSession = null;
      _isResumingCall = false;
      _callState = AiLiveCallState.idle;
      _errorMessage = 'Could not connect to LiveKit voice room: $e';
      notifyListeners();
      return false;
    }
  }

  /// Step 2c: Sends a typed text message directly over LiveKit (`topic: "lk.chat"`)
  /// during an active call. Accepted text is echoed back as `ai_live.ui` transcript
  /// (`speaker: "user"`) and deduplicated against the optimistic bubble.
  Future<bool> sendLiveTextMessage(String rawText) async {
    final trimmed = rawText.trim();
    if (trimmed.isEmpty) return false;

    final language = _activeSession?.languageCode ?? _currentSessionLanguageCode;
    if (trimmed.length > liveTextInputMaxChars) {
      _lastTextRejection = TextInputRejectedEvent(
        sessionCode: _activeSession?.sessionCode,
        code: 'TEXT_INPUT_TOO_LONG',
        message: language == 'KH'
            ? 'សាររបស់អ្នកវែងពេក។ សូមសរសេរមិនលើសពី $liveTextInputMaxChars តួអក្សរ។'
            : 'Your message is too long. Please keep messages under $liveTextInputMaxChars characters.',
        maxChars: liveTextInputMaxChars,
        languageCode: language,
      );
      notifyListeners();
      return false;
    }

    final localParticipant = _room?.localParticipant;
    if (_liveTextSender == null && (!isLiveConnected || localParticipant == null)) {
      _errorMessage = 'Cannot send live text: voice room is not connected.';
      notifyListeners();
      return false;
    }

    _lastTextRejection = null;
    _errorMessage = null;
    _isSendingText = true;

    final pendingId = 'pending-chat-${DateTime.now().microsecondsSinceEpoch}';
    final pendingKey = 'user::$pendingId';
    _captions.add(
      LiveCaption(
        segmentId: pendingId,
        speaker: 'user',
        text: trimmed,
        isFinal: false,
        timestamp: DateTime.now(),
      ),
    );
    _feedEntries.add(_FeedEntry.caption(pendingKey));
    notifyListeners();

    try {
      if (_liveTextSender != null) {
        await _liveTextSender(trimmed, chatTextTopic);
      } else {
        await localParticipant!.sendText(
          trimmed,
          options: SendTextOptions(topic: chatTextTopic),
        );
      }
      _debugLog.livekit(
        'Sent lk.chat text',
        detail: trimmed.length > 80 ? '${trimmed.substring(0, 80)}...' : trimmed,
      );
      _isSendingText = false;
      notifyListeners();
      return true;
    } catch (e) {
      _removeCaptionBySegmentId(pendingId, speaker: 'user');
      _isSendingText = false;
      _errorMessage = 'Failed to send live text message: $e';
      _debugLog.error('LiveKit sendText(lk.chat) failed', detail: '$e');
      notifyListeners();
      return false;
    }
  }

  /// Step 3c: Sends a text message over REST (`POST /api/v18/public/ai-live-session/message`)
  /// without opening a LiveKit voice room. Starts a new session if no `sessionCode`
  /// is active, or continues the existing finished session with prior history.
  Future<SendTextMessageResponse?> sendRestTextMessage({
    required String message,
    String? sessionCode,
    String? languageCode,
    int? shopId,
  }) async {
    if (isInCall || _isSendingText) return null;
    final trimmed = message.trim();
    if (trimmed.isEmpty) return null;

    final resolvedLang = languageCode ?? _currentSessionLanguageCode ?? 'KH';
    if (trimmed.length > restTextChatMaxChars) {
      _lastTextRejection = TextInputRejectedEvent(
        sessionCode: sessionCode ?? _currentSessionCode,
        code: 'TEXT_INPUT_TOO_LONG',
        message: resolvedLang == 'KH'
            ? 'សាររបស់អ្នកវែងពេក។ សូមសរសេរមិនលើសពី $restTextChatMaxChars តួអក្សរ។'
            : 'Your message is too long. Please keep messages under $restTextChatMaxChars characters.',
        maxChars: restTextChatMaxChars,
        languageCode: resolvedLang,
      );
      notifyListeners();
      return null;
    }

    final targetSessionCode = (sessionCode != null && sessionCode.trim().isNotEmpty)
        ? sessionCode.trim()
        : _currentSessionCode;

    _errorMessage = null;
    _lastTextRejection = null;
    _lastEndResponse = null;
    _isSendingText = true;

    final pendingId = 'pending-rest-${DateTime.now().microsecondsSinceEpoch}';
    final pendingKey = 'user::$pendingId';
    _captions.add(
      LiveCaption(
        segmentId: pendingId,
        speaker: 'user',
        text: trimmed,
        isFinal: false,
        timestamp: DateTime.now(),
      ),
    );
    _feedEntries.add(_FeedEntry.caption(pendingKey));
    notifyListeners();

    try {
      final response = await _api.sendAiLiveTextMessage(
        message: trimmed,
        sessionCode: targetSessionCode,
        languageCode: languageCode,
        ecomShopChanelId: shopId,
      );

      _currentSessionCode = response.sessionCode;
      if (response.hasTitle) {
        _currentSessionTitle = response.title;
      }
      _currentSessionLanguageCode = response.languageCode;
      _currentDefaultShopId = response.defaultShopId;
      _currentShops = response.shops;
      _hasKnownShopContext = true;
      _lastCompletedSessionCode = response.sessionCode;

      // Finalize optimistic user turn in place
      final userTurn = response.userTurn;
      final pendingIdx = _captions.indexWhere(
        (c) => c.segmentId == pendingId && c.speaker == 'user',
      );
      if (pendingIdx != -1) {
        _captions[pendingIdx] = _captions[pendingIdx].copyWith(
          text: userTurn.text.isNotEmpty ? userTurn.text : trimmed,
          isFinal: true,
          timestamp: userTurn.createdAt ?? DateTime.now(),
          sequenceNo: userTurn.sequenceNo > 0 ? userTurn.sequenceNo : null,
        );
      }

      // Append assistant turn + any returned charts
      final assistantTurn = response.assistantTurn;
      final asstSegId =
          'rest-seq-${assistantTurn.sequenceNo}-${assistantTurn.id}';
      _captions.add(
        LiveCaption(
          segmentId: asstSegId,
          speaker: 'assistant',
          text: assistantTurn.text,
          isFinal: true,
          timestamp: assistantTurn.createdAt ?? DateTime.now(),
          sequenceNo:
              assistantTurn.sequenceNo > 0 ? assistantTurn.sequenceNo : null,
        ),
      );
      _feedEntries.add(_FeedEntry.caption('assistant::$asstSegId'));

      for (final chart in assistantTurn.charts) {
        final resolvedChart = chart.chartId.isNotEmpty
            ? chart
            : AiLiveChart(
                chartId:
                    'rest-chart-${assistantTurn.sequenceNo}-${_charts.length}',
                intentName: chart.intentName,
                chartType: chart.chartType,
                title: chart.title,
                subtitle: chart.subtitle,
                currency: chart.currency,
                languageCode: chart.languageCode,
                library: chart.library,
                option: chart.option,
                timestampMs: chart.timestampMs,
              );
        final existingIdx = _charts.indexWhere(
          (c) => c.chartId == resolvedChart.chartId,
        );
        if (existingIdx != -1) {
          _charts[existingIdx] = resolvedChart;
        } else {
          _charts.add(resolvedChart);
          _feedEntries.add(_FeedEntry.chart(resolvedChart.chartId));
        }
      }

      if (assistantTurn.hasSources) {
        _upsertSourcesBundle(
          AiLiveSourcesBundle(
            bundleId:
                'rest-sources-${assistantTurn.sequenceNo}-${assistantTurn.id}',
            sessionCode: response.sessionCode,
            timestampMs: assistantTurn.timestampMs,
            sources: assistantTurn.sources,
          ),
        );
      }

      _debugLog.info(
        response.isNewSession
            ? 'Started new AI text session'
            : 'Continued AI text session',
        detail:
            'session=${response.sessionCode}, turns=${userTurn.sequenceNo}/${assistantTurn.sequenceNo}, charts=${assistantTurn.charts.length}',
      );

      _isSendingText = false;
      notifyListeners();
      onRestMessageCompleted?.call(response);
      return response;
    } on ApiException catch (e) {
      _removeCaptionBySegmentId(pendingId, speaker: 'user');
      _isSendingText = false;
      if (e.isTextInputRejected) {
        _lastTextRejection = TextInputRejectedEvent(
          sessionCode: targetSessionCode,
          code: e.devcode ?? 'TEXT_INPUT_REJECTED',
          message: e.message,
          languageCode: resolvedLang,
        );
      } else if (e.isActiveSessionUseLiveChat) {
        _errorMessage =
            'This session currently has an active voice call (409 AiLiveSessionActiveUseLiveChat409). Send text in the live call or end the call first.';
      } else if (e.isSessionNotResumable) {
        _errorMessage =
            'This session cannot be continued (only COMPLETED or EXPIRED sessions are resumable): ${e.message}';
      } else {
        _errorMessage = e.displayMessage;
      }
      notifyListeners();
      return null;
    } catch (e) {
      _removeCaptionBySegmentId(pendingId, speaker: 'user');
      _isSendingText = false;
      _errorMessage = 'Failed to send text message: $e';
      _debugLog.error('POST /message exception', detail: '$e');
      notifyListeners();
      return null;
    }
  }

  Future<bool> recoverActiveSessionAndRetry({
    required String languageCode,
    int? shopId,
    bool retryStart = true,
  }) async {
    if (_isRecoveringConflict) return false;
    _isRecoveringConflict = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final activeList = await _api.listSessions(
        statusCode: 'ACTIVE',
        limit: 10,
        offset: 0,
        languageCode: languageCode,
      );
      final openSessions = <SessionSummary>[...activeList.results];

      if (openSessions.isEmpty) {
        final pendingList = await _api.listSessions(
          statusCode: 'PENDING',
          limit: 10,
          offset: 0,
          languageCode: languageCode,
        );
        openSessions.addAll(pendingList.results);
      }

      if (openSessions.isEmpty) {
        _hasSessionConflict = false;
        _debugLog.info('No open ACTIVE/PENDING sessions found during recovery');
      } else {
        for (final openSession in openSessions) {
          _debugLog.info(
            'Force ending previous open session',
            detail: '${openSession.sessionCode} (${openSession.statusCode})',
          );
          await _api.endAiLiveSession(
            sessionCode: openSession.sessionCode,
            endReason: 'user_ended',
            languageCode: languageCode,
          );
        }
        _hasSessionConflict = false;
      }

      final pendingContinueCode = _conflictContinueSessionCode;
      _conflictContinueSessionCode = null;
      _isRecoveringConflict = false;
      notifyListeners();

      if (retryStart) {
        if (pendingContinueCode != null && pendingContinueCode.isNotEmpty) {
          return await continueCall(
            sessionCode: pendingContinueCode,
            languageCode: languageCode,
            shopId: shopId,
          );
        }
        return await startCall(languageCode: languageCode, shopId: shopId);
      }
      return true;
    } on ApiException catch (e) {
      _isRecoveringConflict = false;
      _errorMessage = 'Conflict recovery failed: ${e.displayMessage}';
      notifyListeners();
      return false;
    } catch (e) {
      _isRecoveringConflict = false;
      _errorMessage = 'Conflict recovery failed: $e';
      notifyListeners();
      return false;
    }
  }

  Future<void> toggleMicMute() async {
    if (!isLiveConnected) return;
    if (_micEnabledSetter == null && _room?.localParticipant == null) return;
    final nextMuted = !_isMicMuted;
    try {
      await _setMicrophoneEnabled(!nextMuted);
      _isMicMuted = nextMuted;
      if (_isMicAutoMutedForVideo) {
        _wasMicMutedBeforeVideo = nextMuted;
      }
      _debugLog.livekit(nextMuted ? 'Microphone muted' : 'Microphone unmuted');
      notifyListeners();
    } catch (e) {
      _debugLog.error('Failed to toggle microphone', detail: '$e');
    }
  }

  /// CRITICAL audio rule (§3.4): Mute local mic (and duck remote agent audio)
  /// while a video guide WebView is open during an active call so Gemini Live
  /// does not capture and interrupt the video's narration.
  Future<void> beginVideoGuidePlayback() async {
    if (!isLiveConnected || _isMicAutoMutedForVideo) return;
    _wasMicMutedBeforeVideo = _isMicMuted;
    _isMicAutoMutedForVideo = true;

    if (!_isMicMuted) {
      try {
        await _setMicrophoneEnabled(false);
        _isMicMuted = true;
        _debugLog.livekit('Auto-muted microphone for video guide playback');
      } catch (e) {
        _debugLog.error(
          'Failed to auto-mute microphone for video guide',
          detail: '$e',
        );
      }
    }

    await _setRemoteAudioMuted(true);
    notifyListeners();
  }

  /// Restores remote agent audio and unmutes local mic after a video guide
  /// WebView closes (unless the user had manually muted before opening it).
  Future<void> endVideoGuidePlayback() async {
    if (!_isMicAutoMutedForVideo) return;
    final restoreMic = !_wasMicMutedBeforeVideo;
    _isMicAutoMutedForVideo = false;
    _wasMicMutedBeforeVideo = false;

    await _setRemoteAudioMuted(false);

    if (isLiveConnected && restoreMic && _isMicMuted) {
      try {
        await _setMicrophoneEnabled(true);
        _isMicMuted = false;
        _debugLog.livekit('Restored microphone after closing video guide');
      } catch (e) {
        _debugLog.error(
          'Failed to restore microphone after video guide',
          detail: '$e',
        );
      }
    }

    notifyListeners();
  }

  Future<void> _setMicrophoneEnabled(bool enabled) async {
    if (_micEnabledSetter != null) {
      await _micEnabledSetter(enabled);
      return;
    }
    await _room?.localParticipant?.setMicrophoneEnabled(enabled);
  }

  Future<void> _setRemoteAudioMuted(bool muted) async {
    if (_remoteAudioMuteSetter != null) {
      await _remoteAudioMuteSetter(muted);
      return;
    }
    final room = _room;
    if (room == null) return;
    for (final participant in room.remoteParticipants.values) {
      for (final pub in participant.audioTrackPublications) {
        final track = pub.track;
        if (track == null) continue;
        try {
          if (muted) {
            await track.disable();
          } else {
            await track.enable();
          }
        } catch (e) {
          _debugLog.error(
            'Failed to ${muted ? "duck" : "restore"} remote audio track',
            detail: '$e',
          );
        }
      }
    }
  }

  @visibleForTesting
  void setCallStateForTesting(
    AiLiveCallState state, {
    bool isMicMuted = false,
    List<AiLiveShop>? shops,
    String? sessionCode,
  }) {
    _callState = state;
    _isMicMuted = isMicMuted;
    if (shops != null) {
      _currentShops = shops;
      _hasKnownShopContext = true;
    }
    if (sessionCode != null) {
      _currentSessionCode = sessionCode;
    }
    notifyListeners();
  }

  Future<void> toggleSpeaker() async {
    final nextSpeaker = !_isSpeakerOn;
    await _applySpeakerphone(nextSpeaker);
    _isSpeakerOn = nextSpeaker;
    _debugLog.livekit(nextSpeaker ? 'Speakerphone ON' : 'Earpiece / Speaker OFF');
    notifyListeners();
  }

  Future<EndSessionResponse?> endCall({
    String endReason = 'user_ended',
    bool fromRemoteDisconnect = false,
  }) async {
    if (_callState == AiLiveCallState.idle ||
        _callState == AiLiveCallState.ending) {
      return _lastEndResponse;
    }

    final session = _activeSession;
    _endingManually = true;
    _callState = AiLiveCallState.ending;
    _stopCountdownTimer();
    notifyListeners();

    if (!fromRemoteDisconnect) {
      try {
        await _room?.localParticipant?.setMicrophoneEnabled(false);
      } catch (_) {}
      await _cleanupRoom();
    } else {
      await _cleanupRoom(alreadyDisconnected: true);
    }

    EndSessionResponse? endResponse;
    if (session != null && session.sessionCode.isNotEmpty) {
      try {
        endResponse = await _api.endAiLiveSession(
          sessionCode: session.sessionCode,
          endReason: endReason,
          languageCode: session.languageCode,
        );
        _lastEndResponse = endResponse;
        _lastCompletedSessionCode = session.sessionCode;
        _debugLog.info(
          'Session ended (${endResponse.status})',
          detail:
              'duration=${endResponse.durationSeconds ?? 0}s, billed=${endResponse.billedMinutes ?? "-"}m, cost=\$${endResponse.estimatedCostUsd ?? "-"}',
        );
      } on ApiException catch (e) {
        _errorMessage = 'Ended locally, but /end failed: ${e.displayMessage}';
        _lastCompletedSessionCode = session.sessionCode;
      } catch (e) {
        _errorMessage = 'Ended locally, but /end failed: $e';
        _lastCompletedSessionCode = session.sessionCode;
      }
    }

    if (session != null && session.sessionCode.isNotEmpty) {
      _currentSessionCode = session.sessionCode;
      if (session.hasTitle) {
        _currentSessionTitle = session.title;
      }
      _currentSessionLanguageCode = session.languageCode;
      _currentDefaultShopId = session.defaultShopId;
      _currentShops = session.shops;
    }

    _activeSession = null;
    _isResumingCall = false;
    _isUserSpeaking = false;
    _isAgentSpeaking = false;
    _isMicAutoMutedForVideo = false;
    _wasMicMutedBeforeVideo = false;
    _agentIdentity = null;
    _callState = AiLiveCallState.idle;
    _endingManually = false;
    notifyListeners();

    if (session != null && session.sessionCode.isNotEmpty) {
      onCallEnded?.call(session.sessionCode);
    }

    return endResponse;
  }

  // ---------------------------------------------------------------------------
  // LiveKit Events & lk.transcription Streaming (§5.2 & §5.3)
  // ---------------------------------------------------------------------------

  void _attachRoomListeners(Room room) {
    _roomListener?.dispose();
    final listener = room.createListener();
    _roomListener = listener;

    listener
      ..on<ParticipantConnectedEvent>((event) {
        _agentIdentity = event.participant.identity;
        if (_callState == AiLiveCallState.connected ||
            _callState == AiLiveCallState.connectingRoom) {
          _callState = AiLiveCallState.agentJoined;
        }
        _debugLog.livekit(
          'ParticipantConnected',
          detail: 'identity=${event.participant.identity}',
        );
        notifyListeners();
      })
      ..on<ParticipantDisconnectedEvent>((event) {
        _debugLog.livekit(
          'ParticipantDisconnected',
          detail: 'identity=${event.participant.identity}',
        );
        if (_agentIdentity == event.participant.identity) {
          _agentIdentity = null;
          _isAgentSpeaking = false;
          if (_callState == AiLiveCallState.agentJoined) {
            _callState = AiLiveCallState.connected;
          }
        }
        notifyListeners();
      })
      ..on<ActiveSpeakersChangedEvent>((event) {
        final localId = _room?.localParticipant?.identity;
        var userSpeaking = false;
        var agentSpeaking = false;
        for (final speaker in event.speakers) {
          if (speaker.identity == localId) {
            userSpeaking = true;
          } else {
            agentSpeaking = true;
          }
        }
        if (userSpeaking != _isUserSpeaking ||
            agentSpeaking != _isAgentSpeaking) {
          _isUserSpeaking = userSpeaking;
          _isAgentSpeaking = agentSpeaking;
          notifyListeners();
        }
      })
      ..on<DataReceivedEvent>((event) {
        handleUiDataPacket(event.data, topic: event.topic);
      })
      ..on<TrackSubscribedEvent>((event) {
        if (_isMicAutoMutedForVideo && event.track is RemoteAudioTrack) {
          unawaited(event.track.disable());
        }
      })
      ..on<RoomReconnectingEvent>((_) {
        _debugLog.livekit('RoomReconnecting');
      })
      ..on<RoomReconnectedEvent>((_) {
        _debugLog.livekit('RoomReconnected');
      })
      ..on<RoomDisconnectedEvent>((event) {
        _debugLog.livekit(
          'RoomDisconnected',
          detail: 'reason=${event.reason}',
        );
        if (!_endingManually && _activeSession != null) {
          final reason =
              _remainingSeconds <= 0 ? 'client_timeout' : 'connection_error';
          unawaited(endCall(endReason: reason, fromRemoteDisconnect: true));
        }
      });
  }

  Future<void> _handleTranscriptionStream(
    TextStreamReader reader,
    String participantIdentity,
  ) async {
    final info = reader.info;
    final attrs = info?.attributes ?? const <String, String>{};

    // Ignore non-transcription chat messages if any (§5.3)
    if (attrs['lk.transcribed_track_id'] == null) {
      return;
    }

    final segmentId =
        (attrs['lk.segment_id'] != null && attrs['lk.segment_id']!.isNotEmpty)
        ? attrs['lk.segment_id']!
        : (info?.id ?? 'seg-${DateTime.now().microsecondsSinceEpoch}');
    final streamId = info?.id ?? segmentId;
    final finalAttr = (attrs['lk.transcription_final'] ?? '').toLowerCase();
    final isFinal = finalAttr == 'true' || finalAttr == '1';
    final isUser = participantIdentity == _room?.localParticipant?.identity;
    final timestamp = (info != null && info.timestamp > 0)
        ? DateTime.fromMillisecondsSinceEpoch(info.timestamp, isUtc: true)
              .toLocal()
        : DateTime.now();

    _debugLog.transcription(
      '${isUser ? "user" : "assistant"} stream ($segmentId)',
      detail: 'final=$isFinal track=${attrs['lk.transcribed_track_id']}',
    );

    try {
      await consumeTranscriptionByteChunks(
        chunks: reader.map((chunk) => chunk.content),
        segmentId: segmentId,
        streamId: streamId,
        speaker: isUser ? 'user' : 'assistant',
        isFinal: isFinal,
        timestamp: timestamp,
      );
    } catch (e) {
      _debugLog.error('Transcription stream decode error', detail: '$e');
    }
  }

  @visibleForTesting
  Future<void> consumeTranscriptionByteChunks({
    required Stream<List<int>> chunks,
    required String segmentId,
    required String streamId,
    required String speaker,
    required bool isFinal,
    required DateTime timestamp,
  }) async {
    final sink = _ChunkedCaptionSink((decodedText) {
      if (decodedText.isEmpty) return;
      upsertTranscriptionChunk(
        segmentId: segmentId,
        streamId: streamId,
        speaker: speaker,
        chunkText: decodedText,
        isFinal: isFinal,
        timestamp: timestamp,
      );
    });
    final utf8Sink = const Utf8Decoder(
      allowMalformed: true,
    ).startChunkedConversion(sink);

    await for (final bytes in chunks) {
      if (bytes.isEmpty) continue;
      utf8Sink.add(bytes);
    }
    utf8Sink.close();

    if (isFinal) {
      final key = '$speaker::$segmentId';
      if (_activeStreamIdBySegment[key] == streamId) {
        _activeStreamIdBySegment.remove(key);
      }
    }
  }

  @visibleForTesting
  void handleUiDataPacket(List<int> data, {String? topic}) {
    if (topic != uiDataTopic || data.isEmpty) return;

    Map<String, dynamic> payload;
    try {
      final decoded = jsonDecode(utf8.decode(data, allowMalformed: true));
      if (decoded is! Map) return;
      payload = decoded.map((k, v) => MapEntry(k.toString(), v));
    } catch (e) {
      _debugLog.error('Invalid ai_live.ui JSON packet', detail: '$e');
      return;
    }

    final type = payload['type']?.toString();
    final timestampMs = _parseInt(payload['timestamp_ms']);

    if (type == 'transcript') {
      _handleUiTranscriptPayload(payload, timestampMs: timestampMs);
    } else if (type == 'chart') {
      _handleUiChartPayload(payload, timestampMs: timestampMs);
    } else if (type == 'sources') {
      _handleUiSourcesPayload(payload, timestampMs: timestampMs);
    } else if (type == 'text_input_rejected') {
      _handleUiTextInputRejectedPayload(payload, timestampMs: timestampMs);
    } else {
      _debugLog.livekit(
        'Ignored ai_live.ui packet',
        detail: 'type=${type ?? "null"}',
      );
    }
  }

  /// Handles incoming LiveKit RPC `open_deep_link` from the voice agent (§4).
  /// Always returns a JSON string `{"ok": true}` or `{"ok": false, "reason": "..."}`.
  @visibleForTesting
  Future<String> handleOpenDeepLinkRpcPayload(
    String payload, {
    String? callerIdentity,
    String? requestId,
  }) async {
    final request = DeepLinkRpcRequest.tryParsePayload(payload);
    if (request == null || request.deepLink.isEmpty) {
      _debugLog.error(
        'RPC open_deep_link invalid payload',
        detail: 'caller=${callerIdentity ?? "-"} req=${requestId ?? "-"}',
      );
      return const DeepLinkRpcResult.failure(
        DeepLinkRpcResult.reasonUnsupportedRoute,
      ).toJsonString();
    }

    _debugLog.livekit(
      'RPC open_deep_link',
      detail:
          '${request.deepLink} (title=${request.title ?? "-"}, caller=${callerIdentity ?? "-"})',
    );

    final handler = onOpenDeepLinkRpc;
    if (handler == null) {
      _debugLog.error('RPC open_deep_link rejected: no app router attached');
      return const DeepLinkRpcResult.failure(
        DeepLinkRpcResult.reasonNotAvailable,
      ).toJsonString();
    }

    try {
      final result = await handler(request);
      _debugLog.livekit(
        'RPC open_deep_link -> ${result.ok ? "ok" : result.reason ?? "failed"}',
        detail: request.deepLink,
      );
      return result.toJsonString();
    } catch (e) {
      _debugLog.error('RPC open_deep_link handler error', detail: '$e');
      return const DeepLinkRpcResult.failure(
        DeepLinkRpcResult.reasonNotAvailable,
      ).toJsonString();
    }
  }

  void _handleUiSourcesPayload(
    Map<String, dynamic> payload, {
    int? timestampMs,
  }) {
    final bundle = AiLiveSourcesBundle.fromJson(payload);
    if (bundle.isEmpty) {
      _debugLog.livekit('Ignored empty ai_live.ui sources packet');
      return;
    }

    final summary = bundle.sources
        .map((s) => '${s.sourceType ?? "guide"}:${s.title}')
        .join(' | ');
    _debugLog.livekit(
      'ai_live.ui sources (${bundle.sources.length})',
      detail: summary.length > 140 ? '${summary.substring(0, 140)}...' : summary,
    );

    _upsertSourcesBundle(bundle);
    notifyListeners();
  }

  void _upsertSourcesBundle(AiLiveSourcesBundle bundle) {
    final existingIdx = _sourcesBundles.indexWhere(
      (b) => b.bundleId == bundle.bundleId,
    );
    if (existingIdx != -1) {
      _sourcesBundles[existingIdx] = bundle;
    } else {
      _sourcesBundles.add(bundle);
      _feedEntries.add(_FeedEntry.sources(bundle.bundleId));
    }
  }

  void _handleUiTextInputRejectedPayload(
    Map<String, dynamic> payload, {
    int? timestampMs,
  }) {
    final event = TextInputRejectedEvent.fromJson(
      payload,
      timestampMs: timestampMs,
    );
    _removeLatestPendingChatCaption();
    _lastTextRejection = event;
    _debugLog.error(
      'ai_live.ui text_input_rejected (${event.code})',
      detail: event.message,
    );
    notifyListeners();
  }

  void _removeCaptionBySegmentId(String segmentId, {required String speaker}) {
    final idx = _captions.indexWhere(
      (c) => c.segmentId == segmentId && c.speaker == speaker,
    );
    if (idx != -1) {
      _captions.removeAt(idx);
    }
    final key = '$speaker::$segmentId';
    _feedEntries.removeWhere(
      (e) => e.kind == _FeedEntryKind.caption && e.key == key,
    );
  }

  void _removeLatestPendingChatCaption() {
    for (var i = _captions.length - 1; i >= 0; i--) {
      final candidate = _captions[i];
      if (candidate.speaker == 'user' &&
          !candidate.isFinal &&
          candidate.segmentId.startsWith('pending-chat-')) {
        _removeCaptionBySegmentId(candidate.segmentId, speaker: 'user');
        return;
      }
    }
  }

  void _handleUiTranscriptPayload(
    Map<String, dynamic> payload, {
    int? timestampMs,
  }) {
    final text = payload['text']?.toString().trim() ?? '';
    if (text.isEmpty) return;

    final speakerRaw = payload['speaker']?.toString().toLowerCase() ?? 'assistant';
    final speaker = speakerRaw == 'user' ? 'user' : 'assistant';
    final sequenceNo = _parseInt(payload['sequence_no']);
    final segmentId = sequenceNo != null
        ? 'ui-seq-$sequenceNo'
        : 'ui-${DateTime.now().microsecondsSinceEpoch}';
    final now = DateTime.now();

    _debugLog.transcription(
      'ai_live.ui $speaker${sequenceNo != null ? " #$sequenceNo" : ""}',
      detail: text.length > 100 ? '${text.substring(0, 100)}...' : text,
    );

    // 1. Update in place if we already received this sequence_no
    if (sequenceNo != null) {
      final bySeqIdx = _captions.indexWhere(
        (c) => c.sequenceNo == sequenceNo && c.speaker == speaker,
      );
      if (bySeqIdx != -1) {
        _captions[bySeqIdx] = _captions[bySeqIdx].copyWith(
          text: text,
          isFinal: true,
          timestamp: now,
          sequenceNo: sequenceNo,
        );
        notifyListeners();
        return;
      }
    }

    // 2. Deduplicate against a recent lk.transcription caption or optimistic
    // lk.chat pending user bubble from the same speaker
    final normalizedIncoming = _normalizeCaptionText(text);
    for (var i = _captions.length - 1; i >= 0 && i >= _captions.length - 4; i--) {
      final candidate = _captions[i];
      if (candidate.speaker == speaker &&
          candidate.sequenceNo == null &&
          _normalizeCaptionText(candidate.text) == normalizedIncoming) {
        _captions[i] = candidate.copyWith(
          text: text,
          isFinal: true,
          timestamp: now,
          sequenceNo: sequenceNo,
        );
        notifyListeners();
        return;
      }
    }

    // 2b. If an optimistic lk.chat user bubble was redacted (e.g. [REDACTED]),
    // replace the oldest unconfirmed pending-chat bubble in place to avoid duplicates
    if (speaker == 'user') {
      final pendingIdx = _captions.indexWhere(
        (c) =>
            c.speaker == 'user' &&
            !c.isFinal &&
            c.sequenceNo == null &&
            c.segmentId.startsWith('pending-chat-'),
      );
      if (pendingIdx != -1) {
        _captions[pendingIdx] = _captions[pendingIdx].copyWith(
          text: text,
          isFinal: true,
          timestamp: now,
          sequenceNo: sequenceNo,
        );
        notifyListeners();
        return;
      }
    }

    // 3. Append as a new finalized caption
    final caption = LiveCaption(
      segmentId: segmentId,
      speaker: speaker,
      text: text,
      isFinal: true,
      timestamp: now,
      sequenceNo: sequenceNo,
    );
    _captions.add(caption);
    _feedEntries.add(_FeedEntry.caption('$speaker::$segmentId'));
    notifyListeners();
  }

  void _handleUiChartPayload(
    Map<String, dynamic> payload, {
    int? timestampMs,
  }) {
    final rawChart = payload['chart'];
    if (rawChart is! Map) {
      _debugLog.error('ai_live.ui chart packet missing chart object');
      return;
    }

    final chartMap = rawChart.map((k, v) => MapEntry(k.toString(), v));
    var chart = AiLiveChart.fromJson(chartMap, timestampMs: timestampMs);
    if (chart.option.isEmpty) {
      _debugLog.error(
        'ai_live.ui chart packet has empty option',
        detail: 'chart_id=${chart.chartId}',
      );
      return;
    }

    if (chart.chartId.isEmpty) {
      chart = AiLiveChart(
        chartId: 'chart-${DateTime.now().microsecondsSinceEpoch}',
        intentName: chart.intentName,
        chartType: chart.chartType,
        title: chart.title,
        subtitle: chart.subtitle,
        currency: chart.currency,
        languageCode: chart.languageCode,
        library: chart.library,
        option: chart.option,
        timestampMs: chart.timestampMs,
      );
    }

    _debugLog.livekit(
      'ai_live.ui chart (${chart.chartType})',
      detail: '${chart.title} [${chart.chartId}]',
    );

    final existingIdx = _charts.indexWhere((c) => c.chartId == chart.chartId);
    if (existingIdx != -1) {
      _charts[existingIdx] = chart;
    } else {
      _charts.add(chart);
      _feedEntries.add(_FeedEntry.chart(chart.chartId));
    }
    notifyListeners();
  }

  static String _normalizeCaptionText(String raw) {
    return raw.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();
  }

  static int? _parseInt(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value.toString());
  }

  @visibleForTesting
  void upsertTranscriptionChunk({
    required String segmentId,
    required String streamId,
    required String speaker,
    required String chunkText,
    required bool isFinal,
    required DateTime timestamp,
  }) {
    final existingIdx = _captions.indexWhere(
      (c) => c.segmentId == segmentId && c.speaker == speaker,
    );
    final key = '$speaker::$segmentId';

    if (existingIdx == -1) {
      _activeStreamIdBySegment[key] = streamId;
      _captions.add(
        LiveCaption(
          segmentId: segmentId,
          speaker: speaker,
          text: chunkText,
          isFinal: isFinal,
          timestamp: timestamp,
        ),
      );
      _feedEntries.add(_FeedEntry.caption(key));
    } else {
      final previous = _captions[existingIdx];
      final activeStream = _activeStreamIdBySegment[key];
      final updatedText = activeStream == streamId
          ? '${previous.text}$chunkText'
          : chunkText;
      _activeStreamIdBySegment[key] = streamId;
      _captions[existingIdx] = previous.copyWith(
        text: updatedText,
        isFinal: isFinal,
        timestamp: timestamp,
      );
    }

    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------------

  Future<bool> _ensureMicrophonePermission() async {
    if (_micPermissionRequester != null) {
      return _micPermissionRequester();
    }
    if (kIsWeb ||
        (defaultTargetPlatform != TargetPlatform.android &&
            defaultTargetPlatform != TargetPlatform.iOS)) {
      return true;
    }
    final status = await Permission.microphone.request();
    return status.isGranted;
  }

  Future<void> _applySpeakerphone(bool enabled) async {
    if (kIsWeb ||
        (defaultTargetPlatform != TargetPlatform.android &&
            defaultTargetPlatform != TargetPlatform.iOS)) {
      return;
    }
    try {
      await AudioManager.instance.setSpeakerOutputPreferred(enabled);
    } catch (e) {
      _debugLog.error('setSpeakerOutputPreferred($enabled) failed', detail: '$e');
    }
  }

  void _startCountdownTimer() {
    _stopCountdownTimer();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      _elapsedSeconds += 1;
      if (_remainingSeconds > 0) {
        _remainingSeconds -= 1;
      }
      notifyListeners();

      if (_remainingSeconds <= 0 && !_endingManually) {
        _debugLog.info('Max session duration reached; ending call');
        unawaited(endCall(endReason: 'client_timeout'));
      }
    });
  }

  void _stopCountdownTimer() {
    _countdownTimer?.cancel();
    _countdownTimer = null;
  }

  Future<void> _cleanupRoom({bool alreadyDisconnected = false}) async {
    final listener = _roomListener;
    _roomListener = null;
    await listener?.dispose();

    final room = _room;
    _room = null;
    if (room != null) {
      try {
        room.unregisterTextStreamHandler('lk.transcription');
      } catch (_) {}
      try {
        room.unregisterRpcMethod(openDeepLinkRpcMethod);
      } catch (_) {}
      if (!alreadyDisconnected) {
        try {
          await room.disconnect();
        } catch (_) {}
      }
      try {
        await room.dispose();
      } catch (_) {}
    }
  }

  static String _formatDuration(int totalSeconds) {
    final safe = totalSeconds < 0 ? 0 : totalSeconds;
    final minutes = (safe ~/ 60).toString().padLeft(2, '0');
    final seconds = (safe % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  @override
  void dispose() {
    _stopCountdownTimer();
    unawaited(_cleanupRoom());
    super.dispose();
  }
}

class _ChunkedCaptionSink implements Sink<String> {
  _ChunkedCaptionSink(this._onDecoded);

  final void Function(String) _onDecoded;

  @override
  void add(String data) => _onDecoded(data);

  @override
  void close() {}
}

enum _FeedEntryKind { caption, chart, sources }

class _FeedEntry {
  const _FeedEntry.caption(this.key) : kind = _FeedEntryKind.caption;
  const _FeedEntry.chart(this.key) : kind = _FeedEntryKind.chart;
  const _FeedEntry.sources(this.key) : kind = _FeedEntryKind.sources;

  final String key;
  final _FeedEntryKind kind;
}
