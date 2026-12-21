import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/debug_log_entry.dart';
import '../services/debug_log_store.dart';
import '../theme/khemra_theme.dart';

/// Collapsible Debug Log Drawer showing raw HTTP status codes, LiveKit room
/// events, transcription streams, and errors (§6.3).
Future<void> showDebugLogSheet(
  BuildContext context, {
  required DebugLogStore store,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: KhemraColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (context) => DraggableScrollableSheet(
      initialChildSize: 0.62,
      minChildSize: 0.35,
      maxChildSize: 0.92,
      expand: false,
      builder: (context, scrollController) => _DebugLogSheetBody(
        store: store,
        scrollController: scrollController,
      ),
    ),
  );
}

class _DebugLogSheetBody extends StatefulWidget {
  const _DebugLogSheetBody({
    required this.store,
    required this.scrollController,
  });

  final DebugLogStore store;
  final ScrollController scrollController;

  @override
  State<_DebugLogSheetBody> createState() => _DebugLogSheetBodyState();
}

class _DebugLogSheetBodyState extends State<_DebugLogSheetBody> {
  DebugLogCategory? _filter;

  Color _badgeColor(DebugLogCategory category) {
    switch (category) {
      case DebugLogCategory.http:
        return const Color(0xFF2563EB);
      case DebugLogCategory.livekit:
        return KhemraColors.positiveGreen;
      case DebugLogCategory.transcription:
        return KhemraColors.navyPrimary;
      case DebugLogCategory.error:
        return KhemraColors.liveRed;
      case DebugLogCategory.info:
        return KhemraColors.textSecondary;
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final entries = _filter == null
            ? widget.store.entries
            : widget.store.entries
                  .where((e) => e.category == _filter)
                  .toList(growable: false);

        return Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: KhemraColors.border,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 8, 6),
              child: Row(
                children: [
                  const Icon(
                    Icons.terminal_rounded,
                    size: 19,
                    color: KhemraColors.navyPrimary,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Debug Log (${entries.length})',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: KhemraColors.navyPrimary,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.copy_all_rounded, size: 19),
                    tooltip: 'Copy all logs',
                    onPressed: entries.isEmpty
                        ? null
                        : () {
                            final dump = entries
                                .map(
                                  (e) =>
                                      '[${e.formattedTime}] [${e.category.name.toUpperCase()}] ${e.title}${e.detail != null ? "\n  ${e.detail}" : ""}',
                                )
                                .join('\n');
                            Clipboard.setData(ClipboardData(text: dump));
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Copied debug logs to clipboard'),
                                duration: Duration(seconds: 2),
                              ),
                            );
                          },
                  ),
                  IconButton(
                    icon: const Icon(Icons.delete_outline_rounded, size: 19),
                    tooltip: 'Clear logs',
                    onPressed: widget.store.entries.isEmpty
                        ? null
                        : widget.store.clear,
                  ),
                ],
              ),
            ),

            // Category filter bar
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Row(
                children: [
                  _FilterChip(
                    label: 'ALL',
                    selected: _filter == null,
                    onTap: () => setState(() => _filter = null),
                  ),
                  for (final cat in DebugLogCategory.values)
                    Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: _FilterChip(
                        label: cat.name.toUpperCase(),
                        selected: _filter == cat,
                        onTap: () => setState(() => _filter = cat),
                      ),
                    ),
                ],
              ),
            ),
            const Divider(height: 1),

            Expanded(
              child: entries.isEmpty
                  ? const Center(
                      child: Text(
                        'No debug events recorded yet.',
                        style: TextStyle(color: KhemraColors.textMuted),
                      ),
                    )
                  : ListView.separated(
                      controller: widget.scrollController,
                      padding: const EdgeInsets.all(12),
                      itemCount: entries.length,
                      separatorBuilder: (_, _) => const Divider(height: 12),
                      itemBuilder: (context, index) {
                        final item = entries[index];
                        final badgeColor = _badgeColor(item.category);
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: badgeColor.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(5),
                                  ),
                                  child: Text(
                                    item.category.name.toUpperCase(),
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      color: badgeColor,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  item.formattedTime,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: KhemraColors.textMuted,
                                    fontFeatures: [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            SelectableText(
                              item.title,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: KhemraColors.textPrimary,
                              ),
                            ),
                            if (item.detail != null &&
                                item.detail!.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              SelectableText(
                                item.detail!,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: KhemraColors.textSecondary,
                                  height: 1.35,
                                ),
                              ),
                            ],
                          ],
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? KhemraColors.navyPrimary : KhemraColors.canvas,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? KhemraColors.navyPrimary : KhemraColors.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: selected ? Colors.white : KhemraColors.textSecondary,
          ),
        ),
      ),
    );
  }
}
