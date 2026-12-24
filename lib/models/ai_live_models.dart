import 'dart:convert';

class AiLiveShop {
  const AiLiveShop({
    required this.id,
    required this.name,
    required this.role,
  });

  final int id;
  final String name;
  final String role;

  factory AiLiveShop.fromJson(Map<String, dynamic> json) {
    return AiLiveShop(
      id: _asInt(json['id']) ?? 0,
      name: json['name']?.toString() ?? 'Shop',
      role: json['role']?.toString() ?? '',
    );
  }
}

class StartSessionResponse {
  const StartSessionResponse({
    required this.sessionCode,
    required this.roomName,
    required this.roomToken,
    required this.livekitUrl,
    required this.maxDurationSeconds,
    required this.languageCode,
    required this.providerUsed,
    required this.shops,
    this.defaultShopId,
    this.isResumed = false,
    this.segmentNo,
    this.sequenceOffset = 0,
    this.title,
    this.devcode,
    this.message,
  });

  final String sessionCode;
  final String roomName;
  final String roomToken;
  final String livekitUrl;
  final int maxDurationSeconds;
  final String languageCode;
  final String providerUsed;
  final int? defaultShopId;
  final List<AiLiveShop> shops;
  final bool isResumed;
  final int? segmentNo;
  final int sequenceOffset;
  final String? title;
  final String? devcode;
  final String? message;

  bool get hasTitle => title != null && title!.trim().isNotEmpty;

  factory StartSessionResponse.fromJson(Map<String, dynamic> json) {
    final messages = json['messages'] as Map<String, dynamic>?;
    final data = (messages?['data'] as Map<String, dynamic>?) ?? json;
    final rawShops = data['shops'] as List<dynamic>? ?? const [];
    final rawTitle = data['title']?.toString().trim();

    return StartSessionResponse(
      sessionCode: data['session_code']?.toString() ?? '',
      roomName: data['room_name']?.toString() ?? '',
      roomToken: data['room_token']?.toString() ?? '',
      livekitUrl: data['livekit_url']?.toString() ?? '',
      maxDurationSeconds: _asInt(data['max_duration_seconds']) ?? 900,
      languageCode: data['language_code']?.toString() ?? 'KH',
      providerUsed: data['provider_used']?.toString() ?? 'direct',
      defaultShopId: _asInt(data['default_shop_id']),
      shops: rawShops
          .whereType<Map<String, dynamic>>()
          .map(AiLiveShop.fromJson)
          .toList(growable: false),
      isResumed: data['is_resumed'] == true,
      segmentNo: _asInt(data['segment_no']),
      sequenceOffset: _asInt(data['sequence_offset']) ?? 0,
      title: (rawTitle != null && rawTitle.isNotEmpty) ? rawTitle : null,
      devcode: messages?['devcode']?.toString(),
      message: messages?['text']?.toString(),
    );
  }
}

class SendTextMessageResponse {
  const SendTextMessageResponse({
    required this.sessionCode,
    required this.isNewSession,
    required this.languageCode,
    required this.shops,
    required this.userTurn,
    required this.assistantTurn,
    this.title,
    this.defaultShopId,
    this.devcode,
    this.message,
  });

  final String sessionCode;
  final bool isNewSession;
  final String? title;
  final String languageCode;
  final int? defaultShopId;
  final List<AiLiveShop> shops;
  final TranscriptTurn userTurn;
  final TranscriptTurn assistantTurn;
  final String? devcode;
  final String? message;

  bool get hasTitle => title != null && title!.trim().isNotEmpty;

  factory SendTextMessageResponse.fromJson(Map<String, dynamic> json) {
    final messages = json['messages'] as Map<String, dynamic>?;
    final data = (messages?['data'] as Map<String, dynamic>?) ?? json;
    final rawShops = data['shops'] as List<dynamic>? ?? const [];
    final rawTitle = data['title']?.toString().trim();
    final rawUserTurn = data['user_turn'] as Map<String, dynamic>? ?? const {};
    final rawAssistantTurn =
        data['assistant_turn'] as Map<String, dynamic>? ?? const {};

    return SendTextMessageResponse(
      sessionCode: data['session_code']?.toString() ?? '',
      isNewSession: data['is_new_session'] == true,
      title: (rawTitle != null && rawTitle.isNotEmpty) ? rawTitle : null,
      languageCode: data['language_code']?.toString() ?? 'KH',
      defaultShopId: _asInt(data['default_shop_id']),
      shops: rawShops
          .whereType<Map<String, dynamic>>()
          .map(AiLiveShop.fromJson)
          .toList(growable: false),
      userTurn: TranscriptTurn.fromJson(rawUserTurn),
      assistantTurn: TranscriptTurn.fromJson(rawAssistantTurn),
      devcode: messages?['devcode']?.toString(),
      message: messages?['text']?.toString(),
    );
  }
}

class TextInputRejectedEvent {
  const TextInputRejectedEvent({
    required this.code,
    required this.message,
    this.sessionCode,
    this.maxChars,
    this.languageCode,
    this.timestampMs,
  });

  final String? sessionCode;
  final String code;
  final String message;
  final int? maxChars;
  final String? languageCode;
  final int? timestampMs;

  factory TextInputRejectedEvent.fromJson(
    Map<String, dynamic> json, {
    int? timestampMs,
  }) {
    final code = json['code']?.toString() ?? 'TEXT_INPUT_REJECTED';
    final rawMsg = json['message']?.toString().trim();
    return TextInputRejectedEvent(
      sessionCode: json['session_code']?.toString(),
      code: code,
      message: (rawMsg != null && rawMsg.isNotEmpty)
          ? rawMsg
          : 'Message was rejected ($code).',
      maxChars: _asInt(json['max_chars']),
      languageCode: json['language_code']?.toString(),
      timestampMs: timestampMs ?? _asInt(json['timestamp_ms']),
    );
  }
}

class EndSessionResponse {
  const EndSessionResponse({
    required this.sessionCode,
    required this.roomName,
    required this.status,
    required this.closed,
    required this.alreadyClosed,
    required this.roomClosed,
    this.endedAt,
    this.durationSeconds,
    this.billedMinutes,
    this.estimatedCostUsd,
    this.endReason,
    this.devcode,
    this.message,
  });

  final String sessionCode;
  final String roomName;
  final String status;
  final bool closed;
  final bool alreadyClosed;
  final bool roomClosed;
  final DateTime? endedAt;
  final int? durationSeconds;
  final String? billedMinutes;
  final String? estimatedCostUsd;
  final String? endReason;
  final String? devcode;
  final String? message;

  factory EndSessionResponse.fromJson(Map<String, dynamic> json) {
    final messages = json['messages'] as Map<String, dynamic>?;
    final data = (messages?['data'] as Map<String, dynamic>?) ?? json;
    return EndSessionResponse(
      sessionCode: data['session_code']?.toString() ?? '',
      roomName: data['room_name']?.toString() ?? '',
      status: data['status']?.toString() ?? 'COMPLETED',
      closed: data['closed'] == true,
      alreadyClosed: data['already_closed'] == true,
      roomClosed: data['room_closed'] == true,
      endedAt: _asDateTime(data['ended_at']),
      durationSeconds: _asInt(data['duration_seconds']),
      billedMinutes: data['billed_minutes']?.toString(),
      estimatedCostUsd: data['estimated_cost_usd']?.toString(),
      endReason: data['end_reason']?.toString(),
      devcode: messages?['devcode']?.toString(),
      message: messages?['text']?.toString(),
    );
  }
}

class SessionSummary {
  const SessionSummary({
    required this.id,
    required this.sessionCode,
    required this.roomName,
    this.title,
    required this.statusCode,
    required this.statusName,
    required this.languageCode,
    required this.maxDurationSeconds,
    this.startedAt,
    this.endedAt,
    this.durationSeconds,
    this.billedMinutes,
    this.estimatedCostUsd,
    this.endReason,
    this.isUsageSynced = false,
    this.createdAt,
    this.updatedAt,
  });

  final int id;
  final String sessionCode;
  final String roomName;
  final String? title;
  final String statusCode;
  final String statusName;
  final String languageCode;
  final int maxDurationSeconds;
  final DateTime? startedAt;
  final DateTime? endedAt;
  final int? durationSeconds;
  final String? billedMinutes;
  final String? estimatedCostUsd;
  final String? endReason;
  final bool isUsageSynced;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  bool get isOpen => statusCode == 'ACTIVE' || statusCode == 'PENDING';
  bool get isResumable => statusCode == 'COMPLETED' || statusCode == 'EXPIRED';
  bool get hasTitle => title != null && title!.trim().isNotEmpty;

  factory SessionSummary.fromJson(Map<String, dynamic> json) {
    final statusRef =
        json['ai_live_session_status_ref'] as Map<String, dynamic>?;
    final statusObj = json['ai_live_session_status'] as Map<String, dynamic>?;
    final statusCode =
        statusRef?['code']?.toString() ??
        json['status']?.toString() ??
        'UNKNOWN';
    final statusName = statusObj?['name']?.toString() ?? statusCode;
    final rawTitle = json['title']?.toString().trim();

    return SessionSummary(
      id: _asInt(json['id']) ?? 0,
      sessionCode: json['session_code']?.toString() ?? '',
      roomName: json['room_name']?.toString() ?? '',
      title: (rawTitle != null && rawTitle.isNotEmpty) ? rawTitle : null,
      statusCode: statusCode,
      statusName: statusName,
      languageCode: json['language_code']?.toString() ?? 'KH',
      maxDurationSeconds: _asInt(json['max_duration_seconds']) ?? 900,
      startedAt: _asDateTime(json['started_at']),
      endedAt: _asDateTime(json['ended_at']),
      durationSeconds: _asInt(json['duration_seconds']),
      billedMinutes: json['billed_minutes']?.toString(),
      estimatedCostUsd: json['estimated_cost_usd']?.toString(),
      endReason: json['end_reason']?.toString(),
      isUsageSynced: json['is_usage_synced'] == true,
      createdAt: _asDateTime(json['created_at']),
      updatedAt: _asDateTime(json['updated_at']),
    );
  }
}

class SessionListResponse {
  const SessionListResponse({
    required this.count,
    required this.results,
    this.next,
    this.previous,
  });

  final int count;
  final String? next;
  final String? previous;
  final List<SessionSummary> results;

  bool get hasMore => next != null && next!.isNotEmpty;

  factory SessionListResponse.fromJson(Map<String, dynamic> json) {
    final data = (json['data'] as Map<String, dynamic>?) ?? json;
    final rawList = data['results'] as List<dynamic>? ?? const [];
    return SessionListResponse(
      count: _asInt(data['count']) ?? rawList.length,
      next: data['next']?.toString(),
      previous: data['previous']?.toString(),
      results: rawList
          .whereType<Map<String, dynamic>>()
          .map(SessionSummary.fromJson)
          .toList(growable: false),
    );
  }
}

class AiLiveChart {
  const AiLiveChart({
    required this.chartId,
    required this.intentName,
    required this.chartType,
    required this.title,
    this.subtitle,
    this.currency,
    this.languageCode,
    this.library = 'echarts',
    required this.option,
    this.timestampMs,
  });

  final String chartId;
  final String intentName;
  final String chartType;
  final String title;
  final String? subtitle;
  final String? currency;
  final String? languageCode;
  final String library;
  final Map<String, dynamic> option;
  final int? timestampMs;

  bool get hasSubtitle => subtitle != null && subtitle!.trim().isNotEmpty;

  String get optionJson => jsonEncode(option);

  factory AiLiveChart.fromJson(
    Map<String, dynamic> json, {
    int? timestampMs,
  }) {
    final rawOption = json['option'];
    final optionMap = rawOption is Map
        ? rawOption.map((k, v) => MapEntry(k.toString(), v))
        : const <String, dynamic>{};
    final rawSubtitle = json['subtitle']?.toString().trim();
    final rawCurrency = json['currency']?.toString().trim();

    return AiLiveChart(
      chartId: json['chart_id']?.toString() ?? '',
      intentName: json['intent_name']?.toString() ?? '',
      chartType: json['chart_type']?.toString() ?? 'bar',
      title: json['title']?.toString().trim() ?? '',
      subtitle: (rawSubtitle != null && rawSubtitle.isNotEmpty)
          ? rawSubtitle
          : null,
      currency: (rawCurrency != null && rawCurrency.isNotEmpty)
          ? rawCurrency
          : null,
      languageCode: json['language_code']?.toString(),
      library: json['library']?.toString() ?? 'echarts',
      option: optionMap,
      timestampMs: timestampMs ?? _asInt(json['timestamp_ms']),
    );
  }
}

class TranscriptTurn {
  const TranscriptTurn({
    required this.id,
    required this.sequenceNo,
    required this.speaker,
    required this.text,
    this.languageCode,
    this.timestampMs,
    this.charts = const [],
    this.createdAt,
  });

  final int id;
  final int sequenceNo;
  final String speaker;
  final String text;
  final String? languageCode;
  final int? timestampMs;
  final List<AiLiveChart> charts;
  final DateTime? createdAt;

  bool get isUser => speaker.toLowerCase() == 'user';
  bool get hasCharts => charts.isNotEmpty;

  factory TranscriptTurn.fromJson(Map<String, dynamic> json) {
    final rawCharts = json['charts'];
    final parsedCharts = rawCharts is List
        ? rawCharts
              .whereType<Map>()
              .map(
                (item) => AiLiveChart.fromJson(
                  item.map((k, v) => MapEntry(k.toString(), v)),
                ),
              )
              .toList(growable: false)
        : const <AiLiveChart>[];

    return TranscriptTurn(
      id: _asInt(json['id']) ?? 0,
      sequenceNo: _asInt(json['sequence_no']) ?? 0,
      speaker: json['speaker']?.toString() ?? 'assistant',
      text: json['text']?.toString() ?? '',
      languageCode: json['language_code']?.toString(),
      timestampMs: _asInt(json['timestamp_ms']),
      charts: parsedCharts,
      createdAt: _asDateTime(json['created_at']),
    );
  }
}

class SessionDetail {
  const SessionDetail({
    required this.summary,
    required this.transcripts,
  });

  final SessionSummary summary;
  final List<TranscriptTurn> transcripts;

  factory SessionDetail.fromJson(Map<String, dynamic> json) {
    final data = json['data'] as Map<String, dynamic>?;
    final results = (data?['results'] as Map<String, dynamic>?) ?? json;
    final rawTranscripts = results['transcripts'] as List<dynamic>? ?? const [];
    final turns =
        rawTranscripts
            .whereType<Map<String, dynamic>>()
            .map(TranscriptTurn.fromJson)
            .toList()
          ..sort((a, b) => a.sequenceNo.compareTo(b.sequenceNo));

    return SessionDetail(
      summary: SessionSummary.fromJson(results),
      transcripts: List.unmodifiable(turns),
    );
  }
}

class LiveCaption {
  const LiveCaption({
    required this.segmentId,
    required this.speaker,
    required this.text,
    required this.isFinal,
    required this.timestamp,
    this.sequenceNo,
  });

  final String segmentId;
  final String speaker; // 'user' | 'assistant'
  final String text;
  final bool isFinal;
  final DateTime timestamp;
  final int? sequenceNo;

  bool get isUser => speaker == 'user';

  LiveCaption copyWith({
    String? text,
    bool? isFinal,
    DateTime? timestamp,
    int? sequenceNo,
  }) {
    return LiveCaption(
      segmentId: segmentId,
      speaker: speaker,
      text: text ?? this.text,
      isFinal: isFinal ?? this.isFinal,
      timestamp: timestamp ?? this.timestamp,
      sequenceNo: sequenceNo ?? this.sequenceNo,
    );
  }
}

enum LiveConversationItemType { caption, chart }

class LiveConversationItem {
  const LiveConversationItem.caption(this.caption)
      : type = LiveConversationItemType.caption,
        chart = null;

  const LiveConversationItem.chart(this.chart)
      : type = LiveConversationItemType.chart,
        caption = null;

  final LiveConversationItemType type;
  final LiveCaption? caption;
  final AiLiveChart? chart;
}

int? _asInt(dynamic value) {
  if (value == null) return null;
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value.toString());
}

DateTime? _asDateTime(dynamic value) {
  if (value == null) return null;
  final raw = value.toString().trim();
  if (raw.isEmpty) return null;
  return DateTime.tryParse(raw)?.toLocal();
}
