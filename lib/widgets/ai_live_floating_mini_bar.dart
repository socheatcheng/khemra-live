import 'package:flutter/material.dart';

import '../controllers/ai_live_controller.dart';
import '../theme/khemra_theme.dart';

/// App-level floating mini-bar shown when an AI Live call remains active while
/// the user has navigated to another screen (e.g., via `open_deep_link` RPC).
class AiLiveFloatingMiniBar extends StatefulWidget {
  const AiLiveFloatingMiniBar({
    super.key,
    required this.controller,
    required this.languageCode,
    required this.onReturnToCall,
    required this.onEndCall,
  });

  final AiLiveController controller;
  final String languageCode;
  final VoidCallback onReturnToCall;
  final VoidCallback onEndCall;

  @override
  State<AiLiveFloatingMiniBar> createState() => _AiLiveFloatingMiniBarState();
}

class _AiLiveFloatingMiniBarState extends State<AiLiveFloatingMiniBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  String _statusLabel(AiLiveController ctrl, bool isKhmer) {
    if (ctrl.isMicMuted) {
      return isKhmer ? 'បានបិទមីក្រូហ្វូន' : 'Mic muted';
    }
    if (ctrl.isAgentSpeaking) {
      return isKhmer ? 'ខេមរាបុត្រ កំពុងនិយាយ...' : 'Khemra AI speaking...';
    }
    if (ctrl.isUserSpeaking) {
      return isKhmer ? 'កំពុងនិយាយ...' : 'Speaking...';
    }
    if (ctrl.callState == AiLiveCallState.agentJoined) {
      return isKhmer ? 'កំពុងស្ដាប់...' : 'Listening...';
    }
    return isKhmer ? 'កំពុងតភ្ជាប់...' : 'Connecting...';
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final isKhmer = widget.languageCode == 'KH';

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        child: Material(
          color: KhemraColors.navyPrimary,
          elevation: 8,
          shadowColor: const Color(0x3318254A),
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            onTap: widget.onReturnToCall,
            borderRadius: BorderRadius.circular(18),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                children: [
                  FadeTransition(
                    opacity: Tween<double>(begin: 0.35, end: 1.0).animate(
                      _pulseController,
                    ),
                    child: Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        color: KhemraColors.liveRed,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                  const SizedBox(width: 7),
                  const Text(
                    'LIVE',
                    style: TextStyle(
                      color: KhemraColors.goldAccent,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.5,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _statusLabel(ctrl, isKhmer),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            fontFamilyFallback: KhemraTheme.fontFallbacks,
                          ),
                        ),
                        Text(
                          isKhmer
                              ? '${ctrl.formattedElapsed} • ចុចដើម្បីត្រឡប់ទៅការហៅ'
                              : '${ctrl.formattedElapsed} • Tap to return to call',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xFFB5C3E3),
                            fontSize: 11,
                            fontFeatures: [FontFeature.tabularFigures()],
                            fontFamilyFallback: KhemraTheme.fontFallbacks,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Semantics(
                    button: true,
                    label: ctrl.isMicMuted ? 'Unmute Mic' : 'Mute Mic',
                    child: Material(
                      color: ctrl.isMicMuted
                          ? KhemraColors.liveRedSoft
                          : KhemraColors.navySurface,
                      shape: const CircleBorder(),
                      child: InkWell(
                        onTap: ctrl.isLiveConnected ? ctrl.toggleMicMute : null,
                        customBorder: const CircleBorder(),
                        child: SizedBox(
                          width: 38,
                          height: 38,
                          child: Icon(
                            ctrl.isMicMuted
                                ? Icons.mic_off_rounded
                                : Icons.mic_none_rounded,
                            size: 19,
                            color: ctrl.isMicMuted
                                ? KhemraColors.liveRed
                                : Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Semantics(
                    button: true,
                    label: isKhmer ? 'បញ្ចប់ការហៅ' : 'End Call',
                    child: Material(
                      color: KhemraColors.liveRed,
                      shape: const CircleBorder(),
                      child: InkWell(
                        onTap: ctrl.callState == AiLiveCallState.ending
                            ? null
                            : widget.onEndCall,
                        customBorder: const CircleBorder(),
                        child: const SizedBox(
                          width: 38,
                          height: 38,
                          child: Icon(
                            Icons.call_end_rounded,
                            size: 19,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
