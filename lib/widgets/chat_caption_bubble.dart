import 'package:flutter/material.dart';

import '../theme/khemra_theme.dart';

class ChatCaptionBubble extends StatelessWidget {
  const ChatCaptionBubble({
    super.key,
    required this.text,
    required this.isUser,
    required this.isFinal,
    required this.timestamp,
    this.sequenceNo,
  });

  final String text;
  final bool isUser;
  final bool isFinal;
  final DateTime? timestamp;
  final int? sequenceNo;

  String _formatTime(DateTime? dt) {
    if (dt == null) return '';
    final hour12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final minute = dt.minute.toString().padLeft(2, '0');
    final suffix = dt.hour >= 12 ? 'pm' : 'am';
    return '$hour12:$minute$suffix';
  }

  @override
  Widget build(BuildContext context) {
    final maxWidth = MediaQuery.sizeOf(context).width * 0.78;
    final timeStr = _formatTime(timestamp);

    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 5),
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
          decoration: BoxDecoration(
            color: isUser
                ? KhemraColors.userBubble
                : KhemraColors.assistantBubble,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(16),
              topRight: const Radius.circular(16),
              bottomLeft: Radius.circular(isUser ? 16 : 6),
              bottomRight: Radius.circular(isUser ? 6 : 16),
            ),
            border: !isFinal
                ? Border.all(
                    color: KhemraColors.navyPrimary.withValues(alpha: 0.25),
                  )
                : null,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                text,
                style: TextStyle(
                  fontSize: 14,
                  height: 1.45,
                  color: isFinal
                      ? KhemraColors.textPrimary
                      : KhemraColors.textSecondary,
                  fontStyle: isFinal ? FontStyle.normal : FontStyle.italic,
                  fontFamilyFallback: KhemraTheme.fontFallbacks,
                ),
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!isUser) ...[
                    const Icon(
                      Icons.volume_up_outlined,
                      size: 14,
                      color: KhemraColors.textSecondary,
                    ),
                    const SizedBox(width: 6),
                  ],
                  if (sequenceNo != null) ...[
                    Text(
                      '#$sequenceNo',
                      style: const TextStyle(
                        fontSize: 11,
                        color: KhemraColors.textMuted,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(width: 6),
                  ],
                  if (!isFinal)
                    const Text(
                      'live...',
                      style: TextStyle(
                        fontSize: 11,
                        color: KhemraColors.navyPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    )
                  else if (timeStr.isNotEmpty)
                    Text(
                      timeStr,
                      style: const TextStyle(
                        fontSize: 11,
                        color: KhemraColors.textMuted,
                      ),
                    ),
                  if (isUser && isFinal) ...[
                    const SizedBox(width: 4),
                    const Icon(
                      Icons.done_all_rounded,
                      size: 14,
                      color: KhemraColors.navyPrimary,
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
