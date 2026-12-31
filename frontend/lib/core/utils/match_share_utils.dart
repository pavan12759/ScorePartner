import 'package:share_plus/share_plus.dart';

import '../../data/models/match_model.dart';
import '../../data/services/test_match_engine.dart';
import '../constants/app_constants.dart';

/// Builds a human-readable match snapshot with the latest score, CRR, status,
/// and live ScorePartner link.
String formatMatchShareText(MatchModel match) {
  final isTest = match.matchFormat == 'Test';
  final statusLower = match.status.toLowerCase();
  final isLive = statusLower == 'live';
  final isCompleted = statusLower == 'completed' || statusLower == 'past';
  final isTeam1Batting = match.currentBattingTeam == 'team1';
  final battingScore = isTeam1Batting ? match.team1Score : match.team2Score;
  final bowlingScore = isTeam1Batting ? match.team2Score : match.team1Score;

  String header;
  if (isLive) {
    header = 'LIVE • ${match.team1Name} vs ${match.team2Name}';
  } else if (isCompleted) {
    header = 'RESULT • ${match.team1Name} vs ${match.team2Name}';
  } else if (statusLower == 'abandoned') {
    header = 'ABANDONED • ${match.team1Name} vs ${match.team2Name}';
  } else {
    header = 'UPCOMING • ${match.team1Name} vs ${match.team2Name}';
  }

  final lines = <String>[header];

  final tournamentName = match.resolvedTournamentName?.trim() ?? '';
  if (tournamentName.isNotEmpty) {
    lines.add('Tournament: $tournamentName');
  }

  if (isTest) {
    final t1Display = TestMatchEngine.groupedTeamScoreDisplay(match, 'team1');
    final t2Display = TestMatchEngine.groupedTeamScoreDisplay(match, 'team2');
    lines.add('${match.team1Name}: $t1Display');
    lines.add('${match.team2Name}: $t2Display');
  } else if (isLive || isCompleted) {
    final isSecondInnings = match.currentInnings == 2;
    final bowlingYetToBat = isLive &&
        !isSecondInnings &&
        bowlingScore.runs == 0 &&
        bowlingScore.wickets == 0 &&
        bowlingScore.overs == 0.0;

    final t1Text = (!isTeam1Batting && bowlingYetToBat)
        ? 'Yet to bat'
        : '${match.team1Score.scoreDisplay} (${match.team1Score.oversDisplay} ov)';
    final t2Text = (isTeam1Batting && bowlingYetToBat)
        ? 'Yet to bat'
        : '${match.team2Score.scoreDisplay} (${match.team2Score.oversDisplay} ov)';
    lines.add('${match.team1Name}: $t1Text');
    lines.add('${match.team2Name}: $t2Text');
  }

  if (isLive) {
    final crr = match.currentRunRate;
    final metrics = <String>[];
    if (battingScore.overs > 0) {
      metrics.add('CRR: ${crr.toStringAsFixed(2)}');
    }
    if (!isTest && match.currentInnings == 2 && match.target != null) {
      metrics.add('Target: ${match.target}');
      if (match.ballsRemaining > 0 && match.runsRequired > 0) {
        metrics.add('RRR: ${match.requiredRunRate.toStringAsFixed(2)}');
      }
    }
    if (metrics.isNotEmpty) {
      lines.add(metrics.join(' • '));
    }
  }

  if (isCompleted) {
    if (isTest) {
      final resultText = TestMatchEngine.formatMatchResult(match);
      if (resultText.isNotEmpty) lines.add(resultText);
    } else if (match.winnerTeam != null && match.winnerTeam!.isNotEmpty) {
      if (match.winnerTeam == 'Match Tied') {
        lines.add('Match Tied');
      } else {
        final margin = match.winningMargin;
        lines.add(
          margin.isNotEmpty
              ? '${match.winnerTeam} won by $margin'
              : '${match.winnerTeam} won',
        );
      }
    }
  } else if (isLive && isTest) {
    final sit = TestMatchEngine.computeSituation(match);
    lines.add('${TestMatchEngine.currentInningsLabel(match)} • ${sit.headline}');
  } else if (isLive &&
      !isTest &&
      match.currentInnings == 2 &&
      match.runsRequired > 0 &&
      match.ballsRemaining > 0) {
    final chaser = isTeam1Batting ? match.team1Name : match.team2Name;
    lines.add(
      '$chaser need ${match.runsRequired} runs in ${match.ballsRemaining} balls',
    );
  } else if (match.tossWinnerId != null && match.tossDecision != null) {
    final tossWinner = match.tossWinnerId == match.team1Id
        ? match.team1Name
        : match.team2Name;
    lines.add('$tossWinner won the toss & chose to ${match.tossDecision}');
  }

  if (match.ground.trim().isNotEmpty) {
    lines.add('Venue: ${match.ground.trim()}');
  }

  final label = isLive ? 'Follow live score (auto-updates)' : 'View match scorecard';
  lines.add('');
  lines.add('$label:');
  lines.add(AppConstants.matchUrl(match.id));

  return lines.join('\n');
}

/// Opens the platform share sheet with the latest match score and live link.
Future<void> shareMatchLive(MatchModel match) {
  return SharePlus.instance.share(
    ShareParams(
      text: formatMatchShareText(match),
      subject: '${match.team1Name} vs ${match.team2Name} • ScorePartner',
    ),
  );
}
