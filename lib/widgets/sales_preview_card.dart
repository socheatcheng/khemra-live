import 'package:flutter/material.dart';

import '../theme/khemra_theme.dart';

/// Rich Khemra AI business insight card matching the assistant response card in
/// the `ai live` UI design. Tapping expand opens the full Analytics screen.
class SalesPreviewCard extends StatelessWidget {
  const SalesPreviewCard({
    super.key,
    required this.isKhmer,
    required this.onExpandAnalytics,
    this.onPromptTap,
  });

  final bool isKhmer;
  final VoidCallback onExpandAnalytics;
  final ValueChanged<String>? onPromptTap;

  static const _bars = <(String, double, bool)>[
    ('Tue', 0.78, false),
    ('Wed', 0.88, false),
    ('Thu', 0.68, false),
    ('Fri', 0.90, false),
    ('Sat', 0.84, false),
    ('Sun', 0.88, false),
    ('Today', 0.96, true),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: KhemraColors.assistantBubble,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: $1,420 +14.5% & expand button
          Row(
            children: [
              const Text(
                '\$1,420',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: KhemraColors.navyPrimary,
                ),
              ),
              const SizedBox(width: 8),
              const Text(
                '+14.5%',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: KhemraColors.positiveGreen,
                ),
              ),
              const Spacer(),
              Material(
                color: KhemraColors.surface,
                shape: const CircleBorder(),
                child: InkWell(
                  onTap: onExpandAnalytics,
                  customBorder: const CircleBorder(),
                  child: const Padding(
                    padding: EdgeInsets.all(7),
                    child: Icon(
                      Icons.open_in_full_rounded,
                      size: 16,
                      color: KhemraColors.navyPrimary,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Inner white bar chart card
          Container(
            padding: const EdgeInsets.fromLTRB(10, 14, 12, 10),
            decoration: BoxDecoration(
              color: KhemraColors.surface,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                const SizedBox(
                  height: 112,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      _AxisLabel('1,500'),
                      _AxisLabel('1,000'),
                      _AxisLabel('500'),
                      _AxisLabel('0'),
                      SizedBox(height: 14),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: SizedBox(
                    height: 112,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        for (final (label, ratio, isToday) in _bars)
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 3,
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  Flexible(
                                    child: Container(
                                      width: 18,
                                      height: 86 * ratio,
                                      decoration: BoxDecoration(
                                        color: isToday
                                            ? KhemraColors.navyPrimary
                                            : KhemraColors.chartBarMuted,
                                        borderRadius:
                                            const BorderRadius.vertical(
                                              top: Radius.circular(5),
                                            ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    label,
                                    maxLines: 1,
                                    overflow: TextOverflow.clip,
                                    style: TextStyle(
                                      fontSize: 9,
                                      fontWeight: isToday
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                      color: isToday
                                          ? KhemraColors.navyPrimary
                                          : KhemraColors.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),

          // Summary text
          Text(
            isKhmer
                ? 'ការលក់ថ្ងៃនេះកើនឡើង 14.5% ធៀបនឹងសប្ដាហ៍មុន។ ចុចប៊ូតុងសំឡេងខាងក្រោមដើម្បីសួរ ខេមរាបុត្រ ផ្ទាល់អំពីហាងរបស់អ្នក។'
                : 'Sample preview card. Tap the navy voice button below to start a live AI call and ask about your real profile, shops, orders, sales, or income.',
            style: const TextStyle(
              fontSize: 12.5,
              height: 1.45,
              color: KhemraColors.textPrimary,
              fontFamilyFallback: KhemraTheme.fontFallbacks,
            ),
          ),
          const SizedBox(height: 10),

          // Quick action chips + speaker icon
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _QuickChip(
                      label: isKhmer ? 'មើលតាមប្រភេទទំនិញ' : 'View Analytics',
                      onTap: onExpandAnalytics,
                    ),
                    _QuickChip(
                      label: isKhmer ? 'ប្រៀបធៀប ៦ ខែ' : '6-Month Report',
                      onTap: () {
                        if (onPromptTap != null) {
                          onPromptTap!(
                            isKhmer
                                ? 'សួស្តី តើការលក់ហាងរបស់ខ្ញុំក្នុងរយៈពេល ៣០ ថ្ងៃចុងក្រោយយ៉ាងម៉េចដែរ?'
                                : 'How much were my shop sales in the last 30 days?',
                          );
                        } else {
                          onExpandAnalytics();
                        }
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              const Icon(
                Icons.volume_up_outlined,
                size: 18,
                color: KhemraColors.navyPrimary,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AxisLabel extends StatelessWidget {
  const _AxisLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 9,
        color: KhemraColors.textMuted,
      ),
    );
  }
}

class _QuickChip extends StatelessWidget {
  const _QuickChip({
    required this.label,
    required this.onTap,
  });

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: KhemraColors.surface,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: KhemraColors.border),
        ),
        child: Text(
          label,
          style: const TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w500,
            color: KhemraColors.navyPrimary,
            fontFamilyFallback: KhemraTheme.fontFallbacks,
          ),
        ),
      ),
    );
  }
}
