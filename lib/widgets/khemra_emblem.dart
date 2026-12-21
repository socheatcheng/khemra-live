import 'package:flutter/material.dart';

import '../theme/khemra_theme.dart';

/// Circular deep-navy Khemra AI avatar with a stylized golden Khmer lotus crest,
/// matching the emblem inside the LIVE voice overlay card.
class KhemraEmblem extends StatelessWidget {
  const KhemraEmblem({
    super.key,
    this.size = 40,
    this.isActive = false,
  });

  final double size;
  final bool isActive;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: KhemraColors.navyPrimary,
        boxShadow: isActive
            ? const [
                BoxShadow(
                  color: Color(0x40E4B43C),
                  blurRadius: 12,
                  spreadRadius: 1,
                ),
              ]
            : null,
      ),
      child: CustomPaint(
        painter: _LotusCrestPainter(),
      ),
    );
  }
}

class _LotusCrestPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final unit = size.width / 40;

    final paint = Paint()
      ..color = KhemraColors.goldAccent
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6 * unit
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final fillPaint = Paint()
      ..color = KhemraColors.goldAccent.withValues(alpha: 0.22)
      ..style = PaintingStyle.fill;

    // Central stylized Khmer spire/petal
    final centerPetal = Path()
      ..moveTo(cx, cy - 11 * unit)
      ..quadraticBezierTo(cx + 5 * unit, cy - 2 * unit, cx, cy + 8 * unit)
      ..quadraticBezierTo(cx - 5 * unit, cy - 2 * unit, cx, cy - 11 * unit)
      ..close();
    canvas.drawPath(centerPetal, fillPaint);
    canvas.drawPath(centerPetal, paint);

    // Left petal
    final leftPetal = Path()
      ..moveTo(cx - 1.5 * unit, cy + 7 * unit)
      ..quadraticBezierTo(
        cx - 10 * unit,
        cy + 2 * unit,
        cx - 8.5 * unit,
        cy - 5.5 * unit,
      )
      ..quadraticBezierTo(
        cx - 3.5 * unit,
        cy - 2 * unit,
        cx - 1.5 * unit,
        cy + 7 * unit,
      );
    canvas.drawPath(leftPetal, paint);

    // Right petal
    final rightPetal = Path()
      ..moveTo(cx + 1.5 * unit, cy + 7 * unit)
      ..quadraticBezierTo(
        cx + 10 * unit,
        cy + 2 * unit,
        cx + 8.5 * unit,
        cy - 5.5 * unit,
      )
      ..quadraticBezierTo(
        cx + 3.5 * unit,
        cy - 2 * unit,
        cx + 1.5 * unit,
        cy + 7 * unit,
      );
    canvas.drawPath(rightPetal, paint);

    // Base flourish
    final baseLine = Path()
      ..moveTo(cx - 6 * unit, cy + 10.5 * unit)
      ..quadraticBezierTo(cx, cy + 8 * unit, cx + 6 * unit, cy + 10.5 * unit);
    canvas.drawPath(baseLine, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
