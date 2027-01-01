import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show Uint8List, debugPrint, kIsWeb;
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:screenshot/screenshot.dart';
import 'package:share_plus/share_plus.dart';

import '../../data/models/match_model.dart';
import '../../data/services/api_service.dart';
import '../../data/services/firebase_data_service.dart';
import '../../data/services/test_match_engine.dart';
import '../../presentation/widgets/match/match_live_share_card.dart';
import '../constants/app_constants.dart';

typedef MatchShareCaptureFn = Future<Uint8List?> Function(
  MatchModel match, {
  String? tournamentName,
  int? liveViewers,
  int? totalViews,
});

typedef MatchShareDispatcher = Future<void> Function(
  Uint8List? imageBytes,
  String text,
  String subject,
  String fileName,
);

bool _isSharingMatch = false;

/// Sanitizes [matchId] into a safe PNG filename for temporary storage & sharing.
String sanitizeMatchShareFileName(String matchId) {
  final cleaned = matchId.trim().replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
  return 'scorepartner_match_${cleaned.isEmpty ? 'live' : cleaned}.png';
}

/// Builds a human-readable match snapshot with the latest score, CRR, status,
/// and live ScorePartner link.
String formatMatchShareText(
  MatchModel match, {
  String? tournamentNameOverride,
}) {
  final s = MatchShareSnapshot.fromMatch(
    match,
    tournamentNameOverride: tournamentNameOverride,
  );

  String header;
  if (s.isLive) {
    header = 'LIVE • ${match.team1Name} vs ${match.team2Name}';
  } else if (s.isCompleted) {
    header = 'RESULT • ${match.team1Name} vs ${match.team2Name}';
  } else if (s.statusLower == 'abandoned') {
    header = 'ABANDONED • ${match.team1Name} vs ${match.team2Name}';
  } else {
    header = 'UPCOMING • ${match.team1Name} vs ${match.team2Name}';
  }

  final lines = <String>[header];

  if (s.tournamentTitle != null && s.tournamentTitle!.isNotEmpty) {
    lines.add('Tournament: ${s.tournamentTitle}');
  }

  if (s.isTest) {
    final t1Display = TestMatchEngine.groupedTeamScoreDisplay(match, 'team1');
    final t2Display = TestMatchEngine.groupedTeamScoreDisplay(match, 'team2');
    lines.add('${match.team1Name}: $t1Display');
    lines.add('${match.team2Name}: $t2Display');
  } else if (s.isLive || s.isCompleted) {
    final t1Text = (!s.isTeam1Batting && s.bowlingYetToBat)
        ? 'Yet to bat'
        : '${match.team1Score.scoreDisplay} (${match.team1Score.oversDisplay} ov)';
    final t2Text = (s.isTeam1Batting && s.bowlingYetToBat)
        ? 'Yet to bat'
        : '${match.team2Score.scoreDisplay} (${match.team2Score.oversDisplay} ov)';
    lines.add('${match.team1Name}: $t1Text');
    lines.add('${match.team2Name}: $t2Text');
  }

  if (s.isLive) {
    final metrics = <String>[];
    if (s.battingScore.overs > 0) {
      metrics.add('CRR: ${s.crr.toStringAsFixed(2)}');
    }
    if (!s.isTest && s.isSecondInnings && match.target != null) {
      metrics.add('Target: ${match.target}');
      if (match.ballsRemaining > 0 && match.runsRequired > 0) {
        metrics.add('RRR: ${match.requiredRunRate.toStringAsFixed(2)}');
      }
    }
    if (metrics.isNotEmpty) {
      lines.add(metrics.join(' • '));
    }
  }

  if (s.isLive && !s.isTest && s.liveEquation.isNotEmpty) {
    lines.add(s.liveEquation);
  } else if (s.statusOrTossLine.isNotEmpty) {
    lines.add(s.statusOrTossLine);
  }

  if (match.ground.trim().isNotEmpty) {
    lines.add('Venue: ${match.ground.trim()}');
  }

  final label = s.isLive
      ? 'Follow live score (auto-updates)'
      : 'View match scorecard';
  lines.add('');
  lines.add('$label:');
  lines.add(AppConstants.matchUrl(match.id));

  return lines.join('\n');
}

/// Renders [MatchLiveShareCard] offscreen into a high-res PNG byte buffer.
Future<Uint8List?> captureMatchShareCardPng(
  MatchModel match, {
  String? tournamentName,
  int? liveViewers,
  int? totalViews,
  double pixelRatio = 3.0,
}) async {
  try {
    final controller = ScreenshotController();
    final bytes = await controller.captureFromLongWidget(
      MatchLiveShareCard(
        match: match,
        tournamentName: tournamentName,
        liveViewers: liveViewers,
        totalViews: totalViews,
      ),
      delay: const Duration(milliseconds: 40),
      pixelRatio: pixelRatio,
      constraints: const BoxConstraints(
        minWidth: 540,
        maxWidth: 540,
        maxHeight: 2000,
      ),
    );
    return bytes.isEmpty ? null : bytes;
  } catch (e) {
    debugPrint('⚠️ Failed to capture match share card: $e');
    return null;
  }
}

Future<({String? tournamentName, int? liveViewers, int? totalViews})>
    _resolveOptionalShareMetadata(
  MatchModel match, {
  String? tournamentName,
  int? liveViewers,
  int? totalViews,
}) async {
  var resolvedTournament = tournamentName?.trim();
  if ((resolvedTournament == null || resolvedTournament.isEmpty)) {
    resolvedTournament = match.resolvedTournamentName?.trim();
  }
  int? resolvedLive = liveViewers;
  int? resolvedTotal = totalViews;

  // Avoid touching Firebase / backend APIs when Firebase isn't initialized (e.g. unit tests).
  if (Firebase.apps.isEmpty || match.id.trim().isEmpty) {
    return (
      tournamentName: (resolvedTournament != null && resolvedTournament.isNotEmpty)
          ? resolvedTournament
          : null,
      liveViewers: resolvedLive,
      totalViews: resolvedTotal,
    );
  }

  final tasks = <Future<void>>[];

  final needsTournament =
      (resolvedTournament == null || resolvedTournament.isEmpty) &&
      (match.tournamentId?.trim().isNotEmpty ?? false);
  if (needsTournament) {
    tasks.add(() async {
      try {
        final t = await FirebaseDataService.instance
            .getTournamentById(match.tournamentId!.trim())
            .timeout(const Duration(milliseconds: 700));
        final name = t?.name.trim() ?? '';
        if (name.isNotEmpty) resolvedTournament = name;
      } catch (_) {}
    }());
  }

  final statusLower = match.status.trim().toLowerCase();
  final showViewers =
      statusLower == 'live' ||
      statusLower == 'completed' ||
      statusLower == 'past';
  if (showViewers && (resolvedLive == null || resolvedTotal == null)) {
    tasks.add(() async {
      try {
        final res = await ApiService.instance
            .getMatchViewers(match.id)
            .timeout(const Duration(milliseconds: 600));
        resolvedLive ??= (res['liveViewers'] as num?)?.toInt();
        resolvedTotal ??= (res['totalViews'] as num?)?.toInt();
      } catch (_) {}
    }());
  }

  if (tasks.isNotEmpty) {
    await Future.wait(tasks);
  }

  final finalTournament = resolvedTournament;
  return (
    tournamentName: (finalTournament != null && finalTournament.isNotEmpty)
        ? finalTournament
        : null,
    liveViewers: resolvedLive,
    totalViews: resolvedTotal,
  );
}

/// Opens the platform share sheet with BOTH the real-time match card PNG
/// image and the formatted match score + clickable link (falling back cleanly
/// to text + link if image capture/file share isn't supported).
Future<void> shareMatchLive(
  MatchModel match, {
  String? tournamentName,
  int? liveViewers,
  int? totalViews,
  MatchShareCaptureFn? onCapturePng,
  MatchShareDispatcher? onShare,
}) async {
  if (_isSharingMatch) return;
  _isSharingMatch = true;

  try {
    final meta = await _resolveOptionalShareMetadata(
      match,
      tournamentName: tournamentName,
      liveViewers: liveViewers,
      totalViews: totalViews,
    );

    final text = formatMatchShareText(
      match,
      tournamentNameOverride: meta.tournamentName,
    );
    final subject = '${match.team1Name} vs ${match.team2Name} • ScorePartner';
    final fileName = sanitizeMatchShareFileName(match.id);

    final captureFn = onCapturePng ?? captureMatchShareCardPng;
    Uint8List? cardBytes;
    try {
      cardBytes = await captureFn(
        match,
        tournamentName: meta.tournamentName,
        liveViewers: meta.liveViewers,
        totalViews: meta.totalViews,
      );
    } catch (e) {
      debugPrint('⚠️ Match card PNG capture failed: $e');
      cardBytes = null;
    }

    if (onShare != null) {
      await onShare(cardBytes, text, subject, fileName);
      return;
    }

    if (cardBytes != null && cardBytes.isNotEmpty) {
      try {
        final XFile cardFile;
        if (kIsWeb) {
          cardFile = XFile.fromData(
            cardBytes,
            mimeType: 'image/png',
            name: fileName,
          );
        } else {
          final dir = await getTemporaryDirectory();
          final filePath = '${dir.path}/$fileName';
          await File(filePath).writeAsBytes(cardBytes, flush: true);
          cardFile = XFile(filePath, mimeType: 'image/png');
        }
        await SharePlus.instance.share(
          ShareParams(
            files: [cardFile],
            text: text,
            subject: subject,
          ),
        );
        return;
      } catch (e) {
        debugPrint('⚠️ Image + link share failed, falling back to text: $e');
      }
    }

    await SharePlus.instance.share(
      ShareParams(
        text: text,
        subject: subject,
      ),
    );
  } finally {
    _isSharingMatch = false;
  }
}
