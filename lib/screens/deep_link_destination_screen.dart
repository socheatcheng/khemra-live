import 'package:flutter/material.dart';

import '../controllers/ai_live_controller.dart';
import '../services/khemra_deep_link_router.dart';
import '../theme/khemra_theme.dart';
import '../widgets/khemra_app_bar.dart';

/// Destination screen for allowlisted `khemra://my-busines/*` routes launched
/// via LiveKit RPC `open_deep_link` or tapped from a guide card.
class DeepLinkDestinationScreen extends StatelessWidget {
  const DeepLinkDestinationScreen({
    super.key,
    required this.spec,
    required this.languageCode,
    required this.liveController,
    this.requestedTitle,
    this.segmentId,
    this.triggeredByVoiceRpc = false,
  });

  final KhemraDeepLinkSpec spec;
  final String languageCode;
  final AiLiveController liveController;
  final String? requestedTitle;
  final String? segmentId;
  final bool triggeredByVoiceRpc;

  @override
  Widget build(BuildContext context) {
    final isKhmer = languageCode == 'KH';
    final title = isKhmer ? spec.titleKh : spec.titleEn;
    final description = isKhmer ? spec.descriptionKh : spec.descriptionEn;
    final audience = isKhmer ? spec.audienceKh : spec.audienceEn;
    final steps = isKhmer ? spec.stepsKh : spec.stepsEn;

    return ListenableBuilder(
      listenable: liveController,
      builder: (context, _) {
        final shops = liveController.currentShops;
        final activeShop = shops.isEmpty
            ? null
            : shops.firstWhere(
                (s) => s.id == liveController.currentDefaultShopId,
                orElse: () => shops.first,
              );

        return Scaffold(
          backgroundColor: KhemraColors.canvas,
          appBar: KhemraAppBar(
            title: title,
            leadingIcon: Icons.chevron_left_rounded,
            leadingTooltip: isKhmer ? 'ត្រឡប់ទៅ AI Live' : 'Back to AI Live',
            onLeadingPressed: () => Navigator.of(context).pop(),
          ),
          body: ListView(
            padding: EdgeInsets.fromLTRB(
              16,
              16,
              16,
              liveController.isInCall ? 104 : 24,
            ),
            children: [
              // Navy hero card confirming exact route & call continuity
              Container(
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
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: KhemraColors.navySurface,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            spec.icon,
                            color: KhemraColors.goldAccent,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                title,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  fontFamilyFallback: KhemraTheme.fontFallbacks,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                audience,
                                style: const TextStyle(
                                  color: KhemraColors.goldAccent,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  fontFamilyFallback: KhemraTheme.fontFallbacks,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      description,
                      style: const TextStyle(
                        color: Color(0xFFD6E0F5),
                        fontSize: 13,
                        height: 1.45,
                        fontFamilyFallback: KhemraTheme.fontFallbacks,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        _BadgePill(
                          icon: Icons.link_rounded,
                          label: spec.uri,
                        ),
                        if (triggeredByVoiceRpc)
                          _BadgePill(
                            icon: Icons.graphic_eq_rounded,
                            label: isKhmer
                                ? 'បើកតាមសំឡេង AI Live'
                                : 'Opened via Voice RPC',
                          ),
                        if (activeShop != null)
                          _BadgePill(
                            icon: Icons.storefront_outlined,
                            label: '${activeShop.name} (${activeShop.role})',
                          ),
                      ],
                    ),
                  ],
                ),
              ),

              if (requestedTitle != null && requestedTitle!.trim().isNotEmpty) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: KhemraColors.assistantBubble,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: KhemraColors.navyPrimary.withValues(alpha: 0.12),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.menu_book_outlined,
                        size: 18,
                        color: KhemraColors.navyPrimary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          isKhmer
                              ? 'ប្រភពមគ្គុទ្ទេសក៍៖ $requestedTitle'
                              : 'Guide context: $requestedTitle',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: KhemraColors.navyPrimary,
                            fontFamilyFallback: KhemraTheme.fontFallbacks,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: KhemraColors.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: KhemraColors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isKhmer ? 'ជំហានការងារក្នុងទំព័រនេះ' : 'Screen Workflow',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: KhemraColors.navyPrimary,
                        fontFamilyFallback: KhemraTheme.fontFallbacks,
                      ),
                    ),
                    const SizedBox(height: 12),
                    for (var i = 0; i < steps.length; i++)
                      Padding(
                        padding: EdgeInsets.only(
                          bottom: i == steps.length - 1 ? 0 : 10,
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 24,
                              height: 24,
                              alignment: Alignment.center,
                              decoration: const BoxDecoration(
                                color: KhemraColors.drawerHighlight,
                                shape: BoxShape.circle,
                              ),
                              child: Text(
                                '${i + 1}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: KhemraColors.navyPrimary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Text(
                                  steps[i],
                                  style: const TextStyle(
                                    fontSize: 13,
                                    color: KhemraColors.textPrimary,
                                    height: 1.4,
                                    fontFamilyFallback:
                                        KhemraTheme.fontFallbacks,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),

              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () =>
                    Navigator.of(context).popUntil((route) => route.isFirst),
                icon: const Icon(Icons.graphic_eq_rounded, size: 18),
                label: Text(
                  liveController.isInCall
                      ? (isKhmer
                            ? 'ត្រឡប់ទៅការហៅ AI Live'
                            : 'Return to Active AI Live Call')
                      : (isKhmer ? 'ត្រឡប់ទៅ AI Live' : 'Back to AI Live'),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _BadgePill extends StatelessWidget {
  const _BadgePill({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: KhemraColors.navySurface,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: KhemraColors.goldAccent),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.w600,
                fontFamilyFallback: KhemraTheme.fontFallbacks,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
