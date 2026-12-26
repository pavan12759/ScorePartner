import 'match_model.dart';
import '../services/test_match_engine.dart';
import '../../presentation/widgets/mvp_calculator_widget.dart';

/// Read-only data class that extracts poster-ready content from a MatchModel.
/// This NEVER mutates match data — it is purely a presentation layer.
class MatchSummaryPosterData {
  final String matchTitle;
  final String? tournamentName;
  final DateTime date;
  final String ground;
  final String location;
  final String matchFormat;

  // Team info
  final String team1Name;
  final String team2Name;
  final String team1Id;
  final String team2Id;

  // Main match scores (NOT super over)
  final TeamScore team1Score;
  final TeamScore team2Score;

  // Multi-innings (Test cricket)
  final TeamScore? team1FirstInningsScore;
  final TeamScore? team2FirstInningsScore;
  final String? team1TestScoreLine;
  final String? team2TestScoreLine;
  final String? testDaySessionLabel;
  final List<TestInningsData> testInnings;

  // Top performers from the MAIN match
  final List<TopBatterData> team1TopBatters;
  final List<TopBatterData> team2TopBatters;
  final List<TopBowlerData> team1TopBowlers;
  final List<TopBowlerData> team2TopBowlers;

  // Man of the Match
  final String manOfMatchName;
  final String manOfMatchTeam;
  final TopBatterData? manOfMatchBatting;
  final TopBowlerData? manOfMatchBowling;

  // Result
  final String resultText;
  final String? winnerTeamName;

  // Super Over (separate from main match)
  final bool hadSuperOver;
  final TeamScore? superOverTeam1Score;
  final TeamScore? superOverTeam2Score;

  // Partnerships
  final List<Partnership> partnerships;

  // Overs per side
  final int oversPerSide;

  const MatchSummaryPosterData({
    required this.matchTitle,
    this.tournamentName,
    required this.date,
    required this.ground,
    required this.location,
    required this.matchFormat,
    required this.team1Name,
    required this.team2Name,
    required this.team1Id,
    required this.team2Id,
    required this.team1Score,
    required this.team2Score,
    this.team1FirstInningsScore,
    this.team2FirstInningsScore,
    this.team1TestScoreLine,
    this.team2TestScoreLine,
    this.testDaySessionLabel,
    this.testInnings = const [],
    required this.team1TopBatters,
    required this.team2TopBatters,
    required this.team1TopBowlers,
    required this.team2TopBowlers,
    required this.manOfMatchName,
    required this.manOfMatchTeam,
    this.manOfMatchBatting,
    this.manOfMatchBowling,
    required this.resultText,
    this.winnerTeamName,
    required this.hadSuperOver,
    this.superOverTeam1Score,
    this.superOverTeam2Score,
    required this.partnerships,
    required this.oversPerSide,
  });

  /// Extract poster data from a completed MatchModel.
  /// Super over statistics are kept separate from main match top performers.
  factory MatchSummaryPosterData.fromMatch(MatchModel match) {
    // Determine main match scores (if super over happened, use mainMatchScores)
    final TeamScore mainTeam1Score;
    final TeamScore mainTeam2Score;
    final bool hadSuperOver;

    if (match.isSuperOver && match.mainMatchScores != null) {
      // Current scores are super over; main match is in mainMatchScores
      mainTeam1Score = match.mainMatchScores!['team1'] ?? match.team1Score;
      mainTeam2Score = match.mainMatchScores!['team2'] ?? match.team2Score;
      hadSuperOver = true;
    } else {
      mainTeam1Score = match.team1Score;
      mainTeam2Score = match.team2Score;
      hadSuperOver = false;
    }

    // Extract top batters & bowlers from MAIN match
    final allBatters = <TopBatterData>[];
    final allBowlers = <TopBowlerData>[];
    final List<TestInningsData> resolvedTestInnings =
        match.matchFormat == 'Test' ? TestMatchEngine.resolveInnings(match) : const [];

    if (match.matchFormat == 'Test') {
      // Combine each player's stats across BOTH innings in Test cricket
      for (final agg in TestMatchEngine.topBatters(match)) {
        allBatters.add(TopBatterData(
          playerName: agg.playerName,
          playerId: agg.playerId,
          teamName: agg.teamName,
          runs: agg.totalRuns,
          balls: agg.totalBalls,
          fours: agg.totalFours,
          sixes: agg.totalSixes,
          strikeRate: agg.strikeRate,
          isOut: agg.allInningsOut,
          inningsBreakdown: agg.battingInnings.length > 1 ? agg.battingBreakdown : null,
        ));
      }
      for (final agg in TestMatchEngine.topBowlers(match)) {
        allBowlers.add(TopBowlerData(
          playerName: agg.playerName,
          playerId: agg.playerId,
          teamName: agg.teamName,
          wickets: agg.totalWickets,
          runsConceded: agg.totalRunsConceded,
          overs: agg.totalOvers,
          balls: agg.remainderBalls,
          maidens: agg.totalMaidens,
          economy: agg.economy,
          inningsBreakdown: agg.bowlingInnings.length > 1 ? agg.bowlingBreakdown : null,
        ));
      }
    } else {
      for (final batter in mainTeam1Score.batters) {
        if (batter.runs > 0 || batter.balls > 0) {
          allBatters.add(TopBatterData(
            playerName: batter.playerName,
            playerId: batter.playerId,
            teamName: match.team1Name,
            runs: batter.runs,
            balls: batter.balls,
            fours: batter.fours,
            sixes: batter.sixes,
            strikeRate: batter.strikeRate,
            isOut: batter.isOut,
          ));
        }
      }
      for (final batter in mainTeam2Score.batters) {
        if (batter.runs > 0 || batter.balls > 0) {
          allBatters.add(TopBatterData(
            playerName: batter.playerName,
            playerId: batter.playerId,
            teamName: match.team2Name,
            runs: batter.runs,
            balls: batter.balls,
            fours: batter.fours,
            sixes: batter.sixes,
            strikeRate: batter.strikeRate,
            isOut: batter.isOut,
          ));
        }
      }
      for (final bowler in mainTeam1Score.bowlers) {
        if (bowler.wickets > 0 || bowler.runs > 0) {
          allBowlers.add(TopBowlerData(
            playerName: bowler.playerName,
            playerId: bowler.playerId,
            teamName: match.team1Name,
            wickets: bowler.wickets,
            runsConceded: bowler.runs,
            overs: bowler.overs,
            balls: bowler.balls,
            maidens: bowler.maidens,
            economy: bowler.economy,
          ));
        }
      }
      for (final bowler in mainTeam2Score.bowlers) {
        if (bowler.wickets > 0 || bowler.runs > 0) {
          allBowlers.add(TopBowlerData(
            playerName: bowler.playerName,
            playerId: bowler.playerId,
            teamName: match.team2Name,
            wickets: bowler.wickets,
            runsConceded: bowler.runs,
            overs: bowler.overs,
            balls: bowler.balls,
            maidens: bowler.maidens,
            economy: bowler.economy,
          ));
        }
      }
    }

    // Sort by runs descending, then by strike rate
    allBatters.sort((a, b) {
      final runComp = b.runs.compareTo(a.runs);
      if (runComp != 0) return runComp;
      return b.strikeRate.compareTo(a.strikeRate);
    });

    // Sort: most wickets first, then best economy
    allBowlers.sort((a, b) {
      final wicketComp = b.wickets.compareTo(a.wickets);
      if (wicketComp != 0) return wicketComp;
      if (a.economy == 0 && b.economy == 0) return 0;
      if (a.economy == 0) return 1;
      if (b.economy == 0) return -1;
      return a.economy.compareTo(b.economy);
    });

    // Build result text
    final resultText = _buildResultText(match, hadSuperOver);

    // Determine winner team name early so duplicate player names resolve to winning team first.
    final winnerTeamName = match.winnerTeam;

    // Man of the Match (unified across Header, LiveTab, MVP card, and Poster)
    final resolvedPom = resolvePlayerOfTheMatch(match);
    String momName = (resolvedPom?.playerName ?? match.result?.manOfMatch ?? '').trim();
    String momTeam = (resolvedPom?.teamName ?? '').trim();
    TopBatterData? momBatting;
    TopBowlerData? momBowling;

    if (momName.isNotEmpty) {
      final normMom = normalizeMvpPlayerName(momName);
      final momBatters = allBatters
          .where((b) =>
              normalizeMvpPlayerName(b.playerName) == normMom &&
              (momTeam.isEmpty || b.teamName == momTeam))
          .toList();
      if (momBatters.isNotEmpty) {
        momBatting = momBatters.firstWhere(
          (b) => winnerTeamName != null && b.teamName == winnerTeamName,
          orElse: () => momBatters.first,
        );
        if (momTeam.isEmpty) momTeam = momBatting.teamName;
      }
      final momBowlers = allBowlers
          .where((b) =>
              normalizeMvpPlayerName(b.playerName) == normMom &&
              (momTeam.isEmpty || b.teamName == momTeam))
          .toList();
      if (momBowlers.isNotEmpty) {
        momBowling = momBowlers.firstWhere(
          (b) => winnerTeamName != null && b.teamName == winnerTeamName,
          orElse: () => momBowlers.first,
        );
        if (momTeam.isEmpty) momTeam = momBowling.teamName;
      }
    }

    // Super over scores (current scores when isSuperOver is true)
    TeamScore? soTeam1;
    TeamScore? soTeam2;
    if (hadSuperOver) {
      soTeam1 = match.team1Score;
      soTeam2 = match.team2Score;
    }

    final isTest = match.matchFormat == 'Test';
    return MatchSummaryPosterData(
      matchTitle: match.matchName,
      tournamentName: match.tournamentName,
      date: match.scheduledDate,
      ground: match.ground,
      location: match.location,
      matchFormat: match.matchFormat,
      team1Name: match.team1Name,
      team2Name: match.team2Name,
      team1Id: match.team1Id,
      team2Id: match.team2Id,
      team1Score: mainTeam1Score,
      team2Score: mainTeam2Score,
      team1FirstInningsScore: match.team1FirstInningsScore,
      team2FirstInningsScore: match.team2FirstInningsScore,
      team1TestScoreLine: isTest ? TestMatchEngine.groupedTeamScoreDisplay(match, 'team1') : null,
      team2TestScoreLine: isTest ? TestMatchEngine.groupedTeamScoreDisplay(match, 'team2') : null,
      testDaySessionLabel: isTest ? TestMatchEngine.daySessionLabel(match) : null,
      testInnings: resolvedTestInnings,
      team1TopBatters: allBatters.where((b) => b.teamName == match.team1Name).take(3).toList(),
      team2TopBatters: allBatters.where((b) => b.teamName == match.team2Name).take(3).toList(),
      team1TopBowlers: allBowlers.where((b) => b.teamName == match.team1Name).take(3).toList(),
      team2TopBowlers: allBowlers.where((b) => b.teamName == match.team2Name).take(3).toList(),
      manOfMatchName: momName,
      manOfMatchTeam: momTeam,
      manOfMatchBatting: momBatting,
      manOfMatchBowling: momBowling,
      resultText: resultText,
      winnerTeamName: winnerTeamName,
      hadSuperOver: hadSuperOver,
      superOverTeam1Score: soTeam1,
      superOverTeam2Score: soTeam2,
      partnerships: match.partnerships,
      oversPerSide: match.oversPerSide,
    );
  }

  static String _buildResultText(MatchModel match, bool hadSuperOver) {
    if (match.matchFormat == 'Test') {
      return TestMatchEngine.formatMatchResult(match).toUpperCase();
    }
    final winner = match.winnerTeam;
    final margin = match.winningMargin;

    if (winner == null || winner.isEmpty) {
      return 'MATCH COMPLETED';
    }

    if (winner.toLowerCase().contains('draw')) {
      return 'MATCH DRAWN';
    }

    if (winner.toLowerCase().contains('tied') ||
        winner.toLowerCase().contains('tie')) {
      return 'MATCH TIED';
    }

    if (winner.toLowerCase().contains('no result') ||
        winner.toLowerCase().contains('abandon')) {
      return 'MATCH ABANDONED';
    }

    if (hadSuperOver) {
      return '${winner.toUpperCase()} WON IN SUPER OVER';
    }

    if (margin.isNotEmpty) {
      return '${winner.toUpperCase()} WON BY ${margin.toUpperCase()}';
    }

    return '${winner.toUpperCase()} WON';
  }
}

/// Top batter data for the poster
class TopBatterData {
  final String playerName;
  final String playerId;
  final String teamName;
  final int runs;
  final int balls;
  final int fours;
  final int sixes;
  final double strikeRate;
  final bool isOut;
  final String? inningsBreakdown;

  const TopBatterData({
    required this.playerName,
    required this.playerId,
    required this.teamName,
    required this.runs,
    required this.balls,
    required this.fours,
    required this.sixes,
    required this.strikeRate,
    required this.isOut,
    this.inningsBreakdown,
  });

  String get scoreDisplay => '$runs ($balls)';
  String get detailDisplay => inningsBreakdown != null
      ? '$inningsBreakdown | 4s: $fours | 6s: $sixes | SR: ${strikeRate.toStringAsFixed(2)}'
      : '4s: $fours | 6s: $sixes | SR: ${strikeRate.toStringAsFixed(2)}';
}

/// Top bowler data for the poster
class TopBowlerData {
  final String playerName;
  final String playerId;
  final String teamName;
  final int wickets;
  final int runsConceded;
  final int overs;
  final int balls;
  final int maidens;
  final double economy;
  final String? inningsBreakdown;

  const TopBowlerData({
    required this.playerName,
    required this.playerId,
    required this.teamName,
    required this.wickets,
    required this.runsConceded,
    required this.overs,
    required this.balls,
    required this.maidens,
    required this.economy,
    this.inningsBreakdown,
  });

  String get figuresDisplay => '$wickets/$runsConceded';
  String get oversDisplay => '$overs.${balls % 6}';
  String get detailDisplay => inningsBreakdown != null
      ? '$inningsBreakdown | $oversDisplay ov | Econ: ${economy.toStringAsFixed(2)}'
      : '$oversDisplay ov | Econ: ${economy.toStringAsFixed(2)}';
}
