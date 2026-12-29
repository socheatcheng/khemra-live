import 'dart:async';

import 'package:flutter/material.dart';

import '../controllers/session_history_controller.dart';
import '../models/ai_live_models.dart';
import '../services/api_exceptions.dart';
import '../services/khemra_deep_link_router.dart';
import '../theme/khemra_theme.dart';
import '../widgets/ai_live_chart_card.dart';
import '../widgets/ai_live_sources_card.dart';
import '../widgets/chat_caption_bubble.dart';
import '../widgets/khemra_app_bar.dart';
import 'guide_viewer_screen.dart';

/// Session Detail & Persisted Transcripts screen (§4.4 & §6.4).
/// Includes Pull-to-Refresh and an optional 2.5s delayed refetch after call end
/// to pick up Step 9 transcripts flushed by `ai_voice_agent`.
class SessionDetailScreen extends StatefulWidget {
  const SessionDetailScreen({
    super.key,
    required this.sessionCode,
    required this.languageCode,
    required this.historyController,
    this.autoDelayedRefresh = false,
    this.initialTitle,
    this.onContinueVoice,
    this.onContinueText,
    this.onOpenGuide,
    this.onOpenDeepLink,
  });

  final String sessionCode;
  final String languageCode;
  final SessionHistoryController historyController;
  final bool autoDelayedRefresh;
  final String? initialTitle;
  final ValueChanged<SessionDetail>? onContinueVoice;
  final ValueChanged<SessionDetail>? onContinueText;
  final ValueChanged<AiLiveSource>? onOpenGuide;
  final ValueChanged<AiLiveSource>? onOpenDeepLink;

  @override
  State<SessionDetailScreen> createState() => _SessionDetailScreenState();
}

class _SessionDetailScreenState extends State<SessionDetailScreen> {
  SessionDetail? _detail;
  bool _isLoading = true;
  bool _waitingAutoRefetch = false;
  String? _error;
  Timer? _delayedTimer;

  @override
  void initState() {
    super.initState();
    _loadDetail();
    if (widget.autoDelayedRefresh) {
      _waitingAutoRefetch = true;
      _delayedTimer = Timer(const Duration(milliseconds: 2500), () {
        if (!mounted) return;
        setState(() => _waitingAutoRefetch = false);
        _loadDetail(silent: true);
      });
    }
  }

  @override
  void dispose() {
    _delayedTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadDetail({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _isLoading = true;
        _error = null;
      });
    }
    try {
      final result = await widget.historyController.fetchDetail(
        sessionCode: widget.sessionCode,
        languageCode: widget.languageCode,
      );
      if (!mounted) return;
      setState(() {
        _detail = result;
        _isLoading = false;
        _error = null;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.displayMessage;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isKhmer = widget.languageCode == 'KH';
    final summary = _detail?.summary;
    final transcripts = _detail?.transcripts ?? const <TranscriptTurn>[];
    final initialTitleTrimmed = widget.initialTitle?.trim();
    final resolvedTitle = (summary?.hasTitle == true)
        ? summary!.title
        : (initialTitleTrimmed != null && initialTitleTrimmed.isNotEmpty
              ? initialTitleTrimmed
              : null);

    return Scaffold(
      backgroundColor: KhemraColors.canvas,
      appBar: KhemraAppBar(
        title: resolvedTitle ??
            (isKhmer ? 'ព័ត៌មានលម្អិតសម័យ' : 'Session Detail'),
        onLeadingPressed: () => Navigator.of(context).pop(),
        extraAction: IconButton(
          icon: const Icon(
            Icons.refresh_rounded,
            color: KhemraColors.navyPrimary,
          ),
          tooltip: 'Refresh transcripts',
          onPressed: () => _loadDetail(),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: () => _loadDetail(silent: true),
        child: _isLoading && _detail == null
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
                children: [
                  if (_waitingAutoRefetch)
                    Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: KhemraColors.drawerHighlight,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Row(
                        children: [
                          SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                          SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Waiting ~2.5s for voice agent to flush final transcripts...',
                              style: TextStyle(
                                fontSize: 12,
                                color: KhemraColors.navyPrimary,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                  if (_error != null)
                    Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: KhemraColors.liveRedSoft,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        _error!,
                        style: const TextStyle(
                          color: KhemraColors.liveRed,
                          fontSize: 12.5,
                        ),
                      ),
                    ),

                  if (summary != null) _SummaryCard(summary: summary),
                  if (_detail != null &&
                      summary != null &&
                      summary.isResumable &&
                      (widget.onContinueVoice != null ||
                          widget.onContinueText != null)) ...[
                    const SizedBox(height: 12),
                    _ContinueActionsCard(
                      isKhmer: isKhmer,
                      onContinueVoice: widget.onContinueVoice == null
                          ? null
                          : () => widget.onContinueVoice!(_detail!),
                      onContinueText: widget.onContinueText == null
                          ? null
                          : () => widget.onContinueText!(_detail!),
                    ),
                  ],
                  const SizedBox(height: 16),

                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          isKhmer
                              ? 'កំណត់ត្រាការសន្ទនា (${transcripts.length})'
                              : 'Saved Transcripts (${transcripts.length})',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: KhemraColors.navyPrimary,
                            fontFamilyFallback: KhemraTheme.fontFallbacks,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        isKhmer ? 'ទាញចុះដើម្បីផ្ទុកឡើងវិញ' : 'Pull to refresh',
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: KhemraColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  if (transcripts.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: KhemraColors.surface,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: KhemraColors.border),
                      ),
                      child: Column(
                        children: [
                          const Icon(
                            Icons.subtitles_off_outlined,
                            size: 36,
                            color: KhemraColors.textMuted,
                          ),
                          const SizedBox(height: 10),
                          const Text(
                            'No persisted transcripts yet.',
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: KhemraColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'After ending a call, ai_voice_agent takes 1–3 seconds to flush transcripts via Step 9. Pull down to refresh.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: KhemraColors.textSecondary,
                              height: 1.4,
                            ),
                          ),
                          const SizedBox(height: 12),
                          OutlinedButton.icon(
                            onPressed: () => _loadDetail(),
                            icon: const Icon(Icons.refresh_rounded, size: 17),
                            label: const Text('Refresh Now'),
                          ),
                        ],
                      ),
                    )
                  else
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: KhemraColors.surface,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: KhemraColors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final turn in transcripts) ...[
                            ChatCaptionBubble(
                              text: turn.text,
                              isUser: turn.isUser,
                              isFinal: true,
                              timestamp: turn.createdAt,
                              sequenceNo: turn.sequenceNo,
                            ),
                            for (final chart in turn.charts)
                              AiLiveChartCard(
                                key: ValueKey(
                                  'detail-chart-${turn.sequenceNo}-${chart.chartId}',
                                ),
                                chart: chart,
                              ),
                            if (turn.hasSources)
                              AiLiveSourcesCard(
                                key: ValueKey(
                                  'detail-sources-${turn.sequenceNo}-${turn.id}',
                                ),
                                sources: turn.sources,
                                isKhmer: isKhmer,
                                onOpenGuide: (source) {
                                  if (widget.onOpenGuide != null) {
                                    widget.onOpenGuide!(source);
                                    return;
                                  }
                                  Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                      settings: const RouteSettings(
                                        name: KhemraDeepLinkRouter
                                            .guideViewerRouteName,
                                      ),
                                      builder: (_) => GuideViewerScreen(
                                        source: source,
                                        languageCode: widget.languageCode,
                                      ),
                                    ),
                                  );
                                },
                                onOpenDeepLink: widget.onOpenDeepLink,
                              ),
                          ],
                        ],
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.summary});

  final SessionSummary summary;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: KhemraColors.navyPrimary,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(
                  color: KhemraColors.navySurface,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '${summary.statusName} • ${summary.statusCode}',
                  style: const TextStyle(
                    color: KhemraColors.goldAccent,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const Spacer(),
              Text(
                summary.languageCode,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (summary.hasTitle) ...[
            Text(
              summary.title!,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 16.5,
                fontWeight: FontWeight.w700,
                height: 1.3,
                fontFamilyFallback: KhemraTheme.fontFallbacks,
              ),
            ),
            const SizedBox(height: 4),
          ],
          SelectableText(
            summary.sessionCode,
            style: const TextStyle(
              color: Color(0xFFB5C3E3),
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _MetricBox(
                  label: 'Duration',
                  value: '${summary.durationSeconds ?? 0}s',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _MetricBox(
                  label: 'Billed Min',
                  value: summary.billedMinutes ?? '-',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _MetricBox(
                  label: 'Est. Cost',
                  value: '\$${summary.estimatedCostUsd ?? "-"}',
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'End reason: ${summary.endReason ?? "-"}  •  Room: ${summary.roomName}',
            style: const TextStyle(
              color: Color(0xFF9FB0D6),
              fontSize: 11.5,
            ),
          ),
        ],
      ),
    );
  }
}

class _ContinueActionsCard extends StatelessWidget {
  const _ContinueActionsCard({
    required this.isKhmer,
    this.onContinueVoice,
    this.onContinueText,
  });

  final bool isKhmer;
  final VoidCallback? onContinueVoice;
  final VoidCallback? onContinueText;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: KhemraColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: KhemraColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            isKhmer
                ? 'បន្តការសន្ទនានេះជាមួយប្រវត្តិមុន'
                : 'Continue this conversation with prior history',
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: KhemraColors.navyPrimary,
              fontFamilyFallback: KhemraTheme.fontFallbacks,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              if (onContinueVoice != null)
                Expanded(
                  child: FilledButton.icon(
                    onPressed: onContinueVoice,
                    style: FilledButton.styleFrom(
                      backgroundColor: KhemraColors.navyPrimary,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(0, 42),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                    icon: const Icon(Icons.graphic_eq_rounded, size: 18),
                    label: Text(
                      isKhmer ? 'បន្តសំឡេងផ្ទាល់' : 'Continue Voice',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        fontFamilyFallback: KhemraTheme.fontFallbacks,
                      ),
                    ),
                  ),
                ),
              if (onContinueVoice != null && onContinueText != null)
                const SizedBox(width: 8),
              if (onContinueText != null)
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: onContinueText,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: KhemraColors.navyPrimary,
                      side: const BorderSide(color: KhemraColors.navyPrimary),
                      minimumSize: const Size(0, 42),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                    icon: const Icon(
                      Icons.chat_bubble_outline_rounded,
                      size: 17,
                    ),
                    label: Text(
                      isKhmer ? 'បន្តជាអក្សរ' : 'Continue Text',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        fontFamilyFallback: KhemraTheme.fontFallbacks,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MetricBox extends StatelessWidget {
  const _MetricBox({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      decoration: BoxDecoration(
        color: KhemraColors.navySurface,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            label,
            style: const TextStyle(
              color: Color(0xFFB5C3E3),
              fontSize: 10.5,
            ),
          ),
        ],
      ),
    );
  }
}
