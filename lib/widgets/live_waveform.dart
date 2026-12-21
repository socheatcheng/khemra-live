import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/khemra_theme.dart';

/// Animated vertical-bar audio waveform matching the soft gradient band in the
/// Khemra AI Live overlay card.
class LiveWaveform extends StatefulWidget {
  const LiveWaveform({
    super.key,
    required this.isActive,
    required this.isSpeaking,
    required this.isMuted,
    this.barColor = KhemraColors.navyPrimary,
  });

  final bool isActive;
  final bool isSpeaking;
  final bool isMuted;
  final Color barColor;

  @override
  State<LiveWaveform> createState() => _LiveWaveformState();
}

class _LiveWaveformState extends State<LiveWaveform>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  static const int _barCount = 27;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 44,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        gradient: const LinearGradient(
          colors: [
            Color(0x00E4EAF5),
            Color(0xFFE6ECF7),
            Color(0xFFE6ECF7),
            Color(0x00E4EAF5),
          ],
          stops: [0.0, 0.2, 0.8, 1.0],
        ),
      ),
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          return CustomPaint(
            painter: _WaveformPainter(
              phase: _controller.value * 2 * math.pi,
              barCount: _barCount,
              isActive: widget.isActive,
              isSpeaking: widget.isSpeaking,
              isMuted: widget.isMuted,
              color: widget.barColor,
            ),
          );
        },
      ),
    );
  }
}

class _WaveformPainter extends CustomPainter {
  _WaveformPainter({
    required this.phase,
    required this.barCount,
    required this.isActive,
    required this.isSpeaking,
    required this.isMuted,
    required this.color,
  });

  final double phase;
  final int barCount;
  final bool isActive;
  final bool isSpeaking;
  final bool isMuted;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final centerY = size.height / 2;
    const barWidth = 2.4;
    const gap = 2.6;
    final totalWidth = barCount * barWidth + (barCount - 1) * gap;
    final startX = (size.width - totalWidth) / 2;

    for (var i = 0; i < barCount; i++) {
      final normalized = (i - (barCount - 1) / 2) / ((barCount - 1) / 2);
      final envelope = math.exp(-normalized * normalized * 2.8);

      double amplitude;
      if (!isActive || isMuted) {
        amplitude = 0.14 + 0.08 * envelope;
      } else if (isSpeaking) {
        final wave1 = math.sin(phase * 2.0 + i * 0.72).abs();
        final wave2 = math.cos(phase * 1.4 - i * 0.48).abs();
        amplitude = (0.22 + 0.78 * ((wave1 * 0.65) + (wave2 * 0.35))) * envelope;
      } else {
        final breath = (math.sin(phase + i * 0.35) + 1) / 2;
        amplitude = (0.18 + 0.38 * breath) * envelope;
      }

      final barHeight = (4.0 + amplitude * (size.height - 10)).clamp(
        3.0,
        size.height - 6,
      );
      final alpha = (0.35 + 0.65 * envelope).clamp(0.25, 1.0);
      final paint = Paint()
        ..color = (isMuted ? KhemraColors.textMuted : color)
            .withValues(alpha: alpha)
        ..style = PaintingStyle.fill;

      final left = startX + i * (barWidth + gap);
      final rect = RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(left + barWidth / 2, centerY),
          width: barWidth,
          height: barHeight,
        ),
        const Radius.circular(2),
      );
      canvas.drawRRect(rect, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _WaveformPainter oldDelegate) =>
      oldDelegate.phase != phase ||
      oldDelegate.isSpeaking != isSpeaking ||
      oldDelegate.isMuted != isMuted ||
      oldDelegate.isActive != isActive;
}
