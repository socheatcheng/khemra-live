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

class AiLiveController extends ChangeNotifier {
  AiLiveController({
    required this._api,
    required this._debugLog,
    this._micPermissionRequester,
  });

  final KhemraApiClient _api;
  final DebugLogStore _debugLog;
  final MicPermissionRequester? _micPermissionRequester;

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
  String? _errorMessage;
  String? _lastCompletedSessionCode;

  static const String uiDataTopic = 'ai_live.ui';

  final List<LiveCaption> _captions = [];
  final List<AiLiveChart> _charts = [];
  final List<_FeedEntry> _feedEntries = [];
  final Map<String, String> _activeStreamIdBySegment = {};

  Room? _room;
  EventsListener<RoomEvent>? _roomListener;
  Timer? _countdownTimer;
  bool _endingManually = false;
  CallEndedCallback? onCallEnded;

  AiLiveCallState get callState => _callState;
  bool get isInCall => _callState != AiLiveCallState.idle;
  bool get isConnecting =>
      _callState == AiLiveCallState.requestingPermission ||
      _callState == AiLiveCallState.startingSession ||
      _callState == AiLiveCallState.connectingRoom;
  bool get isLiveConnected =>
      _callState == AiLiveCallState.connected ||
      _callState == AiLiveCallState.agentJoined;
  StartSessionResponse? get activeSession => _activeSession;
  EndSessionResponse? get lastEndResponse => _lastEndResponse;
  bool get isMicMuted => _isMicMuted;
  bool get isSpeakerOn => _isSpeakerOn;
  bool get isUserSpeaking => _isUserSpeaking;
  bool get isAgentSpeaking => _isAgentSpeaking;
  String? get agentIdentity => _agentIdentity;
  int get elapsedSeconds => _elapsedSeconds;
  int get remainingSeconds => _remainingSeconds;
  bool get hasSessionConflict => _hasSessionConflict;
  bool get isRecoveringConflict => _isRecoveringConflict;
  String? get errorMessage => _errorMessage;
  String? get lastCompletedSessionCode => _lastCompletedSessionCode;
  List<LiveCaption> get captions => List.unmodifiable(_captions);
  List<AiLiveChart> get charts => List.unmodifiable(_charts);

  List<LiveConversationItem> get feedItems {
    final items = <LiveConversationItem>[];
    for (final entry in _feedEntries) {
      if (entry.isChart) {
        final idx = _charts.indexWhere((c) => c.chartId == entry.key);
        if (idx != -1) {
          items.add(LiveConversationItem.chart(_charts[idx]));
        }
      } else {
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
    notifyListeners();
  }

  void resetConversationView() {
    if (isInCall) return;
    _captions.clear();
    _charts.clear();
    _feedEntries.clear();
    _activeStreamIdBySegment.clear();
    _lastEndResponse = null;
    _lastCompletedSessionCode = null;
    _errorMessage = null;
    _hasSessionConflict = false;
    notifyListeners();
  }

  Future<bool> startCall({
    required String languageCode,
    int? shopId,
  }) async {
    if (isInCall) return false;

    _errorMessage = null;
    _hasSessionConflict = false;
    _lastEndResponse = null;
    _lastCompletedSessionCode = null;
    _captions.clear();
    _charts.clear();
    _feedEntries.clear();
    _activeStreamIdBySegment.clear();
    _agentIdentity = null;
    _isUserSpeaking = false;
    _isAgentSpeaking = false;
    _isMicMuted = false;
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

    _activeSession = session;
    _remainingSeconds = session.maxDurationSeconds;
    _callState = AiLiveCallState.connectingRoom;
    notifyListeners();

    // 3. Create & connect LiveKit Room (§5.2 step 3)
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

      // Register live caption text stream handler BEFORE connect (§5.2 & §5.3)
      room.registerTextStreamHandler('lk.transcription', _handleTranscriptionStream);
      _attachRoomListeners(room);

      _debugLog.livekit(
        'Connecting to LiveKit room',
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

      _startCountdownTimer();
      notifyListeners();
      return true;
    } catch (e) {
      _debugLog.error('LiveKit connect failed', detail: '$e');
      await _cleanupRoom();
      // Best-effort close the newly created session so user is not stuck in 409
      try {
        await _api.endAiLiveSession(
          sessionCode: session.sessionCode,
          endReason: 'client_connect_failed',
          languageCode: session.languageCode,
        );
      } catch (endErr) {
        _debugLog.error('Cleanup /end failed after connect error', detail: '$endErr');
      }
      _activeSession = null;
      _callState = AiLiveCallState.idle;
      _errorMessage = 'Could not connect to LiveKit voice room: $e';
      notifyListeners();
      return false;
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

      _isRecoveringConflict = false;
      notifyListeners();

      if (retryStart) {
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
    final localParticipant = _room?.localParticipant;
    if (localParticipant == null || !isLiveConnected) return;
    final nextMuted = !_isMicMuted;
    try {
      await localParticipant.setMicrophoneEnabled(!nextMuted);
      _isMicMuted = nextMuted;
      _debugLog.livekit(nextMuted ? 'Microphone muted' : 'Microphone unmuted');
      notifyListeners();
    } catch (e) {
      _debugLog.error('Failed to toggle microphone', detail: '$e');
    }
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

    _activeSession = null;
    _isUserSpeaking = false;
    _isAgentSpeaking = false;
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
    } else {
      _debugLog.livekit(
        'Ignored ai_live.ui packet',
        detail: 'type=${type ?? "null"}',
      );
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

    // 2. Deduplicate against a recent lk.transcription caption from same speaker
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

class _FeedEntry {
  const _FeedEntry.caption(this.key) : isChart = false;
  const _FeedEntry.chart(this.key) : isChart = true;

  final String key;
  final bool isChart;
}
