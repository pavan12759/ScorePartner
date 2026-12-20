import 'dart:math' as math;

/// DLS (Duckworth-Lewis-Stern) calculator for rain-affected matches.
/// Uses the ICC Standard Edition (2002) resource table for overs 0-50 and
/// wickets lost 0-9, and the Standard Edition target/par formulas.

class DlsResult {
  final double team1Resources;
  final double team2Resources;
  final double team2ResourcesUsed;
  final int parScore; // tie score at the end of Team 2's revised innings
  final int revisedTarget; // runs Team 2 need to win
  final int currentParScore; // par score at the current point of the chase

  const DlsResult({
    required this.team1Resources,
    required this.team2Resources,
    required this.team2ResourcesUsed,
    required this.parScore,
    required this.revisedTarget,
    required this.currentParScore,
  });
}

class DlsCalculator {
  /// ICC Standard Edition (2002) resource percentages remaining.
  /// Row index = overs remaining (0..50), column = wickets lost (0..9).
  static const List<List<double>> _resourceTable = [
    [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0], // 0
    [3.6, 3.6, 3.6, 3.6, 3.6, 3.5, 3.5, 3.4, 3.2, 2.5], // 1
    [7.2, 7.1, 7.1, 7.0, 7.0, 6.8, 6.6, 6.2, 5.5, 3.7], // 2
    [10.6, 10.5, 10.4, 10.3, 10.2, 9.9, 9.5, 8.7, 7.2, 4.2], // 3
    [13.9, 13.8, 13.7, 13.5, 13.2, 12.7, 12.0, 10.7, 8.4, 4.5], // 4
    [17.2, 17.0, 16.8, 16.5, 16.1, 15.4, 14.3, 12.5, 9.4, 4.6], // 5
    [20.3, 20.1, 19.8, 19.4, 18.8, 17.8, 16.4, 13.9, 10.1, 4.6], // 6
    [23.4, 23.1, 22.7, 22.2, 21.4, 20.1, 18.2, 15.2, 10.5, 4.7], // 7
    [26.4, 26.0, 25.5, 24.8, 23.8, 22.3, 19.9, 16.2, 10.9, 4.7], // 8
    [29.3, 28.9, 28.2, 27.4, 26.1, 24.2, 21.4, 17.1, 11.2, 4.7], // 9
    [32.1, 31.6, 30.8, 29.8, 28.3, 26.1, 22.8, 17.9, 11.4, 4.7], // 10
    [34.9, 34.2, 33.4, 32.1, 30.4, 27.8, 24.0, 18.5, 11.5, 4.7], // 11
    [37.6, 36.8, 35.8, 34.3, 32.3, 29.4, 25.1, 19.0, 11.6, 4.7], // 12
    [40.2, 39.3, 38.1, 36.5, 34.2, 30.8, 26.1, 19.5, 11.7, 4.7], // 13
    [42.7, 41.7, 40.4, 38.5, 35.9, 32.2, 27.0, 19.9, 11.8, 4.7], // 14
    [45.2, 44.1, 42.6, 40.5, 37.6, 33.5, 27.8, 20.2, 11.8, 4.7], // 15
    [47.6, 46.3, 44.7, 42.3, 39.1, 34.7, 28.5, 20.5, 11.8, 4.7], // 16
    [49.9, 48.5, 46.7, 44.1, 40.6, 35.8, 29.2, 20.7, 11.9, 4.7], // 17
    [52.2, 50.7, 48.6, 45.9, 42.0, 36.8, 29.8, 20.9, 11.9, 4.7], // 18
    [54.4, 52.8, 50.5, 47.5, 43.4, 37.7, 30.3, 21.1, 11.9, 4.7], // 19
    [56.6, 54.8, 52.4, 49.1, 44.6, 38.6, 30.8, 21.2, 11.9, 4.7], // 20
    [58.7, 56.7, 54.1, 50.6, 45.8, 39.4, 31.2, 21.3, 11.9, 4.7], // 21
    [60.7, 58.6, 55.8, 52.0, 47.0, 40.2, 31.6, 21.4, 11.9, 4.7], // 22
    [62.7, 60.4, 57.4, 53.4, 48.0, 40.9, 32.0, 21.5, 11.9, 4.7], // 23
    [64.6, 62.2, 59.0, 54.7, 49.0, 41.6, 32.3, 21.6, 11.9, 4.7], // 24
    [66.5, 63.9, 60.5, 56.0, 50.0, 42.2, 32.6, 21.6, 11.9, 4.7], // 25
    [68.3, 65.6, 62.0, 57.2, 50.9, 42.8, 32.8, 21.7, 11.9, 4.7], // 26
    [70.1, 67.2, 63.4, 58.4, 51.8, 43.3, 33.0, 21.7, 11.9, 4.7], // 27
    [71.8, 68.8, 64.8, 59.5, 52.6, 43.8, 33.2, 21.8, 11.9, 4.7], // 28
    [73.5, 70.3, 66.1, 60.5, 53.4, 44.2, 33.4, 21.8, 11.9, 4.7], // 29
    [75.1, 71.8, 67.3, 61.6, 54.1, 44.7, 33.6, 21.8, 11.9, 4.7], // 30
    [76.7, 73.2, 68.6, 62.5, 54.8, 45.1, 33.7, 21.9, 11.9, 4.7], // 31
    [78.3, 74.6, 69.7, 63.5, 55.4, 45.4, 33.9, 21.9, 11.9, 4.7], // 32
    [79.8, 75.9, 70.9, 64.4, 56.0, 45.8, 34.0, 21.9, 11.9, 4.7], // 33
    [81.3, 77.2, 72.0, 65.2, 56.6, 46.1, 34.1, 21.9, 11.9, 4.7], // 34
    [82.7, 78.5, 73.0, 66.0, 57.2, 46.4, 34.2, 21.9, 11.9, 4.7], // 35
    [84.1, 79.7, 74.1, 66.8, 57.7, 46.6, 34.3, 21.9, 11.9, 4.7], // 36
    [85.4, 80.9, 75.0, 67.6, 58.2, 46.9, 34.4, 21.9, 11.9, 4.7], // 37
    [86.7, 82.0, 76.0, 68.3, 58.7, 47.1, 34.5, 21.9, 11.9, 4.7], // 38
    [88.0, 83.1, 76.9, 69.0, 59.1, 47.4, 34.5, 22.0, 11.9, 4.7], // 39
    [89.3, 84.2, 77.8, 69.6, 59.5, 47.6, 34.6, 22.0, 11.9, 4.7], // 40
    [90.5, 85.3, 78.7, 70.3, 59.9, 47.8, 34.6, 22.0, 11.9, 4.7], // 41
    [91.7, 86.3, 79.5, 70.9, 60.3, 47.9, 34.7, 22.0, 11.9, 4.7], // 42
    [92.8, 87.3, 80.3, 71.4, 60.7, 48.1, 34.7, 22.0, 11.9, 4.7], // 43
    [93.9, 88.2, 81.0, 72.0, 61.0, 48.3, 34.8, 22.0, 11.9, 4.7], // 44
    [95.0, 89.1, 81.8, 72.5, 61.3, 48.4, 34.8, 22.0, 11.9, 4.7], // 45
    [96.1, 90.0, 82.5, 73.0, 61.6, 48.5, 34.8, 22.0, 11.9, 4.7], // 46
    [97.1, 90.9, 83.2, 73.5, 61.9, 48.6, 34.9, 22.0, 11.9, 4.7], // 47
    [98.1, 91.7, 83.8, 74.0, 62.2, 48.8, 34.9, 22.0, 11.9, 4.7], // 48
    [99.1, 92.6, 84.5, 74.4, 62.5, 48.9, 34.9, 22.0, 11.9, 4.7], // 49
    [100.0, 93.4, 85.1, 74.9, 62.7, 49.0, 34.9, 22.0, 11.9, 4.7], // 50
  ];

  /// Default average first-innings score in a full 50-over innings.
  /// Used only when Team 2 has more resources than Team 1.
  static const double defaultG50 = 245.0;

  /// Resource percentage remaining for the given overs left and wickets lost.
  /// Values between whole overs are linearly interpolated.
  static double getResourcePercentage(double oversRemaining, int wicketsLost) {
    if (wicketsLost < 0) wicketsLost = 0;
    if (wicketsLost > 9) return 0.0;
    if (oversRemaining <= 0) return 0.0;
    if (oversRemaining > 50) oversRemaining = 50;

    final lower = oversRemaining.floor();
    if (lower >= 50) return _resourceTable[50][wicketsLost];
    final fraction = oversRemaining - lower;
    final lowerVal = _resourceTable[lower][wicketsLost];
    final upperVal = _resourceTable[lower + 1][wicketsLost];
    return lowerVal + (upperVal - lowerVal) * fraction;
  }

  /// Convert balls bowled to decimal overs (e.g. 14 overs 3 balls = 14.5).
  static double ballsToOvers(int balls) => balls / 6.0;

  /// Standard Edition DLS calculation.
  ///
  /// [matchOvers] is the overs per side at the start of the match.
  /// [team1OversPlayed] and [team1WicketsLost] describe how Team 1's innings
  /// ended (all out or overs cut short lose resources).
  /// [team2OversAvailable] is Team 2's revised total overs for the chase.
  /// [team2OversUsed] and [team2WicketsLost] describe the current state of
  /// Team 2's chase (use 0 if the chase has not started).
  static DlsResult calculate({
    required int team1Score,
    required double matchOvers,
    required double team1OversPlayed,
    required int team1WicketsLost,
    required double team2OversAvailable,
    double team2OversUsed = 0,
    int team2WicketsLost = 0,
    double g50 = defaultG50,
  }) {
    // Team 1 resources.
    final startResource = getResourcePercentage(matchOvers, 0);
    double r1;
    if (team1WicketsLost >= 10 || team1OversPlayed >= matchOvers - 1e-9) {
      r1 = startResource;
    } else {
      final oversLeftAtEnd = (matchOvers - team1OversPlayed).clamp(0.0, matchOvers);
      final resourcesLeft = getResourcePercentage(oversLeftAtEnd, team1WicketsLost);
      r1 = (startResource - resourcesLeft).clamp(0.0, 100.0);
    }
    if (r1 <= 0) r1 = startResource;

    // Team 2 resources, including an interruption during the chase.
    double r2;
    double r2Used;
    if (team2OversUsed <= 1e-9) {
      r2 = getResourcePercentage(team2OversAvailable, 0);
      r2Used = 0;
    } else {
      final oversLeftAtStop = (matchOvers - team2OversUsed).clamp(0.0, matchOvers);
      final remainingAtStop =
          getResourcePercentage(oversLeftAtStop, team2WicketsLost);
      final revisedLeft =
          (team2OversAvailable - team2OversUsed).clamp(0.0, team2OversAvailable);
      final remainingAfterRestart =
          getResourcePercentage(revisedLeft, team2WicketsLost);
      r2 = (startResource - remainingAtStop + remainingAfterRestart)
          .clamp(0.0, startResource);
      r2Used = (startResource - remainingAtStop).clamp(0.0, r2);
    }

    double parFor(double resources) => resources <= r1
        ? team1Score * (resources / r1)
        : team1Score + g50 * (resources - r1) / 100.0;

    final fullPar = parFor(r2);
    final parScore = fullPar.floor();
    final currentPar = parFor(r2Used).floor();

    return DlsResult(
      team1Resources: r1,
      team2Resources: r2,
      team2ResourcesUsed: r2Used,
      parScore: parScore,
      revisedTarget: parScore + 1,
      currentParScore: currentPar,
    );
  }

  /// Decide the result of an interrupted limited-overs chase by DLS par score.
  /// Returns null when the chase has not started, or when Team 2 has not
  /// faced the minimum overs (unless all out).
  static DlsMatchOutcome? decideChase({
    required int team1Score,
    required double matchOvers,
    required double team1OversPlayed,
    required int team1WicketsLost,
    required int team2Score,
    required double team2OversUsed,
    required int team2WicketsLost,
  }) {
    if (matchOvers <= 0) return null;
    if (team2OversUsed <= 1e-9 && team2WicketsLost == 0) return null;

    // Minimum overs for a DLS result: 20 for 40+ over matches (ODI),
    // otherwise a quarter of the innings (5 for T20), minimum 1.
    final minOvers = matchOvers >= 40
        ? 20.0
        : math.max(1.0, (matchOvers / 4).ceilToDouble());
    if (team2WicketsLost < 10 && team2OversUsed < minOvers - 1e-9) {
      return null;
    }

    final result = calculate(
      team1Score: team1Score,
      matchOvers: matchOvers,
      team1OversPlayed: team1OversPlayed,
      team1WicketsLost: team1WicketsLost,
      team2OversAvailable: matchOvers,
      team2OversUsed: team2OversUsed,
      team2WicketsLost: team2WicketsLost,
    );

    final par = result.currentParScore;
    if (team2Score > par) {
      return DlsMatchOutcome(
        parScore: par,
        team2Won: true,
        team1Won: false,
        isTie: false,
        runsMargin: 0,
        wicketsMargin: math.max(0, 10 - team2WicketsLost),
      );
    }
    if (team2Score < par) {
      return DlsMatchOutcome(
        parScore: par,
        team2Won: false,
        team1Won: true,
        isTie: false,
        runsMargin: par - team2Score,
        wicketsMargin: 0,
      );
    }
    return DlsMatchOutcome(
      parScore: par,
      team2Won: false,
      team1Won: false,
      isTie: true,
      runsMargin: 0,
      wicketsMargin: 0,
    );
  }

  /// Ball-by-ball DLS par score for a chase.
  ///
  /// Each item shows the DLS equation for the state after that ball:
  /// par = Team 1 score x (Team 2 resources used / Team 1 resources).
  /// When Team 2 has more resources than Team 1, the G50 formula is used.
  static List<DlsBallEquation> chaseEquations({
    required int team1Score,
    required double matchOvers,
    required double team1OversPlayed,
    required int team1WicketsLost,
    required List<DlsBallInput> balls,
    double g50 = defaultG50,
  }) {
    if (balls.isEmpty || matchOvers <= 0) return const [];

    final startResource = getResourcePercentage(matchOvers, 0);
    double r1;
    if (team1WicketsLost >= 10 || team1OversPlayed >= matchOvers - 1e-9) {
      r1 = startResource;
    } else {
      final oversLeftAtEnd = (matchOvers - team1OversPlayed).clamp(0.0, matchOvers);
      final resourcesLeft = getResourcePercentage(oversLeftAtEnd, team1WicketsLost);
      r1 = (startResource - resourcesLeft).clamp(0.0, 100.0);
    }
    if (r1 <= 0) r1 = startResource;

    int runs = 0;
    int wickets = 0;
    int legalBalls = 0;
    final equations = <DlsBallEquation>[];
    for (final ball in balls) {
      runs += ball.runs;
      if (ball.isWicket && wickets < 10) wickets++;
      if (ball.isLegal) legalBalls++;

      final oversUsed = legalBalls / 6.0;
      final oversLeft = (matchOvers - oversUsed).clamp(0.0, matchOvers);
      final remaining = getResourcePercentage(oversLeft, wickets);
      final rUsed = (startResource - remaining).clamp(0.0, startResource);
      final normalFormula = rUsed <= r1;
      final parRaw = normalFormula
          ? team1Score * (rUsed / r1)
          : team1Score + g50 * (rUsed - r1) / 100.0;
      final par = parRaw.floor();

      final usedStr = rUsed.toStringAsFixed(1);
      final r1Str = r1.toStringAsFixed(1);
      final equation = normalFormula
          ? 'Par = $team1Score × $usedStr ÷ $r1Str = $par'
          : 'Par = $team1Score + ${g50.toStringAsFixed(0)} × ($usedStr - $r1Str) ÷ 100 = $par';

      equations.add(DlsBallEquation(
        label: ball.label,
        result: ball.result,
        team2Score: runs,
        wicketsLost: wickets,
        resourcesUsed: rUsed,
        team1Resources: r1,
        parScore: par,
        target: par + 1,
        equation: equation,
        aheadBy: runs - par,
      ));
    }
    return equations;
  }
}

/// One ball of the chase, used as input for [DlsCalculator.chaseEquations].
class DlsBallInput {
  final String label;
  final String result;
  final int runs;
  final bool isLegal;
  final bool isWicket;

  const DlsBallInput({
    required this.label,
    this.result = '',
    required this.runs,
    this.isLegal = true,
    this.isWicket = false,
  });
}

/// DLS par score and equation after one ball of the chase.
class DlsBallEquation {
  final String label;
  final String result;
  final int team2Score;
  final int wicketsLost;
  final double resourcesUsed;
  final double team1Resources;
  final int parScore;
  final int target;
  final String equation;
  final int aheadBy;

  const DlsBallEquation({
    required this.label,
    required this.result,
    required this.team2Score,
    required this.wicketsLost,
    required this.resourcesUsed,
    required this.team1Resources,
    required this.parScore,
    required this.target,
    required this.equation,
    required this.aheadBy,
  });

  bool get isAhead => aheadBy > 0;
}

/// Result of an interrupted chase decided by DLS par score.
class DlsMatchOutcome {
  final int parScore;
  final bool team1Won;
  final bool team2Won;
  final bool isTie;
  final int runsMargin;
  final int wicketsMargin;

  const DlsMatchOutcome({
    required this.parScore,
    required this.team1Won,
    required this.team2Won,
    required this.isTie,
    required this.runsMargin,
    required this.wicketsMargin,
  });
}
