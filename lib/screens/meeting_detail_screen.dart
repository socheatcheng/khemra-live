import 'package:flutter/material.dart';

import '../controllers/meeting_detail_controller.dart';
import '../models/minute_tracker_models.dart';
import '../services/debug_log_store.dart';
import '../services/khemra_api_client.dart';
import '../theme/khemra_theme.dart';
import '../widgets/debug_log_sheet.dart';
import '../widgets/khemra_app_bar.dart';
import '../widgets/meeting_audio_player_card.dart';

/// Full 4-Tab AI Minute Tracker detail workspace:
/// - Processing status banner + automatic polling (`QUEUED` / `PROCESSING`) + Retry (`FAILED`)
/// - Executive Summary + Interactive Waveform Audio Player (`audio_playback_url`)
/// - Tab 1: Transcript & Speakers (search, speaker filter, tap-to-seek, rename/link speaker)
/// - Tab 2: Tasks (All / Open / Done filter, checkbox toggle, add/edit/delete)
/// - Tab 3: Notes & Export to Khemra Notes (add/edit/delete, disable export when exported)
/// - Tab 4: Next Meeting (empty state when null, upsert dialog with agenda items)
class MeetingDetailScreen extends StatefulWidget {
  const MeetingDetailScreen({
    super.key,
    required this.api,
    required this.debugLog,
    required this.meetingId,
    required this.languageCode,
    this.initialTitle,
    this.pollInterval = const Duration(seconds: 4),
  });

  final KhemraApiClient api;
  final DebugLogStore debugLog;
  final int meetingId;
  final String languageCode;
  final String? initialTitle;
  final Duration pollInterval;

  @override
  State<MeetingDetailScreen> createState() => _MeetingDetailScreenState();
}

class _MeetingDetailScreenState extends State<MeetingDetailScreen>
    with SingleTickerProviderStateMixin {
  late final MeetingDetailController _controller;
  late final TabController _tabController;
  final MeetingAudioPlayerController _audioController =
      MeetingAudioPlayerController();
  final TextEditingController _transcriptSearchController =
      TextEditingController();

  bool _summaryExpanded = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _controller = MeetingDetailController(
      api: widget.api,
      debugLog: widget.debugLog,
      meetingId: widget.meetingId,
      languageCode: widget.languageCode,
      pollInterval: widget.pollInterval,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _controller.initialize();
    });
  }

  @override
  void dispose() {
    _transcriptSearchController.dispose();
    _audioController.dispose();
    _tabController.dispose();
    _controller.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Dialogs: Edit Meeting, Rename/Link Speaker, Task CRUD, Note CRUD, Next Meeting
  // ---------------------------------------------------------------------------

  Future<void> _showEditMeetingDialog(MeetingDetail detail) async {
    final result = await showDialog<({String title, String summary})>(
      context: context,
      builder: (_) => _EditMeetingDialog(detail: detail),
    );
    if (result != null) {
      await _controller.updateMeetingInfo(
        title: result.title,
        summary: result.summary,
      );
    }
  }

  Future<void> _confirmDeleteMeeting() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Meeting?'),
        content: const Text(
          'Soft-delete this meeting and return to the meetings list?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: KhemraColors.liveRed),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      final ok = await _controller.deleteMeeting();
      if (ok && mounted) {
        Navigator.of(context).pop();
      }
    }
  }

  Future<void> _showEditSpeakerDialog(MeetingSpeaker speaker) async {
    final result = await showDialog<({String displayName, int? linkedUserId})>(
      context: context,
      builder: (_) => _EditSpeakerDialog(speaker: speaker),
    );
    if (result != null && result.displayName.isNotEmpty) {
      await _controller.updateSpeaker(
        speakerId: speaker.id,
        displayName: result.displayName,
        linkedUserId: result.linkedUserId,
        includeLinkedUserId: true,
      );
    }
  }

  Future<void> _showTaskDialog({MeetingTask? existing}) async {
    final speakers = _controller.detail?.speakers ?? const <MeetingSpeaker>[];
    final result = await showDialog<_TaskDialogResult>(
      context: context,
      builder: (_) => _TaskFormDialog(
        existing: existing,
        speakers: speakers,
      ),
    );
    if (result == null || result.title.isEmpty) return;

    if (existing == null) {
      await _controller.addTask(
        title: result.title,
        assigneeSpeakerId: result.assigneeSpeakerId,
        assigneeNameRaw: result.assigneeNameRaw,
        dueDateText: result.dueDateText,
        dueAt: result.dueAt,
      );
    } else {
      await _controller.updateTask(
        taskId: existing.id,
        title: result.title,
        assigneeSpeakerId: result.assigneeSpeakerId,
        clearAssigneeSpeaker:
            existing.assigneeSpeaker != null && result.assigneeSpeakerId == null,
        assigneeNameRaw: result.assigneeNameRaw ?? '',
        dueDateText: result.dueDateText ?? '',
        dueAt: result.dueAt,
      );
    }
  }

  Future<void> _showNoteDialog({MeetingNote? existing}) async {
    final content = await showDialog<String>(
      context: context,
      builder: (_) => _NoteFormDialog(existing: existing),
    );
    if (content == null || content.isEmpty) return;

    if (existing == null) {
      await _controller.addNote(content);
    } else {
      await _controller.updateNote(
        noteId: existing.id,
        content: content,
        sortOrder: existing.sortOrder,
      );
    }
  }

  Future<void> _showNextMeetingDialog({NextMeeting? existing}) async {
    final result = await showDialog<_NextMeetingDialogResult>(
      context: context,
      builder: (_) => _NextMeetingFormDialog(existing: existing),
    );
    if (result == null || result.title.isEmpty) return;

    await _controller.saveNextMeeting(
      title: result.title,
      scheduledText: result.scheduledText,
      scheduledAt: result.scheduledAt,
      location: result.location,
      agenda: result.agenda,
    );
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final detail = _controller.detail;
        final title =
            detail?.title ?? widget.initialTitle ?? 'Meeting #${widget.meetingId}';
        final counts = detail?.counts;

        return Scaffold(
          backgroundColor: KhemraColors.canvas,
          appBar: KhemraAppBar(
            title: title,
            onLeadingPressed: () => Navigator.of(context).pop(),
            extraAction: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (detail != null)
                  IconButton(
                    icon: const Icon(
                      Icons.edit_outlined,
                      size: 20,
                      color: KhemraColors.navyPrimary,
                    ),
                    tooltip: 'Edit meeting title & summary',
                    onPressed: () => _showEditMeetingDialog(detail),
                  ),
                IconButton(
                  icon: const Icon(
                    Icons.refresh_rounded,
                    size: 21,
                    color: KhemraColors.navyPrimary,
                  ),
                  tooltip: 'Refresh meeting',
                  onPressed: () =>
                      _controller.loadDetail(loadTabsIfCompleted: true),
                ),
                PopupMenuButton<String>(
                  icon: const Icon(
                    Icons.more_vert_rounded,
                    color: KhemraColors.navyPrimary,
                  ),
                  onSelected: (value) {
                    if (value == 'logs') {
                      showDebugLogSheet(context, store: widget.debugLog);
                    } else if (value == 'delete') {
                      _confirmDeleteMeeting();
                    }
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: 'logs',
                      child: Row(
                        children: [
                          Icon(Icons.terminal_rounded, size: 18),
                          SizedBox(width: 8),
                          Text('Debug Logs'),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: 'delete',
                      child: Row(
                        children: [
                          Icon(
                            Icons.delete_outline_rounded,
                            size: 18,
                            color: KhemraColors.liveRed,
                          ),
                          SizedBox(width: 8),
                          Text(
                            'Delete Meeting',
                            style: TextStyle(color: KhemraColors.liveRed),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          body: _controller.isLoadingDetail && detail == null
              ? const Center(child: CircularProgressIndicator())
              : Column(
                  children: [
                    // Banners (info / error)
                    if (_controller.errorMessage != null)
                      _InlineNoticeBanner(
                        message: _controller.errorMessage!,
                        isError: true,
                        actionLabel:
                            _controller.lastFailedTranslateLanguage != null
                                ? 'Retry'
                                : null,
                        onAction:
                            _controller.lastFailedTranslateLanguage != null
                                ? () => _controller.translateToLanguage(
                                    _controller.lastFailedTranslateLanguage!,
                                    forceRefresh: true,
                                  )
                                : null,
                        onDismiss: _controller.clearBannerMessages,
                      ),
                    if (_controller.infoMessage != null)
                      _InlineNoticeBanner(
                        message: _controller.infoMessage!,
                        isError: false,
                        onDismiss: _controller.clearBannerMessages,
                      ),

                    // Top overview: processing status banner + audio player + language bar + summary
                    if (detail != null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (!detail.isCompleted)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: _ProcessingStatusCard(
                                  detail: detail,
                                  isPolling: _controller.isPolling,
                                  isRetrying: _controller.isRetrying,
                                  onRetry: _controller.retryProcessing,
                                  onPollNow: _controller.pollStatusOnce,
                                ),
                              ),
                            MeetingAudioPlayerCard(
                              playbackUrl: detail.audioPlaybackUrl,
                              durationSeconds: detail.durationSeconds,
                              waveformPeaks: detail.waveformPeaks,
                              onRefreshPlaybackUrl:
                                  _controller.refreshPlaybackUrl,
                              controller: _audioController,
                            ),
                            if (detail.isCompleted) ...[
                              const SizedBox(height: 8),
                              _MinutesLanguageBar(
                                languageInfo: detail.languageInfo,
                                activeLanguage:
                                    _controller.activeContentLanguage,
                                isTranslating: _controller.isTranslating,
                                isTranslatingUncached:
                                    _controller.isTranslatingUncached,
                                translatingTargetLanguage:
                                    _controller.translatingTargetLanguage,
                                hasPendingDelta:
                                    _controller.hasPendingTranslationDelta,
                                onSelectLanguage: (code) =>
                                    _controller.translateToLanguage(code),
                                onSyncDelta: () =>
                                    _controller.translateToLanguage(
                                      _controller.activeContentLanguage,
                                      forceRefresh: true,
                                    ),
                              ),
                            ],
                            if (detail.summary != null) ...[
                              const SizedBox(height: 8),
                              _ExecutiveSummaryCard(
                                summary: detail.summary!,
                                expanded: _summaryExpanded,
                                languageBadge: _controller.isViewingTranslation
                                    ? _controller.activeContentLanguage
                                    : null,
                                onToggle: () => setState(
                                  () => _summaryExpanded = !_summaryExpanded,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),

                    // 4-Tab Bar
                    Container(
                      color: KhemraColors.surface,
                      child: TabBar(
                        controller: _tabController,
                        labelColor: KhemraColors.navyPrimary,
                        unselectedLabelColor: KhemraColors.textSecondary,
                        indicatorColor: KhemraColors.navyPrimary,
                        indicatorWeight: 2.5,
                        labelPadding: const EdgeInsets.symmetric(horizontal: 4),
                        labelStyle: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                        tabs: [
                          Tab(
                            text: counts != null
                                ? 'Transcript (${counts.transcriptSegments})'
                                : 'Transcript',
                          ),
                          Tab(
                            text: counts != null
                                ? 'Tasks (${counts.tasks})'
                                : 'Tasks',
                          ),
                          Tab(
                            text: counts != null
                                ? 'Notes (${counts.notes})'
                                : 'Notes',
                          ),
                          Tab(
                            text: counts?.hasNextMeeting == true
                                ? 'Next •'
                                : 'Next',
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1),

                    // 4-Tab Body
                    Expanded(
                      child: TabBarView(
                        controller: _tabController,
                        children: [
                          _buildTranscriptTab(detail),
                          _buildTasksTab(),
                          _buildNotesTab(),
                          _buildNextMeetingTab(),
                        ],
                      ),
                    ),
                  ],
                ),
        );
      },
    );
  }

  // ---------------------------------------------------------------------------
  // Tab 1: Transcript & Speakers
  // ---------------------------------------------------------------------------

  Widget _buildTranscriptTab(MeetingDetail? detail) {
    final speakers = detail?.speakers ?? const <MeetingSpeaker>[];

    return Column(
      children: [
        Container(
          color: KhemraColors.surface,
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _transcriptSearchController,
                textInputAction: TextInputAction.search,
                onSubmitted: _controller.setTranscriptSearch,
                decoration: InputDecoration(
                  hintText: 'Search transcript keywords...',
                  isDense: true,
                  prefixIcon: const Icon(Icons.search_rounded, size: 19),
                  suffixIcon:
                      _transcriptSearchController.text.isNotEmpty ||
                              _controller.transcriptSearch.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.close_rounded, size: 18),
                              onPressed: () {
                                _transcriptSearchController.clear();
                                _controller.setTranscriptSearch('');
                              },
                            )
                          : null,
                ),
              ),
              if (_controller.isViewingTranslation) ...[
                const SizedBox(height: 6),
                Row(
                  children: [
                    const Icon(
                      Icons.record_voice_over_outlined,
                      size: 13.5,
                      color: KhemraColors.textMuted,
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        (detail?.languageInfo?.detectedLanguages.isNotEmpty ??
                                false)
                            ? 'Transcript remains in original spoken languages (${detail!.languageInfo!.detectedLanguages.join(", ")}).'
                            : 'Transcript remains in original spoken language.',
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: KhemraColors.textMuted,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              if (speakers.isNotEmpty) ...[
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      ChoiceChip(
                        label: const Text('All Speakers'),
                        selected: _controller.selectedSpeakerId == null,
                        selectedColor: KhemraColors.navyPrimary,
                        backgroundColor: KhemraColors.canvas,
                        labelStyle: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: _controller.selectedSpeakerId == null
                              ? Colors.white
                              : KhemraColors.textSecondary,
                        ),
                        onSelected: (_) => _controller.setSelectedSpeaker(null),
                      ),
                      const SizedBox(width: 6),
                      for (final speaker in speakers)
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: InputChip(
                            label: Text(
                              speaker.linkedUserName != null
                                  ? '${speaker.effectiveName} ✓'
                                  : speaker.effectiveName,
                            ),
                            selected:
                                _controller.selectedSpeakerId == speaker.id,
                            selectedColor: KhemraColors.navyPrimary,
                            backgroundColor: KhemraColors.canvas,
                            labelStyle: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color:
                                  _controller.selectedSpeakerId == speaker.id
                                      ? Colors.white
                                      : KhemraColors.textPrimary,
                            ),
                            deleteIcon: Icon(
                              Icons.edit_rounded,
                              size: 14,
                              color:
                                  _controller.selectedSpeakerId == speaker.id
                                      ? KhemraColors.goldAccent
                                      : KhemraColors.textSecondary,
                            ),
                            deleteButtonTooltipMessage:
                                'Rename or link ${speaker.effectiveName}',
                            onDeleted: () => _showEditSpeakerDialog(speaker),
                            onSelected: (_) =>
                                _controller.setSelectedSpeaker(speaker.id),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () => _controller.loadTranscripts(reset: true),
            child: _controller.isLoadingTranscripts &&
                    _controller.transcripts.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : _controller.transcripts.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(32),
                    children: [
                      const Icon(
                        Icons.subtitles_outlined,
                        size: 42,
                        color: KhemraColors.textMuted,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        detail?.isCompleted == true
                            ? 'No transcript segments found.'
                            : 'Transcript segments will appear once AI processing completes.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: KhemraColors.textSecondary,
                          fontSize: 13.5,
                        ),
                      ),
                    ],
                  )
                : ListenableBuilder(
                    listenable: _audioController,
                    builder: (context, _) {
                      final posMs = _audioController.positionMs;
                      return ListView.builder(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
                        itemCount: _controller.transcripts.length +
                            (_controller.transcriptHasMore ? 1 : 0),
                        itemBuilder: (context, index) {
                          if (index >= _controller.transcripts.length) {
                            return Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: OutlinedButton(
                                onPressed: _controller.isLoadingMoreTranscripts
                                    ? null
                                    : () => _controller.loadTranscripts(
                                        reset: false,
                                      ),
                                child: _controller.isLoadingMoreTranscripts
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : Text(
                                        'Load More (${_controller.transcripts.length}/${_controller.transcriptTotalCount})',
                                      ),
                              ),
                            );
                          }

                          final seg = _controller.transcripts[index];
                          final isActive =
                              _audioController.isPlaying &&
                              posMs >= seg.startTimeMs &&
                              posMs <= seg.endTimeMs;

                          return Card(
                            elevation: 0,
                            margin: const EdgeInsets.only(bottom: 8),
                            color: isActive
                                ? KhemraColors.assistantBubble
                                : KhemraColors.surface,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                              side: BorderSide(
                                color: isActive
                                    ? KhemraColors.navyPrimary
                                    : KhemraColors.border,
                              ),
                            ),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: () => _audioController.seekTo(
                                seg.startDuration,
                                autoPlay: true,
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        InkWell(
                                          onTap: seg.speaker == null
                                              ? null
                                              : () => _showEditSpeakerDialog(
                                                  seg.speaker!,
                                                ),
                                          borderRadius:
                                              BorderRadius.circular(6),
                                          child: Text(
                                            seg.speaker?.effectiveName ??
                                                'Speaker',
                                            style: const TextStyle(
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w700,
                                              color: KhemraColors.navyPrimary,
                                              fontFamilyFallback:
                                                  KhemraTheme.fontFallbacks,
                                            ),
                                          ),
                                        ),
                                        if (seg.speaker?.linkedUserName !=
                                            null) ...[
                                          const SizedBox(width: 6),
                                          Text(
                                            '(${seg.speaker!.linkedUserName})',
                                            style: const TextStyle(
                                              fontSize: 11,
                                              color: KhemraColors.textMuted,
                                            ),
                                          ),
                                        ],
                                        const Spacer(),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 7,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: KhemraColors.drawerHighlight,
                                            borderRadius:
                                                BorderRadius.circular(999),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              const Icon(
                                                Icons.play_arrow_rounded,
                                                size: 13,
                                                color: KhemraColors.navyPrimary,
                                              ),
                                              Text(
                                                MinuteAudioRules
                                                    .formatTimestampMs(
                                                  seg.startTimeMs,
                                                ),
                                                style: const TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w700,
                                                  color:
                                                      KhemraColors.navyPrimary,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      seg.content,
                                      style: const TextStyle(
                                        fontSize: 14,
                                        color: KhemraColors.textPrimary,
                                        height: 1.45,
                                        fontFamilyFallback:
                                            KhemraTheme.fontFallbacks,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      );
                    },
                  ),
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Tab 2: Tasks
  // ---------------------------------------------------------------------------

  Widget _buildTasksTab() {
    return Column(
      children: [
        Container(
          color: KhemraColors.surface,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final (filter, label) in const [
                        (MeetingTaskFilter.all, 'All'),
                        (MeetingTaskFilter.open, 'Open'),
                        (MeetingTaskFilter.completed, 'Completed'),
                      ])
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            label: Text(label),
                            selected: _controller.taskFilter == filter,
                            selectedColor: KhemraColors.navyPrimary,
                            backgroundColor: KhemraColors.canvas,
                            labelStyle: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: _controller.taskFilter == filter
                                  ? Colors.white
                                  : KhemraColors.textSecondary,
                            ),
                            onSelected: (_) => _controller.setTaskFilter(filter),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: () => _showTaskDialog(),
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 36),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  textStyle: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                icon: const Icon(Icons.add_rounded, size: 17),
                label: const Text('Add Task'),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _controller.loadTasks,
            child: _controller.isLoadingTasks && _controller.tasks.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : _controller.tasks.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(32),
                    children: const [
                      Icon(
                        Icons.checklist_rounded,
                        size: 42,
                        color: KhemraColors.textMuted,
                      ),
                      SizedBox(height: 10),
                      Text(
                        'No tasks in this view. Tap "Add Task" to create one manually.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: KhemraColors.textSecondary,
                          fontSize: 13.5,
                        ),
                      ),
                    ],
                  )
                : ListView.builder(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
                    itemCount: _controller.tasks.length,
                    itemBuilder: (context, index) {
                      final task = _controller.tasks[index];
                      return Card(
                        elevation: 0,
                        margin: const EdgeInsets.only(bottom: 8),
                        color: KhemraColors.surface,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: const BorderSide(color: KhemraColors.border),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(6, 8, 8, 8),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Checkbox(
                                value: task.isCompleted,
                                activeColor: KhemraColors.positiveGreen,
                                onChanged: (_) =>
                                    _controller.toggleTaskCompletion(task),
                              ),
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.only(top: 10),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        task.title,
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w600,
                                          color: task.isCompleted
                                              ? KhemraColors.textMuted
                                              : KhemraColors.textPrimary,
                                          decoration: task.isCompleted
                                              ? TextDecoration.lineThrough
                                              : null,
                                          fontFamilyFallback:
                                              KhemraTheme.fontFallbacks,
                                        ),
                                      ),
                                      if (task.displayAssignee != null ||
                                          task.dueDateText != null) ...[
                                        const SizedBox(height: 6),
                                        Wrap(
                                          spacing: 8,
                                          runSpacing: 4,
                                          children: [
                                            if (task.displayAssignee != null)
                                              _TagBadge(
                                                icon: Icons
                                                    .person_outline_rounded,
                                                label: task.displayAssignee!,
                                              ),
                                            if (task.dueDateText != null)
                                              _TagBadge(
                                                icon: Icons.event_outlined,
                                                label: task.dueDateText!,
                                              ),
                                          ],
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                              IconButton(
                                icon: const Icon(
                                  Icons.edit_outlined,
                                  size: 18,
                                  color: KhemraColors.textSecondary,
                                ),
                                tooltip: 'Edit task',
                                onPressed: () =>
                                    _showTaskDialog(existing: task),
                              ),
                              IconButton(
                                icon: const Icon(
                                  Icons.delete_outline_rounded,
                                  size: 18,
                                  color: KhemraColors.liveRed,
                                ),
                                tooltip: 'Delete task',
                                onPressed: () => _controller.deleteTask(task.id),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Tab 3: Notes & Export to Khemra Notes
  // ---------------------------------------------------------------------------

  Widget _buildNotesTab() {
    return Column(
      children: [
        Container(
          color: KhemraColors.surface,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              Text(
                '${_controller.notes.length} meeting notes',
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: KhemraColors.textSecondary,
                ),
              ),
              const Spacer(),
              FilledButton.icon(
                onPressed: () => _showNoteDialog(),
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 36),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  textStyle: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                icon: const Icon(Icons.add_rounded, size: 17),
                label: const Text('Add Note'),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _controller.loadNotes,
            child: _controller.isLoadingNotes && _controller.notes.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : _controller.notes.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(32),
                    children: const [
                      Icon(
                        Icons.sticky_note_2_outlined,
                        size: 42,
                        color: KhemraColors.textMuted,
                      ),
                      SizedBox(height: 10),
                      Text(
                        'No meeting notes yet. Tap "Add Note" to capture decisions or takeaways.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: KhemraColors.textSecondary,
                          fontSize: 13.5,
                        ),
                      ),
                    ],
                  )
                : ListView.builder(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
                    itemCount: _controller.notes.length,
                    itemBuilder: (context, index) {
                      final note = _controller.notes[index];
                      final exporting = _controller.isExportingNote(note.id);
                      final exported = note.isExportedToKhemraNotes;

                      return Card(
                        elevation: 0,
                        margin: const EdgeInsets.only(bottom: 10),
                        color: KhemraColors.surface,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: const BorderSide(color: KhemraColors.border),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                note.content,
                                style: const TextStyle(
                                  fontSize: 14,
                                  color: KhemraColors.textPrimary,
                                  height: 1.45,
                                  fontFamilyFallback: KhemraTheme.fontFallbacks,
                                ),
                              ),
                              const SizedBox(height: 10),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Flexible(
                                    child: OutlinedButton.icon(
                                      onPressed: (exported || exporting)
                                          ? null
                                          : () => _controller
                                              .exportNoteToKhemra(note.id),
                                      style: OutlinedButton.styleFrom(
                                        minimumSize: const Size(0, 34),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                        ),
                                        foregroundColor: exported
                                            ? KhemraColors.positiveGreen
                                            : KhemraColors.navyPrimary,
                                      ),
                                      icon: exporting
                                          ? const SizedBox(
                                              width: 14,
                                              height: 14,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                              ),
                                            )
                                          : Icon(
                                              exported
                                                  ? Icons.check_circle_rounded
                                                  : Icons.ios_share_rounded,
                                              size: 16,
                                            ),
                                      label: Text(
                                        exported
                                            ? 'Exported to Khemra Notes'
                                            : _controller.isViewingTranslation
                                            ? 'Export to Khemra Notes (${_controller.activeContentLanguage})'
                                            : 'Export to Khemra Notes',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 12),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(
                                        icon: const Icon(
                                          Icons.edit_outlined,
                                          size: 18,
                                          color: KhemraColors.textSecondary,
                                        ),
                                        tooltip: 'Edit note',
                                        constraints: const BoxConstraints(
                                          minWidth: 34,
                                          minHeight: 34,
                                        ),
                                        padding: EdgeInsets.zero,
                                        onPressed: () =>
                                            _showNoteDialog(existing: note),
                                      ),
                                      IconButton(
                                        icon: const Icon(
                                          Icons.delete_outline_rounded,
                                          size: 18,
                                          color: KhemraColors.liveRed,
                                        ),
                                        tooltip: 'Delete note',
                                        constraints: const BoxConstraints(
                                          minWidth: 34,
                                          minHeight: 34,
                                        ),
                                        padding: EdgeInsets.zero,
                                        onPressed: () =>
                                            _controller.deleteNote(note.id),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Tab 4: Next Meeting
  // ---------------------------------------------------------------------------

  Widget _buildNextMeetingTab() {
    final next = _controller.nextMeeting;

    return RefreshIndicator(
      onRefresh: _controller.loadNextMeeting,
      child: _controller.isLoadingNextMeeting &&
              !_controller.hasLoadedNextMeeting
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              children: [
                if (next == null)
                  Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: KhemraColors.surface,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: KhemraColors.border),
                    ),
                    child: Column(
                      children: [
                        const Icon(
                          Icons.event_available_outlined,
                          size: 44,
                          color: KhemraColors.textMuted,
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'No Follow-Up Meeting Scheduled',
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                            color: KhemraColors.navyPrimary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'No follow-up meeting was detected in the recording yet. Create one manually with date, location, and agenda items.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            color: KhemraColors.textSecondary,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 16),
                        FilledButton.icon(
                          onPressed: _controller.isSavingNextMeeting
                              ? null
                              : () => _showNextMeetingDialog(),
                          icon: const Icon(Icons.add_rounded, size: 18),
                          label: const Text('Schedule Follow-Up Meeting'),
                        ),
                      ],
                    ),
                  )
                else
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: KhemraColors.surface,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: KhemraColors.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Text(
                                next.title,
                                style: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                  color: KhemraColors.navyPrimary,
                                  fontFamilyFallback: KhemraTheme.fontFallbacks,
                                ),
                              ),
                            ),
                            OutlinedButton.icon(
                              onPressed: _controller.isSavingNextMeeting
                                  ? null
                                  : () => _showNextMeetingDialog(
                                      existing: next,
                                    ),
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(0, 34),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                ),
                              ),
                              icon: const Icon(Icons.edit_outlined, size: 16),
                              label: const Text('Edit'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        if (next.scheduledText != null ||
                            next.scheduledAt != null)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.schedule_rounded,
                                  size: 16,
                                  color: KhemraColors.navyPrimary,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    [
                                      if (next.scheduledText != null)
                                        next.scheduledText!,
                                      if (next.scheduledAt != null)
                                        next.scheduledAt!
                                            .toIso8601String()
                                            .split('.')
                                            .first
                                            .replaceFirst('T', ' '),
                                    ].join(' • '),
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      color: KhemraColors.textPrimary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        if (next.location != null)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.location_on_outlined,
                                  size: 16,
                                  color: KhemraColors.navyPrimary,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    next.location!,
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      color: KhemraColors.textPrimary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        const Divider(height: 20),
                        const Text(
                          'Agenda',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: KhemraColors.navyPrimary,
                          ),
                        ),
                        const SizedBox(height: 8),
                        if (next.agenda.isEmpty)
                          const Text(
                            'No agenda items added.',
                            style: TextStyle(
                              fontSize: 13,
                              color: KhemraColors.textMuted,
                            ),
                          )
                        else
                          for (var i = 0; i < next.agenda.length; i++)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${i + 1}. ',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      color: KhemraColors.navyPrimary,
                                    ),
                                  ),
                                  Expanded(
                                    child: Text(
                                      next.agenda[i],
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        color: KhemraColors.textPrimary,
                                        height: 1.4,
                                        fontFamilyFallback:
                                            KhemraTheme.fontFallbacks,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}

// -----------------------------------------------------------------------------
// Supporting private widgets
// -----------------------------------------------------------------------------

class _InlineNoticeBanner extends StatelessWidget {
  const _InlineNoticeBanner({
    required this.message,
    required this.isError,
    required this.onDismiss,
    this.actionLabel,
    this.onAction,
  });

  final String message;
  final bool isError;
  final VoidCallback onDismiss;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final fg = isError ? KhemraColors.liveRed : KhemraColors.positiveGreen;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      color: isError ? KhemraColors.liveRedSoft : KhemraColors.positiveGreenSoft,
      child: Row(
        children: [
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: fg,
              ),
            ),
          ),
          if (actionLabel != null && onAction != null)
            TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(
                foregroundColor: fg,
                minimumSize: const Size(0, 28),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                textStyle: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              child: Text(actionLabel!),
            ),
          IconButton(
            onPressed: onDismiss,
            icon: Icon(
              Icons.close_rounded,
              size: 17,
              color: fg,
            ),
            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
            padding: EdgeInsets.zero,
          ),
        ],
      ),
    );
  }
}

class _MinutesLanguageBar extends StatelessWidget {
  const _MinutesLanguageBar({
    required this.languageInfo,
    required this.activeLanguage,
    required this.isTranslating,
    required this.isTranslatingUncached,
    required this.translatingTargetLanguage,
    required this.hasPendingDelta,
    required this.onSelectLanguage,
    required this.onSyncDelta,
  });

  final MeetingLanguageInfo? languageInfo;
  final String activeLanguage;
  final bool isTranslating;
  final bool isTranslatingUncached;
  final String? translatingTargetLanguage;
  final bool hasPendingDelta;
  final ValueChanged<String> onSelectLanguage;
  final VoidCallback onSyncDelta;

  @override
  Widget build(BuildContext context) {
    final supported =
        languageInfo?.supportedLanguages ??
        MeetingLanguageInfo.defaultSupportedLanguages;
    final detected = languageInfo?.detectedLanguages ?? const <String>[];
    final isTranslated = languageInfo?.isTranslated ?? false;
    final defaultLang = languageInfo?.defaultLanguage;

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      decoration: BoxDecoration(
        color: KhemraColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: KhemraColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.translate_rounded,
                size: 15,
                color: KhemraColors.navyPrimary,
              ),
              const SizedBox(width: 6),
              const Text(
                'Minutes Language',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: KhemraColors.navyPrimary,
                ),
              ),
              if (isTranslated) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 1.5,
                  ),
                  decoration: BoxDecoration(
                    color: KhemraColors.drawerHighlight,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: const Text(
                    'Translated',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: KhemraColors.navyPrimary,
                    ),
                  ),
                ),
              ],
              if (hasPendingDelta && !isTranslating) ...[
                const SizedBox(width: 6),
                InkWell(
                  onTap: onSyncDelta,
                  borderRadius: BorderRadius.circular(999),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: KhemraColors.warningAmberSoft,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.sync_rounded,
                          size: 11.5,
                          color: KhemraColors.warningAmber,
                        ),
                        SizedBox(width: 3),
                        Text(
                          'Sync edits',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: KhemraColors.warningAmber,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              if (detected.isNotEmpty)
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: Text(
                        'Spoken: ${detected.join(", ")}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 10.5,
                          color: KhemraColors.textMuted,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 7),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final code in supported)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: _LanguageSwitchPill(
                      code: code,
                      label: MeetingLanguageInfo.shortLabelFor(code),
                      isSelected: activeLanguage == code,
                      isDefault: defaultLang == code,
                      isCached: languageInfo?.isCached(code) ?? false,
                      showSpinner:
                          isTranslatingUncached &&
                          translatingTargetLanguage == code,
                      enabled: !isTranslating,
                      onTap: () => onSelectLanguage(code),
                    ),
                  ),
              ],
            ),
          ),
          if (isTranslatingUncached && translatingTargetLanguage != null) ...[
            const SizedBox(height: 6),
            Text(
              'Translating minutes to ${MeetingLanguageInfo.displayNameFor(translatingTargetLanguage!)}…',
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: KhemraColors.navyPrimary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _LanguageSwitchPill extends StatelessWidget {
  const _LanguageSwitchPill({
    required this.code,
    required this.label,
    required this.isSelected,
    required this.isDefault,
    required this.isCached,
    required this.showSpinner,
    required this.enabled,
    required this.onTap,
  });

  final String code;
  final String label;
  final bool isSelected;
  final bool isDefault;
  final bool isCached;
  final bool showSpinner;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bg = isSelected ? KhemraColors.navyPrimary : KhemraColors.canvas;
    final border = isSelected
        ? KhemraColors.navyPrimary
        : KhemraColors.border;
    final fg = isSelected ? Colors.white : KhemraColors.textPrimary;

    return Tooltip(
      message: isDefault
          ? '${MeetingLanguageInfo.displayNameFor(code)} (Original)'
          : isCached
          ? '${MeetingLanguageInfo.displayNameFor(code)} (Cached • instant)'
          : 'Translate to ${MeetingLanguageInfo.displayNameFor(code)}',
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (showSpinner) ...[
                SizedBox(
                  width: 11,
                  height: 11,
                  child: CircularProgressIndicator(
                    strokeWidth: 1.8,
                    color: isSelected ? Colors.white : KhemraColors.navyPrimary,
                  ),
                ),
                const SizedBox(width: 5),
              ] else if (isCached && !isSelected) ...[
                const Icon(
                  Icons.bolt_rounded,
                  size: 12.5,
                  color: KhemraColors.positiveGreen,
                ),
                const SizedBox(width: 2),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: fg,
                  fontFamilyFallback: KhemraTheme.fontFallbacks,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProcessingStatusCard extends StatelessWidget {
  const _ProcessingStatusCard({
    required this.detail,
    required this.isPolling,
    required this.isRetrying,
    required this.onRetry,
    required this.onPollNow,
  });

  final MeetingDetail detail;
  final bool isPolling;
  final bool isRetrying;
  final VoidCallback onRetry;
  final VoidCallback onPollNow;

  @override
  Widget build(BuildContext context) {
    final isFailed = detail.isFailed;
    final job = detail.latestJob;
    final bg = isFailed ? KhemraColors.liveRedSoft : KhemraColors.warningAmberSoft;
    final fg = isFailed ? KhemraColors.liveRed : KhemraColors.warningAmber;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: fg.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (!isFailed) ...[
                SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: fg,
                  ),
                ),
                const SizedBox(width: 8),
              ] else ...[
                Icon(Icons.error_outline_rounded, size: 18, color: fg),
                const SizedBox(width: 6),
              ],
              Expanded(
                child: Text(
                  isFailed
                      ? 'AI Processing Failed (${detail.statusCode})'
                      : '${detail.statusName} (${detail.statusCode})${isPolling ? " • Auto-polling..." : ""}',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: fg,
                  ),
                ),
              ),
              if (isFailed)
                FilledButton.icon(
                  onPressed: isRetrying ? null : onRetry,
                  style: FilledButton.styleFrom(
                    backgroundColor: KhemraColors.liveRed,
                    minimumSize: const Size(0, 32),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    textStyle: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  icon: isRetrying
                      ? const SizedBox(
                          width: 13,
                          height: 13,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.refresh_rounded, size: 16),
                  label: const Text('Retry'),
                )
              else
                TextButton(
                  onPressed: onPollNow,
                  style: TextButton.styleFrom(
                    foregroundColor: fg,
                    minimumSize: const Size(0, 30),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  child: const Text('Check Now'),
                ),
            ],
          ),
          if (!isFailed && job != null && job.estimatedTimeLabel != null) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(
                  job.isAlmostDone
                      ? Icons.hourglass_bottom_rounded
                      : Icons.schedule_rounded,
                  size: 14.5,
                  color: fg,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    job.estimatedTimeLabel!,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: fg,
                    ),
                  ),
                ),
                if (job.elapsedSeconds != null)
                  Text(
                    'Elapsed ${MinuteAudioRules.formatDurationSeconds(job.elapsedSeconds!)}',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: fg.withValues(alpha: 0.85),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: job.estimatedProgress,
                minHeight: 5,
                backgroundColor: fg.withValues(alpha: 0.16),
                valueColor: AlwaysStoppedAnimation<Color>(fg),
              ),
            ),
          ],
          if (job != null) ...[
            const SizedBox(height: 6),
            Text(
              'Job #${job.id} (${job.statusCode}) • Attempt #${job.attemptCount}'
              '${job.sttModel.isNotEmpty ? " • ${job.sttModel}" : ""}'
              '${job.llmModel.isNotEmpty ? " + ${job.llmModel}" : ""}',
              style: TextStyle(
                fontSize: 11.5,
                color: fg.withValues(alpha: 0.9),
              ),
            ),
            if (job.errorMessage != null && job.errorMessage!.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                job.errorMessage!,
                style: TextStyle(
                  fontSize: 12,
                  color: fg,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _ExecutiveSummaryCard extends StatelessWidget {
  const _ExecutiveSummaryCard({
    required this.summary,
    required this.expanded,
    required this.onToggle,
    this.languageBadge,
  });

  final String summary;
  final bool expanded;
  final VoidCallback onToggle;
  final String? languageBadge;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: KhemraColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: KhemraColors.border),
      ),
      child: InkWell(
        onTap: onToggle,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.auto_awesome_rounded,
                  size: 15,
                  color: KhemraColors.goldAccent,
                ),
                const SizedBox(width: 6),
                const Text(
                  'Executive Summary',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: KhemraColors.navyPrimary,
                  ),
                ),
                if (languageBadge != null) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5.5,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: KhemraColors.canvas,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: KhemraColors.border),
                    ),
                    child: Text(
                      languageBadge!,
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: KhemraColors.navyPrimary,
                      ),
                    ),
                  ),
                ],
                const Spacer(),
                Icon(
                  expanded
                      ? Icons.keyboard_arrow_up_rounded
                      : Icons.keyboard_arrow_down_rounded,
                  size: 18,
                  color: KhemraColors.textMuted,
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              summary,
              maxLines: expanded ? null : 2,
              overflow: expanded ? TextOverflow.visible : TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12.5,
                color: KhemraColors.textSecondary,
                height: 1.4,
                fontFamilyFallback: KhemraTheme.fontFallbacks,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TagBadge extends StatelessWidget {
  const _TagBadge({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: KhemraColors.canvas,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: KhemraColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12.5, color: KhemraColors.textSecondary),
          const SizedBox(width: 4),
          Text(
            label,
            style: const TextStyle(
              fontSize: 11.5,
              color: KhemraColors.textSecondary,
              fontFamilyFallback: KhemraTheme.fontFallbacks,
            ),
          ),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Stateful Dialogs (safely dispose TextEditingControllers after route closes)
// -----------------------------------------------------------------------------

class _EditMeetingDialog extends StatefulWidget {
  const _EditMeetingDialog({required this.detail});

  final MeetingDetail detail;

  @override
  State<_EditMeetingDialog> createState() => _EditMeetingDialogState();
}

class _EditMeetingDialogState extends State<_EditMeetingDialog> {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _summaryCtrl;

  @override
  void initState() {
    super.initState();
    _titleCtrl = TextEditingController(text: widget.detail.title);
    _summaryCtrl = TextEditingController(text: widget.detail.summary ?? '');
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _summaryCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Edit Meeting'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _titleCtrl,
              maxLength: 255,
              decoration: const InputDecoration(
                labelText: 'Title',
                counterText: '',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _summaryCtrl,
              maxLines: 5,
              decoration: const InputDecoration(
                labelText: 'Executive Summary',
                alignLabelWithHint: true,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop((
            title: _titleCtrl.text,
            summary: _summaryCtrl.text,
          )),
          child: const Text('Save'),
        ),
      ],
    );
  }
}

class _EditSpeakerDialog extends StatefulWidget {
  const _EditSpeakerDialog({required this.speaker});

  final MeetingSpeaker speaker;

  @override
  State<_EditSpeakerDialog> createState() => _EditSpeakerDialogState();
}

class _EditSpeakerDialogState extends State<_EditSpeakerDialog> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _linkedIdCtrl;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.speaker.displayName);
    _linkedIdCtrl = TextEditingController(
      text: widget.speaker.linkedUserId?.toString() ?? '',
    );
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _linkedIdCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Edit ${widget.speaker.diarizationLabel}'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _nameCtrl,
              decoration: const InputDecoration(
                labelText: 'Display Name',
                hintText: 'e.g. Sreylen',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _linkedIdCtrl,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: 'Linked Khemra User ID (optional)',
                hintText: 'Leave blank to unlink',
                helperText: widget.speaker.linkedUserName != null
                    ? 'Currently linked: ${widget.speaker.linkedUserName}'
                    : 'Pass blank to send linked_user_id: null',
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final rawLinked = _linkedIdCtrl.text.trim();
            final parsedId = rawLinked.isEmpty ? null : int.tryParse(rawLinked);
            Navigator.of(context).pop((
              displayName: _nameCtrl.text.trim(),
              linkedUserId: parsedId,
            ));
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}

class _TaskDialogResult {
  const _TaskDialogResult({
    required this.title,
    this.assigneeSpeakerId,
    this.assigneeNameRaw,
    this.dueDateText,
    this.dueAt,
  });

  final String title;
  final int? assigneeSpeakerId;
  final String? assigneeNameRaw;
  final String? dueDateText;
  final String? dueAt;
}

class _TaskFormDialog extends StatefulWidget {
  const _TaskFormDialog({
    this.existing,
    required this.speakers,
  });

  final MeetingTask? existing;
  final List<MeetingSpeaker> speakers;

  @override
  State<_TaskFormDialog> createState() => _TaskFormDialogState();
}

class _TaskFormDialogState extends State<_TaskFormDialog> {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _assigneeRawCtrl;
  late final TextEditingController _dueTextCtrl;
  late final TextEditingController _dueAtCtrl;
  int? _selectedSpeakerId;

  @override
  void initState() {
    super.initState();
    _titleCtrl = TextEditingController(text: widget.existing?.title ?? '');
    _assigneeRawCtrl = TextEditingController(
      text: widget.existing?.assigneeNameRaw ?? '',
    );
    _dueTextCtrl = TextEditingController(
      text: widget.existing?.dueDateText ?? '',
    );
    _dueAtCtrl = TextEditingController(
      text: widget.existing?.dueAt?.toIso8601String().split('.').first ?? '',
    );
    _selectedSpeakerId = widget.existing?.assigneeSpeaker?.id;
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _assigneeRawCtrl.dispose();
    _dueTextCtrl.dispose();
    _dueAtCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.existing == null ? 'Add Task' : 'Edit Task'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _titleCtrl,
              decoration: const InputDecoration(
                labelText: 'Task Title *',
                hintText: 'e.g. Prepare TestFlight build',
              ),
            ),
            const SizedBox(height: 12),
            if (widget.speakers.isNotEmpty) ...[
              DropdownButtonFormField<int?>(
                initialValue: _selectedSpeakerId,
                decoration: const InputDecoration(
                  labelText: 'Assignee Speaker',
                ),
                items: [
                  const DropdownMenuItem<int?>(
                    value: null,
                    child: Text('None'),
                  ),
                  for (final s in widget.speakers)
                    DropdownMenuItem<int?>(
                      value: s.id,
                      child: Text(s.effectiveName),
                    ),
                ],
                onChanged: (val) {
                  setState(() {
                    _selectedSpeakerId = val;
                    if (val != null && _assigneeRawCtrl.text.trim().isEmpty) {
                      final match = widget.speakers.firstWhere(
                        (s) => s.id == val,
                      );
                      _assigneeRawCtrl.text = match.effectiveName;
                    }
                  });
                },
              ),
              const SizedBox(height: 12),
            ],
            TextField(
              controller: _assigneeRawCtrl,
              decoration: const InputDecoration(
                labelText: 'Assignee Name (optional)',
                hintText: 'e.g. Sreylen',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _dueTextCtrl,
              decoration: const InputDecoration(
                labelText: 'Due Date Text (optional)',
                hintText: 'e.g. Friday 5:00 PM',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _dueAtCtrl,
              decoration: const InputDecoration(
                labelText: 'Due At ISO (optional)',
                hintText: 'YYYY-MM-DDTHH:MM:SS',
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(
            _TaskDialogResult(
              title: _titleCtrl.text.trim(),
              assigneeSpeakerId: _selectedSpeakerId,
              assigneeNameRaw: _assigneeRawCtrl.text.trim().isEmpty
                  ? null
                  : _assigneeRawCtrl.text.trim(),
              dueDateText: _dueTextCtrl.text.trim().isEmpty
                  ? null
                  : _dueTextCtrl.text.trim(),
              dueAt: _dueAtCtrl.text.trim().isEmpty
                  ? null
                  : _dueAtCtrl.text.trim(),
            ),
          ),
          child: const Text('Save'),
        ),
      ],
    );
  }
}

class _NoteFormDialog extends StatefulWidget {
  const _NoteFormDialog({this.existing});

  final MeetingNote? existing;

  @override
  State<_NoteFormDialog> createState() => _NoteFormDialogState();
}

class _NoteFormDialogState extends State<_NoteFormDialog> {
  late final TextEditingController _contentCtrl;

  @override
  void initState() {
    super.initState();
    _contentCtrl = TextEditingController(text: widget.existing?.content ?? '');
  }

  @override
  void dispose() {
    _contentCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.existing == null ? 'Add Note' : 'Edit Note'),
      content: TextField(
        controller: _contentCtrl,
        maxLines: 5,
        decoration: const InputDecoration(
          labelText: 'Note Content *',
          hintText: 'Key decision, follow-up point, or takeaway...',
          alignLabelWithHint: true,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_contentCtrl.text.trim()),
          child: const Text('Save'),
        ),
      ],
    );
  }
}

class _NextMeetingDialogResult {
  const _NextMeetingDialogResult({
    required this.title,
    this.scheduledText,
    this.scheduledAt,
    this.location,
    required this.agenda,
  });

  final String title;
  final String? scheduledText;
  final String? scheduledAt;
  final String? location;
  final List<String> agenda;
}

class _NextMeetingFormDialog extends StatefulWidget {
  const _NextMeetingFormDialog({this.existing});

  final NextMeeting? existing;

  @override
  State<_NextMeetingFormDialog> createState() => _NextMeetingFormDialogState();
}

class _NextMeetingFormDialogState extends State<_NextMeetingFormDialog> {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _scheduledTextCtrl;
  late final TextEditingController _scheduledAtCtrl;
  late final TextEditingController _locationCtrl;
  late final TextEditingController _agendaCtrl;

  @override
  void initState() {
    super.initState();
    _titleCtrl = TextEditingController(text: widget.existing?.title ?? '');
    _scheduledTextCtrl = TextEditingController(
      text: widget.existing?.scheduledText ?? '',
    );
    _scheduledAtCtrl = TextEditingController(
      text:
          widget.existing?.scheduledAt?.toIso8601String().split('.').first ??
          '',
    );
    _locationCtrl = TextEditingController(
      text: widget.existing?.location ?? '',
    );
    _agendaCtrl = TextEditingController(
      text: widget.existing?.agenda.join('\n') ?? '',
    );
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _scheduledTextCtrl.dispose();
    _scheduledAtCtrl.dispose();
    _locationCtrl.dispose();
    _agendaCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        widget.existing == null ? 'Schedule Next Meeting' : 'Edit Next Meeting',
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _titleCtrl,
              decoration: const InputDecoration(
                labelText: 'Title *',
                hintText: 'e.g. V1 Launch Readiness Review',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _scheduledTextCtrl,
              decoration: const InputDecoration(
                labelText: 'Scheduled Text',
                hintText: 'e.g. Next Thursday at 10:00 AM',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _scheduledAtCtrl,
              decoration: const InputDecoration(
                labelText: 'Scheduled At (ISO)',
                hintText: '2026-12-24T10:00:00',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _locationCtrl,
              decoration: const InputDecoration(
                labelText: 'Location',
                hintText: 'e.g. Room 3B / Google Meet',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _agendaCtrl,
              maxLines: 4,
              decoration: const InputDecoration(
                labelText: 'Agenda (one item per line)',
                alignLabelWithHint: true,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final agendaLines = _agendaCtrl.text
                .split('\n')
                .map((e) => e.trim())
                .where((e) => e.isNotEmpty)
                .toList();
            Navigator.of(context).pop(
              _NextMeetingDialogResult(
                title: _titleCtrl.text.trim(),
                scheduledText: _scheduledTextCtrl.text.trim().isEmpty
                    ? null
                    : _scheduledTextCtrl.text.trim(),
                scheduledAt: _scheduledAtCtrl.text.trim().isEmpty
                    ? null
                    : _scheduledAtCtrl.text.trim(),
                location: _locationCtrl.text.trim().isEmpty
                    ? null
                    : _locationCtrl.text.trim(),
                agenda: agendaLines,
              ),
            );
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}
