import 'package:flutter/material.dart';

import '../controllers/auth_controller.dart';
import '../controllers/minute_tracker_controller.dart';
import '../controllers/session_history_controller.dart';
import '../models/ai_live_models.dart';
import '../models/minute_tracker_models.dart';
import '../services/debug_log_store.dart';
import '../theme/khemra_theme.dart';
import '../widgets/debug_log_sheet.dart';
import '../widgets/khemra_app_bar.dart';
import '../widgets/khemra_menu_drawer.dart';
import '../widgets/record_or_upload_meeting_sheet.dart';
import 'meeting_detail_screen.dart';

/// Main dashboard for Khemra AI Minute Tracker (`/api/v19/public/meeting/...`).
class MinuteTrackerScreen extends StatefulWidget {
  const MinuteTrackerScreen({
    super.key,
    required this.authController,
    required this.minuteController,
    required this.debugLog,
    this.historyController,
    this.onOpenAnalytics,
    this.onOpenSessionHistory,
    this.onOpenSessionDetail,
    this.onLogout,
  });

  final AuthController authController;
  final MinuteTrackerController minuteController;
  final DebugLogStore debugLog;
  final SessionHistoryController? historyController;
  final VoidCallback? onOpenAnalytics;
  final VoidCallback? onOpenSessionHistory;
  final ValueChanged<SessionSummary>? onOpenSessionDetail;
  final VoidCallback? onLogout;

  @override
  State<MinuteTrackerScreen> createState() => _MinuteTrackerScreenState();
}

class _MinuteTrackerScreenState extends State<MinuteTrackerScreen> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final TextEditingController _searchController = TextEditingController();

  late String _minuteLangCode;

  @override
  void initState() {
    super.initState();
    _minuteLangCode = widget.authController.languageCode;
    _searchController.text = widget.minuteController.searchQuery;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.minuteController.loadInitial(
        languageCode: _minuteLangCode,
        loadStatuses: true,
      );
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _switchLanguage(String code) async {
    if (_minuteLangCode == code) return;
    setState(() => _minuteLangCode = code);
    await widget.minuteController.loadInitial(
      languageCode: _minuteLangCode,
      loadStatuses: true,
    );
  }

  Future<void> _openNewMeetingSheet() async {
    final newMeetingId = await showRecordOrUploadMeetingSheet(
      context,
      controller: widget.minuteController,
      languageCode: _minuteLangCode,
    );
    if (newMeetingId != null && mounted) {
      await _openMeetingDetail(newMeetingId);
    }
  }

  Future<void> _openMeetingDetail(int meetingId, {String? initialTitle}) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MeetingDetailScreen(
          api: widget.minuteController.api,
          debugLog: widget.debugLog,
          meetingId: meetingId,
          languageCode: _minuteLangCode,
          initialTitle: initialTitle,
        ),
      ),
    );
    if (mounted) {
      widget.minuteController.loadInitial(languageCode: _minuteLangCode);
    }
  }

  Future<void> _confirmDeleteMeeting(MeetingSummary meeting) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Meeting?'),
        content: Text(
          'Soft-delete "${meeting.title}"? This removes it from your meetings list.',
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
      await widget.minuteController.deleteMeeting(meeting.id);
    }
  }

  Color _statusColor(String statusCode) {
    switch (statusCode) {
      case 'COMPLETED':
        return KhemraColors.positiveGreen;
      case 'FAILED':
        return KhemraColors.liveRed;
      case 'QUEUED':
      case 'PROCESSING':
        return KhemraColors.warningAmber;
      case 'UPLOADING':
        return KhemraColors.navyPrimary;
      default:
        return KhemraColors.textSecondary;
    }
  }

  String _formatDate(DateTime? dt) {
    if (dt == null) return '-';
    final y = dt.year.toString();
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '$y-$m-$d $hh:$mm';
  }

  @override
  Widget build(BuildContext context) {
    final isKhmer = _minuteLangCode == 'KH';

    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: KhemraColors.canvas,
      appBar: KhemraAppBar(
        title: isKhmer ? 'កំណត់ត្រាកិច្ចប្រជុំ AI' : 'AI Minute Tracker',
        onLeadingPressed: () => Navigator.of(context).pop(),
        extraAction: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              icon: const Icon(
                Icons.refresh_rounded,
                size: 21,
                color: KhemraColors.navyPrimary,
              ),
              tooltip: 'Refresh meetings',
              onPressed: () => widget.minuteController.loadInitial(
                languageCode: _minuteLangCode,
                loadStatuses: true,
              ),
            ),
            IconButton(
              icon: const Icon(
                Icons.terminal_rounded,
                size: 20,
                color: KhemraColors.navyPrimary,
              ),
              tooltip: 'Debug Logs',
              onPressed: () =>
                  showDebugLogSheet(context, store: widget.debugLog),
            ),
          ],
        ),
        onMenuPressed: widget.historyController == null
            ? null
            : () => _scaffoldKey.currentState?.openEndDrawer(),
      ),
      endDrawer: widget.historyController == null
          ? null
          : KhemraMenuDrawer(
              activeDestination: KhemraNavDestination.minuteTracker,
              authController: widget.authController,
              historyController: widget.historyController!,
              onNewChat: () => Navigator.of(context).pop(),
              onSelectAiLive: () => Navigator.of(context).pop(),
              onSelectMinuteTracker: () {},
              onSelectAnalytics: () {
                Navigator.of(context).pop();
                widget.onOpenAnalytics?.call();
              },
              onSelectSessionHistory: () {
                Navigator.of(context).pop();
                widget.onOpenSessionHistory?.call();
              },
              onSelectSession: (s) {
                Navigator.of(context).pop();
                widget.onOpenSessionDetail?.call(s);
              },
              onOpenDebugLog: () =>
                  showDebugLogSheet(context, store: widget.debugLog),
              onLogout: () {
                Navigator.of(context).pop();
                widget.onLogout?.call();
              },
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openNewMeetingSheet,
        backgroundColor: KhemraColors.navyPrimary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.mic_rounded),
        label: Text(isKhmer ? 'កិច្ចប្រជុំថ្មី' : 'New Meeting'),
      ),
      body: ListenableBuilder(
        listenable: widget.minuteController,
        builder: (context, _) {
          final ctrl = widget.minuteController;

          return Column(
            children: [
              // Search + EN/KH/CH selector + status filter chips
              Container(
                color: KhemraColors.surface,
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _searchController,
                            textInputAction: TextInputAction.search,
                            onSubmitted: (val) => ctrl.setSearchQuery(
                              val,
                              languageCode: _minuteLangCode,
                            ),
                            decoration: InputDecoration(
                              hintText: isKhmer
                                  ? 'ស្វែងរកចំណងជើង ឬសេចក្ដីសង្ខេប...'
                                  : 'Search title or summary...',
                              isDense: true,
                              prefixIcon: const Icon(
                                Icons.search_rounded,
                                size: 20,
                              ),
                              suffixIcon: _searchController.text.isNotEmpty ||
                                      ctrl.searchQuery.isNotEmpty
                                  ? IconButton(
                                      icon: const Icon(
                                        Icons.close_rounded,
                                        size: 18,
                                      ),
                                      onPressed: () {
                                        _searchController.clear();
                                        ctrl.setSearchQuery(
                                          '',
                                          languageCode: _minuteLangCode,
                                        );
                                      },
                                    )
                                  : null,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        _LanguageMiniBar(
                          selected: _minuteLangCode,
                          onSelect: _switchLanguage,
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final code
                              in MinuteTrackerController.defaultStatusCodes)
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ChoiceChip(
                                label: Text(ctrl.localizedStatusLabel(code)),
                                selected: ctrl.selectedStatusCode == code,
                                selectedColor: KhemraColors.navyPrimary,
                                backgroundColor: KhemraColors.canvas,
                                labelStyle: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: ctrl.selectedStatusCode == code
                                      ? Colors.white
                                      : KhemraColors.textSecondary,
                                  fontFamilyFallback: KhemraTheme.fontFallbacks,
                                ),
                                onSelected: (_) => ctrl.setStatusFilter(
                                  code,
                                  languageCode: _minuteLangCode,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),

              if (ctrl.errorMessage != null)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: KhemraColors.liveRedSoft,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    ctrl.errorMessage!,
                    style: const TextStyle(
                      color: KhemraColors.liveRed,
                      fontSize: 12.5,
                    ),
                  ),
                ),

              Expanded(
                child: RefreshIndicator(
                  onRefresh: () => ctrl.loadInitial(
                    languageCode: _minuteLangCode,
                    loadStatuses: true,
                  ),
                  child: ctrl.isLoading && ctrl.meetings.isEmpty
                      ? const Center(child: CircularProgressIndicator())
                      : ctrl.meetings.isEmpty
                      ? ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(24, 72, 24, 96),
                          children: [
                            const Icon(
                              Icons.description_outlined,
                              size: 52,
                              color: KhemraColors.textMuted,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              ctrl.searchQuery.isNotEmpty ||
                                      ctrl.selectedStatusCode != 'ALL'
                                  ? 'No meetings match your current filter.'
                                  : 'No meeting minutes yet.\nRecord or upload an audio file to transcribe & generate tasks, notes, and next meeting agenda.',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 14,
                                color: KhemraColors.textSecondary,
                                height: 1.45,
                              ),
                            ),
                            const SizedBox(height: 18),
                            Center(
                              child: FilledButton.icon(
                                onPressed: _openNewMeetingSheet,
                                icon: const Icon(Icons.mic_rounded, size: 18),
                                label: const Text('Record or Upload Audio'),
                              ),
                            ),
                          ],
                        )
                      : ListView.builder(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                          itemCount:
                              ctrl.meetings.length + (ctrl.hasMore ? 1 : 0),
                          itemBuilder: (context, index) {
                            if (index >= ctrl.meetings.length) {
                              return Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: OutlinedButton(
                                  onPressed: ctrl.isLoadingMore
                                      ? null
                                      : () => ctrl.loadMore(
                                          languageCode: _minuteLangCode,
                                        ),
                                  child: ctrl.isLoadingMore
                                      ? const SizedBox(
                                          width: 18,
                                          height: 18,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : Text(
                                          'Load More (${ctrl.meetings.length}/${ctrl.totalCount})',
                                        ),
                                ),
                              );
                            }

                            final meeting = ctrl.meetings[index];
                            final badgeColor = _statusColor(meeting.statusCode);
                            final retrying = ctrl.isRetrying(meeting.id);
                            final deleting = ctrl.isDeleting(meeting.id);

                            return Card(
                              elevation: 0,
                              margin: const EdgeInsets.only(bottom: 10),
                              color: KhemraColors.surface,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                                side: const BorderSide(
                                  color: KhemraColors.border,
                                ),
                              ),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(16),
                                onTap: () => _openMeetingDetail(
                                  meeting.id,
                                  initialTitle: meeting.title,
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.all(14),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 3,
                                            ),
                                            decoration: BoxDecoration(
                                              color: badgeColor.withValues(
                                                alpha: 0.12,
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(999),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                if (meeting.isProcessing) ...[
                                                  SizedBox(
                                                    width: 10,
                                                    height: 10,
                                                    child:
                                                        CircularProgressIndicator(
                                                      strokeWidth: 1.8,
                                                      color: badgeColor,
                                                    ),
                                                  ),
                                                  const SizedBox(width: 5),
                                                ],
                                                Text(
                                                  '${meeting.statusName} (${meeting.statusCode})',
                                                  style: TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w700,
                                                    color: badgeColor,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          const Spacer(),
                                          if (meeting.isFailed)
                                            Padding(
                                              padding: const EdgeInsets.only(
                                                right: 4,
                                              ),
                                              child: FilledButton(
                                                onPressed: retrying
                                                    ? null
                                                    : () => ctrl.retryMeeting(
                                                        meeting.id,
                                                        languageCode:
                                                            _minuteLangCode,
                                                      ),
                                                style: FilledButton.styleFrom(
                                                  backgroundColor:
                                                      KhemraColors.warningAmber,
                                                  minimumSize: const Size(
                                                    62,
                                                    30,
                                                  ),
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 10,
                                                      ),
                                                  textStyle: const TextStyle(
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                                child: retrying
                                                    ? const SizedBox(
                                                        width: 13,
                                                        height: 13,
                                                        child:
                                                            CircularProgressIndicator(
                                                              strokeWidth: 2,
                                                              color:
                                                                  Colors.white,
                                                            ),
                                                      )
                                                    : const Text('Retry'),
                                              ),
                                            ),
                                          IconButton(
                                            onPressed: deleting
                                                ? null
                                                : () => _confirmDeleteMeeting(
                                                    meeting,
                                                  ),
                                            tooltip: 'Delete meeting',
                                            icon: const Icon(
                                              Icons.delete_outline_rounded,
                                              size: 19,
                                              color: KhemraColors.textMuted,
                                            ),
                                            constraints: const BoxConstraints(
                                              minWidth: 32,
                                              minHeight: 32,
                                            ),
                                            padding: EdgeInsets.zero,
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        meeting.title,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w700,
                                          color: KhemraColors.navyPrimary,
                                          fontFamilyFallback:
                                              KhemraTheme.fontFallbacks,
                                        ),
                                      ),
                                      if (meeting.summary != null) ...[
                                        const SizedBox(height: 4),
                                        Text(
                                          meeting.summary!,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 12.5,
                                            color: KhemraColors.textSecondary,
                                            height: 1.35,
                                            fontFamilyFallback:
                                                KhemraTheme.fontFallbacks,
                                          ),
                                        ),
                                      ],
                                      const SizedBox(height: 10),
                                      Wrap(
                                        spacing: 12,
                                        runSpacing: 6,
                                        children: [
                                          _MetaChip(
                                            icon: Icons.timer_outlined,
                                            text: MinuteAudioRules
                                                .formatDurationSeconds(
                                              meeting.durationSeconds,
                                            ),
                                          ),
                                          _MetaChip(
                                            icon: Icons.check_box_outlined,
                                            text: '${meeting.taskCount} tasks',
                                          ),
                                          _MetaChip(
                                            icon: Icons.sticky_note_2_outlined,
                                            text: '${meeting.noteCount} notes',
                                          ),
                                          _MetaChip(
                                            icon: Icons.schedule_rounded,
                                            text: _formatDate(
                                              meeting.createdAt,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _LanguageMiniBar extends StatelessWidget {
  const _LanguageMiniBar({
    required this.selected,
    required this.onSelect,
  });

  final String selected;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final code in const ['KH', 'EN', 'CH'])
          Padding(
            padding: const EdgeInsets.only(left: 4),
            child: InkWell(
              onTap: () => onSelect(code),
              borderRadius: BorderRadius.circular(8),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 6),
                decoration: BoxDecoration(
                  color: selected == code
                      ? KhemraColors.navyPrimary
                      : KhemraColors.canvas,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: selected == code
                        ? KhemraColors.navyPrimary
                        : KhemraColors.border,
                  ),
                ),
                child: Text(
                  code,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: selected == code
                        ? Colors.white
                        : KhemraColors.textSecondary,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _MetaChip extends StatelessWidget {
  const _MetaChip({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13.5, color: KhemraColors.textMuted),
        const SizedBox(width: 4),
        Text(
          text,
          style: const TextStyle(
            fontSize: 11.5,
            color: KhemraColors.textSecondary,
          ),
        ),
      ],
    );
  }
}
