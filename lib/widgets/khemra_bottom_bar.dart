import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/khemra_theme.dart';

/// Bottom action bar matching the Khemra UI mockups (`+`, input field, send/mic
/// controls, and deep-navy circular live voice button). Supports sending text
/// both over REST (`POST /message`, max 1000 chars) and during active calls
/// over LiveKit (`topic: "lk.chat"`, max 500 chars).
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
    this.focusNode,
    this.onSubmitted,
    this.onSendText,
    this.isSendingText = false,
    this.isTextEnabled = true,
    this.maxChars,
    this.liveButtonTooltip,
  });

  final String placeholder;
  final bool isLiveActive;
  final bool isConnecting;
  final bool isMicMuted;
  final VoidCallback onOptionsPressed;
  final VoidCallback onMicPressed;
  final VoidCallback onLiveButtonPressed;
  final TextEditingController? textController;
  final FocusNode? focusNode;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onSendText;
  final bool isSendingText;
  final bool isTextEnabled;
  final int? maxChars;
  final String? liveButtonTooltip;

  Widget _buildRow(BuildContext context, String currentText) {
    final trimmed = currentText.trim();
    final hasText = trimmed.isNotEmpty;
    final canSend = hasText && isTextEnabled && !isSendingText && onSendText != null;
    final charCount = currentText.length;
    final showCounter =
        maxChars != null && charCount >= (maxChars! * 0.8).floor();

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showCounter)
          Padding(
            padding: const EdgeInsets.only(right: 14, bottom: 4),
            child: Align(
              alignment: Alignment.centerRight,
              child: Text(
                '$charCount / $maxChars',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: charCount >= maxChars!
                      ? KhemraColors.liveRed
                      : KhemraColors.textMuted,
                ),
              ),
            ),
          ),
        Container(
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
                  focusNode: focusNode,
                  enabled: isTextEnabled,
                  onSubmitted: onSubmitted,
                  textInputAction: TextInputAction.send,
                  minLines: 1,
                  maxLines: 3,
                  inputFormatters: maxChars != null
                      ? [LengthLimitingTextInputFormatter(maxChars)]
                      : null,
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
                    disabledBorder: InputBorder.none,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 8,
                    ),
                  ),
                ),
              ),
              if ((hasText || isSendingText) && onSendText != null)
                Padding(
                  padding: const EdgeInsets.only(right: 2),
                  child: IconButton(
                    onPressed: canSend ? onSendText : null,
                    tooltip: isLiveActive
                        ? 'Send live text (lk.chat)'
                        : 'Send text message',
                    icon: isSendingText
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: KhemraColors.navyPrimary,
                            ),
                          )
                        : const Icon(
                            Icons.send_rounded,
                            color: KhemraColors.navyPrimary,
                            size: 20,
                          ),
                    constraints: const BoxConstraints(
                      minWidth: 36,
                      minHeight: 36,
                    ),
                    padding: EdgeInsets.zero,
                  ),
                )
              else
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
                  constraints: const BoxConstraints(
                    minWidth: 38,
                    minHeight: 38,
                  ),
                  padding: EdgeInsets.zero,
                ),
              const SizedBox(width: 4),
              Tooltip(
                message:
                    liveButtonTooltip ??
                    (isLiveActive
                        ? 'End AI Live Call'
                        : 'Start AI Live Call'),
                child: Semantics(
                  button: true,
                  label:
                      liveButtonTooltip ??
                      (isLiveActive
                          ? 'End AI Live Call'
                          : 'Start AI Live Call'),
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
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = textController;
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
        child: controller == null
            ? _buildRow(context, '')
            : ValueListenableBuilder<TextEditingValue>(
                valueListenable: controller,
                builder: (context, value, _) => _buildRow(context, value.text),
              ),
      ),
    );
  }
}
