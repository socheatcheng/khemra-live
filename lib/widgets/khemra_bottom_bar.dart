import 'package:flutter/material.dart';

import '../theme/khemra_theme.dart';

/// Bottom action bar matching the Khemra UI mockups (`+`, input hint, mic icon,
/// and deep-navy circular live voice button).
class KhemraBottomBar extends StatelessWidget {
  const KhemraBottomBar({
    super.key,
    required this.placeholder,
    required this.isLiveActive,
    required this.isConnecting,
    required this.isMicMuted,
    required this.onOptionsPressed,
    required this.onMicPressed,
    required this.onLiveButtonPressed,
    this.textController,
    this.onSubmitted,
  });

  final String placeholder;
  final bool isLiveActive;
  final bool isConnecting;
  final bool isMicMuted;
  final VoidCallback onOptionsPressed;
  final VoidCallback onMicPressed;
  final VoidCallback onLiveButtonPressed;
  final TextEditingController? textController;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
        decoration: const BoxDecoration(
          color: KhemraColors.surface,
          border: Border(
            top: BorderSide(color: KhemraColors.border),
          ),
        ),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          decoration: BoxDecoration(
            color: KhemraColors.canvas,
            borderRadius: BorderRadius.circular(28),
            border: Border.all(color: KhemraColors.border),
          ),
          child: Row(
            children: [
              IconButton(
                onPressed: onOptionsPressed,
                tooltip: 'Session Options',
                icon: const Icon(
                  Icons.add_rounded,
                  color: KhemraColors.navyPrimary,
                  size: 22,
                ),
                constraints: const BoxConstraints(minWidth: 38, minHeight: 38),
                padding: EdgeInsets.zero,
              ),
              Expanded(
                child: TextField(
                  controller: textController,
                  onSubmitted: onSubmitted,
                  textInputAction: TextInputAction.send,
                  style: const TextStyle(
                    fontSize: 14,
                    color: KhemraColors.textPrimary,
                    fontFamilyFallback: KhemraTheme.fontFallbacks,
                  ),
                  decoration: InputDecoration(
                    hintText: placeholder,
                    hintStyle: const TextStyle(
                      fontSize: 13.5,
                      color: KhemraColors.textMuted,
                      fontFamilyFallback: KhemraTheme.fontFallbacks,
                    ),
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 8,
                    ),
                  ),
                ),
              ),
              IconButton(
                onPressed: onMicPressed,
                tooltip: isLiveActive
                    ? (isMicMuted ? 'Unmute Mic' : 'Mute Mic')
                    : 'Start Voice Call',
                icon: Icon(
                  isLiveActive && isMicMuted
                      ? Icons.mic_off_rounded
                      : Icons.mic_none_rounded,
                  color: isLiveActive && isMicMuted
                      ? KhemraColors.liveRed
                      : KhemraColors.navyPrimary,
                  size: 21,
                ),
                constraints: const BoxConstraints(minWidth: 38, minHeight: 38),
                padding: EdgeInsets.zero,
              ),
              const SizedBox(width: 4),
              Semantics(
                button: true,
                label: isLiveActive ? 'End AI Live Call' : 'Start AI Live Call',
                child: Material(
                  color: isLiveActive
                      ? KhemraColors.liveRed
                      : KhemraColors.navyPrimary,
                  shape: const CircleBorder(),
                  child: InkWell(
                    onTap: isConnecting ? null : onLiveButtonPressed,
                    customBorder: const CircleBorder(),
                    child: SizedBox(
                      width: 38,
                      height: 38,
                      child: isConnecting
                          ? const Padding(
                              padding: EdgeInsets.all(10),
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Icon(
                              isLiveActive
                                  ? Icons.call_end_rounded
                                  : Icons.graphic_eq_rounded,
                              color: Colors.white,
                              size: 20,
                            ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
