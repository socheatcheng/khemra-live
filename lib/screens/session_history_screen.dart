import 'package:flutter/material.dart';

import '../controllers/auth_controller.dart';
import '../controllers/session_history_controller.dart';
import '../models/ai_live_models.dart';
import '../theme/khemra_theme.dart';
import '../widgets/khemra_app_bar.dart';

/// Paginated Session History screen (§6.4) with status filters and an inline
/// End button for cleaning up open ACTIVE/PENDING sessions.
class SessionHistoryScreen extends StatefulWidget {
  const SessionHistoryScreen({
    super.key,
    required this.authController,
    required this.historyController,
    required this.onSelectSession,
    this.onContinueSession,
  });

  final AuthController authController;
  final SessionHistoryController historyController;
  final ValueChanged<SessionSummary> onSelectSession;
  final ValueChanged<SessionSummary>? onContinueSession;

  @override
  State<SessionHistoryScreen> createState() => _SessionHistoryScreenState();
}

class _SessionHistoryScreenState extends State<SessionHistoryScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.historyController.loadInitial(
        languageCode: widget.authController.languageCode,
      );
    });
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

  Color _statusColor(String statusCode) {
    switch (statusCode) {
      case 'ACTIVE':
      case 'PENDING':
        return KhemraColors.liveRed;
      case 'COMPLETED':
        return KhemraColors.positiveGreen;
      case 'FAILED':
        return KhemraColors.warningAmber;
      default:
        return KhemraColors.textSecondary;
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = widget.authController.languageCode;
    final isKhmer = lang == 'KH';

    return Scaffold(
      backgroundColor: KhemraColors.canvas,
      appBar: KhemraAppBar(
        title: isKhmer ? 'ប្រវត្តិសំឡេងផ្ទាល់' : 'Session History',
        onLeadingPressed: () => Navigator.of(context).pop(),
        extraAction: IconButton(
          icon: const Icon(
            Icons.refresh_rounded,
            color: KhemraColors.navyPrimary,
          ),
          tooltip: 'Refresh list',
          onPressed: () => widget.historyController.loadInitial(
            languageCode: lang,
          ),
        ),
      ),
      body: ListenableBuilder(
        listenable: widget.historyController,
        builder: (context, _) {
          final ctrl = widget.historyController;

          return Column(
            children: [
              // Status filter strip (§6.4)
              Container(
                color: KhemraColors.surface,
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      for (final status
                          in SessionHistoryController.statusFilters)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(status),
                            selected: ctrl.selectedStatus == status,
                            selectedColor: KhemraColors.navyPrimary,
                            backgroundColor: KhemraColors.canvas,
                            labelStyle: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: ctrl.selectedStatus == status
                                  ? Colors.white
                                  : KhemraColors.textSecondary,
                            ),
                            onSelected: (_) => ctrl.setStatusFilter(
                              status,
                              languageCode: lang,
                            ),
                          ),
                        ),
                    ],
                  ),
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
                  onRefresh: () => ctrl.loadInitial(languageCode: lang),
                  child: ctrl.isLoading && ctrl.sessions.isEmpty
                      ? const Center(child: CircularProgressIndicator())
                      : ctrl.sessions.isEmpty
                      ? ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          children: [
                            const SizedBox(height: 100),
                            const Icon(
                              Icons.history_toggle_off_rounded,
                              size: 48,
                              color: KhemraColors.textMuted,
                            ),
                            const SizedBox(height: 12),
                            Center(
                              child: Text(
                                'No sessions matching "${ctrl.selectedStatus}".',
                                style: const TextStyle(
                                  color: KhemraColors.textSecondary,
                                  fontSize: 14,
                                ),
                              ),
                            ),
                          ],
                        )
                      : ListView.builder(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                          itemCount:
                              ctrl.sessions.length + (ctrl.hasMore ? 1 : 0),
                          itemBuilder: (context, index) {
                            if (index >= ctrl.sessions.length) {
                              return Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: OutlinedButton(
                                  onPressed: ctrl.isLoadingMore
                                      ? null
                                      : () => ctrl.loadMore(languageCode: lang),
                                  child: ctrl.isLoadingMore
                                      ? const SizedBox(
                                          width: 18,
                                          height: 18,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : Text(
                                          'Load More (${ctrl.sessions.length}/${ctrl.totalCount})',
                                        ),
                                ),
                              );
                            }

                            final session = ctrl.sessions[index];
                            final badgeColor = _statusColor(session.statusCode);
                            final ending = ctrl.isEndingSession(
                              session.sessionCode,
                            );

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
                                onTap: () => widget.onSelectSession(session),
                                child: Padding(
                                  padding: const EdgeInsets.all(14),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Row(
                                              children: [
                                                Flexible(
                                                  child: Container(
                                                    padding:
                                                        const EdgeInsets.symmetric(
                                                          horizontal: 8,
                                                          vertical: 3,
                                                        ),
                                                    decoration: BoxDecoration(
                                                      color: badgeColor
                                                          .withValues(
                                                            alpha: 0.12,
                                                          ),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                            999,
                                                          ),
                                                    ),
                                                    child: Text(
                                                      '${session.statusName} (${session.statusCode})',
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: TextStyle(
                                                        fontSize: 11,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        color: badgeColor,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 6),
                                                Container(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 7,
                                                        vertical: 3,
                                                      ),
                                                  decoration: BoxDecoration(
                                                    color: KhemraColors
                                                        .drawerHighlight,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          6,
                                                        ),
                                                  ),
                                                  child: Text(
                                                    session.languageCode,
                                                    style: const TextStyle(
                                                      fontSize: 11,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      color: KhemraColors
                                                          .navyPrimary,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          if (session.isOpen)
                                            FilledButton(
                                              onPressed: ending
                                                  ? null
                                                  : () => ctrl.endSessionInline(
                                                      session.sessionCode,
                                                      languageCode: lang,
                                                    ),
                                              style: FilledButton.styleFrom(
                                                backgroundColor:
                                                    KhemraColors.liveRed,
                                                minimumSize: const Size(56, 30),
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 10,
                                                    ),
                                                textStyle: const TextStyle(
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                              child: ending
                                                  ? const SizedBox(
                                                      width: 13,
                                                      height: 13,
                                                      child:
                                                          CircularProgressIndicator(
                                                            strokeWidth: 2,
                                                            color: Colors.white,
                                                          ),
                                                    )
                                                  : const Text('End'),
                                            )
                                          else if (session.isResumable &&
                                              widget.onContinueSession != null)
                                            OutlinedButton.icon(
                                              onPressed: () =>
                                                  widget.onContinueSession!(
                                                    session,
                                                  ),
                                              style: OutlinedButton.styleFrom(
                                                foregroundColor:
                                                    KhemraColors.navyPrimary,
                                                side: const BorderSide(
                                                  color: KhemraColors.border,
                                                ),
                                                minimumSize: const Size(0, 30),
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 10,
                                                    ),
                                                textStyle: const TextStyle(
                                                  fontSize: 11.5,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                              icon: const Icon(
                                                Icons.play_arrow_rounded,
                                                size: 15,
                                              ),
                                              label: Text(
                                                isKhmer ? 'បន្ត' : 'Continue',
                                              ),
                                            )
                                          else
                                            const Icon(
                                              Icons.chevron_right_rounded,
                                              color: KhemraColors.textMuted,
                                            ),
                                        ],
                                      ),
                                      const SizedBox(height: 8),
                                      if (session.hasTitle) ...[
                                        Text(
                                          session.title!,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 14.5,
                                            fontWeight: FontWeight.w700,
                                            color: KhemraColors.navyPrimary,
                                            height: 1.3,
                                            fontFamilyFallback:
                                                KhemraTheme.fontFallbacks,
                                          ),
                                        ),
                                        const SizedBox(height: 3),
                                      ],
                                      Text(
                                        session.sessionCode,
                                        style: TextStyle(
                                          fontSize:
                                              session.hasTitle ? 11.5 : 12,
                                          fontWeight: session.hasTitle
                                              ? FontWeight.w500
                                              : FontWeight.w600,
                                          color: session.hasTitle
                                              ? KhemraColors.textMuted
                                              : KhemraColors.textPrimary,
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      Wrap(
                                        spacing: 14,
                                        runSpacing: 4,
                                        children: [
                                          _MetaTag(
                                            icon: Icons.schedule_rounded,
                                            text: _formatDate(
                                              session.startedAt ??
                                                  session.createdAt,
                                            ),
                                          ),
                                          if (session.durationSeconds != null)
                                            _MetaTag(
                                              icon: Icons.timer_outlined,
                                              text:
                                                  '${session.durationSeconds}s',
                                            ),
                                          if (session.billedMinutes != null)
                                            _MetaTag(
                                              icon: Icons.receipt_long_outlined,
                                              text:
                                                  '${session.billedMinutes} min • \$${session.estimatedCostUsd ?? "0.00"}',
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

class _MetaTag extends StatelessWidget {
  const _MetaTag({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: KhemraColors.textMuted),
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
