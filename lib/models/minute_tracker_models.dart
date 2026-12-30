import 'dart:math' as math;

/// Allowed audio validation rules matching Section 1 & Section 5B of
/// `AI_MINUTE_TRACKER_API_INTEGRATION.md`.
class MinuteAudioRules {
  const MinuteAudioRules._();

  static const int maxFileSizeBytes = 524288000; // 500 MB

  static const List<String> allowedExtensions = ['m4a', 'mp3', 'wav'];

  static const Set<String> allowedMimeTypes = {
    'audio/mp4',
    'audio/m4a',
    'audio/x-m4a',
    'audio/mpeg',
    'audio/mp3',
    'audio/wav',
    'audio/x-wav',
    'audio/wave',
  };

  /// Maps a file name or extension to a canonical allowed MIME type.
  /// Returns `null` if the extension is not supported.
  static String? mimeTypeFromFilename(String filename) {
    final lower = filename.trim().toLowerCase();
    if (lower.endsWith('.m4a') || lower == 'm4a') {
      return 'audio/mp4';
    }
    if (lower.endsWith('.mp3') || lower == 'mp3') {
      return 'audio/mpeg';
    }
    if (lower.endsWith('.wav') || lower == 'wav') {
      return 'audio/wav';
    }
    return null;
  }

  static bool isMimeTypeAllowed(String mimeType) =>
      allowedMimeTypes.contains(mimeType.trim().toLowerCase());

  static String? validateAudioFile({
    required String filename,
    required int sizeBytes,
    String? explicitMimeType,
  }) {
    final mime = explicitMimeType ?? mimeTypeFromFilename(filename);
    if (mime == null || !isMimeTypeAllowed(mime)) {
      return 'Unsupported audio format. Allowed: .m4a, .mp3, .wav.';
    }
    if (sizeBytes < 0) {
      return 'Invalid audio file size.';
    }
    if (sizeBytes > maxFileSizeBytes) {
      return 'Audio file exceeds 500 MB limit (${formatBytes(sizeBytes)}).';
    }
    return null;
  }

  /// Downsamples / normalizes raw amplitude peaks into at most [maxBars]
  /// integers clamped strictly to `0..100` as required by `confirm-upload`.
  static List<int> normalizeWaveformPeaks(
    List<num> rawPeaks, {
    int maxBars = 64,
  }) {
    if (rawPeaks.isEmpty) return const [];
    final clamped = rawPeaks
        .map((v) => v.round().clamp(0, 100))
        .toList(growable: false);
    if (clamped.length <= maxBars) {
      return clamped;
    }

    final bucketSize = clamped.length / maxBars;
    final result = <int>[];
    for (var i = 0; i < maxBars; i++) {
      final start = (i * bucketSize).floor();
      final end = math.min(((i + 1) * bucketSize).ceil(), clamped.length);
      var maxVal = 0;
      for (var j = start; j < end; j++) {
        if (clamped[j] > maxVal) maxVal = clamped[j];
      }
      result.add(maxVal.clamp(0, 100));
    }
    return result;
  }

  /// Generates deterministic fallback waveform peaks (`0..100`) from raw file
  /// bytes when uploading a pre-recorded file without live recorder samples.
  static List<int> synthesizeWaveformFromBytes(
    List<int> bytes, {
    int bars = 48,
  }) {
    if (bytes.isEmpty || bars <= 0) return const [];
    final step = math.max(1, bytes.length ~/ bars);
    final peaks = <int>[];
    for (var i = 0; i < bars; i++) {
      final start = (i * step).clamp(0, bytes.length - 1);
      final end = math.min(start + math.min(step, 512), bytes.length);
      var energy = 0;
      var count = 0;
      for (var j = start; j < end; j++) {
        energy += (bytes[j] - 128).abs();
        count++;
      }
      final avg = count == 0 ? 0 : (energy / count);
      final normalized = ((avg / 128.0) * 100).round().clamp(12, 95);
      peaks.add(normalized);
    }
    return peaks;
  }

  static String formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  static String formatDurationSeconds(int seconds) {
    final safe = seconds < 0 ? 0 : seconds;
    final hours = safe ~/ 3600;
    final minutes = (safe % 3600) ~/ 60;
    final secs = safe % 60;
    if (hours > 0) {
      return '${hours.toString().padLeft(2, '0')}:'
          '${minutes.toString().padLeft(2, '0')}:'
          '${secs.toString().padLeft(2, '0')}';
    }
    return '${minutes.toString().padLeft(2, '0')}:'
        '${secs.toString().padLeft(2, '0')}';
  }

  static String formatTimestampMs(int ms) {
    return formatDurationSeconds((ms / 1000).floor());
  }
}

// ---------------------------------------------------------------------------
// Parsing helpers
// ---------------------------------------------------------------------------

int _asInt(dynamic value, {int fallback = 0}) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '') ?? fallback;
}

int? _asNullableInt(dynamic value) {
  if (value == null) return null;
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value.toString());
}

DateTime? _parseDate(dynamic value) {
  if (value == null) return null;
  return DateTime.tryParse(value.toString());
}

Map<String, dynamic> _extractMessagesData(Map<String, dynamic> json) {
  final messages = json['messages'];
  if (messages is Map<String, dynamic>) {
    final data = messages['data'];
    if (data is Map<String, dynamic>) {
      return data;
    }
  }
  final data = json['data'];
  if (data is Map<String, dynamic>) {
    return data;
  }
  return json;
}

List<dynamic> _extractMessagesResults(Map<String, dynamic> json) {
  final data = _extractMessagesData(json);
  final results = data['results'];
  if (results is List) {
    return results;
  }
  return const [];
}

// ---------------------------------------------------------------------------
// A. Status Reference Lists
// ---------------------------------------------------------------------------

class StatusRef {
  const StatusRef({
    required this.id,
    required this.code,
  });

  final int id;
  final String code;

  factory StatusRef.fromJson(Map<String, dynamic> json) {
    return StatusRef(
      id: _asInt(json['id']),
      code: json['code']?.toString() ?? '',
    );
  }
}

class MeetingStatusItem {
  const MeetingStatusItem({
    required this.id,
    required this.name,
    required this.languageCode,
    required this.ref,
  });

  final int id;
  final String name;
  final String languageCode;
  final StatusRef ref;

  String get code => ref.code;

  factory MeetingStatusItem.fromJson(Map<String, dynamic> json) {
    final refMap = json['meeting_status_ref'];
    return MeetingStatusItem(
      id: _asInt(json['id']),
      name: json['name']?.toString() ?? '',
      languageCode: json['language_code']?.toString() ?? 'EN',
      ref: refMap is Map<String, dynamic>
          ? StatusRef.fromJson(refMap)
          : const StatusRef(id: 0, code: ''),
    );
  }

  static List<MeetingStatusItem> listFromEnvelope(Map<String, dynamic> json) {
    return _extractMessagesResults(json)
        .whereType<Map<String, dynamic>>()
        .map(MeetingStatusItem.fromJson)
        .toList();
  }
}

class AiProcessingJobStatusItem {
  const AiProcessingJobStatusItem({
    required this.id,
    required this.name,
    required this.languageCode,
    required this.ref,
  });

  final int id;
  final String name;
  final String languageCode;
  final StatusRef ref;

  String get code => ref.code;

  factory AiProcessingJobStatusItem.fromJson(Map<String, dynamic> json) {
    final refMap = json['ai_processing_job_status_ref'];
    return AiProcessingJobStatusItem(
      id: _asInt(json['id']),
      name: json['name']?.toString() ?? '',
      languageCode: json['language_code']?.toString() ?? 'EN',
      ref: refMap is Map<String, dynamic>
          ? StatusRef.fromJson(refMap)
          : const StatusRef(id: 0, code: ''),
    );
  }

  static List<AiProcessingJobStatusItem> listFromEnvelope(
    Map<String, dynamic> json,
  ) {
    return _extractMessagesResults(json)
        .whereType<Map<String, dynamic>>()
        .map(AiProcessingJobStatusItem.fromJson)
        .toList();
  }
}

// ---------------------------------------------------------------------------
// B. Audio Upload & Meeting Lifecycle
// ---------------------------------------------------------------------------

class RequestUploadUrlResponse {
  const RequestUploadUrlResponse({
    required this.meetingId,
    required this.audioFilePath,
    required this.audioMimeType,
    required this.uploadUrl,
    required this.expiresIn,
    required this.statusCode,
  });

  final int meetingId;
  final String audioFilePath;
  final String audioMimeType;
  final String uploadUrl;
  final int expiresIn;
  final String statusCode;

  factory RequestUploadUrlResponse.fromEnvelope(Map<String, dynamic> json) {
    final data = _extractMessagesData(json);
    return RequestUploadUrlResponse(
      meetingId: _asInt(data['meeting_id']),
      audioFilePath: data['audio_file_path']?.toString() ?? '',
      audioMimeType: data['audio_mime_type']?.toString() ?? 'audio/mp4',
      uploadUrl: data['upload_url']?.toString() ?? '',
      expiresIn: _asInt(data['expires_in'], fallback: 900),
      statusCode: data['status_code']?.toString() ?? 'UPLOADING',
    );
  }
}

class ConfirmUploadResponse {
  const ConfirmUploadResponse({
    required this.meetingId,
    required this.jobId,
    required this.externalJobId,
    required this.statusCode,
  });

  final int meetingId;
  final int jobId;
  final String externalJobId;
  final String statusCode;

  factory ConfirmUploadResponse.fromEnvelope(Map<String, dynamic> json) {
    final data = _extractMessagesData(json);
    return ConfirmUploadResponse(
      meetingId: _asInt(data['meeting_id']),
      jobId: _asInt(data['job_id']),
      externalJobId: data['external_job_id']?.toString() ?? '',
      statusCode: data['status_code']?.toString() ?? 'QUEUED',
    );
  }
}

class AiProcessingJob {
  const AiProcessingJob({
    required this.id,
    required this.externalJobId,
    required this.sttModel,
    required this.llmModel,
    required this.statusCode,
    required this.statusName,
    required this.attemptCount,
    this.errorMessage,
    required this.billedAudioSeconds,
    this.startedAt,
    this.completedAt,
    this.createdAt,
    this.estimatedMinSeconds,
    this.estimatedMaxSeconds,
    this.elapsedSeconds,
    this.estimatedRemainingSeconds,
  });

  final int id;
  final String externalJobId;
  final String sttModel;
  final String llmModel;
  final String statusCode;
  final String statusName;
  final int attemptCount;
  final String? errorMessage;
  final int billedAudioSeconds;
  final DateTime? startedAt;
  final DateTime? completedAt;
  final DateTime? createdAt;

  /// Estimated total duration for a normal run (seconds). `null` once terminal.
  final int? estimatedMinSeconds;

  /// Safe upper total duration including a stall retry buffer (seconds). `null` once terminal.
  final int? estimatedMaxSeconds;

  /// Seconds elapsed since `started_at` (or `created_at`). `null` once terminal.
  final int? elapsedSeconds;

  /// Approximate seconds remaining (`max(5, estimatedMax - elapsed)`). `null` once terminal.
  final int? estimatedRemainingSeconds;

  bool get isTerminal =>
      statusCode == 'SUCCEEDED' ||
      statusCode == 'COMPLETED' ||
      statusCode == 'FAILED';

  bool get hasEta =>
      !isTerminal &&
      estimatedMinSeconds != null &&
      estimatedMaxSeconds != null &&
      elapsedSeconds != null;

  bool get isAlmostDone => hasEta && elapsedSeconds! >= estimatedMinSeconds!;

  /// Range-based ETA copy that avoids frozen `0:00` countdowns on retries:
  /// - While `elapsed_seconds < estimated_min_seconds`: `"Estimated time: ~1–2 min"`
  /// - Once `elapsed_seconds >= estimated_min_seconds`: `"Almost done…"`
  String? get estimatedTimeLabel {
    if (!hasEta) return null;
    if (isAlmostDone) return 'Almost done…';
    final range = formatEtaRange(estimatedMinSeconds!, estimatedMaxSeconds!);
    return 'Estimated time: ~$range';
  }

  /// Soft progress ratio in `0.0..0.95` while running within the expected range.
  /// Returns `null` once `isAlmostDone` so the UI can switch to an indeterminate
  /// indicator instead of appearing stuck at 100%.
  double? get estimatedProgress {
    if (!hasEta || isAlmostDone) return null;
    final minSec = estimatedMinSeconds!;
    if (minSec <= 0) return null;
    return (elapsedSeconds! / minSec).clamp(0.05, 0.95);
  }

  /// Formats a min–max ETA window in seconds into a concise human-readable range.
  ///
  /// Example: `formatEtaRange(69, 119)` -> `'1–2 min'`.
  static String formatEtaRange(int minSeconds, int maxSeconds) {
    final safeMin = math.max(0, math.min(minSeconds, maxSeconds));
    final safeMax = math.max(safeMin, math.max(minSeconds, maxSeconds));

    if (safeMax < 60) {
      return safeMin == safeMax ? '$safeMin sec' : '$safeMin–$safeMax sec';
    }
    if (safeMin < 60) {
      final maxMin = (safeMax / 60).ceil();
      return '<1–$maxMin min';
    }
    final minMin = math.max(1, (safeMin / 60).round());
    final maxMin = math.max(minMin, (safeMax / 60).round());
    return minMin == maxMin ? '$minMin min' : '$minMin–$maxMin min';
  }

  factory AiProcessingJob.fromJson(Map<String, dynamic> json) {
    final ref = json['ai_processing_job_status_ref'];
    final statusObj = json['ai_processing_job_status'];
    final code = ref is Map<String, dynamic>
        ? (ref['code']?.toString() ?? '')
        : (statusObj is Map<String, dynamic> &&
                  statusObj['ai_processing_job_status_ref']
                      is Map<String, dynamic>
              ? (statusObj['ai_processing_job_status_ref']['code']?.toString() ??
                    '')
              : '');
    final name = statusObj is Map<String, dynamic>
        ? (statusObj['name']?.toString() ?? code)
        : code;

    return AiProcessingJob(
      id: _asInt(json['id']),
      externalJobId: json['external_job_id']?.toString() ?? '',
      sttModel: json['stt_model']?.toString() ?? '',
      llmModel: json['llm_model']?.toString() ?? '',
      statusCode: code,
      statusName: name,
      attemptCount: _asInt(json['attempt_count'], fallback: 1),
      errorMessage: json['error_message']?.toString(),
      billedAudioSeconds: _asInt(json['billed_audio_seconds']),
      startedAt: _parseDate(json['started_at']),
      completedAt: _parseDate(json['completed_at']),
      createdAt: _parseDate(json['created_at']),
      estimatedMinSeconds: _asNullableInt(json['estimated_min_seconds']),
      estimatedMaxSeconds: _asNullableInt(json['estimated_max_seconds']),
      elapsedSeconds: _asNullableInt(json['elapsed_seconds']),
      estimatedRemainingSeconds: _asNullableInt(
        json['estimated_remaining_seconds'],
      ),
    );
  }
}

class MeetingStatusPollResponse {
  const MeetingStatusPollResponse({
    required this.meetingId,
    required this.statusCode,
    this.updatedAt,
    this.job,
  });

  final int meetingId;
  final String statusCode;
  final DateTime? updatedAt;
  final AiProcessingJob? job;

  bool get isInProgress =>
      statusCode == 'QUEUED' || statusCode == 'PROCESSING';
  bool get isCompleted => statusCode == 'COMPLETED';
  bool get isFailed => statusCode == 'FAILED';

  factory MeetingStatusPollResponse.fromEnvelope(Map<String, dynamic> json) {
    final data = _extractMessagesData(json);
    final rawJob = data['job'];
    return MeetingStatusPollResponse(
      meetingId: _asInt(data['meeting_id']),
      statusCode: data['status_code']?.toString() ?? 'UNKNOWN',
      updatedAt: _parseDate(data['updated_at']),
      job: rawJob is Map<String, dynamic>
          ? AiProcessingJob.fromJson(rawJob)
          : null,
    );
  }
}

class MeetingSpeaker {
  const MeetingSpeaker({
    required this.id,
    required this.meetingId,
    required this.diarizationLabel,
    required this.displayName,
    this.linkedUserId,
    this.linkedUserName,
  });

  final int id;
  final int meetingId;
  final String diarizationLabel;
  final String displayName;
  final int? linkedUserId;
  final String? linkedUserName;

  String get effectiveName =>
      displayName.trim().isNotEmpty ? displayName.trim() : diarizationLabel;

  factory MeetingSpeaker.fromJson(Map<String, dynamic> json) {
    return MeetingSpeaker(
      id: _asInt(json['id']),
      meetingId: _asInt(json['meeting_id']),
      diarizationLabel: json['diarization_label']?.toString() ?? 'Speaker',
      displayName: json['display_name']?.toString() ??
          json['diarization_label']?.toString() ??
          'Speaker',
      linkedUserId: _asNullableInt(json['linked_user_id']),
      linkedUserName: json['linked_user_name']?.toString(),
    );
  }

  factory MeetingSpeaker.fromEnvelope(Map<String, dynamic> json) {
    return MeetingSpeaker.fromJson(_extractMessagesData(json));
  }
}

class MeetingCounts {
  const MeetingCounts({
    required this.transcriptSegments,
    required this.tasks,
    required this.notes,
    required this.hasNextMeeting,
  });

  final int transcriptSegments;
  final int tasks;
  final int notes;
  final bool hasNextMeeting;

  MeetingCounts copyWith({
    int? transcriptSegments,
    int? tasks,
    int? notes,
    bool? hasNextMeeting,
  }) {
    return MeetingCounts(
      transcriptSegments: transcriptSegments ?? this.transcriptSegments,
      tasks: tasks ?? this.tasks,
      notes: notes ?? this.notes,
      hasNextMeeting: hasNextMeeting ?? this.hasNextMeeting,
    );
  }

  factory MeetingCounts.fromJson(Map<String, dynamic> json) {
    return MeetingCounts(
      transcriptSegments: _asInt(json['transcript_segments']),
      tasks: _asInt(json['tasks']),
      notes: _asInt(json['notes']),
      hasNextMeeting: json['has_next_meeting'] == true,
    );
  }
}

class MeetingLanguageInfo {
  const MeetingLanguageInfo({
    required this.defaultLanguage,
    required this.activeLanguage,
    required this.isTranslated,
    required this.detectedLanguages,
    required this.cachedLanguages,
    required this.supportedLanguages,
  });

  static const List<String> defaultSupportedLanguages = ['KH', 'EN', 'ZH'];

  final String defaultLanguage;
  final String activeLanguage;
  final bool isTranslated;
  final List<String> detectedLanguages;
  final List<String> cachedLanguages;
  final List<String> supportedLanguages;

  /// Normalizes a UI or content language code into a backend minutes content
  /// language code (`KH`, `EN`, `ZH`). Maps UI `'CH'` -> `'ZH'`.
  static String normalizeContentLanguage(
    String? code, {
    String fallback = 'KH',
  }) {
    final upper = code?.trim().toUpperCase() ?? '';
    if (upper == 'CH' || upper == 'ZH') return 'ZH';
    if (upper == 'EN') return 'EN';
    if (upper == 'KH') return 'KH';
    return upper.isNotEmpty ? upper : fallback;
  }

  static String shortLabelFor(String code) {
    switch (normalizeContentLanguage(code, fallback: code)) {
      case 'KH':
        return 'KH ខ្មែរ';
      case 'EN':
        return 'EN';
      case 'ZH':
        return 'ZH 中文';
      default:
        return code.toUpperCase();
    }
  }

  static String displayNameFor(String code) {
    switch (normalizeContentLanguage(code, fallback: code)) {
      case 'KH':
        return 'Khmer (KH)';
      case 'EN':
        return 'English (EN)';
      case 'ZH':
        return 'Chinese (ZH)';
      default:
        return code.toUpperCase();
    }
  }

  bool isCached(String code) {
    final target = normalizeContentLanguage(code, fallback: code);
    if (target == defaultLanguage.toUpperCase()) return true;
    return cachedLanguages.any((c) => c.toUpperCase() == target);
  }

  MeetingLanguageInfo copyWith({
    String? defaultLanguage,
    String? activeLanguage,
    bool? isTranslated,
    List<String>? detectedLanguages,
    List<String>? cachedLanguages,
    List<String>? supportedLanguages,
  }) {
    return MeetingLanguageInfo(
      defaultLanguage: defaultLanguage ?? this.defaultLanguage,
      activeLanguage: activeLanguage ?? this.activeLanguage,
      isTranslated: isTranslated ?? this.isTranslated,
      detectedLanguages: detectedLanguages ?? this.detectedLanguages,
      cachedLanguages: cachedLanguages ?? this.cachedLanguages,
      supportedLanguages: supportedLanguages ?? this.supportedLanguages,
    );
  }

  static List<String> _parseLangList(
    dynamic raw, {
    List<String> fallback = const [],
  }) {
    if (raw is! List) return fallback;
    final parsed = raw
        .map((e) => e.toString().trim().toUpperCase())
        .where((e) => e.isNotEmpty)
        .toList(growable: false);
    return parsed.isEmpty ? fallback : parsed;
  }

  factory MeetingLanguageInfo.fromJson(Map<String, dynamic> json) {
    final defaultLang = normalizeContentLanguage(
      json['default_language']?.toString(),
      fallback: 'KH',
    );
    final activeLang = normalizeContentLanguage(
      json['active_language']?.toString(),
      fallback: defaultLang,
    );
    return MeetingLanguageInfo(
      defaultLanguage: defaultLang,
      activeLanguage: activeLang,
      isTranslated: json['is_translated'] == true,
      detectedLanguages: _parseLangList(json['detected_languages']),
      cachedLanguages: _parseLangList(
        json['cached_languages'],
        fallback: [defaultLang],
      ),
      supportedLanguages: _parseLangList(
        json['supported_languages'],
        fallback: defaultSupportedLanguages,
      ),
    );
  }
}

class TranslateMeetingResponse {
  const TranslateMeetingResponse({
    required this.meetingId,
    required this.cached,
    required this.languageInfo,
    this.summary,
    required this.tasks,
    required this.notes,
    this.nextMeeting,
  });

  final int meetingId;
  final bool cached;
  final MeetingLanguageInfo languageInfo;
  final String? summary;
  final List<MeetingTask> tasks;
  final List<MeetingNote> notes;
  final NextMeeting? nextMeeting;

  factory TranslateMeetingResponse.fromEnvelope(Map<String, dynamic> json) {
    final data = _extractMessagesData(json);
    final rawLangInfo = data['language_info'];
    final rawSummary = data['summary']?.toString().trim();
    final rawTasks = data['tasks'] is List ? data['tasks'] as List : const [];
    final rawNotes = data['notes'] is List ? data['notes'] as List : const [];
    final rawNext = data['next_meeting'];

    return TranslateMeetingResponse(
      meetingId: _asInt(data['meeting_id']),
      cached: data['cached'] == true,
      languageInfo: rawLangInfo is Map<String, dynamic>
          ? MeetingLanguageInfo.fromJson(rawLangInfo)
          : const MeetingLanguageInfo(
              defaultLanguage: 'KH',
              activeLanguage: 'KH',
              isTranslated: false,
              detectedLanguages: [],
              cachedLanguages: ['KH'],
              supportedLanguages: MeetingLanguageInfo.defaultSupportedLanguages,
            ),
      summary: (rawSummary == null || rawSummary.isEmpty) ? null : rawSummary,
      tasks: rawTasks
          .whereType<Map<String, dynamic>>()
          .map(MeetingTask.fromJson)
          .toList(),
      notes: rawNotes
          .whereType<Map<String, dynamic>>()
          .map(MeetingNote.fromJson)
          .toList(),
      nextMeeting: rawNext is Map<String, dynamic>
          ? NextMeeting.fromJson(rawNext)
          : null,
    );
  }
}

class MeetingSummary {
  const MeetingSummary({
    required this.id,
    required this.title,
    this.summary,
    required this.audioFilePath,
    required this.audioMimeType,
    required this.audioFileSizeBytes,
    required this.durationSeconds,
    required this.statusCode,
    required this.statusName,
    required this.taskCount,
    required this.noteCount,
    this.createdAt,
    this.updatedAt,
  });

  final int id;
  final String title;
  final String? summary;
  final String audioFilePath;
  final String audioMimeType;
  final int audioFileSizeBytes;
  final int durationSeconds;
  final String statusCode;
  final String statusName;
  final int taskCount;
  final int noteCount;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  bool get isProcessing =>
      statusCode == 'QUEUED' || statusCode == 'PROCESSING';
  bool get isFailed => statusCode == 'FAILED';
  bool get isCompleted => statusCode == 'COMPLETED';
  bool get isUploading => statusCode == 'UPLOADING';

  factory MeetingSummary.fromJson(Map<String, dynamic> json) {
    final ref = json['meeting_status_ref'];
    final statusObj = json['meeting_status'];
    final statusCode = ref is Map<String, dynamic>
        ? (ref['code']?.toString() ?? 'UNKNOWN')
        : (json['status_code']?.toString() ?? 'UNKNOWN');
    final statusName = statusObj is Map<String, dynamic>
        ? (statusObj['name']?.toString() ?? statusCode)
        : statusCode;

    final rawSummary = json['summary']?.toString().trim();

    return MeetingSummary(
      id: _asInt(json['id']),
      title: json['title']?.toString() ?? 'Untitled Meeting',
      summary: (rawSummary == null || rawSummary.isEmpty) ? null : rawSummary,
      audioFilePath: json['audio_file_path']?.toString() ?? '',
      audioMimeType: json['audio_mime_type']?.toString() ?? 'audio/mp4',
      audioFileSizeBytes: _asInt(json['audio_file_size_bytes']),
      durationSeconds: _asInt(json['duration_seconds']),
      statusCode: statusCode,
      statusName: statusName,
      taskCount: _asInt(json['task_count']),
      noteCount: _asInt(json['note_count']),
      createdAt: _parseDate(json['created_at']),
      updatedAt: _parseDate(json['updated_at']),
    );
  }
}

class MeetingListResponse {
  const MeetingListResponse({
    required this.count,
    this.next,
    this.previous,
    required this.results,
  });

  final int count;
  final String? next;
  final String? previous;
  final List<MeetingSummary> results;

  bool get hasMore => next != null && next!.isNotEmpty;

  factory MeetingListResponse.fromJson(Map<String, dynamic> json) {
    final data = (json['data'] is Map<String, dynamic>)
        ? json['data'] as Map<String, dynamic>
        : json;
    final rawResults = data['results'] is List
        ? data['results'] as List
        : const [];
    return MeetingListResponse(
      count: _asInt(data['count'], fallback: rawResults.length),
      next: data['next']?.toString(),
      previous: data['previous']?.toString(),
      results: rawResults
          .whereType<Map<String, dynamic>>()
          .map(MeetingSummary.fromJson)
          .toList(),
    );
  }
}

class MeetingDetail {
  const MeetingDetail({
    required this.id,
    required this.createdById,
    required this.title,
    this.summary,
    required this.audioFilePath,
    this.audioPlaybackUrl,
    required this.audioMimeType,
    required this.audioFileSizeBytes,
    required this.durationSeconds,
    required this.waveformPeaks,
    required this.statusCode,
    required this.statusName,
    required this.speakers,
    this.latestJob,
    required this.counts,
    this.languageInfo,
    this.createdAt,
    this.updatedAt,
  });

  final int id;
  final int createdById;
  final String title;
  final String? summary;
  final String audioFilePath;
  final String? audioPlaybackUrl;
  final String audioMimeType;
  final int audioFileSizeBytes;
  final int durationSeconds;
  final List<int> waveformPeaks;
  final String statusCode;
  final String statusName;
  final List<MeetingSpeaker> speakers;
  final AiProcessingJob? latestJob;
  final MeetingCounts counts;
  final MeetingLanguageInfo? languageInfo;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  bool get isInProgress =>
      statusCode == 'QUEUED' || statusCode == 'PROCESSING';
  bool get isFailed => statusCode == 'FAILED';
  bool get isCompleted => statusCode == 'COMPLETED';
  bool get isUploading => statusCode == 'UPLOADING';

  MeetingDetail copyWith({
    String? title,
    String? summary,
    bool clearSummary = false,
    String? audioPlaybackUrl,
    String? statusCode,
    String? statusName,
    List<MeetingSpeaker>? speakers,
    AiProcessingJob? latestJob,
    MeetingCounts? counts,
    MeetingLanguageInfo? languageInfo,
  }) {
    return MeetingDetail(
      id: id,
      createdById: createdById,
      title: title ?? this.title,
      summary: clearSummary ? null : (summary ?? this.summary),
      audioFilePath: audioFilePath,
      audioPlaybackUrl: audioPlaybackUrl ?? this.audioPlaybackUrl,
      audioMimeType: audioMimeType,
      audioFileSizeBytes: audioFileSizeBytes,
      durationSeconds: durationSeconds,
      waveformPeaks: waveformPeaks,
      statusCode: statusCode ?? this.statusCode,
      statusName: statusName ?? this.statusName,
      speakers: speakers ?? this.speakers,
      latestJob: latestJob ?? this.latestJob,
      counts: counts ?? this.counts,
      languageInfo: languageInfo ?? this.languageInfo,
      createdAt: createdAt,
      updatedAt: updatedAt,
    );
  }

  factory MeetingDetail.fromEnvelope(Map<String, dynamic> json) {
    final data = _extractMessagesData(json);
    final ref = data['meeting_status_ref'];
    final statusObj = data['meeting_status'];
    final statusCode = ref is Map<String, dynamic>
        ? (ref['code']?.toString() ?? 'UNKNOWN')
        : (data['status_code']?.toString() ?? 'UNKNOWN');
    final statusName = statusObj is Map<String, dynamic>
        ? (statusObj['name']?.toString() ?? statusCode)
        : statusCode;

    final rawSummary = data['summary']?.toString().trim();
    final rawPlayback = data['audio_playback_url']?.toString().trim();
    final rawPeaks = data['waveform_peaks'];
    final peaks = rawPeaks is List
        ? rawPeaks
              .map((v) => _asInt(v).clamp(0, 100))
              .toList(growable: false)
        : const <int>[];

    final rawSpeakers = data['speakers'] is List
        ? data['speakers'] as List
        : const [];
    final rawJob = data['latest_job'];
    final rawCounts = data['counts'];
    final rawLangInfo = data['language_info'];

    return MeetingDetail(
      id: _asInt(data['id']),
      createdById: _asInt(data['created_by_id']),
      title: data['title']?.toString() ?? 'Untitled Meeting',
      summary: (rawSummary == null || rawSummary.isEmpty) ? null : rawSummary,
      audioFilePath: data['audio_file_path']?.toString() ?? '',
      audioPlaybackUrl:
          (rawPlayback == null || rawPlayback.isEmpty) ? null : rawPlayback,
      audioMimeType: data['audio_mime_type']?.toString() ?? 'audio/mp4',
      audioFileSizeBytes: _asInt(data['audio_file_size_bytes']),
      durationSeconds: _asInt(data['duration_seconds']),
      waveformPeaks: peaks,
      statusCode: statusCode,
      statusName: statusName,
      speakers: rawSpeakers
          .whereType<Map<String, dynamic>>()
          .map(MeetingSpeaker.fromJson)
          .toList(),
      latestJob: rawJob is Map<String, dynamic>
          ? AiProcessingJob.fromJson(rawJob)
          : null,
      counts: rawCounts is Map<String, dynamic>
          ? MeetingCounts.fromJson(rawCounts)
          : const MeetingCounts(
              transcriptSegments: 0,
              tasks: 0,
              notes: 0,
              hasNextMeeting: false,
            ),
      languageInfo: rawLangInfo is Map<String, dynamic>
          ? MeetingLanguageInfo.fromJson(rawLangInfo)
          : null,
      createdAt: _parseDate(data['created_at']),
      updatedAt: _parseDate(data['updated_at']),
    );
  }
}

// ---------------------------------------------------------------------------
// C. Tab 1 — Transcript & Speakers
// ---------------------------------------------------------------------------

class TranscriptSegment {
  const TranscriptSegment({
    required this.id,
    required this.meetingId,
    this.speaker,
    required this.startTimeMs,
    required this.endTimeMs,
    required this.content,
    required this.sequenceOrder,
  });

  final int id;
  final int meetingId;
  final MeetingSpeaker? speaker;
  final int startTimeMs;
  final int endTimeMs;
  final String content;
  final int sequenceOrder;

  Duration get startDuration => Duration(milliseconds: startTimeMs);
  Duration get endDuration => Duration(milliseconds: endTimeMs);

  TranscriptSegment copyWith({MeetingSpeaker? speaker}) {
    return TranscriptSegment(
      id: id,
      meetingId: meetingId,
      speaker: speaker ?? this.speaker,
      startTimeMs: startTimeMs,
      endTimeMs: endTimeMs,
      content: content,
      sequenceOrder: sequenceOrder,
    );
  }

  factory TranscriptSegment.fromJson(Map<String, dynamic> json) {
    final rawSpeaker = json['speaker'];
    return TranscriptSegment(
      id: _asInt(json['id']),
      meetingId: _asInt(json['meeting_id']),
      speaker: rawSpeaker is Map<String, dynamic>
          ? MeetingSpeaker.fromJson(rawSpeaker)
          : null,
      startTimeMs: _asInt(json['start_time_ms']),
      endTimeMs: _asInt(json['end_time_ms']),
      content: json['content']?.toString() ?? '',
      sequenceOrder: _asInt(json['sequence_order']),
    );
  }
}

class TranscriptListResponse {
  const TranscriptListResponse({
    required this.count,
    this.next,
    this.previous,
    required this.results,
  });

  final int count;
  final String? next;
  final String? previous;
  final List<TranscriptSegment> results;

  bool get hasMore => next != null && next!.isNotEmpty;

  factory TranscriptListResponse.fromJson(Map<String, dynamic> json) {
    final data = (json['data'] is Map<String, dynamic>)
        ? json['data'] as Map<String, dynamic>
        : json;
    final rawResults = data['results'] is List
        ? data['results'] as List
        : const [];
    return TranscriptListResponse(
      count: _asInt(data['count'], fallback: rawResults.length),
      next: data['next']?.toString(),
      previous: data['previous']?.toString(),
      results: rawResults
          .whereType<Map<String, dynamic>>()
          .map(TranscriptSegment.fromJson)
          .toList(),
    );
  }
}

// ---------------------------------------------------------------------------
// D. Tab 2 — Tasks
// ---------------------------------------------------------------------------

class MeetingTask {
  const MeetingTask({
    required this.id,
    required this.meetingId,
    this.assigneeSpeaker,
    this.assigneeNameRaw,
    required this.title,
    this.dueDateText,
    this.dueAt,
    required this.isCompleted,
    required this.sortOrder,
  });

  final int id;
  final int meetingId;
  final MeetingSpeaker? assigneeSpeaker;
  final String? assigneeNameRaw;
  final String title;
  final String? dueDateText;
  final DateTime? dueAt;
  final bool isCompleted;
  final int sortOrder;

  String? get displayAssignee {
    if (assigneeSpeaker != null) return assigneeSpeaker!.effectiveName;
    if (assigneeNameRaw != null && assigneeNameRaw!.trim().isNotEmpty) {
      return assigneeNameRaw!.trim();
    }
    return null;
  }

  MeetingTask copyWith({
    MeetingSpeaker? assigneeSpeaker,
    String? assigneeNameRaw,
    String? title,
    String? dueDateText,
    DateTime? dueAt,
    bool? isCompleted,
    int? sortOrder,
  }) {
    return MeetingTask(
      id: id,
      meetingId: meetingId,
      assigneeSpeaker: assigneeSpeaker ?? this.assigneeSpeaker,
      assigneeNameRaw: assigneeNameRaw ?? this.assigneeNameRaw,
      title: title ?? this.title,
      dueDateText: dueDateText ?? this.dueDateText,
      dueAt: dueAt ?? this.dueAt,
      isCompleted: isCompleted ?? this.isCompleted,
      sortOrder: sortOrder ?? this.sortOrder,
    );
  }

  factory MeetingTask.fromJson(Map<String, dynamic> json) {
    final rawSpeaker = json['assignee_speaker'];
    final rawAssigneeName = json['assignee_name_raw']?.toString().trim();
    final rawDueText = json['due_date_text']?.toString().trim();

    return MeetingTask(
      id: _asInt(json['id']),
      meetingId: _asInt(json['meeting_id']),
      assigneeSpeaker: rawSpeaker is Map<String, dynamic>
          ? MeetingSpeaker.fromJson(rawSpeaker)
          : null,
      assigneeNameRaw:
          (rawAssigneeName == null || rawAssigneeName.isEmpty)
              ? null
              : rawAssigneeName,
      title: json['title']?.toString() ?? '',
      dueDateText:
          (rawDueText == null || rawDueText.isEmpty) ? null : rawDueText,
      dueAt: _parseDate(json['due_at']),
      isCompleted: json['is_completed'] == true,
      sortOrder: _asInt(json['sort_order']),
    );
  }

  factory MeetingTask.fromEnvelope(Map<String, dynamic> json) {
    return MeetingTask.fromJson(_extractMessagesData(json));
  }

  static List<MeetingTask> listFromEnvelope(Map<String, dynamic> json) {
    return _extractMessagesResults(json)
        .whereType<Map<String, dynamic>>()
        .map(MeetingTask.fromJson)
        .toList();
  }
}

// ---------------------------------------------------------------------------
// E. Tab 3 — Notes & Export to Khemra Notes
// ---------------------------------------------------------------------------

class MeetingNote {
  const MeetingNote({
    required this.id,
    required this.meetingId,
    required this.content,
    required this.sortOrder,
    required this.isExportedToKhemraNotes,
  });

  final int id;
  final int meetingId;
  final String content;
  final int sortOrder;
  final bool isExportedToKhemraNotes;

  MeetingNote copyWith({
    String? content,
    int? sortOrder,
    bool? isExportedToKhemraNotes,
  }) {
    return MeetingNote(
      id: id,
      meetingId: meetingId,
      content: content ?? this.content,
      sortOrder: sortOrder ?? this.sortOrder,
      isExportedToKhemraNotes:
          isExportedToKhemraNotes ?? this.isExportedToKhemraNotes,
    );
  }

  factory MeetingNote.fromJson(Map<String, dynamic> json) {
    return MeetingNote(
      id: _asInt(json['id']),
      meetingId: _asInt(json['meeting_id']),
      content: json['content']?.toString() ?? '',
      sortOrder: _asInt(json['sort_order']),
      isExportedToKhemraNotes: json['is_exported_to_khemra_notes'] == true,
    );
  }

  factory MeetingNote.fromEnvelope(Map<String, dynamic> json) {
    return MeetingNote.fromJson(_extractMessagesData(json));
  }

  static List<MeetingNote> listFromEnvelope(Map<String, dynamic> json) {
    return _extractMessagesResults(json)
        .whereType<Map<String, dynamic>>()
        .map(MeetingNote.fromJson)
        .toList();
  }
}

class ExportNoteResponse {
  const ExportNoteResponse({
    required this.noteId,
    required this.khemraNoteId,
    required this.isExportedToKhemraNotes,
    this.exportedLanguage,
  });

  final int noteId;
  final int khemraNoteId;
  final bool isExportedToKhemraNotes;
  final String? exportedLanguage;

  factory ExportNoteResponse.fromEnvelope(Map<String, dynamic> json) {
    final data = _extractMessagesData(json);
    final rawLang = data['exported_language']?.toString().trim();
    return ExportNoteResponse(
      noteId: _asInt(data['note_id']),
      khemraNoteId: _asInt(data['khemra_note_id']),
      isExportedToKhemraNotes: data['is_exported_to_khemra_notes'] == true,
      exportedLanguage:
          (rawLang == null || rawLang.isEmpty) ? null : rawLang.toUpperCase(),
    );
  }
}

// ---------------------------------------------------------------------------
// F. Tab 4 — Next Meeting
// ---------------------------------------------------------------------------

class NextMeeting {
  const NextMeeting({
    required this.id,
    required this.meetingId,
    required this.title,
    this.scheduledAt,
    this.scheduledText,
    this.location,
    required this.agenda,
    this.createdAt,
    this.updatedAt,
  });

  final int id;
  final int meetingId;
  final String title;
  final DateTime? scheduledAt;
  final String? scheduledText;
  final String? location;
  final List<String> agenda;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  factory NextMeeting.fromJson(Map<String, dynamic> json) {
    final rawAgenda = json['agenda'] is List ? json['agenda'] as List : const [];
    final rawScheduledText = json['scheduled_text']?.toString().trim();
    final rawLocation = json['location']?.toString().trim();

    return NextMeeting(
      id: _asInt(json['id']),
      meetingId: _asInt(json['meeting_id']),
      title: json['title']?.toString() ?? '',
      scheduledAt: _parseDate(json['scheduled_at']),
      scheduledText:
          (rawScheduledText == null || rawScheduledText.isEmpty)
              ? null
              : rawScheduledText,
      location:
          (rawLocation == null || rawLocation.isEmpty) ? null : rawLocation,
      agenda: rawAgenda
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toList(),
      createdAt: _parseDate(json['created_at']),
      updatedAt: _parseDate(json['updated_at']),
    );
  }

  /// Returns `null` when `messages.data` is `null` (no follow-up meeting yet).
  static NextMeeting? fromNullableEnvelope(Map<String, dynamic> json) {
    final messages = json['messages'];
    if (messages is Map<String, dynamic>) {
      final data = messages['data'];
      if (data == null) return null;
      if (data is Map<String, dynamic>) {
        return NextMeeting.fromJson(data);
      }
      return null;
    }
    final data = json['data'];
    if (data == null) return null;
    if (data is Map<String, dynamic>) {
      return NextMeeting.fromJson(data);
    }
    return null;
  }
}
