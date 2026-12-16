import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:gal/gal.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:scorepatner/data/models/team_model.dart';

/// Visual style presets mimicking ChatGPT viral sports & collectible posters.
enum PerformerPosterStyle {
  magazine(
    id: 'magazine',
    label: 'Magazine Cover',
    subtitle: 'Bold editorial sports hero',
    gradient: [Color(0xFF0B1120), Color(0xFF172554), Color(0xFF7C2D12)],
    accent: Color(0xFFFF6B2B),
    secondary: Color(0xFFFFD166),
    badgeBg: Color(0xFFFF6B2B),
    watermark: 'HERO',
  ),
  collectible3d(
    id: 'collectible_3d',
    label: '3D Action Card',
    subtitle: 'Glossy collectible glow',
    gradient: [Color(0xFF090D16), Color(0xFF102A43), Color(0xFF0F3D3E)],
    accent: Color(0xFF00E5A3),
    secondary: Color(0xFF38BDF8),
    badgeBg: Color(0xFF06B6D4),
    watermark: 'ICON',
  ),
  floodlightGold(
    id: 'floodlight_gold',
    label: 'Stadium Gold',
    subtitle: 'Night arena trophy aura',
    gradient: [Color(0xFF0F172A), Color(0xFF291D0D), Color(0xFF451A03)],
    accent: Color(0xFFFFD700),
    secondary: Color(0xFFFF8C42),
    badgeBg: Color(0xFFF59E0B),
    watermark: 'MVP',
  ),
  royalTrophy(
    id: 'royal_trophy',
    label: 'Royal Crown',
    subtitle: 'Purple & gold championship',
    gradient: [Color(0xFF180C2E), Color(0xFF3B1361), Color(0xFF2D190C)],
    accent: Color(0xFFEAB308),
    secondary: Color(0xFFC084FC),
    badgeBg: Color(0xFF9333EA),
    watermark: 'KING',
  );

  final String id;
  final String label;
  final String subtitle;
  final List<Color> gradient;
  final Color accent;
  final Color secondary;
  final Color badgeBg;
  final String watermark;

  const PerformerPosterStyle({
    required this.id,
    required this.label,
    required this.subtitle,
    required this.gradient,
    required this.accent,
    required this.secondary,
    required this.badgeBg,
    required this.watermark,
  });

  static PerformerPosterStyle fromId(String id) {
    for (final s in PerformerPosterStyle.values) {
      if (s.id == id) return s;
    }
    return PerformerPosterStyle.magazine;
  }
}

/// Top-performer award badge definition derived from tournament stats.
class TournamentPerformerAward {
  final String key;
  final String title;
  final String subtitle;
  final String playerId;
  final String playerName;
  final String teamName;
  final String statText;
  final Color accentColor;
  final IconData icon;
  final bool isAssigned;

  const TournamentPerformerAward({
    required this.key,
    required this.title,
    required this.subtitle,
    required this.playerId,
    required this.playerName,
    required this.teamName,
    required this.statText,
    required this.accentColor,
    required this.icon,
    required this.isAssigned,
  });
}

class _MvpTally {
  final String playerId;
  final String playerName;
  final String teamName;
  int runs = 0;
  int wickets = 0;
  int sixes = 0;
  int fours = 0;

  _MvpTally(this.playerId, this.playerName, this.teamName);

  int get score => runs + (wickets * 25) + (sixes * 6) + (fours * 4);
}

/// Extracts top performer award badges from tournament leaderboards using the
/// standard weighted MVP formula (`runs + wickets*25 + sixes*6 + fours*4`).
List<TournamentPerformerAward> extractTournamentPerformerAwards(
  TournamentModel tournament,
) {
  final Map<String, _MvpTally> tallies = {};

  _MvpTally touch(TournamentLeaderboardEntry e) {
    final key = e.playerId.isNotEmpty ? e.playerId : e.playerName.toLowerCase();
    return tallies.putIfAbsent(
      key,
      () => _MvpTally(e.playerId, e.playerName, e.teamName),
    );
  }

  for (final e in tournament.topRunScorers) {
    touch(e).runs = e.value;
  }
  for (final e in tournament.topWicketTakers) {
    touch(e).wickets = e.value;
  }
  for (final e in tournament.topSixHitters) {
    touch(e).sixes = e.value;
  }
  for (final e in tournament.topFourHitters) {
    touch(e).fours = e.value;
  }

  final sortedMvp = tallies.values.toList()
    ..sort((a, b) => b.score.compareTo(a.score));
  final topMvp = sortedMvp.isNotEmpty ? sortedMvp.first : null;

  TournamentPerformerAward buildLeaderAward({
    required String key,
    required String title,
    required String subtitle,
    required List<TournamentLeaderboardEntry> list,
    required String Function(TournamentLeaderboardEntry) formatStat,
    required Color accentColor,
    required IconData icon,
  }) {
    final leader = list.isNotEmpty ? list.first : null;
    return TournamentPerformerAward(
      key: key,
      title: title,
      subtitle: subtitle,
      playerId: leader?.playerId ?? '',
      playerName: leader?.playerName ?? 'TBA',
      teamName: leader?.teamName ?? '',
      statText: leader != null ? formatStat(leader) : 'Play matches to unlock',
      accentColor: accentColor,
      icon: icon,
      isAssigned: leader != null,
    );
  }

  return [
    TournamentPerformerAward(
      key: 'mvp',
      title: 'Tournament MVP',
      subtitle: 'Player of the Tournament',
      playerId: topMvp?.playerId ?? '',
      playerName: topMvp?.playerName ?? 'TBA',
      teamName: topMvp?.teamName ?? '',
      statText: topMvp != null ? '${topMvp.score} MVP PTS' : 'Play matches to unlock',
      accentColor: const Color(0xFFFFD700),
      icon: Icons.emoji_events_rounded,
      isAssigned: topMvp != null,
    ),
    buildLeaderAward(
      key: 'best_batsman',
      title: 'Orange Cap',
      subtitle: 'Top Run Scorer',
      list: tournament.topRunScorers,
      formatStat: (e) => '${e.value} RUNS',
      accentColor: const Color(0xFFFF5722),
      icon: Icons.sports_cricket_rounded,
    ),
    buildLeaderAward(
      key: 'best_bowler',
      title: 'Purple Cap',
      subtitle: 'Top Wicket Taker',
      list: tournament.topWicketTakers,
      formatStat: (e) => '${e.value} WKTS',
      accentColor: const Color(0xFFA855F7),
      icon: Icons.sports_baseball_rounded,
    ),
    buildLeaderAward(
      key: 'most_sixes',
      title: 'Sixer King',
      subtitle: 'Maximum Sixes',
      list: tournament.topSixHitters,
      formatStat: (e) => '${e.value} SIXES',
      accentColor: const Color(0xFF06B6D4),
      icon: Icons.rocket_launch_rounded,
    ),
    buildLeaderAward(
      key: 'most_fours',
      title: 'Boundary Boss',
      subtitle: 'Most Fours',
      list: tournament.topFourHitters,
      formatStat: (e) => '${e.value} FOURS',
      accentColor: const Color(0xFFF59E0B),
      icon: Icons.flash_on_rounded,
    ),
    buildLeaderAward(
      key: 'best_economy',
      title: 'Economy Ace',
      subtitle: 'Tightest Bowler',
      list: tournament.bestEconomy,
      formatStat: (e) =>
          e.description != null && e.description!.isNotEmpty
              ? e.description!
              : '${e.average.toStringAsFixed(2)} ECON',
      accentColor: const Color(0xFF10B981),
      icon: Icons.shield_rounded,
    ),
  ];
}

/// Resolves either a base64 `data:image` URL or HTTPS image URL to an [ImageProvider].
ImageProvider? posterImageProviderFromUrl(String? imageUrl) {
  if (imageUrl == null || imageUrl.trim().isEmpty) return null;
  final url = imageUrl.trim();
  if (url.startsWith('data:image')) {
    try {
      final commaIdx = url.indexOf(',');
      if (commaIdx != -1) {
        final rawB64 = url.substring(commaIdx + 1).trim();
        return MemoryImage(base64Decode(rawB64));
      }
    } catch (_) {
      return null;
    }
  }
  if (url.startsWith('http://') || url.startsWith('https://')) {
    return NetworkImage(url);
  }
  return null;
}

/// Captures a wrapped [RepaintBoundary] widget to PNG bytes for export or upload.
Future<Uint8List?> capturePosterBoundaryPng(
  GlobalKey boundaryKey, {
  double pixelRatio = 3.0,
}) async {
  try {
    final renderObject = boundaryKey.currentContext?.findRenderObject();
    if (renderObject is! RenderRepaintBoundary) return null;
    final image = await renderObject.toImage(pixelRatio: pixelRatio);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return byteData?.buffer.asUint8List();
  } catch (e) {
    debugPrint('❌ Error capturing performer poster: $e');
    return null;
  }
}

/// Saves PNG poster bytes to phone gallery (mobile) or triggers download (web).
Future<void> savePosterPngToGallery(
  Uint8List pngBytes, {
  required String fileNamePrefix,
}) async {
  final safePrefix = fileNamePrefix
      .replaceAll(RegExp(r'[^\w\s-]'), '')
      .replaceAll(RegExp(r'\s+'), '_')
      .toLowerCase();
  final fileName =
      '${safePrefix.isEmpty ? 'performer' : safePrefix}_poster_${DateTime.now().millisecondsSinceEpoch}.png';

  if (kIsWeb) {
    final xFile = XFile.fromData(pngBytes, name: fileName, mimeType: 'image/png');
    await xFile.saveTo(fileName);
    return;
  }

  final dir = await getTemporaryDirectory();
  final filePath = '${dir.path}/$fileName';
  final file = File(filePath);
  await file.writeAsBytes(pngBytes);

  final hasAccess = await Gal.hasAccess();
  if (!hasAccess) {
    await Gal.requestAccess();
  }
  await Gal.putImage(filePath, album: 'ScorePartner');
}

/// Shares PNG poster bytes through OS share sheet (WhatsApp, Instagram, etc.).
Future<void> sharePosterPng(
  Uint8List pngBytes, {
  required String fileNamePrefix,
  required String caption,
}) async {
  final safePrefix = fileNamePrefix
      .replaceAll(RegExp(r'[^\w\s-]'), '')
      .replaceAll(RegExp(r'\s+'), '_')
      .toLowerCase();
  final fileName = '${safePrefix.isEmpty ? 'performer' : safePrefix}_poster.png';

  if (kIsWeb) {
    final xFile = XFile.fromData(pngBytes, name: fileName, mimeType: 'image/png');
    await SharePlus.instance.share(
      ShareParams(files: [xFile], text: caption),
    );
    return;
  }

  final dir = await getTemporaryDirectory();
  final filePath = '${dir.path}/$fileName';
  await File(filePath).writeAsBytes(pngBytes);

  await SharePlus.instance.share(
    ShareParams(files: [XFile(filePath)], text: caption),
  );
}

/// Proportionally scaled 3:4 ChatGPT-style Performer Award Poster artwork.
/// Works reliably as both live preview and high-DPI PNG render target.
class PerformerPosterArtwork extends StatelessWidget {
  final String playerName;
  final String teamName;
  final String tournamentName;
  final String location;
  final String awardTitle;
  final String statText;
  final PerformerPosterStyle style;
  final Uint8List? photoBytes;
  final String? fallbackPhotoUrl;
  final int year;

  const PerformerPosterArtwork({
    super.key,
    required this.playerName,
    this.teamName = '',
    required this.tournamentName,
    this.location = '',
    required this.awardTitle,
    this.statText = '',
    this.style = PerformerPosterStyle.magazine,
    this.photoBytes,
    this.fallbackPhotoUrl,
    this.year = 2026,
  });

  @override
  Widget build(BuildContext context) {
    ImageProvider? photoProvider;
    if (photoBytes != null && photoBytes!.isNotEmpty) {
      photoProvider = MemoryImage(photoBytes!);
    } else {
      photoProvider = posterImageProviderFromUrl(fallbackPhotoUrl);
    }

    return AspectRatio(
      aspectRatio: 3 / 4,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final w = constraints.maxWidth;
          final h = constraints.maxHeight;
          final isCollectible = style == PerformerPosterStyle.collectible3d;

          return ClipRRect(
            borderRadius: BorderRadius.circular(w * 0.055),
            child: Stack(
              fit: StackFit.expand,
              children: [
                // 1. Stadium floodlights, halftone bokeh & metallic frame paint
                CustomPaint(
                  painter: _StudioPosterBackdropPainter(style: style),
                ),

                // 2. Massive editorial background watermark text
                Positioned(
                  top: h * 0.14,
                  left: -w * 0.05,
                  right: -w * 0.05,
                  child: Center(
                    child: Text(
                      style.watermark,
                      maxLines: 1,
                      softWrap: false,
                      style: TextStyle(
                        fontSize: w * 0.34,
                        fontWeight: FontWeight.w900,
                        letterSpacing: w * 0.02,
                        color: Colors.white.withValues(alpha: 0.055),
                        height: 0.9,
                      ),
                    ),
                  ),
                ),

                // 3. Top Tournament Ribbon + Award Badge Pill
                Positioned(
                  top: h * 0.045,
                  left: w * 0.065,
                  right: w * 0.065,
                  child: Column(
                    children: [
                      Text(
                        tournamentName.trim().isEmpty
                            ? 'SCOREPARTNER CHAMPIONSHIP'
                            : tournamentName.trim().toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: style.secondary,
                          fontSize: w * 0.036,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.4,
                        ),
                      ),
                      if (location.trim().isNotEmpty) ...[
                        SizedBox(height: h * 0.004),
                        Text(
                          location.trim().toUpperCase(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.72),
                            fontSize: w * 0.024,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.1,
                          ),
                        ),
                      ],
                      SizedBox(height: h * 0.014),
                      Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: w * 0.045,
                          vertical: h * 0.008,
                        ),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [style.accent, style.secondary],
                          ),
                          borderRadius: BorderRadius.circular(w * 0.1),
                          boxShadow: [
                            BoxShadow(
                              color: style.accent.withValues(alpha: 0.45),
                              blurRadius: w * 0.04,
                              offset: Offset(0, h * 0.006),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.workspace_premium_rounded,
                              size: w * 0.044,
                              color: const Color(0xFF0F172A),
                            ),
                            SizedBox(width: w * 0.015),
                            Flexible(
                              child: Text(
                                awardTitle.trim().isEmpty
                                    ? 'TOP PERFORMER'
                                    : awardTitle.trim().toUpperCase(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: const Color(0xFF0F172A),
                                  fontSize: w * 0.032,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 1.1,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                // 4. Centerpiece Hero Portrait Frame
                Positioned(
                  top: h * 0.19,
                  bottom: h * 0.25,
                  left: isCollectible ? w * 0.14 : w * 0.09,
                  right: isCollectible ? w * 0.14 : w * 0.09,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      // Outer aura glow
                      Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(
                            isCollectible ? w * 0.07 : w * 0.4,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: style.accent.withValues(alpha: 0.36),
                              blurRadius: w * 0.11,
                              spreadRadius: w * 0.01,
                            ),
                          ],
                        ),
                      ),
                      // Framed portrait container
                      Container(
                        width: double.infinity,
                        height: double.infinity,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(w * 0.065),
                          border: Border.all(
                            color: style.secondary.withValues(alpha: 0.85),
                            width: isCollectible ? w * 0.012 : w * 0.007,
                          ),
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              style.accent.withValues(alpha: 0.22),
                              const Color(0xFF090D16),
                            ],
                          ),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(w * 0.055),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              if (photoProvider != null)
                                Image(
                                  image: photoProvider,
                                  fit: BoxFit.cover,
                                  alignment: const Alignment(0, -0.2),
                                )
                              else
                                Container(
                                  color: const Color(0xFF111827),
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        Icons.sports_cricket_rounded,
                                        size: w * 0.22,
                                        color:
                                            style.secondary.withValues(alpha: 0.7),
                                      ),
                                      SizedBox(height: h * 0.01),
                                      Text(
                                        'ADD PLAYER PHOTO',
                                        style: TextStyle(
                                          color: Colors.white54,
                                          fontSize: w * 0.032,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: 1.2,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              // Bottom gradient fade for crisp overlay legibility
                              DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    stops: const [0.0, 0.55, 1.0],
                                    colors: [
                                      Colors.white.withValues(
                                        alpha: isCollectible ? 0.12 : 0.04,
                                      ),
                                      Colors.transparent,
                                      style.gradient.first.withValues(alpha: 0.9),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // 5. Bottom Hero Name, Stat Callout & Official Stamp
                Positioned(
                  left: w * 0.065,
                  right: w * 0.065,
                  bottom: h * 0.038,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (statText.trim().isNotEmpty)
                        Container(
                          margin: EdgeInsets.only(bottom: h * 0.012),
                          padding: EdgeInsets.symmetric(
                            horizontal: w * 0.045,
                            vertical: h * 0.008,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFF0F172A).withValues(alpha: 0.9),
                            borderRadius: BorderRadius.circular(w * 0.03),
                            border: Border.all(
                              color: style.secondary,
                              width: 1.5,
                            ),
                          ),
                          child: Text(
                            statText.trim().toUpperCase(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: style.secondary,
                              fontSize: w * 0.042,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 1.1,
                            ),
                          ),
                        ),
                      SizedBox(
                        width: double.infinity,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            playerName.trim().isEmpty
                                ? 'CHAMPION PLAYER'
                                : playerName.trim().toUpperCase(),
                            maxLines: 1,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: w * 0.088,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 1.2,
                              shadows: [
                                Shadow(
                                  color: style.accent.withValues(alpha: 0.65),
                                  blurRadius: w * 0.04,
                                ),
                                const Shadow(
                                  color: Colors.black87,
                                  offset: Offset(0, 2),
                                  blurRadius: 6,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      if (teamName.trim().isNotEmpty) ...[
                        SizedBox(height: h * 0.004),
                        Text(
                          teamName.trim().toUpperCase(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.85),
                            fontSize: w * 0.033,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.4,
                          ),
                        ),
                      ],
                      SizedBox(height: h * 0.012),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            height: 1,
                            width: w * 0.1,
                            color: style.secondary.withValues(alpha: 0.45),
                          ),
                          Padding(
                            padding: EdgeInsets.symmetric(horizontal: w * 0.02),
                            child: Text(
                              'SCOREPARTNER AWARD • $year',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.62),
                                fontSize: w * 0.022,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.2,
                              ),
                            ),
                          ),
                          Container(
                            height: 1,
                            width: w * 0.1,
                            color: style.secondary.withValues(alpha: 0.45),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _StudioPosterBackdropPainter extends CustomPainter {
  final PerformerPosterStyle style;

  const _StudioPosterBackdropPainter({required this.style});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final rect = Rect.fromLTWH(0, 0, w, h);

    // 1. Multi-stop backdrop gradient
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: style.gradient,
        ).createShader(rect),
    );

    // 2. Floodlight beams from top corners
    final leftBeam = Path()
      ..moveTo(w * 0.1, -h * 0.02)
      ..lineTo(w * 0.68, h)
      ..lineTo(w * 0.25, h)
      ..close();
    canvas.drawPath(
      leftBeam,
      Paint()..color = style.secondary.withValues(alpha: 0.09),
    );

    final rightBeam = Path()
      ..moveTo(w * 0.9, -h * 0.02)
      ..lineTo(w * 0.75, h)
      ..lineTo(w * 0.32, h)
      ..close();
    canvas.drawPath(
      rightBeam,
      Paint()..color = style.accent.withValues(alpha: 0.11),
    );

    // 3. Radial halo behind hero subject
    canvas.drawCircle(
      Offset(w * 0.5, h * 0.46),
      w * 0.48,
      Paint()
        ..shader = RadialGradient(
          colors: [
            style.accent.withValues(alpha: 0.28),
            style.secondary.withValues(alpha: 0.08),
            Colors.transparent,
          ],
        ).createShader(
          Rect.fromCircle(center: Offset(w * 0.5, h * 0.46), radius: w * 0.48),
        ),
    );

    // 4. Subtle confetti/ember sparks
    final rng = math.Random(style.index * 37 + 19);
    final sparkPaint = Paint();
    for (int i = 0; i < 24; i++) {
      final sx = rng.nextDouble() * w;
      final sy = rng.nextDouble() * h;
      final r = (rng.nextDouble() * 2.2 + 0.8) * (w / 320);
      sparkPaint.color = (i.isEven ? style.secondary : style.accent)
          .withValues(alpha: 0.28 + rng.nextDouble() * 0.35);
      canvas.drawCircle(Offset(sx, sy), r, sparkPaint);
    }

    // 5. Sleek outer metallic border
    final inset = w * 0.022;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(inset, inset, w - inset * 2, h - inset * 2),
        Radius.circular(w * 0.042),
      ),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.006
        ..shader = LinearGradient(
          colors: [
            style.secondary.withValues(alpha: 0.7),
            style.accent.withValues(alpha: 0.3),
            style.secondary.withValues(alpha: 0.7),
          ],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_StudioPosterBackdropPainter oldDelegate) =>
      oldDelegate.style != style;
}
