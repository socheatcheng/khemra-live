import 'package:flutter/material.dart';

import '../theme/khemra_theme.dart';

/// Inline recovery banner displayed when POST /add returns 409
/// `AiLiveSessionConflict409` (§4.1 & §6.2).
class ConflictRecoveryBanner extends StatelessWidget {
  const ConflictRecoveryBanner({
    super.key,
    required this.isRecovering,
    required this.onForceEndAndRetry,
    required this.onForceEndOnly,
  });

  final bool isRecovering;
  final VoidCallback onForceEndAndRetry;
  final VoidCallback onForceEndOnly;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: KhemraColors.warningAmberSoft,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: KhemraColors.warningAmber.withValues(alpha: 0.4),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(
                Icons.warning_amber_rounded,
                color: KhemraColors.warningAmber,
                size: 20,
              ),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Active Session Conflict (409)',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: KhemraColors.textPrimary,
                    fontSize: 14,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Your account already has an open AI Live session (ACTIVE/PENDING). Force end the previous session and retry.',
            style: TextStyle(
              fontSize: 12.5,
              color: KhemraColors.textSecondary,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: isRecovering ? null : onForceEndAndRetry,
                style: FilledButton.styleFrom(
                  backgroundColor: KhemraColors.navyPrimary,
                  minimumSize: const Size(0, 38),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                ),
                icon: isRecovering
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.restart_alt_rounded, size: 17),
                label: const Text('Force End Previous & Retry'),
              ),
              OutlinedButton(
                onPressed: isRecovering ? null : onForceEndOnly,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 38),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),
                child: const Text('Force End Only'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
