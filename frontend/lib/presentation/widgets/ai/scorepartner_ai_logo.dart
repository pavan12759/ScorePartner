import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../core/theme/app_theme.dart';

/// Custom vector ScorePartner AI logo fusing ScorePartner's signature
/// tilted cricket bat & handle with a futuristic AI neural star and orbit arc.
class ScorePartnerAiLogo extends StatelessWidget {
  final double size;
  final bool circular;
  final double? borderRadius;
  final bool showGlow;

  const ScorePartnerAiLogo({
    super.key,
    this.size = 40,
    this.circular = true,
    this.borderRadius,
    this.showGlow = true,
  });

  @override
  Widget build(BuildContext context) {
    final radius = borderRadius ?? (size * 0.30);

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: circular ? BoxShape.circle : BoxShape.rectangle,
        borderRadius: circular ? null : BorderRadius.circular(radius),
        gradient: const LinearGradient(
          colors: [
            Color(0xFFFF6B00),
            Color(0xFFE11D48),
            Color(0xFF7C3AED),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: showGlow
            ? [
                BoxShadow(
                  color: const Color(0xFF7C3AED).withValues(alpha: 0.30),
                  blurRadius: size * 0.34,
                  offset: Offset(0, size * 0.06),
                ),
                BoxShadow(
                  color: AppTheme.primaryOrange.withValues(alpha: 0.25),
                  blurRadius: size * 0.26,
                  offset: Offset(-size * 0.04, 0),
                ),
              ]
            : null,
      ),
      child: CustomPaint(
        size: Size.square(size),
        painter: const _ScorePartnerAiLogoPainter(),
      ),
    );
  }
}

class _ScorePartnerAiLogoPainter extends CustomPainter {
  const _ScorePartnerAiLogoPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final whitePaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    // 1. Subtle futuristic orbital arc embracing the bat + AI spark
    final orbitPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.32)
      ..style = PaintingStyle.stroke
      ..strokeWidth = (s * 0.042).clamp(1.1, 3.0)
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;

    canvas.save();
    canvas.translate(s * 0.50, s * 0.50);
    canvas.rotate(-math.pi / 6);
    canvas.drawArc(
      Rect.fromCenter(
        center: Offset.zero,
        width: s * 0.78,
        height: s * 0.44,
      ),
      math.pi * 0.14,
      math.pi * 0.76,
      false,
      orbitPaint,
    );
    canvas.restore();

    // 2. ScorePartner signature tilted cricket bat blade + detached handle
    canvas.save();
    canvas.translate(s * 0.41, s * 0.54);
    canvas.rotate(-math.pi / 4);

    final bladeW = s * 0.19;
    final bladeH = s * 0.40;
    final bladeRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(0, -s * 0.07),
        width: bladeW,
        height: bladeH,
      ),
      Radius.circular(s * 0.055),
    );
    canvas.drawRRect(bladeRect, whitePaint);

    // Subtle glossy ridge line down bat center for crisp 3D depth
    final ridgePaint = Paint()
      ..color = const Color(0xFFFF6B00).withValues(alpha: 0.25)
      ..style = PaintingStyle.stroke
      ..strokeWidth = (s * 0.025).clamp(0.8, 2.0)
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;
    canvas.drawLine(
      Offset(0, -s * 0.20),
      Offset(0, s * 0.04),
      ridgePaint,
    );

    final handleW = s * 0.09;
    final handleH = s * 0.19;
    final handleRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(0, s * 0.26),
        width: handleW,
        height: handleH,
      ),
      Radius.circular(s * 0.032),
    );
    canvas.drawRRect(handleRect, whitePaint);
    canvas.restore();

    // 3. Signature AI Neural Star fused into the cricket-ball upper-right spot
    _drawFourPointStar(
      canvas,
      center: Offset(s * 0.67, s * 0.34),
      radius: s * 0.165,
      paint: whitePaint,
    );

    // 4. Secondary micro-sparkle for tech balance
    final microPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.88)
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;
    _drawFourPointStar(
      canvas,
      center: Offset(s * 0.76, s * 0.56),
      radius: s * 0.072,
      paint: microPaint,
    );
  }

  void _drawFourPointStar(
    Canvas canvas, {
    required Offset center,
    required double radius,
    required Paint paint,
  }) {
    final cx = center.dx;
    final cy = center.dy;
    final ctrl = radius * 0.22;

    final path = Path()
      ..moveTo(cx, cy - radius)
      ..quadraticBezierTo(cx + ctrl, cy - ctrl, cx + radius, cy)
      ..quadraticBezierTo(cx + ctrl, cy + ctrl, cx, cy + radius)
      ..quadraticBezierTo(cx - ctrl, cy + ctrl, cx - radius, cy)
      ..quadraticBezierTo(cx - ctrl, cy - ctrl, cx, cy - radius)
      ..close();

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _ScorePartnerAiLogoPainter oldDelegate) => false;
}
