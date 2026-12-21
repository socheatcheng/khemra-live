import 'package:flutter/material.dart';

import '../controllers/auth_controller.dart';
import '../controllers/session_history_controller.dart';
import '../models/ai_live_models.dart';
import '../theme/khemra_theme.dart';
import '../widgets/khemra_app_bar.dart';
import '../widgets/khemra_bottom_bar.dart';
import '../widgets/khemra_menu_drawer.dart';

/// Analytics screen faithfully implementing the `analytic` UI design mockup,
/// plus a live "AI Live Usage" tab driven by real sessions from `/get-list`.
class AnalyticsScreen extends StatefulWidget {
  const AnalyticsScreen({
    super.key,
    required this.authController,
    required this.historyController,
    required this.onStartVoiceFromAnalytics,
    this.onOpenMinuteTracker,
    required this.onOpenSessionHistory,
    required this.onOpenSessionDetail,
    required this.onOpenDebugLog,
    required this.onLogout,
  });

  final AuthController authController;
  final SessionHistoryController historyController;
  final VoidCallback onStartVoiceFromAnalytics;
  final VoidCallback? onOpenMinuteTracker;
  final VoidCallback onOpenSessionHistory;
  final ValueChanged<SessionSummary> onOpenSessionDetail;
  final VoidCallback onOpenDebugLog;
  final VoidCallback onLogout;

  @override
  State<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends State<AnalyticsScreen> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  bool _showLiveUsageStats = false;

  static const _sixMonthBars = <(String, double, double)>[
    ('កក្កដា', 0.65, 0.45),
    ('សីហា', 0.72, 0.50),
    ('កញ្ញា', 0.68, 0.48),
    ('តុលា', 0.80, 0.55),
    ('វិច្ឆិកា', 0.85, 0.62),
    ('ធ្នូ', 0.96, 0.72),
  ];

  @override
  Widget build(BuildContext context) {
    final isKhmer = widget.authController.languageCode == 'KH';

    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: KhemraColors.canvas,
      appBar: KhemraAppBar(
        title: 'ខេមរាបុត្រ',
        onLeadingPressed: () => Navigator.of(context).pop(),
        onMenuPressed: () => _scaffoldKey.currentState?.openEndDrawer(),
      ),
      endDrawer: KhemraMenuDrawer(
        activeDestination: KhemraNavDestination.analytics,
        authController: widget.authController,
        historyController: widget.historyController,
        onNewChat: () => Navigator.of(context).pop(),
        onSelectAiLive: () => Navigator.of(context).pop(),
        onSelectMinuteTracker: widget.onOpenMinuteTracker == null
            ? null
            : () {
                Navigator.of(context).pop();
                widget.onOpenMinuteTracker!();
              },
        onSelectAnalytics: () {},
        onSelectSessionHistory: widget.onOpenSessionHistory,
        onSelectSession: widget.onOpenSessionDetail,
        onOpenDebugLog: widget.onOpenDebugLog,
        onLogout: widget.onLogout,
      ),
      body: Column(
        children: [
          // Mode switcher: Business Mockup Overview vs Real AI Live Usage
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Row(
              children: [
                _TabPill(
                  label: isKhmer ? 'ស្ថានភាពអាជីវកម្ម' : 'Business Overview',
                  selected: !_showLiveUsageStats,
                  onTap: () => setState(() => _showLiveUsageStats = false),
                ),
                const SizedBox(width: 8),
                _TabPill(
                  label: isKhmer ? 'ស្ថិតិ AI Live ផ្ទាល់' : 'AI Live Usage',
                  selected: _showLiveUsageStats,
                  onTap: () {
                    setState(() => _showLiveUsageStats = true);
                    widget.historyController.loadInitial(
                      languageCode: widget.authController.languageCode,
                    );
                  },
                ),
              ],
            ),
          ),

          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: _showLiveUsageStats
                  ? _buildLiveUsageView(isKhmer)
                  : _buildBusinessOverview(isKhmer),
            ),
          ),

          KhemraBottomBar(
            placeholder: isKhmer ? 'សួរ ខេមរាបុត្រ...' : 'Ask Khemra AI...',
            isLiveActive: false,
            isConnecting: false,
            isMicMuted: false,
            onOptionsPressed: widget.onOpenSessionHistory,
            onMicPressed: () {
              Navigator.of(context).pop();
              widget.onStartVoiceFromAnalytics();
            },
            onLiveButtonPressed: () {
              Navigator.of(context).pop();
              widget.onStartVoiceFromAnalytics();
            },
          ),
        ],
      ),
    );
  }

  /// Faithful visual recreation of the `analytic` UI screen from the design.
  Widget _buildBusinessOverview(bool isKhmer) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Hero dark navy summary card
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: KhemraColors.navyPrimary,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      isKhmer
                          ? 'ស្ថានភាពអាជីវកម្មទាំងមូល • ខែធ្នូ ឆ្នាំ2026'
                          : 'Overall Business Health • Dec 2026',
                      style: const TextStyle(
                        color: Color(0xFFB5C3E3),
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        fontFamilyFallback: KhemraTheme.fontFallbacks,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: KhemraColors.goldBadgeBg,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: const Text(
                      '+12.4%',
                      style: TextStyle(
                        color: KhemraColors.goldAccent,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Text(
                '\$41,800',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 30,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                isKhmer
                    ? 'សរុបការលក់រាយប្រចាំខែ • ការបញ្ជាទិញ 312 • ចំណេញសុទ្ធ +\$10.3k'
                    : 'Monthly revenue • 312 orders • Net profit +\$10.3k',
                style: const TextStyle(
                  color: Color(0xFF9FB0D6),
                  fontSize: 11.5,
                  fontFamilyFallback: KhemraTheme.fontFallbacks,
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: _HeroMetricTile(
                      value: '24.6%',
                      label: isKhmer ? 'អត្រាចំណេញសុទ្ធ' : 'Net Margin',
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _HeroMetricTile(
                      value: '\$5.2k',
                      label: isKhmer ? 'ប្រាក់ត្រូវទទួល' : 'Receivables',
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _HeroMetricTile(
                      value: '96%',
                      label: isKhmer ? 'ទាន់ពេលវេលា' : 'On-time',
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Middle grouped bar chart card (6 months: Revenue vs Expense)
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
                children: [
                  Expanded(
                    child: Text(
                      isKhmer
                          ? 'ចំណូល ធៀបនឹង ចំណាយ (6 ខែ)'
                          : 'Revenue vs Expense (6 Mo)',
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: KhemraColors.navyPrimary,
                        fontFamilyFallback: KhemraTheme.fontFallbacks,
                      ),
                    ),
                  ),
                  Text(
                    isKhmer ? 'ចំណេញសុទ្ធ +\$10.3k' : 'Net +\$10.3k',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: KhemraColors.positiveGreen,
                      fontFamilyFallback: KhemraTheme.fontFallbacks,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  const SizedBox(
                    height: 130,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          '40',
                          style: TextStyle(
                            fontSize: 10,
                            color: KhemraColors.textMuted,
                          ),
                        ),
                        Text(
                          '20',
                          style: TextStyle(
                            fontSize: 10,
                            color: KhemraColors.textMuted,
                          ),
                        ),
                        Text(
                          '0',
                          style: TextStyle(
                            fontSize: 10,
                            color: KhemraColors.textMuted,
                          ),
                        ),
                        SizedBox(height: 16),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: SizedBox(
                      height: 130,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          for (final (month, rev, exp) in _sixMonthBars)
                            Expanded(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Container(
                                        width: 9,
                                        height: 100 * rev,
                                        decoration: const BoxDecoration(
                                          color: KhemraColors.navyPrimary,
                                          borderRadius: BorderRadius.vertical(
                                            top: Radius.circular(4),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 3),
                                      Container(
                                        width: 9,
                                        height: 100 * exp,
                                        decoration: const BoxDecoration(
                                          color: KhemraColors.goldAccent,
                                          borderRadius: BorderRadius.vertical(
                                            top: Radius.circular(4),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    month,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 10,
                                      color: KhemraColors.textSecondary,
                                      fontFamilyFallback:
                                          KhemraTheme.fontFallbacks,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 18,
                runSpacing: 6,
                children: [
                  _LegendDot(
                    color: KhemraColors.navyPrimary,
                    label: isKhmer ? 'ចំណូលពីការលក់' : 'Sales Revenue',
                  ),
                  _LegendDot(
                    color: KhemraColors.goldAccent,
                    label: isKhmer ? 'ចំណាយ' : 'Expenses',
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Bottom ranked product progress bars card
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
                children: [
                  Expanded(
                    child: Text(
                      isKhmer ? 'ទំនិញលក់ដាច់ជាងគេ' : 'Top Selling Products',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: KhemraColors.navyPrimary,
                        fontFamilyFallback: KhemraTheme.fontFallbacks,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    isKhmer ? 'ចំណែកនៃការលក់' : 'Share of Sales',
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: KhemraColors.textMuted,
                      fontFamilyFallback: KhemraTheme.fontFallbacks,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              const _RankedProductRow(
                rank: '1',
                name: 'ត្រីប្រា',
                valueText: '\$18.4k (44%)',
                fraction: 0.44,
                barColor: KhemraColors.navyPrimary,
              ),
              const SizedBox(height: 12),
              const _RankedProductRow(
                rank: '2',
                name: 'បង្គាស្រស់',
                valueText: '\$9.6k (23%)',
                fraction: 0.23,
                barColor: KhemraColors.goldAccent,
              ),
              const SizedBox(height: 12),
              const _RankedProductRow(
                rank: '3',
                name: 'ត្រីរ៉ស់',
                valueText: '\$6.8k (16%)',
                fraction: 0.16,
                barColor: Color(0xFF7B8BB0),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Real AI Live usage summary computed from the authenticated user's sessions.
  Widget _buildLiveUsageView(bool isKhmer) {
    return ListenableBuilder(
      listenable: widget.historyController,
      builder: (context, _) {
        final sessions = widget.historyController.sessions;
        final totalSessions = widget.historyController.totalCount;
        var totalSeconds = 0;
        var totalBilledMinutes = 0.0;
        var totalCost = 0.0;
        var khCount = 0;
        var enCount = 0;
        var completedCount = 0;

        for (final s in sessions) {
          totalSeconds += s.durationSeconds ?? 0;
          totalBilledMinutes += double.tryParse(s.billedMinutes ?? '') ?? 0;
          totalCost += double.tryParse(s.estimatedCostUsd ?? '') ?? 0;
          if (s.languageCode == 'EN') {
            enCount++;
          } else {
            khCount++;
          }
          if (s.statusCode == 'COMPLETED') {
            completedCount++;
          }
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: KhemraColors.navyPrimary,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isKhmer
                        ? 'សង្ខេបការប្រើប្រាស់ AI Live'
                        : 'AI Live Usage Summary',
                    style: const TextStyle(
                      color: Color(0xFFB5C3E3),
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '\$${totalCost.toStringAsFixed(4)}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Estimated USD cost across ${sessions.length} loaded sessions ($totalSessions total)',
                    style: const TextStyle(
                      color: Color(0xFF9FB0D6),
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: _HeroMetricTile(
                          value: '$totalSessions',
                          label: 'Sessions',
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _HeroMetricTile(
                          value: '${totalBilledMinutes.toStringAsFixed(2)}m',
                          label: 'Billed Min',
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _HeroMetricTile(
                          value: '${totalSeconds}s',
                          label: 'Total Dur.',
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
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
                  const Text(
                    'Language & Completion Breakdown',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: KhemraColors.navyPrimary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _RankedProductRow(
                    rank: 'KH',
                    name: 'Khmer Sessions',
                    valueText: '$khCount',
                    fraction: sessions.isEmpty ? 0 : khCount / sessions.length,
                    barColor: KhemraColors.navyPrimary,
                  ),
                  const SizedBox(height: 10),
                  _RankedProductRow(
                    rank: 'EN',
                    name: 'English Sessions',
                    valueText: '$enCount',
                    fraction: sessions.isEmpty ? 0 : enCount / sessions.length,
                    barColor: KhemraColors.goldAccent,
                  ),
                  const SizedBox(height: 10),
                  _RankedProductRow(
                    rank: 'OK',
                    name: 'Completed Sessions',
                    valueText: '$completedCount / ${sessions.length}',
                    fraction: sessions.isEmpty
                        ? 0
                        : completedCount / sessions.length,
                    barColor: KhemraColors.positiveGreen,
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _TabPill extends StatelessWidget {
  const _TabPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 9),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? KhemraColors.navyPrimary : KhemraColors.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? KhemraColors.navyPrimary : KhemraColors.border,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: selected ? Colors.white : KhemraColors.textSecondary,
              fontFamilyFallback: KhemraTheme.fontFallbacks,
            ),
          ),
        ),
      ),
    );
  }
}

class _HeroMetricTile extends StatelessWidget {
  const _HeroMetricTile({required this.value, required this.label});

  final String value;
  final String label;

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
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Color(0xFFB5C3E3),
              fontSize: 10.5,
              fontFamilyFallback: KhemraTheme.fontFallbacks,
            ),
          ),
        ],
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2.5),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: const TextStyle(
            fontSize: 11.5,
            color: KhemraColors.textSecondary,
            fontFamilyFallback: KhemraTheme.fontFallbacks,
          ),
        ),
      ],
    );
  }
}

class _RankedProductRow extends StatelessWidget {
  const _RankedProductRow({
    required this.rank,
    required this.name,
    required this.valueText,
    required this.fraction,
    required this.barColor,
  });

  final String rank;
  final String name;
  final String valueText;
  final double fraction;
  final Color barColor;

  @override
  Widget build(BuildContext context) {
    final safeFraction = fraction.clamp(0.0, 1.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '$rank  $name',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: KhemraColors.textPrimary,
                  fontFamilyFallback: KhemraTheme.fontFallbacks,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              valueText,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: KhemraColors.navyPrimary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: Container(
            height: 6,
            color: KhemraColors.canvas,
            child: FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: safeFraction == 0 ? 0.02 : safeFraction,
              child: Container(
                decoration: BoxDecoration(
                  color: barColor,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
