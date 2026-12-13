import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Custom Gen-Z cricket bat & ball emblem shown when an OTP is verified.
class CricketBatBallIcon extends StatelessWidget {
  final double size;
  final Color batColor;
  final Color handleDetailColor;
  final Color ballColor;
  final Color accentColor;

  const CricketBatBallIcon({
    super.key,
    required this.size,
    this.batColor = Colors.white,
    this.handleDetailColor = const Color(0xFF00A85D),
    this.ballColor = const Color(0xFFFF2E54),
    this.accentColor = Colors.white,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _CricketBatBallPainter(
          batColor: batColor,
          handleDetailColor: handleDetailColor,
          ballColor: ballColor,
          accentColor: accentColor,
        ),
      ),
    );
  }
}

class _CricketBatBallPainter extends CustomPainter {
  final Color batColor;
  final Color handleDetailColor;
  final Color ballColor;
  final Color accentColor;

  const _CricketBatBallPainter({
    required this.batColor,
    required this.handleDetailColor,
    required this.ballColor,
    required this.accentColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final s = math.min(size.width, size.height);

    // Subtle Gen-Z motion/impact sparks behind the sweet spot.
    final sparkPaint = Paint()
      ..color = accentColor.withValues(alpha: 0.72)
      ..strokeWidth = s * 0.042
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    canvas.drawLine(
      Offset(s * 0.16, s * 0.24),
      Offset(s * 0.24, s * 0.30),
      sparkPaint,
    );
    canvas.drawLine(
      Offset(s * 0.12, s * 0.38),
      Offset(s * 0.20, s * 0.40),
      sparkPaint,
    );

    // Cricket bat angled from top-right handle down to bottom-left toe.
    canvas.save();
    canvas.translate(s * 0.44, s * 0.50);
    canvas.rotate(0.64);

    final handlePaint = Paint()
      ..color = batColor
      ..style = PaintingStyle.fill;

    final handleRect = RRect.fromRectAndRadius(
      Rect.fromLTRB(-s * 0.048, -s * 0.43, s * 0.048, -s * 0.15),
      Radius.circular(s * 0.03),
    );
    canvas.drawRRect(handleRect, handlePaint);

    // Handle grip bands for immediate bat silhouette recognition.
    final gripPaint = Paint()
      ..color = handleDetailColor.withValues(alpha: 0.85)
      ..strokeWidth = s * 0.028
      ..strokeCap = StrokeCap.round;

    canvas.drawLine(
      Offset(-s * 0.042, -s * 0.35),
      Offset(s * 0.042, -s * 0.35),
      gripPaint,
    );
    canvas.drawLine(
      Offset(-s * 0.042, -s * 0.27),
      Offset(s * 0.042, -s * 0.27),
      gripPaint,
    );

    // Tapered willow blade with rounded toe.
    final bladePath = Path()
      ..moveTo(-s * 0.048, -s * 0.16)
      ..lineTo(-s * 0.145, -s * 0.06)
      ..lineTo(-s * 0.145, s * 0.33)
      ..quadraticBezierTo(-s * 0.145, s * 0.41, 0, s * 0.41)
      ..quadraticBezierTo(s * 0.145, s * 0.41, s * 0.145, s * 0.33)
      ..lineTo(s * 0.145, -s * 0.06)
      ..lineTo(s * 0.048, -s * 0.16)
      ..close();

    canvas.drawPath(bladePath, handlePaint);

    // Subtle center spine ridge on the bat blade.
    final spinePaint = Paint()
      ..color = handleDetailColor.withValues(alpha: 0.35)
      ..strokeWidth = s * 0.028
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(0, -s * 0.08),
      Offset(0, s * 0.31),
      spinePaint,
    );

    canvas.restore();

    // Red stitched cricket ball tucked cleanly near the lower-right sweet spot.
    final ballCenter = Offset(s * 0.71, s * 0.65);
    final ballRadius = s * 0.175;

    final ballOutlinePaint = Paint()
      ..color = accentColor
      ..style = PaintingStyle.fill;
    canvas.drawCircle(ballCenter, ballRadius + s * 0.032, ballOutlinePaint);

    final ballFillPaint = Paint()
      ..color = ballColor
      ..style = PaintingStyle.fill;
    canvas.drawCircle(ballCenter, ballRadius, ballFillPaint);

    // White angled cricket ball seam.
    canvas.save();
    canvas.translate(ballCenter.dx, ballCenter.dy);
    canvas.rotate(-0.55);

    final seamPaint = Paint()
      ..color = accentColor
      ..strokeWidth = s * 0.025
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    canvas.drawLine(
      Offset(-ballRadius * 0.72, -s * 0.022),
      Offset(ballRadius * 0.72, -s * 0.022),
      seamPaint,
    );
    canvas.drawLine(
      Offset(-ballRadius * 0.72, s * 0.022),
      Offset(ballRadius * 0.72, s * 0.022),
      seamPaint,
    );
    canvas.restore();

    // Glossy ball highlight dot.
    final glossPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.75)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(
      Offset(ballCenter.dx - ballRadius * 0.38, ballCenter.dy - ballRadius * 0.38),
      s * 0.028,
      glossPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _CricketBatBallPainter oldDelegate) =>
      oldDelegate.batColor != batColor ||
      oldDelegate.handleDetailColor != handleDetailColor ||
      oldDelegate.ballColor != ballColor ||
      oldDelegate.accentColor != accentColor;
}

/// Custom "three wickets knocked down" emblem shown when an OTP fails.
class CricketWicketsDownIcon extends StatelessWidget {
  final double size;
  final Color stumpColor;
  final Color bailColor;
  final Color groundColor;

  const CricketWicketsDownIcon({
    super.key,
    required this.size,
    this.stumpColor = Colors.white,
    this.bailColor = const Color(0xFFFFD166),
    this.groundColor = Colors.white,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _CricketWicketsDownPainter(
          stumpColor: stumpColor,
          bailColor: bailColor,
          groundColor: groundColor,
        ),
      ),
    );
  }
}

class _CricketWicketsDownPainter extends CustomPainter {
  final Color stumpColor;
  final Color bailColor;
  final Color groundColor;

  const _CricketWicketsDownPainter({
    required this.stumpColor,
    required this.bailColor,
    required this.groundColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final s = math.min(size.width, size.height);

    // Subtle crease turf line under the fallen stumps.
    final creasePaint = Paint()
      ..color = groundColor.withValues(alpha: 0.42)
      ..strokeWidth = s * 0.042
      ..strokeCap = StrokeCap.round;

    canvas.drawLine(
      Offset(s * 0.14, s * 0.85),
      Offset(s * 0.86, s * 0.85),
      creasePaint,
    );

    // Three knocked-down stumps splayed across the pitch (clean bowled).
    final stumpPaint = Paint()
      ..color = stumpColor
      ..strokeWidth = s * 0.072
      ..strokeCap = StrokeCap.round;

    // 1. Left stump kicked outward left.
    canvas.drawLine(
      Offset(s * 0.37, s * 0.78),
      Offset(s * 0.14, s * 0.50),
      stumpPaint,
    );

    // 2. Middle stump tumbling diagonally backward.
    canvas.drawLine(
      Offset(s * 0.43, s * 0.62),
      Offset(s * 0.73, s * 0.39),
      stumpPaint,
    );

    // 3. Right stump knocked flat on the right.
    canvas.drawLine(
      Offset(s * 0.53, s * 0.79),
      Offset(s * 0.86, s * 0.71),
      stumpPaint,
    );

    // Two gold bails spinning off in the air above the scattered wickets.
    final bailPaint = Paint()
      ..color = bailColor
      ..strokeWidth = s * 0.052
      ..strokeCap = StrokeCap.round;

    canvas.drawLine(
      Offset(s * 0.21, s * 0.31),
      Offset(s * 0.35, s * 0.24),
      bailPaint,
    );
    canvas.drawLine(
      Offset(s * 0.51, s * 0.20),
      Offset(s * 0.65, s * 0.27),
      bailPaint,
    );

    // Tiny impact burst ticks near the top-right to heighten the "clean bowled" motion.
    final burstPaint = Paint()
      ..color = bailColor.withValues(alpha: 0.85)
      ..strokeWidth = s * 0.032
      ..strokeCap = StrokeCap.round;

    canvas.drawLine(
      Offset(s * 0.77, s * 0.20),
      Offset(s * 0.84, s * 0.15),
      burstPaint,
    );
    canvas.drawLine(
      Offset(s * 0.81, s * 0.29),
      Offset(s * 0.89, s * 0.28),
      burstPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _CricketWicketsDownPainter oldDelegate) =>
      oldDelegate.stumpColor != stumpColor ||
      oldDelegate.bailColor != bailColor ||
      oldDelegate.groundColor != groundColor;
}
