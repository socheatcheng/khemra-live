import 'package:flutter/material.dart';

import '../controllers/auth_controller.dart';
import '../controllers/session_history_controller.dart';
import '../models/ai_live_models.dart';
import '../theme/khemra_theme.dart';

enum KhemraNavDestination {
  aiLive,
  minuteTracker,
  analytics,
  sessionHistory,
}

/// Right-hand slide-over menu matching the `menu` screen in the provided UI.
class KhemraMenuDrawer extends StatelessWidget {
  const KhemraMenuDrawer({
    super.key,
    required this.activeDestination,
    required this.authController,
    required this.historyController,
    required this.onNewChat,
    required this.onSelectAiLive,
    this.onSelectMinuteTracker,
    required this.onSelectAnalytics,
    required this.onSelectSessionHistory,
    required this.onSelectSession,
    required this.onOpenDebugLog,
    required this.onLogout,
  });

  final KhemraNavDestination activeDestination;
  final AuthController authController;
  final SessionHistoryController historyController;
  final VoidCallback onNewChat;
  final VoidCallback onSelectAiLive;
  final VoidCallback? onSelectMinuteTracker;
  final VoidCallback onSelectAnalytics;
  final VoidCallback onSelectSessionHistory;
  final ValueChanged<SessionSummary> onSelectSession;
  final VoidCallback onOpenDebugLog;
  final VoidCallback onLogout;

  String _sessionMetaLabel(SessionSummary s) {
    final dt = s.startedAt ?? s.createdAt;
    final datePart = dt == null
        ? s.sessionCode.substring(0, s.sessionCode.length.clamp(0, 8))
        : '${dt.month}/${dt.day} ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
    final durPart = s.durationSeconds != null ? ' • ${s.durationSeconds}s' : '';
    return '[${s.languageCode}] $datePart$durPart';
  }

  String _sessionTitle(SessionSummary s) {
    if (s.hasTitle) {
      return s.title!;
    }
    return _sessionMetaLabel(s);
  }

  String _sessionSubtitle(SessionSummary s) {
    if (s.hasTitle) {
      return '${s.statusName} • ${_sessionMetaLabel(s)}';
    }
    return s.statusName;
  }

  @override
  Widget build(BuildContext context) {
    final isKhmer = authController.languageCode == 'KH';
    final profile = authController.userProfile;

    return Drawer(
      width: (MediaQuery.sizeOf(context).width * 0.80).clamp(270.0, 340.0),
      backgroundColor: KhemraColors.surface,
      shape: const RoundedRectangleBorder(),
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header: ខេមរាបុត្រ + Close (X)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 12, 8),
              child: Row(
                children: [
                  const Text(
                    'ខេមរាបុត្រ',
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                      color: KhemraColors.navyPrimary,
                      fontFamilyFallback: KhemraTheme.fontFallbacks,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(
                      Icons.close_rounded,
                      color: KhemraColors.textSecondary,
                      size: 22,
                    ),
                    tooltip: 'Close menu',
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),

            // Primary navigation items
            _DrawerNavTile(
              icon: Icons.edit_note_rounded,
              label: isKhmer ? 'ការជជែកថ្មី' : 'New Session',
              isHighlighted: false,
              onTap: () {
                Navigator.of(context).pop();
                onNewChat();
              },
            ),
            _DrawerNavTile(
              icon: Icons.graphic_eq_rounded,
              label: isKhmer ? 'សំឡេងផ្ទាល់' : 'Live Voice',
              isHighlighted: activeDestination == KhemraNavDestination.aiLive,
              onTap: () {
                Navigator.of(context).pop();
                onSelectAiLive();
              },
            ),
            if (onSelectMinuteTracker != null)
              _DrawerNavTile(
                icon: Icons.description_outlined,
                label: isKhmer ? 'កំណត់ត្រាកិច្ចប្រជុំ AI' : 'AI Minute Tracker',
                isHighlighted:
                    activeDestination == KhemraNavDestination.minuteTracker,
                onTap: () {
                  Navigator.of(context).pop();
                  onSelectMinuteTracker!();
                },
              ),
            _DrawerNavTile(
              icon: Icons.bar_chart_rounded,
              label: isKhmer ? 'របាយការណ៍វិភាគ' : 'Analytics',
              isHighlighted:
                  activeDestination == KhemraNavDestination.analytics,
              onTap: () {
                Navigator.of(context).pop();
                onSelectAnalytics();
              },
            ),
            _DrawerNavTile(
              icon: Icons.history_rounded,
              label: isKhmer ? 'ប្រវត្តិសំឡេងទាំងអស់' : 'All Session History',
              isHighlighted:
                  activeDestination == KhemraNavDestination.sessionHistory,
              onTap: () {
                Navigator.of(context).pop();
                onSelectSessionHistory();
              },
            ),

            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Divider(height: 1),
            ),

            // Section header: ប្រវត្តិការជជែក
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 12, 6),
              child: Row(
                children: [
                  Text(
                    isKhmer ? 'ប្រវត្តិការជជែក' : 'Recent Sessions',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: KhemraColors.textMuted,
                      fontFamilyFallback: KhemraTheme.fontFallbacks,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(
                      Icons.refresh_rounded,
                      size: 18,
                      color: KhemraColors.textMuted,
                    ),
                    tooltip: 'Refresh sessions',
                    constraints: const BoxConstraints(
                      minWidth: 32,
                      minHeight: 32,
                    ),
                    padding: EdgeInsets.zero,
                    onPressed: () => historyController.loadInitial(
                      languageCode: authController.languageCode,
                    ),
                  ),
                ],
              ),
            ),

            // Recent sessions list
            Expanded(
              child: ListenableBuilder(
                listenable: historyController,
                builder: (context, _) {
                  if (historyController.isLoading &&
                      historyController.sessions.isEmpty) {
                    return const Center(
                      child: SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    );
                  }

                  final items = historyController.sessions;
                  if (items.isEmpty) {
                    return Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 12,
                      ),
                      child: Text(
                        isKhmer
                            ? 'មិនទាន់មានប្រវត្តិសំឡេងផ្ទាល់នៅឡើយទេ។'
                            : 'No AI Live sessions yet. Tap Live Voice to start.',
                        style: const TextStyle(
                          fontSize: 13,
                          color: KhemraColors.textMuted,
                          fontFamilyFallback: KhemraTheme.fontFallbacks,
                        ),
                      ),
                    );
                  }

                  return ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    itemCount: items.length,
                    itemBuilder: (context, index) {
                      final session = items[index];
                      return ListTile(
                        dense: true,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 2,
                        ),
                        leading: Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: session.isOpen
                                ? KhemraColors.liveRed
                                : session.statusCode == 'COMPLETED'
                                ? KhemraColors.positiveGreen
                                : KhemraColors.textMuted,
                          ),
                        ),
                        minLeadingWidth: 12,
                        title: Text(
                          _sessionTitle(session),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13.5,
                            color: KhemraColors.textPrimary,
                            fontWeight: FontWeight.w600,
                            fontFamilyFallback: KhemraTheme.fontFallbacks,
                          ),
                        ),
                        subtitle: Text(
                          _sessionSubtitle(session),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: KhemraColors.textSecondary,
                            fontFamilyFallback: KhemraTheme.fontFallbacks,
                          ),
                        ),
                        onTap: () {
                          Navigator.of(context).pop();
                          onSelectSession(session);
                        },
                      );
                    },
                  );
                },
              ),
            ),

            const Divider(height: 1),

            // Footer: Account + Debug Log + Logout
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 16,
                        backgroundColor: KhemraColors.drawerHighlight,
                        child: Text(
                          (profile?.displayName.isNotEmpty == true
                                  ? profile!.displayName[0]
                                  : 'K')
                              .toUpperCase(),
                          style: const TextStyle(
                            color: KhemraColors.navyPrimary,
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              profile?.displayName ?? 'Khemra User',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                color: KhemraColors.textPrimary,
                              ),
                            ),
                            Text(
                              profile?.userCode ?? authController.baseUrl,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11,
                                color: KhemraColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(
                          Icons.terminal_rounded,
                          size: 19,
                          color: KhemraColors.textSecondary,
                        ),
                        tooltip: 'Debug Logs',
                        onPressed: () {
                          Navigator.of(context).pop();
                          onOpenDebugLog();
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.of(context).pop();
                        onLogout();
                      },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: KhemraColors.liveRed,
                        side: const BorderSide(color: Color(0xFFF5C2C2)),
                        minimumSize: const Size(0, 40),
                      ),
                      icon: const Icon(Icons.logout_rounded, size: 17),
                      label: Text(isKhmer ? 'ចាកចេញ' : 'Logout'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DrawerNavTile extends StatelessWidget {
  const _DrawerNavTile({
    required this.icon,
    required this.label,
    required this.isHighlighted,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool isHighlighted;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: ListTile(
        dense: true,
        tileColor: isHighlighted ? KhemraColors.drawerHighlight : null,
        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 2),
        leading: Icon(
          icon,
          size: 20,
          color: KhemraColors.navyPrimary,
        ),
        minLeadingWidth: 24,
        title: Text(
          label,
          style: TextStyle(
            fontSize: 14.5,
            fontWeight: isHighlighted ? FontWeight.w700 : FontWeight.w500,
            color: KhemraColors.navyPrimary,
            fontFamilyFallback: KhemraTheme.fontFallbacks,
          ),
        ),
        onTap: onTap,
      ),
    );
  }
}
