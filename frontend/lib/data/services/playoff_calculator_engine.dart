import 'dart:math' as math;
import '../models/team_model.dart';

enum QualificationVerdict {
  clinched,
  inControl,
  needsHelp,
  eliminated,
}

class PlayoffAnalysis {
  final String teamId;
  final String teamName;
  final int currentPosition;
  final int currentPoints;
  final double currentNrr;
  final int remainingMatches;
  final int maxPoints;
  final int cutoffPoints;
  final int winsNeededForCleanTopK;
  final int? minRunsMarginToPassBenchmark;
  final int? maxChaseBallsToPassBenchmark;
  final String? benchmarkTeamName;
  final double? benchmarkNrr;
  final int benchmarkRank;
  final int cleanQualifyScenarios;
  final int nrrTieScenarios;
  final int totalScenarios;
  final bool exactEnumeration;
  final QualificationVerdict verdict;
  final String headline;
  final String detail;

  const PlayoffAnalysis({
    required this.teamId,
    required this.teamName,
    required this.currentPosition,
    required this.currentPoints,
    required this.currentNrr,
    required this.remainingMatches,
    required this.maxPoints,
    required this.cutoffPoints,
    required this.winsNeededForCleanTopK,
    required this.verdict,
    required this.headline,
    required this.detail,
    this.minRunsMarginToPassBenchmark,
    this.maxChaseBallsToPassBenchmark,
    this.benchmarkTeamName,
    this.benchmarkNrr,
    this.benchmarkRank = 2,
    this.cleanQualifyScenarios = 0,
    this.nrrTieScenarios = 0,
    this.totalScenarios = 1,
    this.exactEnumeration = true,
  });

  /// Display overs string (`X.Y`) for [maxChaseBallsToPassBenchmark].
  static String formatBallsAsOvers(int balls) {
    final overs = balls ~/ 6;
    final remBalls = balls % 6;
    return '$overs.$remBalls';
  }
}

/// ICC / IPL / CricHeroes compliant standings simulator & playoff calculator.
class PlayoffCalculatorEngine {
  PlayoffCalculatorEngine._();

  static const String noResultChoice = 'NR';

  static bool isKnockoutRound(String round) {
    final lower = round.trim().toLowerCase();
    return lower.contains('semi') ||
        lower.contains('quarter') ||
        lower.contains('final') ||
        lower.contains('eliminator') ||
        lower.contains('qualifier') ||
        lower.contains('playoff') ||
        lower.contains('3rd place');
  }

  /// Filters to non-completed league/group fixtures with concrete teams.
  static List<TournamentFixture> remainingLeagueFixtures(
    List<TournamentFixture> fixtures, {
    Set<String>? allowedTeamIds,
  }) {
    return fixtures.where((f) {
      if (f.status.toLowerCase() == 'completed') return false;
      final t1Lower = f.team1Id.trim().toLowerCase();
      final t2Lower = f.team2Id.trim().toLowerCase();
      if (t1Lower.isEmpty || t2Lower.isEmpty) return false;
      if (t1Lower.startsWith('tbd') || t2Lower.startsWith('tbd')) return false;
      if (isKnockoutRound(f.round)) return false;
      if (allowedTeamIds != null &&
          allowedTeamIds.isNotEmpty &&
          (!allowedTeamIds.contains(f.team1Id) || !allowedTeamIds.contains(f.team2Id))) {
        return false;
      }
      return true;
    }).toList();
  }

  /// Standard Cricket sorting: Points DESC, NRR DESC, Wins DESC (IPL / CricHeroes / ScorePartner).
  static int compareStandings(TeamPoints a, TeamPoints b) {
    final pts = b.points.compareTo(a.points);
    if (pts != 0) return pts;
    final nrrCmp = b.nrr.compareTo(a.nrr);
    if (nrrCmp != 0) return nrrCmp;
    return b.won.compareTo(a.won);
  }

  /// Applies user-selected What-If match winners WITHOUT fabricating fake NRR margins.
  /// Winner gets +2 pts & +1 W; Tie/NR gives +1 pt & +1 NR each; existing NRR is preserved.
  static List<TeamPoints> simulateStandings({
    required List<TeamPoints> baseStandings,
    required List<TournamentFixture> remainingFixtures,
    required Map<String, String> simulatedOutcomes,
  }) {
    final byId = <String, TeamPoints>{
      for (final p in baseStandings) p.teamId: p,
    };

    for (final fixture in remainingFixtures) {
      final choice = simulatedOutcomes[fixture.id];
      if (choice == null || choice.isEmpty) continue;

      final t1 = byId[fixture.team1Id];
      final t2 = byId[fixture.team2Id];
      if (t1 == null || t2 == null) continue;

      if (choice == noResultChoice) {
        byId[t1.teamId] = t1.copyWith(
          played: t1.played + 1,
          noResult: t1.noResult + 1,
          points: t1.points + 1,
        );
        byId[t2.teamId] = t2.copyWith(
          played: t2.played + 1,
          noResult: t2.noResult + 1,
          points: t2.points + 1,
        );
        continue;
      }

      if (choice != fixture.team1Id && choice != fixture.team2Id) continue;

      final team1Won = choice == fixture.team1Id;
      final winner = team1Won ? t1 : t2;
      final loser = team1Won ? t2 : t1;

      byId[winner.teamId] = winner.copyWith(
        played: winner.played + 1,
        won: winner.won + 1,
        points: winner.points + 2,
      );
      byId[loser.teamId] = loser.copyWith(
        played: loser.played + 1,
        lost: loser.lost + 1,
      );
    }

    return byId.values.toList()..sort(compareStandings);
  }

  /// ICC NRR projection for one hypothetical match win (`TeamPoints.calculateNRR` + ICC full-overs rule).
  /// - Defending [firstInningsScore]: Team faces [oversPerMatch] overs (`fullBalls`), and opponent bowled
  ///   all out or completing full overs ALSO counts as full [oversPerMatch] overs per ICC Playing Conditions.
  /// - Chasing [targetToChase]: Opponent scored `targetToChase - 1` (all out or full overs -> counts as `fullBalls`),
  ///   while chasing team scores `targetToChase` in `chaseBalls`.
  static double projectMatchNRR({
    required TeamPoints team,
    required int oversPerMatch,
    int firstInningsScore = 160,
    int? winByRuns,
    int? chaseBalls,
    int? chaseScoreReached,
  }) {
    final fullOvers = oversPerMatch > 0 ? oversPerMatch : 20;
    final fullBalls = fullOvers * 6;

    int addedRunsFor;
    int addedBallsFor;
    int addedRunsAgainst;
    int addedBallsAgainst;

    if (winByRuns != null) {
      final margin = winByRuns.clamp(1, firstInningsScore);
      addedRunsFor = firstInningsScore;
      addedBallsFor = fullBalls;
      addedRunsAgainst = firstInningsScore - margin;
      addedBallsAgainst = fullBalls;
    } else {
      final target = math.max(1, firstInningsScore);
      final actualChaseBalls = (chaseBalls ?? fullBalls).clamp(1, fullBalls);
      addedRunsFor = (chaseScoreReached ?? target).clamp(target, target + 5);
      addedBallsFor = actualChaseBalls;
      addedRunsAgainst = target - 1;
      addedBallsAgainst = fullBalls;
    }

    return TeamPoints.calculateNRR(
      team.runsFor + addedRunsFor,
      team.ballsFor + addedBallsFor,
      team.runsAgainst + addedRunsAgainst,
      team.ballsAgainst + addedBallsAgainst,
    );
  }

  /// Minimum runs margin defending [firstInningsScore] in [oversPerMatch] for [team] to pass [targetNrr].
  static int? minRunsMarginToBeatNRR({
    required TeamPoints team,
    required double targetNrr,
    required int oversPerMatch,
    int firstInningsScore = 160,
  }) {
    for (int margin = 1; margin <= firstInningsScore; margin++) {
      final nrr = projectMatchNRR(
        team: team,
        oversPerMatch: oversPerMatch,
        firstInningsScore: firstInningsScore,
        winByRuns: margin,
      );
      if (nrr > targetNrr + 1e-9) {
        return margin;
      }
    }
    return null;
  }

  /// Maximum legal balls in chase of [targetScore] (`oppScore = targetScore - 1`) to beat [targetNrr].
  static int? maxChaseBallsToBeatNRR({
    required TeamPoints team,
    required double targetNrr,
    required int oversPerMatch,
    int targetScore = 160,
  }) {
    final fullOvers = oversPerMatch > 0 ? oversPerMatch : 20;
    final fullBalls = fullOvers * 6;
    for (int balls = fullBalls; balls >= 1; balls--) {
      final nrr = projectMatchNRR(
        team: team,
        oversPerMatch: fullOvers,
        firstInningsScore: targetScore,
        chaseBalls: balls,
      );
      if (nrr > targetNrr + 1e-9) {
        return balls;
      }
    }
    return null;
  }

  /// Exact schedule-aware qualification analysis (enumerating remaining match pairings).
  static PlayoffAnalysis analyzeTeam({
    required List<TeamPoints> currentStandings,
    required List<TournamentFixture> remainingFixtures,
    required Map<String, String> simulatedOutcomes,
    required String targetTeamId,
    required int qualificationCutoff,
    int oversPerMatch = 20,
    int referenceFirstInningsScore = 160,
  }) {
    final sortedCurrent = List<TeamPoints>.from(currentStandings)..sort(compareStandings);
    final safeCutoff = qualificationCutoff.clamp(1, sortedCurrent.length.clamp(1, 999));
    final idx = sortedCurrent.indexWhere((t) => t.teamId == targetTeamId);
    final team = idx >= 0 ? sortedCurrent[idx] : sortedCurrent.first;
    final pos = idx >= 0 ? idx + 1 : 1;

    final unsimulated = remainingFixtures
        .where((f) => simulatedOutcomes[f.id] == null)
        .toList();

    int remainingCount = 0;
    for (final f in unsimulated) {
      if (f.team1Id == team.teamId || f.team2Id == team.teamId) {
        remainingCount++;
      }
    }
    final maxPoints = team.points + (remainingCount * 2);

    // Cutoff team & NRR benchmark team
    final cutoffPoints = sortedCurrent.length >= safeCutoff
        ? sortedCurrent[safeCutoff - 1].points
        : 0;
    TeamPoints? benchmarkTeam;
    int benchmarkRank = safeCutoff;
    if (sortedCurrent.length > safeCutoff && pos <= safeCutoff) {
      // If currently inside Top K, compare NRR against highest challenger right outside cutoff
      benchmarkTeam = sortedCurrent[safeCutoff];
      benchmarkRank = safeCutoff + 1;
    } else if (sortedCurrent.length >= safeCutoff) {
      // If outside Top K, compare NRR against last team inside Top K
      benchmarkTeam = sortedCurrent[safeCutoff - 1];
      benchmarkRank = safeCutoff;
    }

    int? minRunsMargin;
    int? maxChaseBalls;
    if (benchmarkTeam != null && benchmarkTeam.teamId != team.teamId) {
      minRunsMargin = minRunsMarginToBeatNRR(
        team: team,
        targetNrr: benchmarkTeam.nrr,
        oversPerMatch: oversPerMatch,
        firstInningsScore: referenceFirstInningsScore,
      );
      maxChaseBalls = maxChaseBallsToBeatNRR(
        team: team,
        targetNrr: benchmarkTeam.nrr,
        oversPerMatch: oversPerMatch,
        targetScore: referenceFirstInningsScore,
      );
    }

    // Enumerate exact W/L schedules when <= 12 unsimulated matches, else seeded Monte Carlo
    final basePts = <String, int>{for (final t in sortedCurrent) t.teamId: t.points};
    final baseNrr = <String, double>{for (final t in sortedCurrent) t.teamId: t.nrr};
    final m = unsimulated.length;
    final exact = m <= 12;
    final totalScenarios = exact ? (1 << m) : 2048;

    int cleanQualify = 0;
    int nrrTieQualify = 0;
    final minWinsForStrictQual = List<int>.filled(remainingCount + 1, 0);
    final totalWithTargetWins = List<int>.filled(remainingCount + 1, 0);
    final cleanOrNrrWithTargetWins = List<int>.filled(remainingCount + 1, 0);

    final rng = math.Random(42);
    for (int s = 0; s < totalScenarios; s++) {
      final pts = Map<String, int>.from(basePts);
      int targetWins = 0;

      for (int i = 0; i < m; i++) {
        final f = unsimulated[i];
        final team1Wins = exact ? (((s >> i) & 1) == 0) : rng.nextBool();
        final winner = team1Wins ? f.team1Id : f.team2Id;
        if (winner == team.teamId) targetWins++;
        if (pts.containsKey(winner)) {
          pts[winner] = pts[winner]! + 2;
        }
      }

      final myPts = pts[team.teamId] ?? team.points;
      int strictlyAbove = 0;
      int tiedOnPts = 0;
      int betterWithCurrentNrr = 0;

      for (final entry in pts.entries) {
        if (entry.key == team.teamId) continue;
        if (entry.value > myPts) {
          strictlyAbove++;
        } else if (entry.value == myPts) {
          tiedOnPts++;
          if ((baseNrr[entry.key] ?? 0.0) > team.nrr) {
            betterWithCurrentNrr++;
          }
        }
      }

      final canStrictlyTopK = strictlyAbove + tiedOnPts < safeCutoff;
      final inTopKOnTieNRR = strictlyAbove < safeCutoff && strictlyAbove + tiedOnPts >= safeCutoff;
      final holdsEdgeRightNow = strictlyAbove + betterWithCurrentNrr < safeCutoff;

      if (targetWins <= remainingCount) {
        totalWithTargetWins[targetWins]++;
      }

      if (canStrictlyTopK) {
        cleanQualify++;
        if (targetWins <= remainingCount) {
          minWinsForStrictQual[targetWins]++;
          cleanOrNrrWithTargetWins[targetWins]++;
        }
      } else if (inTopKOnTieNRR) {
        nrrTieQualify++;
        if (targetWins <= remainingCount && holdsEdgeRightNow) {
          cleanOrNrrWithTargetWins[targetWins]++;
        }
      }
    }

    // Determine fewest wins W that ALWAYS qualifies cleanly regardless of other match results
    int? guaranteedCleanWins;
    int? guaranteedWithNrrEdgeWins;
    for (int w = 0; w <= remainingCount; w++) {
      if (totalWithTargetWins[w] > 0) {
        if (guaranteedCleanWins == null && minWinsForStrictQual[w] == totalWithTargetWins[w]) {
          guaranteedCleanWins = w;
        }
        if (guaranteedWithNrrEdgeWins == null &&
            cleanOrNrrWithTargetWins[w] == totalWithTargetWins[w]) {
          guaranteedWithNrrEdgeWins = w;
        }
      }
    }

    final anyPossible = cleanQualify > 0 || nrrTieQualify > 0;
    final winsNeededDisplay =
        guaranteedCleanWins ?? guaranteedWithNrrEdgeWins ?? remainingCount;

    QualificationVerdict verdict;
    String headline;
    String detail;

    if (unsimulated.isEmpty) {
      final finalQualified = pos <= safeCutoff;
      verdict = finalQualified
          ? QualificationVerdict.clinched
          : QualificationVerdict.eliminated;
      headline = finalQualified
          ? 'Qualified (#$pos • ${team.points} pts)'
          : 'Eliminated (#$pos • ${team.points} pts)';
      detail = finalQualified
          ? 'All league games completed — ${team.teamName} finished in Top $safeCutoff (NRR ${team.nrr >= 0 ? '+' : ''}${team.nrr.toStringAsFixed(3)}).'
          : 'All league games completed — finished outside Top $safeCutoff cutoff ($cutoffPoints pts).';
    } else if (!anyPossible) {
      verdict = QualificationVerdict.eliminated;
      headline = 'Mathematically Eliminated';
      detail =
          'No remaining match combination lifts ${team.teamName} (max $maxPoints pts) into Top $safeCutoff.';
    } else if (cleanQualify == totalScenarios ||
        (cleanQualify + nrrTieQualify == totalScenarios &&
            guaranteedCleanWins == 0)) {
      verdict = QualificationVerdict.clinched;
      headline = 'Playoff Spot Clinched (100%)';
      detail =
          'Guaranteed Top $safeCutoff finish across all ${exact ? '$totalScenarios' : 'simulated'} remaining scenarios.';
    } else if (guaranteedCleanWins != null && guaranteedCleanWins <= remainingCount) {
      verdict = QualificationVerdict.inControl;
      headline =
          'Win $guaranteedCleanWins of $remainingCount Left to Lock Top $safeCutoff';
      detail =
          'Qualifies outright in $cleanQualify/$totalScenarios outcomes (+NRR tiebreaker in $nrrTieQualify).';
    } else if (remainingCount == 0) {
      verdict = pos <= safeCutoff
          ? QualificationVerdict.inControl
          : QualificationVerdict.needsHelp;
      final totalPlayable = cleanQualify + nrrTieQualify;
      headline = 'All League Games Done (${team.points} pts • #$pos)';
      detail =
          'Qualifies in $totalPlayable/$totalScenarios remaining match scenarios (NRR: ${team.nrr >= 0 ? '+' : ''}${team.nrr.toStringAsFixed(3)}).';
    } else {
      verdict = QualificationVerdict.needsHelp;
      final winText = guaranteedWithNrrEdgeWins != null
          ? 'Win $guaranteedWithNrrEdgeWins of $remainingCount + Protect NRR'
          : 'Win Remaining $remainingCount + Needs NRR / Other Results';
      headline = winText;
      detail =
          'Top-$safeCutoff path open in ${cleanQualify + nrrTieQualify}/$totalScenarios outcomes ($nrrTieQualify decided by NRR).';
    }

    return PlayoffAnalysis(
      teamId: team.teamId,
      teamName: team.teamName,
      currentPosition: pos,
      currentPoints: team.points,
      currentNrr: team.nrr,
      remainingMatches: remainingCount,
      maxPoints: maxPoints,
      cutoffPoints: cutoffPoints,
      winsNeededForCleanTopK: winsNeededDisplay,
      minRunsMarginToPassBenchmark: minRunsMargin,
      maxChaseBallsToPassBenchmark: maxChaseBalls,
      benchmarkTeamName: benchmarkTeam?.teamName,
      benchmarkNrr: benchmarkTeam?.nrr,
      benchmarkRank: benchmarkRank,
      cleanQualifyScenarios: cleanQualify,
      nrrTieScenarios: nrrTieQualify,
      totalScenarios: totalScenarios,
      exactEnumeration: exact,
      verdict: verdict,
      headline: headline,
      detail: detail,
    );
  }
}
