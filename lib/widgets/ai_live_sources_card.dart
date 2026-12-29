import 'package:flutter/material.dart';

import '../models/ai_live_models.dart';
import '../services/khemra_deep_link_router.dart';
import '../theme/khemra_theme.dart';

/// Compact tappable guide card list rendered inline for `ai_live.ui`
/// `type: "sources"` packets and persisted Phase 2 `transcripts[].sources[]`.
/// Never auto-opens WebView; the user explicitly taps to open the guide or
/// jump to an allowlisted Khemra screen (§2 & §3).
class AiLiveSourcesCard extends StatelessWidget {
  const AiLiveSourcesCard({
    super.key,
    required this.sources,
    required this.isKhmer,
    required this.onOpenGuide,
    this.onOpenDeepLink,
  });

  final List<AiLiveSource> sources;
  final bool isKhmer;
  final ValueChanged<AiLiveSource> onOpenGuide;
  final ValueChanged<AiLiveSource>? onOpenDeepLink;

  @override
  Widget build(BuildContext context) {
    if (sources.isEmpty) return const SizedBox.shrink();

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
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: KhemraColors.surface,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: const Icon(
                  Icons.menu_book_rounded,
                  size: 17,
                  color: KhemraColors.navyPrimary,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  isKhmer ? 'មគ្គុទ្ទេសក៍ណែនាំ' : 'Khemra Guides',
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
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: KhemraColors.surface,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: KhemraColors.border),
                ),
                child: Text(
                  '${sources.length}',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: KhemraColors.navyPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < sources.length; i++)
            Padding(
              padding: EdgeInsets.only(bottom: i == sources.length - 1 ? 0 : 8),
              child: _SourceItemTile(
                source: sources[i],
                isKhmer: isKhmer,
                onOpenGuide: () => onOpenGuide(sources[i]),
                onOpenDeepLink: onOpenDeepLink == null
                    ? null
                    : () => onOpenDeepLink!(sources[i]),
              ),
            ),
        ],
      ),
    );
  }
}

class _SourceItemTile extends StatelessWidget {
  const _SourceItemTile({
    required this.source,
    required this.isKhmer,
    required this.onOpenGuide,
    this.onOpenDeepLink,
  });

  final AiLiveSource source;
  final bool isKhmer;
  final VoidCallback onOpenGuide;
  final VoidCallback? onOpenDeepLink;

  IconData get _mediaIcon {
    if (source.isVideo) return Icons.play_circle_filled_rounded;
    if (source.isPdf) return Icons.picture_as_pdf_rounded;
    return Icons.article_outlined;
  }

  String get _mediaBadgeText {
    if (source.isVideo) return 'VIDEO';
    if (source.isPdf) return 'PDF';
    return 'GUIDE';
  }

  Color get _mediaAccentColor {
    if (source.isVideo) return KhemraColors.liveRed;
    if (source.isPdf) return KhemraColors.warningAmber;
    return KhemraColors.navyPrimary;
  }

  Color get _mediaAccentSoftColor {
    if (source.isVideo) return KhemraColors.liveRedSoft;
    if (source.isPdf) return KhemraColors.warningAmberSoft;
    return KhemraColors.drawerHighlight;
  }

  String get _primaryActionLabel {
    if (source.isVideo) {
      return isKhmer ? 'មើលវីដេអូ' : 'Watch Video';
    }
    if (source.isPdf) {
      return isKhmer ? 'មើល PDF' : 'View PDF';
    }
    return isKhmer ? 'បើកមគ្គុទ្ទេសក៍' : 'Open Guide';
  }

  String _deepLinkLabel(String deepLink) {
    final spec = KhemraDeepLinkRouter.specFor(deepLink);
    if (spec != null) {
      return isKhmer ? 'បើក ${spec.titleKh}' : 'Open ${spec.titleEn}';
    }
    return isKhmer ? 'បើកទំព័រ' : 'Open Screen';
  }

  @override
  Widget build(BuildContext context) {
    final timeRange = source.formattedTimestampRange;
    final pageRange = source.formattedPageRange;
    final langUpper = source.language?.toUpperCase();
    final canOpenGuide = source.hasOpenableGuide;
    final showDeepLink = source.hasDeepLink && onOpenDeepLink != null;

    return Material(
      color: KhemraColors.surface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: canOpenGuide ? onOpenGuide : null,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: KhemraColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: _mediaAccentSoftColor,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      _mediaIcon,
                      size: 20,
                      color: _mediaAccentColor,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 1.5,
                              ),
                              decoration: BoxDecoration(
                                color: _mediaAccentSoftColor,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                '${source.n} • $_mediaBadgeText',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  color: _mediaAccentColor,
                                  letterSpacing: 0.3,
                                ),
                              ),
                            ),
                            if (langUpper != null) ...[
                              const SizedBox(width: 6),
                              Flexible(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 1.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: KhemraColors.canvas,
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(
                                      color: KhemraColors.border,
                                    ),
                                  ),
                                  child: Text(
                                    source.isFallback
                                        ? (isKhmer
                                              ? '$langUpper • ភាសាជំនួស'
                                              : '$langUpper • Fallback')
                                        : langUpper,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w600,
                                      color: KhemraColors.textSecondary,
                                      fontFamilyFallback:
                                          KhemraTheme.fontFallbacks,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 5),
                        Text(
                          source.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: KhemraColors.textPrimary,
                            height: 1.3,
                            fontFamilyFallback: KhemraTheme.fontFallbacks,
                          ),
                        ),
                        if (source.hasKnowledgeTitle) ...[
                          const SizedBox(height: 2),
                          Text(
                            source.knowledgeTitle!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: KhemraColors.textSecondary,
                              fontFamilyFallback: KhemraTheme.fontFallbacks,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),

              if (timeRange != null || pageRange != null) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    if (timeRange != null)
                      _DetailChip(
                        icon: Icons.schedule_rounded,
                        label: timeRange,
                      ),
                    if (pageRange != null)
                      _DetailChip(
                        icon: Icons.auto_stories_outlined,
                        label: pageRange,
                      ),
                  ],
                ),
              ],

              if (canOpenGuide || showDeepLink) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (canOpenGuide)
                      FilledButton.icon(
                        onPressed: onOpenGuide,
                        style: FilledButton.styleFrom(
                          backgroundColor: KhemraColors.navyPrimary,
                          foregroundColor: Colors.white,
                          minimumSize: const Size(0, 36),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          textStyle: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            fontFamilyFallback: KhemraTheme.fontFallbacks,
                          ),
                        ),
                        icon: Icon(
                          source.isVideo
                              ? Icons.play_arrow_rounded
                              : Icons.visibility_outlined,
                          size: 16,
                        ),
                        label: Text(_primaryActionLabel),
                      ),
                    if (showDeepLink)
                      OutlinedButton.icon(
                        onPressed: onOpenDeepLink,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: KhemraColors.navyPrimary,
                          side: const BorderSide(color: KhemraColors.border),
                          minimumSize: const Size(0, 36),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          textStyle: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            fontFamilyFallback: KhemraTheme.fontFallbacks,
                          ),
                        ),
                        icon: const Icon(Icons.open_in_new_rounded, size: 15),
                        label: Text(
                          _deepLinkLabel(source.deepLink!),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _DetailChip extends StatelessWidget {
  const _DetailChip({required this.icon, required this.label});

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
          Icon(icon, size: 12, color: KhemraColors.navyPrimary),
          const SizedBox(width: 4),
          Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: KhemraColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}
