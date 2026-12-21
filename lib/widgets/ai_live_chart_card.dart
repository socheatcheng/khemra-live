import 'package:flutter/material.dart';

import '../models/ai_live_models.dart';
import '../theme/khemra_theme.dart';
import 'chart_web_view.dart';

/// Interactive business chart card powered by Apache ECharts (`ChartWebView`).
/// Used identically in both the live AI voice feed (`ai_live.ui`) and saved
/// Session Detail transcripts (`GET /get-detail` `transcripts[].charts`).
class AiLiveChartCard extends StatelessWidget {
  const AiLiveChartCard({
    super.key,
    required this.chart,
    this.chartHeight = 220,
    this.showExpandButton = true,
  });

  final AiLiveChart chart;
  final double chartHeight;
  final bool showExpandButton;

  IconData _chartTypeIcon(String type) {
    switch (type.toLowerCase()) {
      case 'line':
        return Icons.show_chart_rounded;
      case 'pie':
      case 'donut':
        return Icons.pie_chart_outline_rounded;
      default:
        return Icons.bar_chart_rounded;
    }
  }

  void _openExpandedChart(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (context) {
        final screenHeight = MediaQuery.sizeOf(context).height;
        final expandedHeight = (screenHeight * 0.48).clamp(280.0, 440.0);
        return Dialog(
          insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 24),
          backgroundColor: KhemraColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            chart.title.isNotEmpty ? chart.title : 'Chart',
                            style: const TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w700,
                              color: KhemraColors.navyPrimary,
                              fontFamilyFallback: KhemraTheme.fontFallbacks,
                            ),
                          ),
                          if (chart.hasSubtitle) ...[
                            const SizedBox(height: 3),
                            Text(
                              chart.subtitle!,
                              style: const TextStyle(
                                fontSize: 12,
                                color: KhemraColors.textSecondary,
                                fontFamilyFallback: KhemraTheme.fontFallbacks,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(
                        Icons.close_rounded,
                        color: KhemraColors.textSecondary,
                      ),
                      tooltip: 'Close',
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: KhemraColors.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: KhemraColors.border),
                  ),
                  child: ChartWebView(
                    option: chart.option,
                    height: expandedHeight,
                    chartType: chart.chartType,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: KhemraColors.assistantBubble,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: KhemraColors.navyPrimary.withValues(alpha: 0.12),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: KhemraColors.surface,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(
                  _chartTypeIcon(chart.chartType),
                  size: 17,
                  color: KhemraColors.navyPrimary,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      chart.title.isNotEmpty ? chart.title : 'Business Chart',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: KhemraColors.navyPrimary,
                        fontFamilyFallback: KhemraTheme.fontFallbacks,
                      ),
                    ),
                    if (chart.hasSubtitle) ...[
                      const SizedBox(height: 2),
                      Text(
                        chart.subtitle!,
                        style: const TextStyle(
                          fontSize: 12,
                          color: KhemraColors.textSecondary,
                          fontFamilyFallback: KhemraTheme.fontFallbacks,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (chart.currency != null) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: KhemraColors.surface,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: KhemraColors.border),
                  ),
                  child: Text(
                    chart.currency!,
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: KhemraColors.navyPrimary,
                    ),
                  ),
                ),
              ],
              if (showExpandButton) ...[
                const SizedBox(width: 6),
                Material(
                  color: KhemraColors.surface,
                  shape: const CircleBorder(),
                  child: InkWell(
                    onTap: () => _openExpandedChart(context),
                    customBorder: const CircleBorder(),
                    child: const Padding(
                      padding: EdgeInsets.all(6),
                      child: Icon(
                        Icons.open_in_full_rounded,
                        size: 15,
                        color: KhemraColors.navyPrimary,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: KhemraColors.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: KhemraColors.border),
              ),
              child: ChartWebView(
                key: ValueKey('chart-webview-${chart.chartId}'),
                option: chart.option,
                height: chartHeight,
                chartType: chart.chartType,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
