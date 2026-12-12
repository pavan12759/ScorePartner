import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:scorepatner/core/theme/app_theme.dart';

/// Frame kinematics for the cricket bat-and-ball typing animation.
class CricketTypingFrame {
  final Offset ballPos;
  final double ballOpacity;
  final double ballRotation;
  final double batAngleRad;
  final Offset impactPos;
  final double impactProgress; // 0..1 while spark burst is visible, 0 otherwise
  final double trailProgress; // 0..1 while outgoing speed lines are visible

  const CricketTypingFrame({
    required this.ballPos,
    required this.ballOpacity,
    required this.ballRotation,
    required this.batAngleRad,
    required this.impactPos,
    required this.impactProgress,
    required this.trailProgress,
  });
}

/// Computes normalized (0..1 space) bat, ball, and impact positions at [t] in [0, 1].
CricketTypingFrame computeCricketTypingFrame(double t) {
  final clamped = t.clamp(0.0, 1.0);
  const impactT = 0.50;
  const impactPoint = Offset(0.49, 0.66);
  const entryPoint = Offset(0.92, 0.40);
  const bouncePoint = Offset(0.68, 0.78);
  const exitPoint = Offset(0.94, 0.28);

  late final Offset ballPos;
  late final double ballOpacity;
  late final double ballRotation;

  if (clamped <= 0.30) {
    // Ball drops in smoothly from right toward a good length bounce
    final p = Curves.easeIn.transform(clamped / 0.30);
    ballPos = Offset.lerp(entryPoint, bouncePoint, p)!;
    ballOpacity = (clamped / 0.08).clamp(0.0, 1.0);
    ballRotation = -clamped * 10.0;
  } else if (clamped <= impactT) {
    // Ball rises off the bounce into the bat's sweet spot
    final p = Curves.easeOut.transform((clamped - 0.30) / (impactT - 0.30));
    ballPos = Offset.lerp(bouncePoint, impactPoint, p)!;
    ballOpacity = 1.0;
    ballRotation = -clamped * 10.0;
  } else if (clamped <= 0.90) {
    // Ball rockets cleanly off the bat toward the upper-right
    final p = Curves.easeOutCubic.transform((clamped - impactT) / (0.90 - impactT));
    ballPos = Offset(
      impactPoint.dx + (exitPoint.dx - impactPoint.dx) * p,
      impactPoint.dy + (exitPoint.dy - impactPoint.dy) * p - math.sin(p * math.pi) * 0.14,
    );
    ballOpacity = clamped > 0.78 ? ((0.90 - clamped) / 0.12).clamp(0.0, 1.0) : 1.0;
    ballRotation = (clamped - impactT) * 18.0;
  } else {
    ballPos = exitPoint;
    ballOpacity = 0.0;
    ballRotation = 0.0;
  }

  // Bat angle (in radians, 0 points +x; positive tilts handle top-left -> toe bottom-right)
  late final double batAngle;
  if (clamped < 0.36) {
    final p = Curves.easeInOut.transform(clamped / 0.36);
    batAngle = 0.34 - 0.12 * p; // Slight backlift (0.34 -> 0.22)
  } else if (clamped <= impactT) {
    final p = Curves.easeInQuad.transform((clamped - 0.36) / (impactT - 0.36));
    batAngle = 0.22 + 0.36 * p; // Crisp downswing to sweet-spot contact (0.22 -> 0.58)
  } else if (clamped <= 0.70) {
    final p = Curves.easeOut.transform((clamped - impactT) / 0.20);
    batAngle = 0.58 - 0.20 * p; // Follow-through lift (0.58 -> 0.38)
  } else {
    final p = Curves.easeInOut.transform((clamped - 0.70) / 0.30);
    batAngle = 0.38 - 0.04 * p; // Smoothly return to start angle (0.38 -> 0.34)
  }

  final double impactProgress = (clamped >= impactT && clamped <= 0.74)
      ? ((clamped - impactT) / 0.24).clamp(0.0, 1.0)
      : 0.0;
  final double trailProgress = (clamped >= impactT && clamped <= 0.84)
      ? ((clamped - impactT) / 0.34).clamp(0.0, 1.0)
      : 0.0;

  return CricketTypingFrame(
    ballPos: ballPos,
    ballOpacity: ballOpacity,
    ballRotation: ballRotation,
    batAngleRad: batAngle,
    impactPos: impactPoint,
    impactProgress: impactProgress,
    trailProgress: trailProgress,
  );
}

/// Compact continuous cricket bat-and-ball typing indicator animation.
class TypingIndicator extends StatefulWidget {
  final double width;
  final double height;
  final Color accentColor;
  final bool animate;

  const TypingIndicator({
    super.key,
    this.width = 92.0,
    this.height = 38.0,
    this.accentColor = AppTheme.primaryOrange,
    this.animate = true,
  });

  @override
  State<TypingIndicator> createState() => _TypingIndicatorState();
}

class _TypingIndicatorState extends State<TypingIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1350),
    );
    if (widget.animate) {
      _controller.repeat();
    } else {
      _controller.value = 0.52;
    }
  }

  @override
  void didUpdateWidget(covariant TypingIndicator oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.animate != oldWidget.animate) {
      if (widget.animate) {
        _controller.repeat();
      } else {
        _controller.stop();
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: widget.width,
          maxHeight: widget.height,
        ),
        child: SizedBox(
          width: widget.width,
          height: widget.height,
          child: ClipRect(
            child: AnimatedBuilder(
              animation: _controller,
              builder: (context, _) {
                return CustomPaint(
                  size: Size(widget.width, widget.height),
                  painter: _CricketBatBallPainter(
                    progress: _controller.value,
                    accentColor: widget.accentColor,
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// Compact ScorePartner-styled bubble that mounts/animates [TypingIndicator]
/// only while another participant is actively typing.
class TypingIndicatorBubble extends StatelessWidget {
  final bool isTyping;

  const TypingIndicatorBubble({super.key, required this.isTyping});

  @override
  Widget build(BuildContext context) {
    if (!isTyping) return const SizedBox.shrink();
    final th = ThemeHelper.of(context);

    return Padding(
      padding: EdgeInsets.only(left: 16.w, bottom: 8.h),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 6.h),
          decoration: BoxDecoration(
            color: th.isDark ? th.containerColor : const Color(0xFFF3F2EE),
            borderRadius: BorderRadius.only(
              topLeft: Radius.circular(20.r),
              topRight: Radius.circular(20.r),
              bottomRight: Radius.circular(20.r),
              bottomLeft: Radius.circular(4.r),
            ),
            border: Border.all(
              color: th.borderColor,
              width: 1,
            ),
          ),
          child: const TypingIndicator(),
        ),
      ),
    );
  }
}

class _CricketBatBallPainter extends CustomPainter {
  final double progress;
  final Color accentColor;

  _CricketBatBallPainter({
    required this.progress,
    required this.accentColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final frame = computeCricketTypingFrame(progress);
    final w = size.width;
    final h = size.height;

    // 1. Subtle ground crease shadow under impact zone
    final shadowPaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.08)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(w * 0.49, h * 0.86),
        width: w * 0.28,
        height: h * 0.10,
      ),
      shadowPaint,
    );

    // 2. Motion speed arcs behind outgoing ball
    if (frame.trailProgress > 0 && frame.trailProgress < 1) {
      final trailAlpha = (1.0 - frame.trailProgress) * 0.65;
      final trailPaint = Paint()
        ..color = accentColor.withValues(alpha: trailAlpha)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..strokeCap = StrokeCap.round;

      final bx = frame.ballPos.dx * w;
      final by = frame.ballPos.dy * h;
      for (int i = -1; i <= 1; i++) {
        final offsetY = i * 3.8;
        final path = Path()
          ..moveTo(bx - 16, by + 6 + offsetY)
          ..quadraticBezierTo(bx - 9, by + 2 + offsetY, bx - 4, by + 1 + offsetY);
        canvas.drawPath(path, trailPaint);
      }
    }

    // 3. Impact spark rays at bat-ball contact
    if (frame.impactProgress > 0 && frame.impactProgress < 1) {
      final sparkAlpha = (1.0 - frame.impactProgress).clamp(0.0, 1.0);
      final ix = frame.impactPos.dx * w;
      final iy = frame.impactPos.dy * h;
      final reach = 4.0 + frame.impactProgress * 9.0;

      // Inner contact flash
      canvas.drawCircle(
        Offset(ix, iy),
        3.5 + frame.impactProgress * 5.0,
        Paint()..color = const Color(0xFFFFB703).withValues(alpha: sparkAlpha * 0.35),
      );

      final sparkAngles = [-2.2, -1.6, -1.0, -0.45, 0.25];
      for (int i = 0; i < sparkAngles.length; i++) {
        final a = sparkAngles[i];
        final inner = 3.0 + frame.impactProgress * 3.0;
        final outer = inner + reach * (i.isEven ? 1.0 : 0.7);
        final rayPaint = Paint()
          ..color = (i.isEven ? accentColor : const Color(0xFFFFB703))
              .withValues(alpha: sparkAlpha)
          ..strokeWidth = i.isEven ? 1.8 : 1.3
          ..strokeCap = StrokeCap.round;
        canvas.drawLine(
          Offset(ix + math.cos(a) * inner, iy + math.sin(a) * inner),
          Offset(ix + math.cos(a) * outer, iy + math.sin(a) * outer),
          rayPaint,
        );
      }
    }

    // 4. Cricket bat pivoted near handle end
    _drawBat(canvas, size, frame.batAngleRad);

    // 5. Red cricket ball with stitched white seam
    if (frame.ballOpacity > 0.01) {
      _drawBall(
        canvas,
        Offset(frame.ballPos.dx * w, frame.ballPos.dy * h),
        math.min(w, h) * 0.145,
        frame.ballRotation,
        frame.ballOpacity,
      );
    }
  }

  void _drawBat(Canvas canvas, Size size, double angleRad) {
    final pivot = Offset(size.width * 0.11, size.height * 0.24);
    final batLen = size.width * 0.43;
    final handleLen = batLen * 0.32;
    final bladeLen = batLen - handleLen;
    final bladeHalfH = math.max(3.6, size.height * 0.125);
    final handleHalfH = bladeHalfH * 0.42;

    canvas.save();
    canvas.translate(pivot.dx, pivot.dy);
    canvas.rotate(angleRad);

    // Handle shaft + ScorePartner orange grip stripes
    final handleRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, -handleHalfH, handleLen + 2, handleHalfH * 2),
      Radius.circular(handleHalfH),
    );
    canvas.drawRRect(handleRect, Paint()..color = const Color(0xFF2B2D33));

    final gripPaint = Paint()..color = accentColor;
    canvas.drawRect(
      Rect.fromLTWH(handleLen * 0.25, -handleHalfH, handleLen * 0.45, handleHalfH * 2),
      gripPaint,
    );
    canvas.drawCircle(
      Offset(0, 0),
      handleHalfH * 1.15,
      Paint()..color = const Color(0xFF1F2024),
    );

    // Willow blade body with warm wood gradient
    final bladeRect = RRect.fromRectAndCorners(
      Rect.fromLTWH(handleLen, -bladeHalfH, bladeLen, bladeHalfH * 2),
      topLeft: Radius.circular(bladeHalfH * 0.45),
      bottomLeft: Radius.circular(bladeHalfH * 0.45),
      topRight: Radius.circular(bladeHalfH * 0.7),
      bottomRight: Radius.circular(bladeHalfH * 0.7),
    );
    final woodPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: const [
          Color(0xFFF6D7A8),
          Color(0xFFE5AE6C),
          Color(0xFFCC8B45),
        ],
      ).createShader(bladeRect.outerRect);
    canvas.drawRRect(bladeRect, woodPaint);

    // Subtle blade border + center spine highlight
    canvas.drawRRect(
      bladeRect,
      Paint()
        ..color = const Color(0xFFB07234)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9,
    );
    canvas.drawLine(
      Offset(handleLen + 3, 0),
      Offset(handleLen + bladeLen - 3, 0),
      Paint()
        ..color = const Color(0xFFFFE8C4).withValues(alpha: 0.7)
        ..strokeWidth = 1.1,
    );

    canvas.restore();
  }

  void _drawBall(
    Canvas canvas,
    Offset center,
    double radius,
    double rotation,
    double opacity,
  ) {
    final sphereRect = Rect.fromCircle(center: center, radius: radius);
    final ballPaint = Paint()
      ..shader = RadialGradient(
        center: const Alignment(-0.35, -0.35),
        radius: 0.95,
        colors: [
          const Color(0xFFEF5350).withValues(alpha: opacity),
          const Color(0xFFC62828).withValues(alpha: opacity),
          const Color(0xFF7F0000).withValues(alpha: opacity),
        ],
      ).createShader(sphereRect);
    canvas.drawCircle(center, radius, ballPaint);

    // Crisp white stitched seam rotated with ball travel
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(rotation);
    final seamPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.92 * opacity)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..strokeCap = StrokeCap.round;
    final seamPath = Path()
      ..moveTo(-radius * 0.65, -radius * 0.35)
      ..quadraticBezierTo(0, radius * 0.15, radius * 0.65, -radius * 0.35);
    canvas.drawPath(seamPath, seamPaint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _CricketBatBallPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.accentColor != accentColor;
  }
}
