import 'package:flutter/material.dart';

import '../controllers/ai_live_controller.dart';
import '../theme/khemra_theme.dart';
import 'khemra_emblem.dart';
import 'live_waveform.dart';

/// Floating white LIVE voice card matching the `ai live` UI design.
class LiveVoiceOverlayCard extends StatefulWidget {
  const LiveVoiceOverlayCard({
    super.key,
    required this.controller,
    required this.languageCode,
    required this.onEndCall,
    required this.onOpenDebugLog,
  });

  final AiLiveController controller;
  final String languageCode;
  final VoidCallback onEndCall;
  final VoidCallback onOpenDebugLog;

  @override
  State<LiveVoiceOverlayCard> createState() => _LiveVoiceOverlayCardState();
}

class _LiveVoiceOverlayCardState extends State<LiveVoiceOverlayCard>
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

  String _statusText(AiLiveController ctrl, bool isKhmer) {
    switch (ctrl.callState) {
      case AiLiveCallState.requestingPermission:
        return isKhmer ? 'សុំសិទ្ធិមីក្រូហ្វូន...' : 'Requesting microphone...';
      case AiLiveCallState.startingSession:
        if (ctrl.isResumingCall) {
          return isKhmer ? 'កំពុងបន្តសម័យ...' : 'Continuing AI session...';
        }
        return isKhmer ? 'កំពុងបង្កើតសម័យ...' : 'Starting AI session...';
      case AiLiveCallState.connectingRoom:
        return isKhmer ? 'កំពុងតភ្ជាប់ LiveKit...' : 'Connecting to LiveKit...';
      case AiLiveCallState.connected:
        return isKhmer ? 'រង់ចាំជំនួយការ AI ចូលរួម...' : 'Waiting for AI agent...';
      case AiLiveCallState.agentJoined:
        if (ctrl.isMicMuted) {
          return isKhmer ? 'បានបិទមីក្រូហ្វូន' : 'Microphone muted';
        }
        if (ctrl.isAgentSpeaking) {
          return isKhmer ? 'ខេមរាបុត្រ កំពុងនិយាយ...' : 'Khemra AI is speaking...';
        }
        if (ctrl.isUserSpeaking) {
          return isKhmer ? 'កំពុងនិយាយ...' : 'You are speaking...';
        }
        return isKhmer ? 'កំពុងស្ដាប់...' : 'Listening...';
      case AiLiveCallState.ending:
        return isKhmer ? 'កំពុងបញ្ចប់ការហៅ...' : 'Ending session...';
      case AiLiveCallState.idle:
        return '';
    }
  }

  String _connectionBadge(AiLiveCallState state) {
    switch (state) {
      case AiLiveCallState.requestingPermission:
      case AiLiveCallState.startingSession:
      case AiLiveCallState.connectingRoom:
        return 'Connecting';
      case AiLiveCallState.connected:
        return 'Connected';
      case AiLiveCallState.agentJoined:
        return 'Agent Joined';
      case AiLiveCallState.ending:
        return 'Ending';
      case AiLiveCallState.idle:
        return 'Idle';
    }
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final isKhmer = widget.languageCode == 'KH';
    final isSpeaking = ctrl.isUserSpeaking || ctrl.isAgentSpeaking;
    final badgeText = _connectionBadge(ctrl.callState);
    final isAgentReady = ctrl.callState == AiLiveCallState.agentJoined;

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      decoration: BoxDecoration(
        color: KhemraColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: KhemraColors.border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1818254A),
            blurRadius: 22,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Top row: Red pulsing LIVE dot + connection status + debug button
          Row(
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
              const SizedBox(width: 6),
              const Text(
                'LIVE',
                style: TextStyle(
                  color: KhemraColors.liveRed,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.6,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: isAgentReady
                      ? KhemraColors.positiveGreenSoft
                      : KhemraColors.drawerHighlight,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isAgentReady
                          ? Icons.check_circle_outline_rounded
                          : Icons.sync_rounded,
                      size: 12,
                      color: isAgentReady
                          ? KhemraColors.positiveGreen
                          : KhemraColors.navyPrimary,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      badgeText,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: isAgentReady
                            ? KhemraColors.positiveGreen
                            : KhemraColors.navyPrimary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ctrl.activeSession != null
                    ? Text(
                        '${ctrl.activeSession!.isResumed ? "r${ctrl.activeSession!.segmentNo ?? 2} • " : ""}${ctrl.activeSession!.languageCode} • -${ctrl.formattedRemaining}',
                        textAlign: TextAlign.end,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          color: KhemraColors.textSecondary,
                          fontWeight: FontWeight.w500,
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
              const SizedBox(width: 4),
              InkWell(
                onTap: widget.onOpenDebugLog,
                borderRadius: BorderRadius.circular(8),
                child: const Padding(
                  padding: EdgeInsets.all(4),
                  child: Icon(
                    Icons.terminal_rounded,
                    size: 17,
                    color: KhemraColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Middle row: Khemra golden emblem + animated waveform + elapsed timer
          Row(
            children: [
              KhemraEmblem(size: 40, isActive: ctrl.isAgentSpeaking),
              const SizedBox(width: 10),
              Expanded(
                child: LiveWaveform(
                  isActive: ctrl.isLiveConnected,
                  isSpeaking: isSpeaking,
                  isMuted: ctrl.isMicMuted,
                  barColor: ctrl.isAgentSpeaking
                      ? KhemraColors.navyPrimary
                      : const Color(0xFF2B4380),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                ctrl.formattedElapsed,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: KhemraColors.textSecondary,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // Centered live status text (e.g. កំពុងនិយាយ...)
          Text(
            _statusText(ctrl, isKhmer),
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: KhemraColors.textSecondary,
              fontFamilyFallback: KhemraTheme.fontFallbacks,
            ),
          ),
          const SizedBox(height: 12),

          // Controls: Mute Mic | Dark Navy Pill បញ្ចប់ (End) | Speaker Toggle
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _CircleControlButton(
                icon: ctrl.isMicMuted
                    ? Icons.mic_off_rounded
                    : Icons.mic_none_rounded,
                tooltip: ctrl.isMicMuted ? 'Unmute Mic' : 'Mute Mic',
                isActive: ctrl.isMicMuted,
                activeColor: KhemraColors.liveRed,
                activeBg: KhemraColors.liveRedSoft,
                onPressed: ctrl.isLiveConnected ? ctrl.toggleMicMute : null,
              ),
              const SizedBox(width: 10),
              Flexible(
                child: FilledButton.icon(
                  onPressed: ctrl.callState == AiLiveCallState.ending
                      ? null
                      : widget.onEndCall,
                  style: FilledButton.styleFrom(
                    backgroundColor: KhemraColors.navyPrimary,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(104, 42),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    shape: const StadiumBorder(),
                  ),
                  icon: ctrl.callState == AiLiveCallState.ending
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.mic_rounded, size: 18),
                  label: Text(
                    isKhmer ? 'បញ្ចប់' : 'End',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      fontFamilyFallback: KhemraTheme.fontFallbacks,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              _CircleControlButton(
                icon: ctrl.isSpeakerOn
                    ? Icons.volume_up_rounded
                    : Icons.hearing_rounded,
                tooltip: ctrl.isSpeakerOn ? 'Speaker On' : 'Earpiece Mode',
                isActive: ctrl.isSpeakerOn,
                activeColor: KhemraColors.navyPrimary,
                activeBg: KhemraColors.drawerHighlight,
                onPressed: ctrl.isLiveConnected ? ctrl.toggleSpeaker : null,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CircleControlButton extends StatelessWidget {
  const _CircleControlButton({
    required this.icon,
    required this.tooltip,
    required this.isActive,
    required this.activeColor,
    required this.activeBg,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final bool isActive;
  final Color activeColor;
  final Color activeBg;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: isActive ? activeBg : KhemraColors.canvas,
        shape: const CircleBorder(
          side: BorderSide(color: KhemraColors.border),
        ),
        child: InkWell(
          onTap: onPressed,
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: 42,
            height: 42,
            child: Icon(
              icon,
              size: 20,
              color: onPressed == null
                  ? KhemraColors.textMuted
                  : (isActive ? activeColor : KhemraColors.textSecondary),
            ),
          ),
        ),
      ),
    );
  }
}
