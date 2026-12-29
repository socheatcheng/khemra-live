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

class AiLiveSource {
  const AiLiveSource({
    required this.n,
    required this.title,
    this.segmentId,
    this.knowledgeTitle,
    this.sourceType,
    this.fileUrl,
    this.viewerUrl,
    this.deepLink,
    this.language,
    this.isFallback = false,
    this.startSeconds,
    this.endSeconds,
    this.durationSeconds,
    this.pageStart,
    this.pageEnd,
    this.pageCount,
  });

  final int n;
  final String? segmentId;
  final String title;
  final String? knowledgeTitle;
  final String? sourceType; // 'video' | 'pdf' | 'text'
  final String? fileUrl;
  final String? viewerUrl;
  final String? deepLink;
  final String? language; // 'km' | 'en' | 'zh'
  final bool isFallback;
  final double? startSeconds;
  final double? endSeconds;
  final double? durationSeconds;
  final int? pageStart;
  final int? pageEnd;
  final int? pageCount;

  String get normalizedType => (sourceType ?? '').trim().toLowerCase();
  bool get isVideo => normalizedType == 'video';
  bool get isPdf => normalizedType == 'pdf';
  bool get isText => normalizedType == 'text';
  bool get hasKnowledgeTitle =>
      knowledgeTitle != null &&
      knowledgeTitle!.trim().isNotEmpty &&
      knowledgeTitle!.trim() != title.trim();

  /// Prefers gateway-signed `viewer_url`, falling back to `file_url`.
  /// Strictly restricts schemes to `http`/`https` with a non-empty host.
  String? get preferredViewerUrl =>
      _validHttpUrl(viewerUrl) ?? _validHttpUrl(fileUrl);

  bool get hasOpenableGuide => preferredViewerUrl != null;
  bool get hasDeepLink => deepLink != null && deepLink!.trim().isNotEmpty;

  String? get formattedTimestampRange {
    final start = startSeconds;
    if (start == null || start < 0) return null;
    final startLabel = _formatSeconds(start);
    final end = endSeconds;
    if (end != null && end > start) {
      return '$startLabel–${_formatSeconds(end)}';
    }
    return startLabel;
  }

  String? get formattedPageRange {
    final start = pageStart;
    if (start == null || start <= 0) return null;
    final end = pageEnd;
    final range = (end != null && end > start) ? 'p. $start–$end' : 'p. $start';
    final total = pageCount;
    if (total != null && total > 0) {
      return '$range / $total';
    }
    return range;
  }

  factory AiLiveSource.fromJson(
    Map<String, dynamic> json, {
    int fallbackRank = 1,
  }) {
    final rawTitle = json['title']?.toString().trim() ?? '';
    final rawKnowledgeTitle = json['knowledge_title']?.toString().trim();
    final rawSegmentId = json['segment_id']?.toString().trim();
    final rawSourceType = json['source_type']?.toString().trim();
    final rawFileUrl = json['file_url']?.toString().trim();
    final rawViewerUrl = json['viewer_url']?.toString().trim();
    final rawDeepLink = json['deep_link']?.toString().trim();
    final rawLang = json['language']?.toString().trim();

    return AiLiveSource(
      n: _asInt(json['n']) ?? fallbackRank,
      segmentId: (rawSegmentId != null && rawSegmentId.isNotEmpty)
          ? rawSegmentId
          : null,
      title: rawTitle,
      knowledgeTitle:
          (rawKnowledgeTitle != null && rawKnowledgeTitle.isNotEmpty)
          ? rawKnowledgeTitle
          : null,
      sourceType: (rawSourceType != null && rawSourceType.isNotEmpty)
          ? rawSourceType
          : null,
      fileUrl: (rawFileUrl != null && rawFileUrl.isNotEmpty)
          ? rawFileUrl
          : null,
      viewerUrl: (rawViewerUrl != null && rawViewerUrl.isNotEmpty)
          ? rawViewerUrl
          : null,
      deepLink: (rawDeepLink != null && rawDeepLink.isNotEmpty)
          ? rawDeepLink
          : null,
      language: (rawLang != null && rawLang.isNotEmpty) ? rawLang : null,
      isFallback: json['is_fallback'] == true,
      startSeconds:
          _asDouble(json['start_seconds']) ??
          _asDouble(json['start_time_seconds']),
      endSeconds:
          _asDouble(json['end_seconds']) ?? _asDouble(json['end_time_seconds']),
      durationSeconds: _asDouble(json['duration_seconds']),
      pageStart: _asInt(json['page_start']),
      pageEnd: _asInt(json['page_end']),
      pageCount: _asInt(json['page_count']),
    );
  }

  static String? _validHttpUrl(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final uri = Uri.tryParse(trimmed);
    if (uri == null) return null;
    final scheme = uri.scheme.toLowerCase();
    if ((scheme != 'https' && scheme != 'http') || uri.host.isEmpty) {
      return null;
    }
    return trimmed;
  }

  static String _formatSeconds(double seconds) {
    final total = seconds.isFinite && seconds >= 0 ? seconds.floor() : 0;
    final hours = total ~/ 3600;
    final minutes = (total % 3600) ~/ 60;
    final secs = (total % 60).toString().padLeft(2, '0');
    if (hours > 0) {
      return '$hours:${minutes.toString().padLeft(2, '0')}:$secs';
    }
    return '$minutes:$secs';
  }
}

class AiLiveSourcesBundle {
  const AiLiveSourcesBundle({
    required this.bundleId,
    required this.sources,
    this.sessionCode,
    this.timestampMs,
  });

  static const int maxSourcesPerPacket = 3;

  final String bundleId;
  final String? sessionCode;
  final int? timestampMs;
  final List<AiLiveSource> sources;

  bool get isEmpty => sources.isEmpty;
  bool get isNotEmpty => sources.isNotEmpty;

  factory AiLiveSourcesBundle.fromJson(
    Map<String, dynamic> json, {
    String? fallbackBundleId,
  }) {
    final timestampMs = _asInt(json['timestamp_ms']);
    final rawSources = json['sources'];
    final parsed = <AiLiveSource>[];
    if (rawSources is List) {
      for (final item in rawSources) {
        if (parsed.length >= maxSourcesPerPacket) break;
        if (item is! Map) continue;
        final source = AiLiveSource.fromJson(
          item.map((k, v) => MapEntry(k.toString(), v)),
          fallbackRank: parsed.length + 1,
        );
        if (source.title.isEmpty) continue;
        parsed.add(source);
      }
    }

    final rawSessionCode = json['session_code']?.toString().trim();
    final fingerprint = parsed
        .map((s) => s.segmentId ?? s.title)
        .join('|');
    final resolvedId =
        fallbackBundleId ??
        'sources-${timestampMs ?? 0}-${fingerprint.hashCode}';

    return AiLiveSourcesBundle(
      bundleId: resolvedId,
      sessionCode: (rawSessionCode != null && rawSessionCode.isNotEmpty)
          ? rawSessionCode
          : null,
      timestampMs: timestampMs,
      sources: List.unmodifiable(parsed),
    );
  }
}

class DeepLinkRpcRequest {
  const DeepLinkRpcRequest({
    this.version = 1,
    this.sessionCode,
    required this.deepLink,
    this.title,
    this.segmentId,
  });

  final int version;
  final String? sessionCode;
  final String deepLink;
  final String? title;
  final String? segmentId;

  factory DeepLinkRpcRequest.fromJson(Map<String, dynamic> json) {
    final rawSessionCode = json['session_code']?.toString().trim();
    final rawTitle = json['title']?.toString().trim();
    final rawSegmentId = json['segment_id']?.toString().trim();
    return DeepLinkRpcRequest(
      version: _asInt(json['version']) ?? 1,
      sessionCode: (rawSessionCode != null && rawSessionCode.isNotEmpty)
          ? rawSessionCode
          : null,
      deepLink: (json['deep_link']?.toString() ?? '').trim(),
      title: (rawTitle != null && rawTitle.isNotEmpty) ? rawTitle : null,
      segmentId: (rawSegmentId != null && rawSegmentId.isNotEmpty)
          ? rawSegmentId
          : null,
    );
  }

  static DeepLinkRpcRequest? tryParsePayload(String payload) {
    try {
      final decoded = jsonDecode(payload);
      if (decoded is! Map) return null;
      return DeepLinkRpcRequest.fromJson(
        decoded.map((k, v) => MapEntry(k.toString(), v)),
      );
    } catch (_) {
      return null;
    }
  }
}

class DeepLinkRpcResult {
  const DeepLinkRpcResult._({
    required this.ok,
    this.reason,
  });

  const DeepLinkRpcResult.success() : this._(ok: true);

  const DeepLinkRpcResult.failure(String reason)
    : this._(ok: false, reason: reason);

  static const String reasonUnsupportedRoute = 'unsupported_route';
  static const String reasonSellerRequired = 'seller_required';
  static const String reasonPermissionDenied = 'permission_denied';
  static const String reasonUserCancelled = 'user_cancelled';
  static const String reasonNotAvailable = 'not_available';
  static const int maxReasonLength = 50;

  final bool ok;
  final String? reason;

  String toJsonString() {
    if (ok) {
      return jsonEncode({'ok': true});
    }
    final cleaned = (reason ?? reasonNotAvailable).trim();
    final safeReason = cleaned.isEmpty
        ? reasonNotAvailable
        : (cleaned.length > maxReasonLength
              ? cleaned.substring(0, maxReasonLength)
              : cleaned);
    return jsonEncode({'ok': false, 'reason': safeReason});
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
    this.sources = const [],
    this.createdAt,
  });

  final int id;
  final int sequenceNo;
  final String speaker;
  final String text;
  final String? languageCode;
  final int? timestampMs;
  final List<AiLiveChart> charts;
  final List<AiLiveSource> sources;
  final DateTime? createdAt;

  bool get isUser => speaker.toLowerCase() == 'user';
  bool get hasCharts => charts.isNotEmpty;
  bool get hasSources => sources.isNotEmpty;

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

    final rawSources = json['sources'];
    final parsedSources = <AiLiveSource>[];
    if (rawSources is List) {
      for (final item in rawSources) {
        if (parsedSources.length >= AiLiveSourcesBundle.maxSourcesPerPacket) {
          break;
        }
        if (item is! Map) continue;
        final parsed = AiLiveSource.fromJson(
          item.map((k, v) => MapEntry(k.toString(), v)),
          fallbackRank: parsedSources.length + 1,
        );
        if (parsed.title.isEmpty) continue;
        parsedSources.add(parsed);
      }
    }

    return TranscriptTurn(
      id: _asInt(json['id']) ?? 0,
      sequenceNo: _asInt(json['sequence_no']) ?? 0,
      speaker: json['speaker']?.toString() ?? 'assistant',
      text: json['text']?.toString() ?? '',
      languageCode: json['language_code']?.toString(),
      timestampMs: _asInt(json['timestamp_ms']),
      charts: parsedCharts,
      sources: List.unmodifiable(parsedSources),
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

enum LiveConversationItemType { caption, chart, sources }

class LiveConversationItem {
  const LiveConversationItem.caption(this.caption)
      : type = LiveConversationItemType.caption,
        chart = null,
        sourcesBundle = null;

  const LiveConversationItem.chart(this.chart)
      : type = LiveConversationItemType.chart,
        caption = null,
        sourcesBundle = null;

  const LiveConversationItem.sources(this.sourcesBundle)
      : type = LiveConversationItemType.sources,
        caption = null,
        chart = null;

  final LiveConversationItemType type;
  final LiveCaption? caption;
  final AiLiveChart? chart;
  final AiLiveSourcesBundle? sourcesBundle;
}

int? _asInt(dynamic value) {
  if (value == null) return null;
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value.toString());
}

double? _asDouble(dynamic value) {
  if (value == null) return null;
  if (value is double) return value;
  if (value is num) return value.toDouble();
  return double.tryParse(value.toString());
}

DateTime? _asDateTime(dynamic value) {
  if (value == null) return null;
  final raw = value.toString().trim();
  if (raw.isEmpty) return null;
  return DateTime.tryParse(raw)?.toLocal();
}
