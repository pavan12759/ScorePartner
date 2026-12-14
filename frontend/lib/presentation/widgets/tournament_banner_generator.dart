import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';

/// Selectable cricket artwork scene rendered in AI-generated banners.
enum TournamentBannerScene {
  wicketsBatBall('Bat & Wickets', Icons.sports_cricket_rounded),
  batterHitting('Batter Hitting', Icons.flash_on_rounded),
  bowlerBowling('Bowler Bowling', Icons.speed_rounded);

  final String label;
  final IconData icon;
  const TournamentBannerScene(this.label, this.icon);
}

/// Visual style preset for AI-generated tournament backgrounds.
class TournamentBannerStyle {
  final String id;
  final String label;
  final List<Color> gradient;
  final Color accent;
  final Color secondaryAccent;
  final String tagline;

  const TournamentBannerStyle({
    required this.id,
    required this.label,
    required this.gradient,
    required this.accent,
    required this.secondaryAccent,
    required this.tagline,
  });
}

/// Renders bespoke 800x400 tournament backgrounds incorporating the tournament name,
/// location, floodlight stadium atmosphere, and cricket bat, ball & wickets artwork.
class TournamentBannerGenerator {
  static const List<TournamentBannerStyle> styles = [
    TournamentBannerStyle(
      id: 'floodlights',
      label: 'Stadium Floodlights',
      gradient: [Color(0xFF0F172A), Color(0xFF1E293B), Color(0xFF3A1C0F)],
      accent: Color(0xFFFF7A2F),
      secondaryAccent: Color(0xFFFFD166),
      tagline: 'UNDER THE LIGHTS',
    ),
    TournamentBannerStyle(
      id: 'neon_turf',
      label: 'Neon Turf Night',
      gradient: [Color(0xFF071B1E), Color(0xFF0D2F2C), Color(0xFF134E4A)],
      accent: Color(0xFF00E58B),
      secondaryAccent: Color(0xFF38BDF8),
      tagline: 'GAME ON PITCH',
    ),
    TournamentBannerStyle(
      id: 'royal_gold',
      label: 'Royal Gold Cup',
      gradient: [Color(0xFF1B102E), Color(0xFF2D164D), Color(0xFF3D2412)],
      accent: Color(0xFFFFB703),
      secondaryAccent: Color(0xFFFF8800),
      tagline: 'CHAMPIONSHIP SERIES',
    ),
    TournamentBannerStyle(
      id: 'blaze_strike',
      label: 'Blaze Strike',
      gradient: [Color(0xFF210B14), Color(0xFF4A1023), Color(0xFF7C2D12)],
      accent: Color(0xFFFF3B5C),
      secondaryAccent: Color(0xFFFF9F1C),
      tagline: 'HIGH VOLTAGE CLASH',
    ),
    TournamentBannerStyle(
      id: 'electric_arena',
      label: 'Electric Arena',
      gradient: [Color(0xFF0A1931), Color(0xFF183A6E), Color(0xFF0F4C75)],
      accent: Color(0xFF38BDF8),
      secondaryAccent: Color(0xFFFFD166),
      tagline: 'PREMIER EDITION',
    ),
  ];

  /// Picks a tailored style from tournament name & location keywords (or stable hash).
  static TournamentBannerStyle pickSmartStyle(
    String tournamentName,
    String location, {
    int variation = 0,
  }) {
    final text = '$tournamentName $location'.toLowerCase();
    int baseIndex;

    if (text.contains('night') ||
        text.contains('flood') ||
        text.contains('box') ||
        text.contains('turf') ||
        text.contains('neon')) {
      baseIndex = 1; // Neon Turf Night
    } else if (text.contains('gold') ||
        text.contains('royal') ||
        text.contains('king') ||
        text.contains('trophy') ||
        text.contains('champions')) {
      baseIndex = 2; // Royal Gold Cup
    } else if (text.contains('fire') ||
        text.contains('thunder') ||
        text.contains('smash') ||
        text.contains('blaze') ||
        text.contains('storm')) {
      baseIndex = 3; // Blaze Strike
    } else if (text.contains('premier') ||
        text.contains('league') ||
        text.contains('super') ||
        text.contains('city')) {
      baseIndex = 4; // Electric Arena
    } else {
      final hash = text.codeUnits.fold<int>(0, (acc, c) => acc + c);
      baseIndex = hash % styles.length;
    }

    return styles[(baseIndex + variation) % styles.length];
  }

  /// Picks an artwork scene from keywords or cycles cleanly on variation.
  static TournamentBannerScene pickSmartScene(
    String tournamentName,
    String location, {
    int variation = 0,
  }) {
    final text = '$tournamentName $location'.toLowerCase();
    int baseIndex;
    if (text.contains('hit') ||
        text.contains('six') ||
        text.contains('blast') ||
        text.contains('smash') ||
        text.contains('super')) {
      baseIndex = 1; // batterHitting
    } else if (text.contains('pace') ||
        text.contains('speed') ||
        text.contains('bowl') ||
        text.contains('strike')) {
      baseIndex = 2; // bowlerBowling
    } else {
      final hash = text.codeUnits.fold<int>(0, (acc, c) => acc + c);
      baseIndex = hash % TournamentBannerScene.values.length;
    }
    return TournamentBannerScene
        .values[(baseIndex + variation) % TournamentBannerScene.values.length];
  }

  /// Renders the AI-styled banner directly to crisp 800x400 PNG bytes.
  static Future<Uint8List> renderBannerToBytes({
    required String tournamentName,
    required String location,
    required TournamentBannerStyle style,
    TournamentBannerScene scene = TournamentBannerScene.wicketsBatBall,
    int seed = 0,
    int width = 800,
    int height = 400,
  }) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final size = Size(width.toDouble(), height.toDouble());

    final painter = TournamentBannerPainter(
      tournamentName: tournamentName,
      location: location,
      style: style,
      scene: scene,
      seed: seed,
    );
    painter.paint(canvas, size);

    final picture = recorder.endRecording();
    final image = await picture.toImage(width, height);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    return byteData?.buffer.asUint8List() ?? Uint8List(0);
  }
}

/// Live vector preview widget backed by the exact same painter as PNG export.
class TournamentBannerPreview extends StatelessWidget {
  final String tournamentName;
  final String location;
  final TournamentBannerStyle style;
  final TournamentBannerScene scene;
  final int seed;

  const TournamentBannerPreview({
    super.key,
    required this.tournamentName,
    required this.location,
    required this.style,
    this.scene = TournamentBannerScene.wicketsBatBall,
    this.seed = 0,
  });

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 2.0,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: CustomPaint(
          painter: TournamentBannerPainter(
            tournamentName: tournamentName,
            location: location,
            style: style,
            scene: scene,
            seed: seed,
          ),
        ),
      ),
    );
  }
}

class TournamentBannerPainter extends CustomPainter {
  final String tournamentName;
  final String location;
  final TournamentBannerStyle style;
  final TournamentBannerScene scene;
  final int seed;

  const TournamentBannerPainter({
    required this.tournamentName,
    required this.location,
    required this.style,
    this.scene = TournamentBannerScene.wicketsBatBall,
    this.seed = 0,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final rect = Rect.fromLTWH(0, 0, w, h);

    // 1. Rich multi-stop stadium backdrop
    final bgPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: style.gradient,
      ).createShader(rect);
    canvas.drawRect(rect, bgPaint);

    // 2. Sweeping floodlight beams (shifted subtly by variation seed)
    final beamShift = ((seed % 5) - 2) * 0.03 * w;
    _drawFloodlightBeam(
      canvas,
      origin: Offset(w * 0.28 + beamShift, -h * 0.06),
      bottomLeft: Offset(w * 0.06, h),
      bottomRight: Offset(w * 0.56, h),
      color: style.secondaryAccent.withValues(alpha: 0.11),
    );
    _drawFloodlightBeam(
      canvas,
      origin: Offset(w * 0.84 - beamShift, -h * 0.06),
      bottomLeft: Offset(w * 0.48, h),
      bottomRight: Offset(w * 1.02, h),
      color: style.accent.withValues(alpha: 0.16),
    );

    // Subtle stadium floodlight clusters at top edge
    final lightGlowPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          Colors.white.withValues(alpha: 0.28),
          style.secondaryAccent.withValues(alpha: 0.08),
          Colors.transparent,
        ],
      ).createShader(Rect.fromCircle(
        center: Offset(w * 0.84 - beamShift, h * 0.04),
        radius: h * 0.34,
      ));
    canvas.drawCircle(
      Offset(w * 0.84 - beamShift, h * 0.04),
      h * 0.34,
      lightGlowPaint,
    );

    // 3. Diagonal sports graphic stripes + boundary arc on pitch floor
    final stripePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.03)
      ..strokeWidth = w * 0.025;
    for (int i = -1; i < 6; i++) {
      final startX = w * (0.08 + i * 0.18);
      canvas.drawLine(
        Offset(startX, h),
        Offset(startX + h * 0.45, h * 0.35),
        stripePaint,
      );
    }

    // Mowed outfield grass strip & 30-yard glowing circle arc
    final pitchFloorPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Colors.transparent,
          Colors.black.withValues(alpha: 0.32),
        ],
      ).createShader(Rect.fromLTWH(0, h * 0.65, w, h * 0.35));
    canvas.drawRect(Rect.fromLTWH(0, h * 0.65, w, h * 0.35), pitchFloorPaint);

    final boundaryArcPaint = Paint()
      ..color = style.accent.withValues(alpha: 0.24)
      ..style = PaintingStyle.stroke
      ..strokeWidth = h * 0.008;
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(w * 0.74, h * 0.86),
        width: w * 0.66,
        height: h * 0.30,
      ),
      boundaryArcPaint,
    );

    // 4. Giant faint tournament watermark across upper backdrop
    final cleanName = tournamentName.trim().isNotEmpty
        ? tournamentName.trim()
        : 'CRICKET CUP';
    final cleanLocation =
        location.trim().isNotEmpty ? location.trim() : 'STADIUM GROUND';

    final watermarkPainter = TextPainter(
      text: TextSpan(
        text: cleanName.toUpperCase(),
        style: TextStyle(
          color: Colors.white.withValues(alpha: 0.055),
          fontSize: h * 0.22,
          fontWeight: FontWeight.w900,
          letterSpacing: w * 0.008,
        ),
      ),
      maxLines: 1,
      ellipsis: '...',
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: w * 0.94);
    watermarkPainter.paint(canvas, Offset(w * 0.04, h * 0.06));

    // 5. Right-side hero aura & cricket emblem backdrop
    final emblemCenter = Offset(w * 0.75, h * 0.62);
    final auraPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          style.accent.withValues(alpha: 0.38),
          style.secondaryAccent.withValues(alpha: 0.12),
          Colors.transparent,
        ],
      ).createShader(Rect.fromCircle(center: emblemCenter, radius: h * 0.40));
    canvas.drawCircle(emblemCenter, h * 0.40, auraPaint);

    final crestRingPaint = Paint()
      ..color = style.secondaryAccent.withValues(alpha: 0.22)
      ..style = PaintingStyle.stroke
      ..strokeWidth = h * 0.007;
    canvas.drawCircle(emblemCenter, h * 0.28, crestRingPaint);

    // 6. Tournament Name + Location stadium badge on the right above the stumps
    _drawBannerTitleAndLocation(canvas, w, h, cleanName, cleanLocation);

    // 7. Crisp selected cricket artwork scene on the right stadium pitch
    switch (scene) {
      case TournamentBannerScene.wicketsBatBall:
        _drawWicketsBatAndBall(canvas, w, h);
        break;
      case TournamentBannerScene.batterHitting:
        _drawBatterHittingScene(canvas, w, h);
        break;
      case TournamentBannerScene.bowlerBowling:
        _drawBowlerBowlingScene(canvas, w, h);
        break;
    }

    // 8. Decorative bokeh sparks matching seed
    final sparkPaint = Paint()..style = PaintingStyle.fill;
    final sparkPoints = [
      Offset(w * 0.48, h * (0.24 + (seed % 3) * 0.04)),
      Offset(w * 0.55, h * (0.76 - (seed % 2) * 0.06)),
      Offset(w * 0.91, h * (0.34 + (seed % 4) * 0.03)),
      Offset(w * 0.62, h * 0.30),
      Offset(w * 0.89, h * 0.74),
    ];
    for (int i = 0; i < sparkPoints.length; i++) {
      sparkPaint.color = (i.isEven ? style.secondaryAccent : style.accent)
          .withValues(alpha: 0.55);
      canvas.drawCircle(sparkPoints[i], h * (0.009 + (i % 2) * 0.006), sparkPaint);
    }
  }

  void _drawFloodlightBeam(
    Canvas canvas, {
    required Offset origin,
    required Offset bottomLeft,
    required Offset bottomRight,
    required Color color,
  }) {
    final path = Path()
      ..moveTo(origin.dx, origin.dy)
      ..lineTo(bottomLeft.dx, bottomLeft.dy)
      ..lineTo(bottomRight.dx, bottomRight.dy)
      ..close();

    final paint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [color, color.withValues(alpha: 0.0)],
      ).createShader(Rect.fromPoints(origin, bottomRight));

    canvas.drawPath(path, paint);
  }

  void _drawBannerTitleAndLocation(
    Canvas canvas,
    double w,
    double h,
    String name,
    String loc,
  ) {
    // Frame the Tournament Name & Location cleanly on the upper-right stadium zone
    // right above the bat, ball & wickets so it showcases clearly in previews without
    // colliding with the left-aligned overlay text in TournamentDetailsScreen.
    final double rightEdge = w * 0.945;
    final double maxTextW = w * 0.44;

    final tagPainter = TextPainter(
      text: TextSpan(
        text: '✦ ${style.tagline}',
        style: TextStyle(
          color: style.secondaryAccent.withValues(alpha: 0.92),
          fontSize: h * 0.038,
          fontWeight: FontWeight.w900,
          letterSpacing: w * 0.0025,
        ),
      ),
      textAlign: TextAlign.right,
      maxLines: 1,
      ellipsis: '...',
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: maxTextW);
    tagPainter.paint(canvas, Offset(rightEdge - tagPainter.width, h * 0.165));

    final titlePainter = TextPainter(
      text: TextSpan(
        text: name.toUpperCase(),
        style: TextStyle(
          color: Colors.white.withValues(alpha: 0.94),
          fontSize: h * 0.072,
          fontWeight: FontWeight.w900,
          height: 1.06,
          shadows: [
            Shadow(
              color: Colors.black.withValues(alpha: 0.55),
              blurRadius: h * 0.028,
              offset: Offset(0, h * 0.008),
            ),
          ],
        ),
      ),
      textAlign: TextAlign.right,
      maxLines: 1,
      ellipsis: '...',
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: maxTextW);
    titlePainter.paint(
      canvas,
      Offset(rightEdge - titlePainter.width, h * 0.215),
    );

    final locPainter = TextPainter(
      text: TextSpan(
        text: loc.toUpperCase(),
        style: TextStyle(
          color: style.secondaryAccent.withValues(alpha: 0.95),
          fontSize: h * 0.040,
          fontWeight: FontWeight.w800,
          letterSpacing: w * 0.0018,
        ),
      ),
      textAlign: TextAlign.right,
      maxLines: 1,
      ellipsis: '...',
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: maxTextW - w * 0.04);
    final locLeft = rightEdge - locPainter.width;
    final pinCenter = Offset(locLeft - w * 0.018, h * 0.324);
    final pinPaint = Paint()
      ..color = style.accent
      ..style = PaintingStyle.fill;
    canvas.drawCircle(pinCenter, h * 0.014, pinPaint);
    canvas.drawCircle(
      pinCenter,
      h * 0.0055,
      Paint()..color = Colors.white,
    );
    locPainter.paint(canvas, Offset(locLeft, h * 0.302));
  }

  void _drawStumps(
    Canvas canvas,
    double w,
    double h, {
    required double centerX,
    required double spacing,
    required double topY,
    required double creaseY,
    required double strokeWidth,
  }) {
    final shadowPaint = Paint()..color = Colors.black.withValues(alpha: 0.40);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(centerX, creaseY + h * 0.014),
        width: spacing * 5.0,
        height: h * 0.042,
      ),
      shadowPaint,
    );

    final creasePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.55)
      ..strokeWidth = h * 0.009
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(centerX - spacing * 3.0, creaseY),
      Offset(centerX + spacing * 3.0, creaseY),
      creasePaint,
    );

    final List<double> xs = [centerX - spacing, centerX, centerX + spacing];
    final stumpPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: [Color(0xFFFFF8E8), Color(0xFFE9C992), Color(0xFFCFA260)],
      ).createShader(
          Rect.fromLTWH(xs.first, topY, spacing * 2.2, creaseY - topY))
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    final collarPaint = Paint()
      ..color = style.accent
      ..strokeWidth = strokeWidth * 1.05
      ..strokeCap = StrokeCap.butt;

    final double stumpLen = creaseY - topY;
    for (final x in xs) {
      canvas.drawLine(Offset(x, topY), Offset(x, creaseY), stumpPaint);
      canvas.drawLine(
        Offset(x, topY + stumpLen * 0.11),
        Offset(x, topY + stumpLen * 0.20),
        collarPaint,
      );
      canvas.drawLine(
        Offset(x, creaseY - stumpLen * 0.16),
        Offset(x, creaseY - stumpLen * 0.07),
        collarPaint,
      );
    }

    final bailPaint = Paint()
      ..color = style.secondaryAccent
      ..strokeWidth = strokeWidth * 0.72
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(xs[0] - strokeWidth * 0.2, topY - h * 0.005),
      Offset(xs[1] - strokeWidth * 0.2, topY - h * 0.011),
      bailPaint,
    );
    canvas.drawLine(
      Offset(xs[1] + strokeWidth * 0.2, topY - h * 0.011),
      Offset(xs[2] + strokeWidth * 0.2, topY - h * 0.005),
      bailPaint,
    );
  }

  void _drawCricketBall(
    Canvas canvas,
    Offset center,
    double radius,
    double h, {
    bool showMotionTrails = true,
    double trailSign = 1.0,
  }) {
    if (showMotionTrails) {
      final trailPaint = Paint()
        ..strokeCap = StrokeCap.round
        ..strokeWidth = radius * 0.24;
      trailPaint.color = style.secondaryAccent.withValues(alpha: 0.52);
      canvas.drawLine(
        Offset(center.dx - trailSign * radius * 2.2, center.dy - radius * 0.55),
        Offset(center.dx - trailSign * radius * 1.1, center.dy - radius * 0.30),
        trailPaint,
      );
      trailPaint.color = style.accent.withValues(alpha: 0.45);
      canvas.drawLine(
        Offset(center.dx - trailSign * radius * 1.9, center.dy + radius * 0.28),
        Offset(center.dx - trailSign * radius * 1.15, center.dy + radius * 0.16),
        trailPaint,
      );
    }

    canvas.drawCircle(
      center,
      radius + radius * 0.08,
      Paint()..color = Colors.white.withValues(alpha: 0.88),
    );

    final ballPaint = Paint()
      ..shader = const RadialGradient(
        center: Alignment(-0.35, -0.35),
        radius: 0.9,
        colors: [
          Color(0xFFFF5E78),
          Color(0xFFE11D48),
          Color(0xFF881337),
        ],
      ).createShader(Rect.fromCircle(center: center, radius: radius));
    canvas.drawCircle(center, radius, ballPaint);

    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(-0.55);
    final seamPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.92)
      ..strokeWidth = radius * 0.14
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(-radius * 0.76, -radius * 0.14),
      Offset(radius * 0.76, -radius * 0.14),
      seamPaint,
    );
    canvas.drawLine(
      Offset(-radius * 0.76, radius * 0.14),
      Offset(radius * 0.76, radius * 0.14),
      seamPaint,
    );
    canvas.restore();

    canvas.drawCircle(
      Offset(center.dx - radius * 0.36, center.dy - radius * 0.38),
      radius * 0.16,
      Paint()..color = Colors.white.withValues(alpha: 0.78),
    );
  }

  void _drawWicketsBatAndBall(Canvas canvas, double w, double h) {
    final double creaseY = h * 0.84;
    final double stumpTopY = h * 0.40;
    final double stumpStroke = w * 0.015;

    _drawStumps(
      canvas,
      w,
      h,
      centerX: w * 0.745,
      spacing: w * 0.045,
      topY: stumpTopY,
      creaseY: creaseY,
      strokeWidth: stumpStroke,
    );

    // Angled Cricket Bat leaning beside & slightly ahead of the stumps
    canvas.save();
    canvas.translate(w * 0.645, h * 0.60);
    canvas.rotate(-0.46);

    // Subtle rim glow behind bat
    final batGlowPaint = Paint()
      ..color = style.accent.withValues(alpha: 0.35)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, h * 0.025);
    final bladeRectPath = Path()
      ..moveTo(-w * 0.013, -h * 0.09)
      ..lineTo(-w * 0.038, -h * 0.01)
      ..lineTo(-w * 0.038, h * 0.24)
      ..quadraticBezierTo(-w * 0.038, h * 0.29, 0, h * 0.29)
      ..quadraticBezierTo(w * 0.038, h * 0.29, w * 0.038, h * 0.24)
      ..lineTo(w * 0.038, -h * 0.01)
      ..lineTo(w * 0.013, -h * 0.09)
      ..close();
    canvas.drawPath(bladeRectPath, batGlowPaint);

    // Bat handle with rubber grip rings
    final handlePaint = Paint()
      ..color = const Color(0xFF1F2937)
      ..style = PaintingStyle.fill;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(-w * 0.012, -h * 0.27, w * 0.012, -h * 0.085),
        Radius.circular(w * 0.007),
      ),
      handlePaint,
    );

    final gripBandPaint = Paint()
      ..color = style.accent
      ..strokeWidth = h * 0.016
      ..strokeCap = StrokeCap.round;
    for (int i = 0; i < 3; i++) {
      final gy = -h * (0.24 - i * 0.045);
      canvas.drawLine(Offset(-w * 0.012, gy), Offset(w * 0.012, gy), gripBandPaint);
    }

    // English willow bat face (bright left bevel + shaded right bevel)
    final bladeLeftPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: [Color(0xFFFFF8EC), Color(0xFFF3DEC0), Color(0xFFD6AF7A)],
      ).createShader(Rect.fromLTRB(-w * 0.04, -h * 0.09, w * 0.04, h * 0.29));
    canvas.drawPath(bladeRectPath, bladeLeftPaint);

    // Center bat spine ridge & sticker stripe
    final spinePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.72)
      ..strokeWidth = w * 0.004
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(0, -h * 0.02), Offset(0, h * 0.23), spinePaint);

    final stickerPaint = Paint()..color = style.accent;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(-w * 0.024, h * 0.03, w * 0.024, h * 0.085),
        Radius.circular(w * 0.004),
      ),
      stickerPaint,
    );

    canvas.restore();

    _drawCricketBall(
      canvas,
      Offset(w * 0.85, h * 0.66),
      h * 0.118,
      h,
    );
  }

  void _drawBatterHittingScene(Canvas canvas, double w, double h) {
    final double creaseY = h * 0.86;

    // 1. Background wickets on the right pitch
    _drawStumps(
      canvas,
      w,
      h,
      centerX: w * 0.86,
      spacing: w * 0.026,
      topY: h * 0.56,
      creaseY: creaseY,
      strokeWidth: w * 0.009,
    );

    // Ground shadow under batter's stance
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(w * 0.68, creaseY + h * 0.012),
        width: w * 0.18,
        height: h * 0.045,
      ),
      Paint()..color = Colors.black.withValues(alpha: 0.42),
    );

    final bodyPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.94)
      ..style = PaintingStyle.fill;
    final limbPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.94)
      ..strokeWidth = w * 0.024
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    final padPaint = Paint()
      ..color = const Color(0xFFE2E8F0)
      ..strokeWidth = w * 0.030
      ..strokeCap = StrokeCap.round;
    final padTrimPaint = Paint()
      ..color = style.accent
      ..strokeWidth = w * 0.008
      ..strokeCap = StrokeCap.round;

    // 2. Dynamic athletic stride legs with batting pads
    // Front leg stepping toward pitch
    canvas.drawLine(Offset(w * 0.66, h * 0.66), Offset(w * 0.62, h * 0.76), limbPaint);
    canvas.drawLine(Offset(w * 0.62, h * 0.76), Offset(w * 0.60, creaseY - h * 0.01), padPaint);
    canvas.drawLine(Offset(w * 0.614, h * 0.77), Offset(w * 0.594, creaseY - h * 0.02), padTrimPaint);

    // Back leg bent firmly at crease
    canvas.drawLine(Offset(w * 0.70, h * 0.66), Offset(w * 0.735, h * 0.75), limbPaint);
    canvas.drawLine(Offset(w * 0.735, h * 0.75), Offset(w * 0.745, creaseY - h * 0.01), padPaint);
    canvas.drawLine(Offset(w * 0.742, h * 0.76), Offset(w * 0.752, creaseY - h * 0.02), padTrimPaint);

    // 3. Leaning athletic torso (jersey silhouette + diagonal accent stripe)
    final torsoPath = Path()
      ..moveTo(w * 0.65, h * 0.50)
      ..lineTo(w * 0.715, h * 0.51)
      ..lineTo(w * 0.71, h * 0.67)
      ..lineTo(w * 0.645, h * 0.67)
      ..close();
    canvas.drawPath(torsoPath, bodyPaint);

    final jerseyStripe = Paint()
      ..color = style.accent
      ..strokeWidth = w * 0.012
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(w * 0.655, h * 0.54), Offset(w * 0.705, h * 0.63), jerseyStripe);

    // 4. Cricket helmet + peaked visor & face grill
    final headCenter = Offset(w * 0.68, h * 0.445);
    canvas.drawOval(
      Rect.fromCenter(center: headCenter, width: w * 0.046, height: h * 0.088),
      bodyPaint,
    );
    canvas.drawArc(
      Rect.fromCenter(center: headCenter, width: w * 0.052, height: h * 0.095),
      -math.pi * 0.9,
      math.pi * 0.7,
      false,
      Paint()
        ..color = style.accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.006
        ..strokeCap = StrokeCap.round,
    );
    // Helmet peak & grill facing shot direction
    canvas.drawLine(
      Offset(w * 0.662, h * 0.435),
      Offset(w * 0.636, h * 0.442),
      Paint()
        ..color = style.secondaryAccent
        ..strokeWidth = h * 0.014
        ..strokeCap = StrokeCap.round,
    );

    // 5. Follow-through arms gripping bat handle + high lofted swing swoosh
    final handlePos = Offset(w * 0.618, h * 0.485);
    canvas.drawLine(
      Offset(w * 0.662, h * 0.525),
      handlePos,
      Paint()
        ..color = Colors.white
        ..strokeWidth = w * 0.017
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawLine(
      Offset(w * 0.705, h * 0.535),
      Offset(w * 0.635, h * 0.500),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.9)
        ..strokeWidth = w * 0.016
        ..strokeCap = StrokeCap.round,
    );

    // Glowing swing arc swoosh behind bat follow-through
    final swooshPaint = Paint()
      ..shader = LinearGradient(
        colors: [
          style.secondaryAccent.withValues(alpha: 0.0),
          style.secondaryAccent.withValues(alpha: 0.85),
          style.accent.withValues(alpha: 0.9),
        ],
      ).createShader(Rect.fromLTWH(w * 0.48, h * 0.38, w * 0.22, h * 0.30))
      ..style = PaintingStyle.stroke
      ..strokeWidth = h * 0.018
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      Rect.fromCenter(center: Offset(w * 0.64, h * 0.58), width: w * 0.25, height: h * 0.42),
      math.pi * 0.85,
      math.pi * 0.62,
      false,
      swooshPaint,
    );

    // Swung cricket bat sweeping up from hands
    canvas.save();
    canvas.translate(handlePos.dx, handlePos.dy);
    canvas.rotate(-1.05);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(-w * 0.008, -h * 0.10, w * 0.008, 0),
        Radius.circular(w * 0.004),
      ),
      Paint()..color = style.accent,
    );
    final batBlade = Path()
      ..moveTo(-w * 0.008, -h * 0.095)
      ..lineTo(-w * 0.025, -h * 0.145)
      ..lineTo(-w * 0.025, -h * 0.355)
      ..quadraticBezierTo(0, -h * 0.385, w * 0.025, -h * 0.355)
      ..lineTo(w * 0.025, -h * 0.145)
      ..lineTo(w * 0.008, -h * 0.095)
      ..close();
    canvas.drawPath(
      batBlade,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFFFFF8EC), Color(0xFFE7C28D)],
        ).createShader(Rect.fromLTRB(-w * 0.03, -h * 0.39, w * 0.03, -h * 0.09)),
    );
    canvas.restore();

    // 6. Impact spark + soaring cricket ball arcing into the night sky
    final impactCenter = Offset(w * 0.535, h * 0.425);
    final burstPaint = Paint()
      ..color = style.secondaryAccent.withValues(alpha: 0.9)
      ..strokeWidth = h * 0.010
      ..strokeCap = StrokeCap.round;
    for (int i = 0; i < 6; i++) {
      final a = (math.pi * 2 / 6) * i + 0.25;
      canvas.drawLine(
        Offset(impactCenter.dx + math.cos(a) * h * 0.02, impactCenter.dy + math.sin(a) * h * 0.02),
        Offset(impactCenter.dx + math.cos(a) * h * 0.055, impactCenter.dy + math.sin(a) * h * 0.055),
        burstPaint,
      );
    }

    // Blazing sixer trajectory curve from impact to rising crimson ball
    final flightBall = Offset(w * 0.89, h * 0.44);
    final trailPath = Path()
      ..moveTo(impactCenter.dx, impactCenter.dy)
      ..quadraticBezierTo(w * 0.72, h * 0.33, flightBall.dx, flightBall.dy);
    canvas.drawPath(
      trailPath,
      Paint()
        ..color = style.secondaryAccent.withValues(alpha: 0.55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = h * 0.012
        ..strokeCap = StrokeCap.round,
    );

    _drawCricketBall(
      canvas,
      flightBall,
      h * 0.088,
      h,
      showMotionTrails: true,
    );
  }

  void _drawBowlerBowlingScene(Canvas canvas, double w, double h) {
    final double creaseY = h * 0.86;

    // 1. Target wickets standing on far right
    _drawStumps(
      canvas,
      w,
      h,
      centerX: w * 0.88,
      spacing: w * 0.028,
      topY: h * 0.51,
      creaseY: creaseY,
      strokeWidth: w * 0.011,
    );

    // Shadow under bowler stride
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(w * 0.64, creaseY + h * 0.012),
        width: w * 0.20,
        height: h * 0.045,
      ),
      Paint()..color = Colors.black.withValues(alpha: 0.42),
    );

    final bodyPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.94)
      ..style = PaintingStyle.fill;
    final legPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.94)
      ..strokeWidth = w * 0.022
      ..strokeCap = StrokeCap.round;

    // 2. Bowling stride legs (bracing front leg + driving back knee)
    canvas.drawLine(Offset(w * 0.63, h * 0.65), Offset(w * 0.675, h * 0.755), legPaint);
    canvas.drawLine(Offset(w * 0.675, h * 0.755), Offset(w * 0.715, creaseY - h * 0.01), legPaint);
    canvas.drawLine(Offset(w * 0.61, h * 0.65), Offset(w * 0.575, h * 0.745), legPaint);
    canvas.drawLine(Offset(w * 0.575, h * 0.745), Offset(w * 0.555, creaseY - h * 0.01), legPaint);

    // 3. Athletic leaning forward bowler torso
    final torsoPath = Path()
      ..moveTo(w * 0.60, h * 0.49)
      ..lineTo(w * 0.665, h * 0.505)
      ..lineTo(w * 0.65, h * 0.665)
      ..lineTo(w * 0.59, h * 0.66)
      ..close();
    canvas.drawPath(torsoPath, bodyPaint);

    // Diagonal jersey accent stripe
    canvas.drawLine(
      Offset(w * 0.605, h * 0.53),
      Offset(w * 0.645, h * 0.625),
      Paint()
        ..color = style.accent
        ..strokeWidth = w * 0.011
        ..strokeCap = StrokeCap.round,
    );

    // 4. Bowler head looking fiercely toward stumps
    canvas.drawCircle(Offset(w * 0.645, h * 0.435), h * 0.044, bodyPaint);
    // Athletic headband/collar highlight
    canvas.drawLine(
      Offset(w * 0.635, h * 0.42),
      Offset(w * 0.672, h * 0.422),
      Paint()
        ..color = style.accent
        ..strokeWidth = h * 0.014
        ..strokeCap = StrokeCap.round,
    );

    // 5. Bracing non-bowling left arm + soaring overhead bowling release arm
    final armPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.94)
      ..strokeWidth = w * 0.015
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(w * 0.655, h * 0.525), Offset(w * 0.695, h * 0.61), armPaint);

    final releasePoint = Offset(w * 0.665, h * 0.365);
    canvas.drawLine(Offset(w * 0.612, h * 0.495), releasePoint, armPaint);

    // High-arm wheel arc around shoulder to convey fast bowling momentum
    canvas.drawArc(
      Rect.fromCenter(center: Offset(w * 0.62, h * 0.49), width: w * 0.14, height: h * 0.28),
      -math.pi * 0.95,
      math.pi * 0.68,
      false,
      Paint()
        ..color = style.secondaryAccent.withValues(alpha: 0.65)
        ..style = PaintingStyle.stroke
        ..strokeWidth = h * 0.014
        ..strokeCap = StrokeCap.round,
    );

    // 6. Delivery speed path straight toward the wickets
    final speedBallPos = Offset(w * 0.77, h * 0.525);
    final deliveryPath = Path()
      ..moveTo(releasePoint.dx, releasePoint.dy)
      ..quadraticBezierTo(w * 0.72, h * 0.40, speedBallPos.dx, speedBallPos.dy);
    canvas.drawPath(
      deliveryPath,
      Paint()
        ..color = style.secondaryAccent.withValues(alpha: 0.70)
        ..style = PaintingStyle.stroke
        ..strokeWidth = h * 0.013
        ..strokeCap = StrokeCap.round,
    );
    // Target path continuation to stumps
    canvas.drawLine(
      speedBallPos,
      Offset(w * 0.855, h * 0.635),
      Paint()
        ..color = style.accent.withValues(alpha: 0.45)
        ..strokeWidth = h * 0.010
        ..strokeCap = StrokeCap.round,
    );

    _drawCricketBall(
      canvas,
      speedBallPos,
      h * 0.095,
      h,
      showMotionTrails: true,
    );
  }

  @override
  bool shouldRepaint(covariant TournamentBannerPainter oldDelegate) =>
      oldDelegate.tournamentName != tournamentName ||
      oldDelegate.location != location ||
      oldDelegate.style.id != style.id ||
      oldDelegate.scene != scene ||
      oldDelegate.seed != seed;
}
