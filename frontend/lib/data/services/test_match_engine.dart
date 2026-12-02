import 'dart:math' as math;

import '../models/match_model.dart';

/// Calculated live/final positional state of a Test match across all innings.
class TestMatchSituation {
  final int team1Total;
  final int team2Total;
  final int? team1Inn1;
  final int? team1Inn2;
  final int? team2Inn1;
  final int? team2Inn2;
  final int battingTeamTotal;
  final int bowlingTeamTotal;
  final int battingLead; // battingTotal - bowlingTotal (negative = trail)
  final int? targetForFourthInnings;
  final int? runsNeededToWin;
  final String leadTrailText; // Explicit aggregate lead/trail (e.g., "India lead by 256 runs")
  final String? chaseText; // 4th-innings chase text (e.g., "New Zealand need 257 runs to win")
  final String headline; // Primary situational summary
  final String shortBadge; // Compact summary for cards/overlays
  final bool isFollowOnPossible;
  final int followOnThreshold;

  const TestMatchSituation({
    required this.team1Total,
    required this.team2Total,
    this.team1Inn1,
    this.team1Inn2,
    this.team2Inn1,
    this.team2Inn2,
    required this.battingTeamTotal,
    required this.bowlingTeamTotal,
    required this.battingLead,
    this.targetForFourthInnings,
    this.runsNeededToWin,
    required this.leadTrailText,
    this.chaseText,
    required this.headline,
    required this.shortBadge,
    required this.isFollowOnPossible,
    required this.followOnThreshold,
  });
}

/// Fall of wicket record scoped to a single innings.
class FallOfWicketEntry {
  final int wicketNumber;
  final int runs;
  final String overs;
  final String batterId;
  final String batterName;
  final String dismissalType;

  const FallOfWicketEntry({
    required this.wicketNumber,
    required this.runs,
    required this.overs,
    required this.batterId,
    required this.batterName,
    required this.dismissalType,
  });
}

/// Result of a Test match state transition (ball, declare, follow-on, break end).
class TestTransitionResult {
  final MatchModel match;
  final bool matchCompleted;
  final bool inningsEnded;
  final bool followOnPromptRequired;
  final String? announcement;

  const TestTransitionResult({
    required this.match,
    this.matchCompleted = false,
    this.inningsEnded = false,
    this.followOnPromptRequired = false,
    this.announcement,
  });
}

/// Single-innings batting slice used inside [TestPlayerAggregate].
class TestInningsBattingEntry {
  final int inningsNumber;
  final int teamInningsNumber;
  final int runs;
  final int balls;
  final int fours;
  final int sixes;
  final bool isOut;

  const TestInningsBattingEntry({
    required this.inningsNumber,
    required this.teamInningsNumber,
    required this.runs,
    required this.balls,
    required this.fours,
    required this.sixes,
    required this.isOut,
  });

  String get shortDisplay => '$runs${!isOut && (runs > 0 || balls > 0) ? '*' : ''}';
}

/// Single-innings bowling slice used inside [TestPlayerAggregate].
class TestInningsBowlingEntry {
  final int inningsNumber;
  final int teamInningsNumber;
  final int overs;
  final int balls;
  final int maidens;
  final int runs;
  final int wickets;

  const TestInningsBowlingEntry({
    required this.inningsNumber,
    required this.teamInningsNumber,
    required this.overs,
    required this.balls,
    required this.maidens,
    required this.runs,
    required this.wickets,
  });

  String get figuresDisplay => '$wickets/$runs';
}

/// Combined match performance for a player across all innings of a Test match.
class TestPlayerAggregate {
  final String playerId;
  final String playerName;
  final String teamKey;
  final String teamId;
  final String teamName;
  final List<TestInningsBattingEntry> battingInnings;
  final List<TestInningsBowlingEntry> bowlingInnings;
  final int catches;
  final int runOuts;
  final int stumpings;

  const TestPlayerAggregate({
    required this.playerId,
    required this.playerName,
    required this.teamKey,
    required this.teamId,
    required this.teamName,
    this.battingInnings = const [],
    this.bowlingInnings = const [],
    this.catches = 0,
    this.runOuts = 0,
    this.stumpings = 0,
  });

  int get totalRuns => battingInnings.fold(0, (s, e) => s + e.runs);
  int get totalBalls => battingInnings.fold(0, (s, e) => s + e.balls);
  int get totalFours => battingInnings.fold(0, (s, e) => s + e.fours);
  int get totalSixes => battingInnings.fold(0, (s, e) => s + e.sixes);
  bool get allInningsOut =>
      battingInnings.isNotEmpty && battingInnings.every((e) => e.isOut);
  bool get hasNotOut => battingInnings.any((e) => !e.isOut);
  double get strikeRate => totalBalls > 0 ? (totalRuns / totalBalls) * 100.0 : 0.0;
  String get battingBreakdown =>
      battingInnings.map((e) => e.shortDisplay).join(' & ');

  int get totalWickets => bowlingInnings.fold(0, (s, e) => s + e.wickets);
  int get totalRunsConceded => bowlingInnings.fold(0, (s, e) => s + e.runs);
  int get totalMaidens => bowlingInnings.fold(0, (s, e) => s + e.maidens);
  int get totalLegalBalls =>
      bowlingInnings.fold(0, (s, e) => s + (e.overs * 6) + e.balls);
  int get totalOvers => totalLegalBalls ~/ 6;
  int get remainderBalls => totalLegalBalls % 6;
  String get oversDisplay => '$totalOvers.$remainderBalls';
  double get economy =>
      totalLegalBalls > 0 ? totalRunsConceded / (totalLegalBalls / 6.0) : 0.0;
  String get bowlingBreakdown =>
      bowlingInnings.map((e) => e.figuresDisplay).join(' & ');

  double get impactPoints =>
      (totalRuns * 1.0) +
      (totalFours * 1.0) +
      (totalSixes * 2.0) +
      (totalWickets * 20.0) +
      (totalMaidens * 10.0) +
      (catches * 2.0) +
      ((runOuts + stumpings) * 5.0);

  String get momBattingSummary {
    if (battingInnings.isEmpty) return '';
    if (battingInnings.length > 1) {
      return '$totalRuns runs ($battingBreakdown)';
    }
    final only = battingInnings.first;
    return '${only.runs}${!only.isOut ? '*' : ''} (${only.balls}b)';
  }

  String get momBowlingSummary {
    if (bowlingInnings.isEmpty) return '';
    if (bowlingInnings.length > 1) {
      return '$totalWickets/$totalRunsConceded ($bowlingBreakdown)';
    }
    return '$totalWickets/$totalRunsConceded ($oversDisplay ov)';
  }

  BatterStats toCombinedBatterStats() => BatterStats(
        playerId: playerId,
        playerName: playerName,
        runs: totalRuns,
        balls: totalBalls,
        fours: totalFours,
        sixes: totalSixes,
        isOut: allInningsOut,
        isPlaying: !allInningsOut && battingInnings.isNotEmpty,
      );

  BowlerStats toCombinedBowlerStats() => BowlerStats(
        playerId: playerId,
        playerName: playerName,
        overs: totalOvers,
        balls: remainderBalls,
        maidens: totalMaidens,
        runs: totalRunsConceded,
        wickets: totalWickets,
      );
}

/// Pure-Dart domain engine for Test Match cricket rules, innings sequencing,
/// declarations, Law 14 follow-on eligibility, aggregate lead/trail/results,
/// day/session tracking, and chronological innings-isolated recalculation.
class TestMatchEngine {
  TestMatchEngine._();

  // =========================================================================
  // TEAM & INNINGS NAMING HELPERS
  // =========================================================================

  static String teamAbbreviation(String teamName) {
    final trimmed = teamName.trim();
    if (trimmed.isEmpty) return 'TEAM';
    final words = trimmed
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.length >= 2) {
      final initials = words.take(3).map((w) => w[0].toUpperCase()).join();
      return initials;
    }
    return trimmed.length <= 3
        ? trimmed.toUpperCase()
        : trimmed.substring(0, 3).toUpperCase();
  }

  static String ordinal(int number) {
    if (number == 1) return '1st';
    if (number == 2) return '2nd';
    if (number == 3) return '3rd';
    return '${number}th';
  }

  static String teamKeyForIdOrKey(MatchModel match, String teamRef) {
    if (teamRef == 'team1' || teamRef == match.team1Id) return 'team1';
    if (teamRef == 'team2' || teamRef == match.team2Id) return 'team2';
    return teamRef;
  }

  static String teamNameForKey(MatchModel match, String teamKey) =>
      teamKey == 'team1' ? match.team1Name : match.team2Name;

  static String teamIdForKey(MatchModel match, String teamKey) =>
      teamKey == 'team1' ? match.team1Id : match.team2Id;

  static String otherTeamKey(String teamKey) =>
      teamKey == 'team1' ? 'team2' : 'team1';

  /// Always identifies the team name alongside its innings number (never generic "Innings 1").
  static String inningsLabel(
    TestInningsData inn, {
    bool abbreviated = false,
    bool includeFollowOn = true,
  }) {
    final name = abbreviated ? teamAbbreviation(inn.teamName) : inn.teamName;
    final ord = inn.teamInningsNumber == 2 ? '2nd' : '1st';
    final fo = includeFollowOn && inn.isFollowOn ? ' (f/o)' : '';
    return '$name – $ord Innings$fo';
  }

  static String currentInningsLabel(MatchModel match, {bool abbreviated = false}) {
    final innings = resolveInnings(match);
    if (innings.isNotEmpty) {
      final active = innings.firstWhere(
        (i) => i.inningsNumber == match.currentInnings,
        orElse: () => innings.last,
      );
      return inningsLabel(active, abbreviated: abbreviated);
    }
    final name = match.currentBattingTeam == 'team1'
        ? match.team1Name
        : match.team2Name;
    final display = abbreviated ? teamAbbreviation(name) : name;
    final teamInn = match.currentInnings >= 3 ? 2 : 1;
    final ord = teamInn == 2 ? '2nd' : '1st';
    return '$display – $ord Innings';
  }

  // =========================================================================
  // DAY, SESSION & PLAY STATE HELPERS
  // =========================================================================

  static String sessionName(int session) {
    switch (session) {
      case 1:
        return 'Session 1';
      case 2:
        return 'Session 2';
      case 3:
        return 'Session 3';
      default:
        return 'Session $session';
    }
  }

  static String sessionTimeOfDay(int session) {
    switch (session) {
      case 1:
        return 'Morning';
      case 2:
        return 'Afternoon';
      case 3:
        return 'Evening';
      default:
        return 'Session $session';
    }
  }

  static String daySessionLabel(MatchModel match) {
    if (match.status == 'completed') {
      return match.result != null
          ? formatMatchResult(match)
          : 'Match Completed';
    }
    if (match.status == 'upcoming') {
      return 'Scheduled • ${match.matchDurationDays}-Day Test';
    }
    final day = match.currentDay;
    switch (match.playState) {
      case 'stumps':
        return 'Day ${match.stumpsDay ?? day} – Stumps';
      case 'lunch':
        return 'Day $day – Lunch Break';
      case 'tea':
        return 'Day $day – Tea Break';
      case 'drinks':
        return 'Day $day – Drinks Break';
      case 'rain_delay':
        return 'Day $day – Rain Delay';
      case 'bad_light':
        return 'Day $day – Bad Light';
      case 'follow_on_decision':
        return 'Day $day – Follow-on Decision';
      case 'innings_break':
        return 'Day $day – Innings Break';
      case 'in_play':
      default:
        return 'Day $day – ${sessionName(match.currentSession)}';
    }
  }

  // =========================================================================
  // FOLLOW-ON ELIGIBILITY (MCC LAW 14)
  // =========================================================================

  static int followOnThresholdForDuration({
    int matchDurationDays = 5,
    int? firstPlayDay,
  }) {
    final scheduled = matchDurationDays > 0 ? matchDurationDays : 5;
    final lostStart = (firstPlayDay ?? 1) - 1;
    final remaining = scheduled - (lostStart > 0 ? lostStart : 0);
    final effectiveDays = remaining > 0 ? remaining : 1;
    if (effectiveDays >= 5) return 200;
    if (effectiveDays >= 3) return 150;
    if (effectiveDays == 2) return 100;
    return 75;
  }

  /// Returns true when Innings 2 has ended (all out or declared), decision has not yet
  /// been finalized, and the side batting first leads by at least Law 14 threshold.
  static bool canOfferFollowOnDecision(MatchModel match) {
    if (match.matchFormat != 'Test' || match.followOnDecided) return false;
    final innings = resolveInnings(match);
    if (innings.length < 2) return false;
    final inn1 = innings[0];
    final inn2 = innings[1];
    final threshold = followOnThresholdForDuration(
      matchDurationDays: match.matchDurationDays,
      firstPlayDay: match.firstPlayDay,
    );
    return (inn1.runs - inn2.runs) >= threshold;
  }

  // =========================================================================
  // CHRONOLOGICAL INNINGS RESOLUTION & LEGACY RECONSTRUCTION
  // =========================================================================

  /// Returns the ordered list of Test innings played so far (up to 4).
  /// When `match.testInnings` is empty (legacy Firestore matches), reconstructs
  /// accurate `TestInningsData` from `team1FirstInningsScore`, `team2FirstInningsScore`,
  /// `team1Score`, `team2Score`, `currentInnings`, and `followOnEnforced`.
  static List<TestInningsData> resolveInnings(MatchModel match) {
    if (match.matchFormat != 'Test') return const [];

    if (match.testInnings.isNotEmpty) {
      final sorted = [...match.testInnings]
        ..sort((a, b) => a.inningsNumber.compareTo(b.inningsNumber));
      return sorted;
    }

    // Legacy reconstruction when `testInnings` was not persisted
    final List<TestInningsData> result = [];
    final bool t1BattedFirst = _didTeam1BatFirstLegacy(match);
    final String firstKey = t1BattedFirst ? 'team1' : 'team2';
    final String secondKey = t1BattedFirst ? 'team2' : 'team1';

    final TeamScore? firstInn1Legacy = t1BattedFirst
        ? match.team1FirstInningsScore
        : match.team2FirstInningsScore;
    final TeamScore? secondInn1Legacy = t1BattedFirst
        ? match.team2FirstInningsScore
        : match.team1FirstInningsScore;

    if (match.currentInnings <= 1) {
      final s1 = t1BattedFirst ? match.team1Score : match.team2Score;
      final bowlers1 =
          t1BattedFirst ? match.team2Score.bowlers : match.team1Score.bowlers;
      result.add(TestInningsData(
        inningsNumber: 1,
        teamKey: firstKey,
        teamId: teamIdForKey(match, firstKey),
        teamName: teamNameForKey(match, firstKey),
        teamInningsNumber: 1,
        status: s1.isDeclared
            ? 'declared'
            : (match.status == 'completed' || s1.wickets >= 10
                ? 'completed'
                : 'in_progress'),
        score: s1,
        bowlers: bowlers1,
        partnerships: match.partnerships,
      ));
      return result;
    }

    // Innings 1 completed
    final s1 = firstInn1Legacy ??
        (t1BattedFirst ? match.team1Score : match.team2Score);
    result.add(TestInningsData(
      inningsNumber: 1,
      teamKey: firstKey,
      teamId: teamIdForKey(match, firstKey),
      teamName: teamNameForKey(match, firstKey),
      teamInningsNumber: 1,
      status: s1.isDeclared ? 'declared' : 'completed',
      score: s1,
      bowlers: const [],
    ));

    if (match.currentInnings == 2) {
      final s2 = t1BattedFirst ? match.team2Score : match.team1Score;
      final bowlers2 =
          t1BattedFirst ? match.team1Score.bowlers : match.team2Score.bowlers;
      result.add(TestInningsData(
        inningsNumber: 2,
        teamKey: secondKey,
        teamId: teamIdForKey(match, secondKey),
        teamName: teamNameForKey(match, secondKey),
        teamInningsNumber: 1,
        status: s2.isDeclared
            ? 'declared'
            : (match.status == 'completed' || s2.wickets >= 10
                ? 'completed'
                : 'in_progress'),
        score: s2,
        bowlers: bowlers2,
        partnerships: match.partnerships,
      ));
      return result;
    }

    // Innings 2 completed
    final s2 = secondInn1Legacy ??
        (t1BattedFirst ? match.team2Score : match.team1Score);
    result.add(TestInningsData(
      inningsNumber: 2,
      teamKey: secondKey,
      teamId: teamIdForKey(match, secondKey),
      teamName: teamNameForKey(match, secondKey),
      teamInningsNumber: 1,
      status: s2.isDeclared ? 'declared' : 'completed',
      score: s2,
      bowlers: const [],
    ));

    // Determine follow-on if not explicitly flagged in legacy doc
    final bool isFO = match.followOnEnforced ||
        (match.currentInnings == 3 && match.currentBattingTeam == secondKey) ||
        (match.currentInnings == 4 && match.currentBattingTeam == firstKey);

    final String inn3Key = isFO ? secondKey : firstKey;
    final String inn4Key = isFO ? firstKey : secondKey;

    if (match.currentInnings == 3) {
      final s3 = inn3Key == 'team1' ? match.team1Score : match.team2Score;
      final b3 = inn3Key == 'team1'
          ? match.team2Score.bowlers
          : match.team1Score.bowlers;
      result.add(TestInningsData(
        inningsNumber: 3,
        teamKey: inn3Key,
        teamId: teamIdForKey(match, inn3Key),
        teamName: teamNameForKey(match, inn3Key),
        teamInningsNumber: 2,
        isFollowOn: isFO,
        status: s3.isDeclared
            ? 'declared'
            : (match.status == 'completed' ? 'completed' : 'in_progress'),
        score: s3,
        bowlers: b3,
        partnerships: match.partnerships,
      ));
      return result;
    }

    // Innings 3 completed and 4 active/completed
    final s3 = inn3Key == 'team1' ? match.team1Score : match.team2Score;
    result.add(TestInningsData(
      inningsNumber: 3,
      teamKey: inn3Key,
      teamId: teamIdForKey(match, inn3Key),
      teamName: teamNameForKey(match, inn3Key),
      teamInningsNumber: 2,
      isFollowOn: isFO,
      status: s3.isDeclared ? 'declared' : 'completed',
      score: s3,
      bowlers: const [],
    ));

    final s4 = inn4Key == 'team1' ? match.team1Score : match.team2Score;
    final b4 = inn4Key == 'team1'
        ? match.team2Score.bowlers
        : match.team1Score.bowlers;
    result.add(TestInningsData(
      inningsNumber: 4,
      teamKey: inn4Key,
      teamId: teamIdForKey(match, inn4Key),
      teamName: teamNameForKey(match, inn4Key),
      teamInningsNumber: 2,
      status: s4.isDeclared
          ? 'declared'
          : (match.status == 'completed' ? 'completed' : 'in_progress'),
      score: s4,
      bowlers: b4,
      partnerships: match.partnerships,
    ));

    return result;
  }

  static bool _didTeam1BatFirstLegacy(MatchModel match) {
    if (match.ballByBall.isNotEmpty) {
      for (final b in match.ballByBall) {
        if (b.isSystemEvent || b.battingTeam == 'SYSTEM') continue;
        return b.battingTeam == match.team1Id || b.battingTeam == 'team1';
      }
    }
    if (match.team1FirstInningsScore != null) return true;
    if (match.team2FirstInningsScore != null) return false;
    if (match.currentInnings == 1) return match.currentBattingTeam == 'team1';
    if (match.currentInnings == 2) return match.currentBattingTeam == 'team2';
    return true;
  }

  // =========================================================================
  // LEAD, TRAIL, TARGET & RESULT COMPUTATION
  // =========================================================================

  static TestMatchSituation computeSituation(MatchModel match) {
    final innings = resolveInnings(match);
    int? t1Inn1;
    int? t1Inn2;
    int? t2Inn1;
    int? t2Inn2;

    for (final inn in innings) {
      if (inn.teamKey == 'team1') {
        if (inn.teamInningsNumber == 1) {
          t1Inn1 = inn.runs;
        } else {
          t1Inn2 = inn.runs;
        }
      } else {
        if (inn.teamInningsNumber == 1) {
          t2Inn1 = inn.runs;
        } else {
          t2Inn2 = inn.runs;
        }
      }
    }

    final t1Total = (t1Inn1 ?? 0) + (t1Inn2 ?? 0);
    final t2Total = (t2Inn1 ?? 0) + (t2Inn2 ?? 0);

    final activeKey = match.currentBattingTeam == 'team2' ? 'team2' : 'team1';
    final battingTotal = activeKey == 'team1' ? t1Total : t2Total;
    final bowlingTotal = activeKey == 'team1' ? t2Total : t1Total;
    final battingName = teamNameForKey(match, activeKey);
    final bowlingName = teamNameForKey(match, otherTeamKey(activeKey));
    final diff = battingTotal - bowlingTotal; // +ve: batting leads, -ve: trails

    final threshold = followOnThresholdForDuration(
      matchDurationDays: match.matchDurationDays,
      firstPlayDay: match.firstPlayDay,
    );

    final bool foPossible = match.currentInnings == 2 &&
        !match.followOnDecided &&
        innings.length >= 2 &&
        (innings[0].runs - innings[1].runs) >= threshold;

    int? target4th;
    int? needed;
    if (match.currentInnings == 4) {
      final battingFirstInn = activeKey == 'team1' ? (t1Inn1 ?? 0) : (t2Inn1 ?? 0);
      final targetInInn = (bowlingTotal - battingFirstInn) + 1;
      target4th = match.target ?? (targetInInn > 0 ? targetInInn : 1);
      final activeInnRuns = activeKey == 'team1' ? (t1Inn2 ?? 0) : (t2Inn2 ?? 0);
      final rem = target4th - activeInnRuns;
      needed = rem > 0 ? rem : 0;
    }

    String leadTrailText = '';
    String? chaseText;
    String headline = '';
    String shortBadge = '';

    if (match.status == 'completed' && match.result != null) {
      headline = formatMatchResult(match);
      leadTrailText = headline;
      shortBadge = headline;
    } else if (match.playState == 'follow_on_decision' && innings.length >= 2) {
      final leadTeam = innings[0].teamName;
      final leadBy = innings[0].runs - innings[1].runs;
      leadTrailText = '$leadTeam lead by ${_runsPhrase(leadBy)}';
      headline = '$leadTrailText • Follow-on available';
      shortBadge = '$leadTeam lead by $leadBy (FO option)';
    } else if (match.currentInnings <= 1 && innings.length <= 1) {
      leadTrailText = innings.isNotEmpty
          ? inningsLabel(innings.first)
          : currentInningsLabel(match);
      headline = leadTrailText;
      shortBadge = daySessionLabel(match);
    } else if (match.currentInnings == 4 && needed != null) {
      if (diff < 0) {
        leadTrailText = '$bowlingName lead by ${_runsPhrase(-diff)}';
      } else if (diff == 0) {
        leadTrailText = 'Scores level';
      } else {
        leadTrailText = '$battingName lead by ${_runsPhrase(diff)}';
      }

      if (needed <= 0) {
        chaseText = '$battingName reached the target';
        headline = chaseText;
        shortBadge = headline;
      } else if (diff == 0) {
        chaseText = '$battingName need ${_runsPhrase(needed)} to win';
        headline = 'Scores level • $chaseText';
        shortBadge = 'Need $needed to win';
      } else {
        chaseText = '$battingName need ${_runsPhrase(needed)} to win';
        headline = chaseText;
        shortBadge = '${teamAbbreviation(battingName)} need $needed';
      }
    } else {
      // Innings 2 or 3 (including follow-on)
      if (diff == 0) {
        leadTrailText = 'Scores level';
        headline = leadTrailText;
        shortBadge = 'Scores level';
      } else if (diff > 0) {
        leadTrailText = '$battingName lead by ${_runsPhrase(diff)}';
        headline = leadTrailText;
        shortBadge = '${teamAbbreviation(battingName)} lead by $diff';
      } else {
        if (match.playState == 'innings_break' && innings.length == 2) {
          final inn1 = innings[0];
          final inn2 = innings[1];
          final l = inn1.runs - inn2.runs;
          if (l > 0) {
            leadTrailText = '${inn1.teamName} lead by ${_runsPhrase(l)}';
            headline = leadTrailText;
            shortBadge = '${teamAbbreviation(inn1.teamName)} lead by $l';
          } else if (l < 0) {
            leadTrailText = '${inn2.teamName} lead by ${_runsPhrase(-l)}';
            headline = leadTrailText;
            shortBadge = '${teamAbbreviation(inn2.teamName)} lead by ${-l}';
          } else {
            leadTrailText = 'Scores level after 1st innings';
            headline = leadTrailText;
            shortBadge = 'Scores level';
          }
        } else if (match.playState == 'innings_break' && innings.length == 3) {
          leadTrailText = '$bowlingName lead by ${_runsPhrase(-diff)}';
          headline = leadTrailText;
          shortBadge = '${teamAbbreviation(bowlingName)} lead by ${-diff}';
        } else {
          leadTrailText = '$battingName trail by ${_runsPhrase(-diff)}';
          headline = leadTrailText;
          shortBadge = '${teamAbbreviation(battingName)} trail by ${-diff}';
        }
      }
    }

    return TestMatchSituation(
      team1Total: t1Total,
      team2Total: t2Total,
      team1Inn1: t1Inn1,
      team1Inn2: t1Inn2,
      team2Inn1: t2Inn1,
      team2Inn2: t2Inn2,
      battingTeamTotal: battingTotal,
      bowlingTeamTotal: bowlingTotal,
      battingLead: diff,
      targetForFourthInnings: target4th,
      runsNeededToWin: needed,
      leadTrailText: leadTrailText,
      chaseText: chaseText,
      headline: headline,
      shortBadge: shortBadge,
      isFollowOnPossible: foPossible,
      followOnThreshold: threshold,
    );
  }

  static String _runsPhrase(int n) => '$n run${n == 1 ? '' : 's'}';

  static String formatMatchResult(MatchModel match) {
    final res = match.result;
    if (res == null) return 'Completed';
    if (res.winner == 'Match Drawn') {
      return res.margin.isNotEmpty && res.margin != 'Drawn'
          ? 'Match Drawn (${res.margin})'
          : 'Match Drawn';
    }
    if (res.winner == 'Match Tied' || res.winner == 'tied') {
      return 'Match Tied';
    }
    if (res.winner == 'No Result') {
      return res.margin.isNotEmpty ? 'Match Abandoned (${res.margin})' : 'Match Abandoned';
    }
    final margin = res.margin.trim();
    if (margin.isEmpty) return '${res.winner} won';
    if (margin.toLowerCase().contains('won') ||
        margin.toLowerCase().contains('conced') ||
        margin.toLowerCase().contains('forfeit')) {
      return margin;
    }
    return '${res.winner} won by $margin';
  }

  // =========================================================================
  // PER-TEAM COMPACT SUMMARY STRINGS (MATCH CARD / HEADER)
  // =========================================================================

  static String groupedTeamScoreDisplay(MatchModel match, String teamKey) {
    final innings = resolveInnings(match)
        .where((i) => i.teamKey == teamKey)
        .toList();
    if (innings.isEmpty) {
      final score = teamKey == 'team1' ? match.team1Score : match.team2Score;
      return score.scoreDisplay;
    }
    return innings.map((inn) {
      final isLiveActive = match.status != 'completed' &&
          inn.inningsNumber == match.currentInnings &&
          inn.status == 'in_progress';
      final compact = inn.score.formatCompact(
        isAllOut: !isLiveActive && inn.status == 'completed' && inn.score.wickets >= 10,
      );
      final foSuffix = inn.isFollowOn ? ' (f/o)' : '';
      return '$compact$foSuffix';
    }).join(' & ');
  }

  // =========================================================================
  // BALL FILTERING, FOW & PARTNERSHIPS PER INNINGS
  // =========================================================================

  /// Maps every non-system ball in `match.ballByBall` to a chronological innings number (1..4).
  static List<BallEvent> ballsForInnings(
    MatchModel match,
    int targetInningsNumber,
  ) {
    final List<BallEvent> result = [];
    int inferredInnings = 1;
    String? lastTeamKey;

    for (final ball in match.ballByBall) {
      if (ball.isSystemEvent || ball.battingTeam == 'SYSTEM') continue;

      final int ballInnings;
      if (ball.inningsNumber != null && ball.inningsNumber! > 0) {
        ballInnings = ball.inningsNumber!;
        inferredInnings = ballInnings;
        lastTeamKey = teamKeyForIdOrKey(match, ball.battingTeam);
      } else {
        final thisKey = teamKeyForIdOrKey(match, ball.battingTeam);
        if (lastTeamKey != null && lastTeamKey != thisKey) {
          inferredInnings++;
        }
        lastTeamKey = thisKey;
        ballInnings = inferredInnings;
      }

      if (ballInnings == targetInningsNumber) {
        result.add(ball);
      }
    }
    return result;
  }

  static List<FallOfWicketEntry> fallOfWicketsForInnings(
    MatchModel match,
    TestInningsData inn,
  ) {
    final balls = ballsForInnings(match, inn.inningsNumber);
    final Map<String, String> nameLookup = {
      for (final b in inn.score.batters) b.playerId: b.playerName,
    };

    final List<FallOfWicketEntry> fows = [];
    int cumulativeRuns = 0;
    int wicketCount = 0;
    for (final ball in balls) {
      cumulativeRuns += ball.totalRuns;
      if (ball.wicket != null) {
        wicketCount++;
        final w = ball.wicket!;
        final bName = nameLookup[w.playerId] ??
            (w.playerId == ball.batsmanId && ball.batsmanName.isNotEmpty
                ? ball.batsmanName
                : 'Batter');
        fows.add(FallOfWicketEntry(
          wicketNumber: wicketCount,
          runs: cumulativeRuns,
          overs: '${ball.overNumber}.${ball.ballNumber}',
          batterId: w.playerId,
          batterName: bName,
          dismissalType: w.type,
        ));
      }
    }
    return fows;
  }

  static List<Partnership> partnershipsForInnings(
    MatchModel match,
    TestInningsData inn,
  ) {
    final balls = ballsForInnings(match, inn.inningsNumber);
    if (balls.isEmpty) return inn.partnerships;

    final Map<String, String> nameLookup = {
      for (final b in inn.score.batters) b.playerId: b.playerName,
    };

    final List<Partnership> list = [];
    String p1Id = balls.first.batsmanId;
    String p1Name = nameLookup[p1Id] ?? balls.first.batsmanName;
    String? p2Id;
    String p2Name = '';

    // Identify initial non-striker from batters list or later deliveries before first wicket
    for (final ball in balls) {
      if (ball.wicket != null) break;
      if (ball.batsmanId != p1Id) {
        p2Id = ball.batsmanId;
        p2Name = nameLookup[p2Id] ?? ball.batsmanName;
        break;
      }
    }
    if (p2Id == null && inn.score.batters.length >= 2) {
      for (final b in inn.score.batters) {
        if (b.playerId != p1Id) {
          p2Id = b.playerId;
          p2Name = b.playerName;
          break;
        }
      }
    }

    int pRuns = 0;
    int pBalls = 0;
    int p1Runs = 0;
    int p2Runs = 0;
    final Set<String> outIds = {};

    for (final ball in balls) {
      pRuns += ball.totalRuns;
      if (ball.extraType != 'wide' && ball.extraType != 'no-ball') {
        pBalls++;
      }

      if (ball.batsmanId == p1Id) {
        p1Runs += ball.runs;
      } else if (p2Id == null) {
        p2Id = ball.batsmanId;
        p2Name = nameLookup[p2Id] ?? ball.batsmanName;
        p2Runs += ball.runs;
      } else if (ball.batsmanId == p2Id) {
        p2Runs += ball.runs;
      }

      if (ball.wicket != null) {
        final outId = ball.wicket!.playerId;
        outIds.add(outId);
        list.add(Partnership(
          batter1Id: p1Id,
          batter2Id: p2Id ?? '',
          batter1Name: p1Name,
          batter2Name: p2Name.isNotEmpty ? p2Name : 'Partner',
          runs: pRuns,
          balls: pBalls,
          batter1Runs: p1Runs,
          batter2Runs: p2Runs,
        ));
        // Reset for next stand
        if (outId == p1Id) {
          p1Id = '';
          p1Name = '';
        } else {
          p2Id = null;
          p2Name = '';
        }
        pRuns = 0;
        pBalls = 0;
        p1Runs = 0;
        p2Runs = 0;

        // Reassign surviving batter cleanly into p1 slot if needed
        if (p1Id.isEmpty && p2Id != null) {
          p1Id = p2Id;
          p1Name = p2Name;
          p2Id = null;
          p2Name = '';
        }
        // Try finding next incoming batter from batter order not yet out
        final next = inn.score.batters.where(
          (b) => !outIds.contains(b.playerId) && b.playerId != p1Id,
        );
        if (p1Id.isEmpty && next.isNotEmpty) {
          p1Id = next.first.playerId;
          p1Name = next.first.playerName;
        }
      }
    }

    // Add unbroken stand if any balls/batters remain
    if (pRuns > 0 || pBalls > 0 || (!inn.isComplete && p1Id.isNotEmpty)) {
      list.add(Partnership(
        batter1Id: p1Id,
        batter2Id: p2Id ?? '',
        batter1Name: p1Name,
        batter2Name: p2Name.isNotEmpty ? p2Name : 'Partner',
        runs: pRuns,
        balls: pBalls,
        batter1Runs: p1Runs,
        batter2Runs: p2Runs,
      ));
    }

    return list;
  }

  // =========================================================================
  // STATE SYNC & BALL EVALUATION
  // =========================================================================

  /// Ensures `testInnings` has an entry for `currentInnings`, syncing the live
  /// batting score and fielding bowling stats into that entry and updating
  /// legacy `team1FirstInningsScore`/`team2FirstInningsScore`.
  static MatchModel syncActiveInningsSnapshot(MatchModel match) {
    if (match.matchFormat != 'Test') return match;
    final innings = List<TestInningsData>.from(resolveInnings(match));
    final activeKey = match.currentBattingTeam == 'team2' ? 'team2' : 'team1';
    final isTeam1 = activeKey == 'team1';
    final battingScore = isTeam1 ? match.team1Score : match.team2Score;
    final fieldingBowlers =
        isTeam1 ? match.team2Score.bowlers : match.team1Score.bowlers;

    final int idx =
        innings.indexWhere((i) => i.inningsNumber == match.currentInnings);

    final priorCountForTeam = innings
        .where((i) =>
            i.inningsNumber < match.currentInnings && i.teamKey == activeKey)
        .length;
    final int teamInnNum = idx >= 0
        ? innings[idx].teamInningsNumber
        : math.min(2, priorCountForTeam + 1);
    final bool isFo = idx >= 0
        ? innings[idx].isFollowOn
        : (match.followOnEnforced &&
            match.currentInnings == 3 &&
            teamInnNum == 2);

    final updatedEntry = (idx >= 0
            ? innings[idx]
            : TestInningsData(
                inningsNumber: match.currentInnings,
                teamKey: activeKey,
                teamId: teamIdForKey(match, activeKey),
                teamName: teamNameForKey(match, activeKey),
                teamInningsNumber: teamInnNum,
                isFollowOn: isFo,
                startedDay: match.currentDay,
                startedSession: match.currentSession,
              ))
        .copyWith(
      score: battingScore,
      bowlers: fieldingBowlers,
      partnerships: match.partnerships,
    );

    if (idx >= 0) {
      innings[idx] = updatedEntry;
    } else {
      innings.add(updatedEntry);
      innings.sort((a, b) => a.inningsNumber.compareTo(b.inningsNumber));
    }

    return _withSyncedLegacyScores(match.copyWith(testInnings: innings));
  }

  static MatchModel _withSyncedLegacyScores(MatchModel match) {
    final innings = match.testInnings;
    TeamScore? t1Inn1;
    TeamScore? t2Inn1;
    for (final inn in innings) {
      if (inn.teamKey == 'team1' && inn.teamInningsNumber == 1) {
        t1Inn1 = inn.score;
      } else if (inn.teamKey == 'team2' && inn.teamInningsNumber == 1) {
        t2Inn1 = inn.score;
      }
    }
    return match.copyWith(
      team1FirstInningsScore: t1Inn1 ?? match.team1FirstInningsScore,
      team2FirstInningsScore: t2Inn1 ?? match.team2FirstInningsScore,
    );
  }

  /// Evaluates Test match rules right after a ball is scored in `updatedMatch`.
  static TestTransitionResult evaluateAfterBall(
    MatchModel updatedMatch, {
    DateTime? timestamp,
  }) {
    final now = timestamp ?? DateTime.now();
    var m = syncActiveInningsSnapshot(updatedMatch);
    if (m.firstPlayDay == null) {
      m = m.copyWith(firstPlayDay: m.currentDay);
    }

    final activeKey = m.currentBattingTeam == 'team2' ? 'team2' : 'team1';
    final activeScore = activeKey == 'team1' ? m.team1Score : m.team2Score;
    final bool isAllOut = activeScore.wickets >= 10;

    final sit = computeSituation(m);
    if (m.currentInnings == 4) {
      final target = sit.targetForFourthInnings ?? m.target;
      if (target != null && activeScore.runs >= target) {
        final wicketsRemaining = math.max(1, 10 - activeScore.wickets);
        final margin =
            '$wicketsRemaining wicket${wicketsRemaining == 1 ? '' : 's'}';
        final winnerId = teamIdForKey(m, activeKey);
        final winnerName = teamNameForKey(m, activeKey);
        m = _markActiveInningsComplete(m, declared: false);
        m = m.copyWith(
          status: 'completed',
          playState: 'completed',
          winnerTeamId: winnerId,
          winningMarginField: margin,
          result: MatchResult(
            winner: winnerName,
            margin: margin,
            manOfMatch: m.result?.manOfMatch ?? '',
          ),
          timelineEvents: [
            ...m.timelineEvents,
            _makeTimeline(
              type: 'match_completed',
              title: 'Match Result',
              description: '$winnerName won by $margin',
              match: m,
              timestamp: now,
              scoreDisplay: activeScore.scoreDisplay,
              leadTrailDisplay: '$winnerName won by $margin',
            ),
          ],
        );
        return TestTransitionResult(
          match: m,
          matchCompleted: true,
          inningsEnded: true,
          announcement: '$winnerName won by $margin',
        );
      }
    }

    if (!isAllOut) {
      return TestTransitionResult(match: m);
    }

    // Active innings just concluded by all-out
    return _handleInningsClosed(m, isDeclaration: false, timestamp: now);
  }

  // =========================================================================
  // DECLARATION
  // =========================================================================

  static String? declarationValidationError(MatchModel match) {
    if (match.matchFormat != 'Test') {
      return 'Declarations are only permitted in Test cricket.';
    }
    if (match.status == 'completed') {
      return 'Match is already completed.';
    }
    if (match.followOnDecisionPending) {
      return 'Complete the follow-on decision before starting or declaring the next innings.';
    }
    if (match.playState == 'stumps') {
      return 'Play is currently at Stumps. Reopen the day or start the next day first.';
    }
    if (match.playState == 'innings_break') {
      return 'The current innings has already ended.';
    }
    final activeInn = resolveInnings(match)
        .where((i) => i.inningsNumber == match.currentInnings)
        .toList();
    if (activeInn.isNotEmpty && activeInn.first.isComplete) {
      return 'This innings is already completed.';
    }
    return null;
  }

  /// Declares the current batting innings closed without recording fake outs,
  /// preserves exact score/overs, logs timeline + commentary event, and resolves
  /// next innings / follow-on decision / innings defeat / win/draw state.
  static TestTransitionResult declareCurrentInnings(
    MatchModel match, {
    DateTime? timestamp,
  }) {
    final err = declarationValidationError(match);
    if (err != null) {
      throw StateError(err);
    }
    final now = timestamp ?? DateTime.now();
    var m = syncActiveInningsSnapshot(match);

    final activeKey = m.currentBattingTeam == 'team2' ? 'team2' : 'team1';
    final activeName = teamNameForKey(m, activeKey);
    final activeScore = (activeKey == 'team1' ? m.team1Score : m.team2Score)
        .copyWith(isDeclared: true);

    m = m.copyWith(
      team1Score: activeKey == 'team1' ? activeScore : m.team1Score,
      team2Score: activeKey == 'team2' ? activeScore : m.team2Score,
    );
    m = _markActiveInningsComplete(m, declared: true);

    final sitAfterDeclare = computeSituation(m);
    final activeInn = resolveInnings(m)
        .firstWhere((i) => i.inningsNumber == m.currentInnings);
    final declScoreText = activeScore.scoreDisplay;
    final declDesc =
        '$activeName declared their ${ordinal(activeInn.teamInningsNumber)} innings at $declScoreText (${activeScore.oversDisplay} ov)';

    m = m.copyWith(
      timelineEvents: [
        ...m.timelineEvents,
        _makeTimeline(
          type: 'declaration',
          title: 'Innings Declared',
          description: declDesc,
          match: m,
          timestamp: now,
          teamId: teamIdForKey(m, activeKey),
          teamName: activeName,
          teamInningsNumber: activeInn.teamInningsNumber,
          scoreDisplay: declScoreText,
          leadTrailDisplay: sitAfterDeclare.headline,
        ),
      ],
    );

    final closedRes =
        _handleInningsClosed(m, isDeclaration: true, timestamp: now);
    return TestTransitionResult(
      match: closedRes.match,
      matchCompleted: closedRes.matchCompleted,
      inningsEnded: true,
      followOnPromptRequired: closedRes.followOnPromptRequired,
      announcement: declDesc,
    );
  }

  static TestTransitionResult _handleInningsClosed(
    MatchModel match, {
    required bool isDeclaration,
    required DateTime timestamp,
  }) {
    var m = _markActiveInningsComplete(match, declared: isDeclaration);
    final innings = resolveInnings(m);
    final currentInn = innings.firstWhere(
      (i) => i.inningsNumber == m.currentInnings,
      orElse: () => innings.last,
    );

    // Log innings_end event (declaration already added declaration event)
    if (!isDeclaration) {
      final sit = computeSituation(m);
      m = m.copyWith(
        timelineEvents: [
          ...m.timelineEvents,
          _makeTimeline(
            type: 'innings_end',
            title: '${inningsLabel(currentInn)} Complete',
            description:
                '${inningsLabel(currentInn)} ended on ${currentInn.scoreWithDeclared} (${currentInn.score.oversDisplay} overs)',
            match: m,
            timestamp: timestamp,
            teamId: currentInn.teamId,
            teamName: currentInn.teamName,
            teamInningsNumber: currentInn.teamInningsNumber,
            scoreDisplay: currentInn.scoreWithDeclared,
            leadTrailDisplay: sit.headline,
          ),
        ],
      );
    }

    // Case A: End of Innings 1 -> automatically transition to Innings Break (or ready for Inn 2)
    if (m.currentInnings == 1) {
      m = m.copyWith(
        playState: 'innings_break',
        clearCurrentStriker: true,
        clearCurrentNonStriker: true,
        clearCurrentBowler: true,
        clearCurrentPartnership: true,
      );
      return TestTransitionResult(
        match: m,
        inningsEnded: true,
        announcement:
            '${inningsLabel(currentInn)} ended at ${currentInn.scoreWithDeclared}',
      );
    }

    // Case B: End of Innings 2 -> Check Law 14 follow-on eligibility!
    if (m.currentInnings == 2 && innings.length >= 2) {
      final inn1 = innings[0];
      final inn2 = innings[1];
      final lead = inn1.runs - inn2.runs;
      final threshold = followOnThresholdForDuration(
        matchDurationDays: m.matchDurationDays,
        firstPlayDay: m.firstPlayDay,
      );

      if (lead >= threshold && !m.followOnDecided) {
        m = m.copyWith(
          followOnDecisionPending: true,
          playState: 'follow_on_decision',
          clearCurrentStriker: true,
          clearCurrentNonStriker: true,
          clearCurrentBowler: true,
          clearCurrentPartnership: true,
          timelineEvents: [
            ...m.timelineEvents,
            _makeTimeline(
              type: 'follow_on_eligible',
              title: 'Follow-On Eligible',
              description:
                  '${inn1.teamName} lead by $lead runs (minimum $threshold required) and may enforce the follow-on.',
              match: m,
              timestamp: timestamp,
              teamId: inn1.teamId,
              teamName: inn1.teamName,
              scoreDisplay: inn2.scoreWithDeclared,
              leadTrailDisplay: '${inn1.teamName} lead by ${_runsPhrase(lead)}',
            ),
          ],
        );
        return TestTransitionResult(
          match: m,
          inningsEnded: true,
          followOnPromptRequired: true,
          announcement:
              '${inn1.teamName} lead by $lead runs and can enforce the follow-on.',
        );
      }

      // Not eligible for follow-on -> proceed to Innings Break before normal Innings 3
      m = m.copyWith(
        followOnDecided: true,
        followOnEnforced: false,
        followOnDecisionPending: false,
        playState: 'innings_break',
        clearCurrentStriker: true,
        clearCurrentNonStriker: true,
        clearCurrentBowler: true,
        clearCurrentPartnership: true,
      );
      return TestTransitionResult(
        match: m,
        inningsEnded: true,
        announcement:
            '${inningsLabel(currentInn)} ended at ${currentInn.scoreWithDeclared}',
      );
    }

    // Case C: End of Innings 3 -> Check Innings Victory OR set 4th-innings Target!
    if (m.currentInnings == 3 && innings.length >= 3) {
      final inn3 = innings[2];

      final twiceTeamKey = inn3.teamKey;
      final onceTeamKey = otherTeamKey(twiceTeamKey);

      final twiceTotal = innings
          .where((i) => i.teamKey == twiceTeamKey)
          .fold<int>(0, (sum, i) => sum + i.runs);
      final onceTotal = innings
          .where((i) => i.teamKey == onceTeamKey)
          .fold<int>(0, (sum, i) => sum + i.runs);

      // Strictly `<` here! Exact equality (`twiceTotal == onceTotal`) means target 1 run in Innings 4.
      if (twiceTotal < onceTotal) {
        final deficit = onceTotal - twiceTotal;
        final margin = 'an innings and ${_runsPhrase(deficit)}';
        final winnerId = teamIdForKey(m, onceTeamKey);
        final winnerName = teamNameForKey(m, onceTeamKey);
        m = m.copyWith(
          status: 'completed',
          playState: 'completed',
          winnerTeamId: winnerId,
          winningMarginField: margin,
          result: MatchResult(
            winner: winnerName,
            margin: margin,
            manOfMatch: m.result?.manOfMatch ?? '',
          ),
          clearCurrentStriker: true,
          clearCurrentNonStriker: true,
          clearCurrentBowler: true,
          clearCurrentPartnership: true,
          timelineEvents: [
            ...m.timelineEvents,
            _makeTimeline(
              type: 'match_completed',
              title: 'Innings Victory',
              description: '$winnerName won by $margin',
              match: m,
              timestamp: timestamp,
              teamId: winnerId,
              teamName: winnerName,
              scoreDisplay: inn3.scoreWithDeclared,
              leadTrailDisplay: '$winnerName won by $margin',
            ),
          ],
        );
        return TestTransitionResult(
          match: m,
          matchCompleted: true,
          inningsEnded: true,
          announcement: '$winnerName won by $margin',
        );
      }

      // Otherwise team that only batted once needs (twiceTotal - onceTotal) + 1 in Innings 4!
      final int target = (twiceTotal - onceTotal) + 1;
      final String chasingName = teamNameForKey(m, onceTeamKey);
      m = m.copyWith(
        target: target,
        playState: 'innings_break',
        clearCurrentStriker: true,
        clearCurrentNonStriker: true,
        clearCurrentBowler: true,
        clearCurrentPartnership: true,
      );
      return TestTransitionResult(
        match: m,
        inningsEnded: true,
        announcement:
            '$chasingName need ${_runsPhrase(target)} to win (Target: $target)',
      );
    }

    // Case D: End of Innings 4 (all out or declared) -> Compare aggregates!
    final sit = computeSituation(m);
    final chasingKey = m.currentBattingTeam == 'team2' ? 'team2' : 'team1';
    final defendingKey = otherTeamKey(chasingKey);

    if (sit.battingTeamTotal > sit.bowlingTeamTotal) {
      // Defensive check: declared or completed with runs already past target
      final wkts = math.max(1, 10 - currentInn.score.wickets);
      final margin = '$wkts wicket${wkts == 1 ? '' : 's'}';
      final winnerId = teamIdForKey(m, chasingKey);
      final winnerName = teamNameForKey(m, chasingKey);
      m = m.copyWith(
        status: 'completed',
        playState: 'completed',
        winnerTeamId: winnerId,
        winningMarginField: margin,
        result: MatchResult(
          winner: winnerName,
          margin: margin,
          manOfMatch: m.result?.manOfMatch ?? '',
        ),
      );
      return TestTransitionResult(
        match: m,
        matchCompleted: true,
        inningsEnded: true,
        announcement: '$winnerName won by $margin',
      );
    } else if (sit.battingTeamTotal == sit.bowlingTeamTotal) {
      m = m.copyWith(
        status: 'completed',
        playState: 'completed',
        winnerTeamId: 'tied',
        winningMarginField: 'Match Tied',
        result: MatchResult(
          winner: 'Match Tied',
          margin: 'Tied',
          manOfMatch: m.result?.manOfMatch ?? '',
        ),
        timelineEvents: [
          ...m.timelineEvents,
          _makeTimeline(
            type: 'match_completed',
            title: 'Match Tied',
            description: 'Scores finish level at ${sit.battingTeamTotal} runs each.',
            match: m,
            timestamp: timestamp,
            scoreDisplay: currentInn.scoreWithDeclared,
            leadTrailDisplay: 'Match Tied',
          ),
        ],
      );
      return TestTransitionResult(
        match: m,
        matchCompleted: true,
        inningsEnded: true,
        announcement: 'Match Tied!',
      );
    } else {
      final marginRuns = sit.bowlingTeamTotal - sit.battingTeamTotal;
      final margin = _runsPhrase(marginRuns);
      final winnerId = teamIdForKey(m, defendingKey);
      final winnerName = teamNameForKey(m, defendingKey);
      m = m.copyWith(
        status: 'completed',
        playState: 'completed',
        winnerTeamId: winnerId,
        winningMarginField: margin,
        result: MatchResult(
          winner: winnerName,
          margin: margin,
          manOfMatch: m.result?.manOfMatch ?? '',
        ),
        timelineEvents: [
          ...m.timelineEvents,
          _makeTimeline(
            type: 'match_completed',
            title: 'Match Result',
            description: '$winnerName won by $margin',
            match: m,
            timestamp: timestamp,
            teamId: winnerId,
            teamName: winnerName,
            scoreDisplay: currentInn.scoreWithDeclared,
            leadTrailDisplay: '$winnerName won by $margin',
          ),
        ],
      );
      return TestTransitionResult(
        match: m,
        matchCompleted: true,
        inningsEnded: true,
        announcement: '$winnerName won by $margin',
      );
    }
  }

  static MatchModel _markActiveInningsComplete(
    MatchModel match, {
    required bool declared,
  }) {
    final innings = List<TestInningsData>.from(resolveInnings(match));
    final idx =
        innings.indexWhere((i) => i.inningsNumber == match.currentInnings);
    if (idx < 0) return match;

    final existing = innings[idx];
    final markedScore = existing.score.copyWith(
      isDeclared: declared || existing.score.isDeclared,
      batters: existing.score.batters
          .map((b) => b.copyWith(isPlaying: false, isOnStrike: false))
          .toList(),
    );
    innings[idx] = existing.copyWith(
      status: declared ? 'declared' : 'completed',
      score: markedScore,
      endedDay: match.currentDay,
      endedSession: match.currentSession,
    );

    final isTeam1 = existing.teamKey == 'team1';
    return _withSyncedLegacyScores(match.copyWith(
      testInnings: innings,
      team1Score: isTeam1 ? markedScore : match.team1Score,
      team2Score: !isTeam1 ? markedScore : match.team2Score,
    ));
  }

  // =========================================================================
  // FOLLOW-ON DECISION & STARTING NEXT INNINGS
  // =========================================================================

  /// Irreversibly records whether the leading captain enforces or declines follow-on
  /// after Innings 2 and initializes Innings 3 with the exact resulting batting side.
  static TestTransitionResult applyFollowOnDecision(
    MatchModel match, {
    required bool enforce,
    DateTime? timestamp,
  }) {
    if (match.matchFormat != 'Test') {
      throw StateError('Follow-on only applies to Test matches.');
    }
    if (match.followOnDecided) {
      throw StateError(
          'Follow-on decision has already been confirmed and cannot be reversed.');
    }
    if (!canOfferFollowOnDecision(match)) {
      throw StateError('Follow-on threshold has not been met.');
    }

    final now = timestamp ?? DateTime.now();
    final innings = List<TestInningsData>.from(resolveInnings(match));
    final inn1 = innings[0];
    final inn2 = innings[1];
    final lead = inn1.runs - inn2.runs;

    final nextBattingKey = enforce ? inn2.teamKey : inn1.teamKey;
    final nextBowlingKey = otherTeamKey(nextBattingKey);
    final nextTeamName = teamNameForKey(match, nextBattingKey);
    final nextTeamId = teamIdForKey(match, nextBattingKey);

    final desc = enforce
        ? '${inn1.teamName} (lead $lead runs) enforced the follow-on. $nextTeamName to bat 2nd innings.'
        : '${inn1.teamName} (lead $lead runs) declined the follow-on and will bat their 2nd innings.';

    var m = match.copyWith(
      followOnDecided: true,
      followOnEnforced: enforce,
      followOnDecisionPending: false,
      timelineEvents: [
        ...match.timelineEvents,
        _makeTimeline(
          type: enforce ? 'follow_on_enforced' : 'follow_on_declined',
          title: enforce ? 'Follow-On Enforced' : 'Follow-On Declined',
          description: desc,
          match: match,
          timestamp: now,
          teamId: nextTeamId,
          teamName: nextTeamName,
          teamInningsNumber: 2,
          followOnEnforced: enforce,
          leadTrailDisplay: '${inn1.teamName} lead by ${_runsPhrase(lead)}',
        ),
      ],
    );

    m = _initializeNextTestInnings(
      m,
      nextInningsNumber: 3,
      battingTeamKey: nextBattingKey,
      bowlingTeamKey: nextBowlingKey,
      teamInningsNumber: 2,
      isFollowOn: enforce,
      target: null,
      timestamp: now,
    );

    return TestTransitionResult(
      match: m,
      announcement: desc,
    );
  }

  /// Advances from `innings_break` (or manual/auto innings completion) to the
  /// next Test innings following standard sequence or confirmed follow-on order.
  static TestTransitionResult advanceToNextInnings(
    MatchModel match, {
    bool? enforceFollowOnIfEligible,
    DateTime? timestamp,
  }) {
    final now = timestamp ?? DateTime.now();
    var m = syncActiveInningsSnapshot(match);

    if (m.currentInnings == 2 && m.followOnDecisionPending) {
      if (enforceFollowOnIfEligible == null) {
        throw StateError('Follow-on decision is required before starting 3rd innings.');
      }
      return applyFollowOnDecision(
        m,
        enforce: enforceFollowOnIfEligible,
        timestamp: now,
      );
    }

    if (m.currentInnings == 2 &&
        !m.followOnDecided &&
        canOfferFollowOnDecision(m)) {
      if (enforceFollowOnIfEligible != null) {
        return applyFollowOnDecision(
          m,
          enforce: enforceFollowOnIfEligible,
          timestamp: now,
        );
      }
      return TestTransitionResult(
        match: m.copyWith(
          followOnDecisionPending: true,
          playState: 'follow_on_decision',
        ),
        followOnPromptRequired: true,
        announcement: 'Follow-on eligible – awaiting decision.',
      );
    }

    final innings = resolveInnings(m);
    if (m.currentInnings >= 4) {
      throw StateError('Test match cannot exceed 4 innings.');
    }

    // Ensure current active innings is marked completed if not declared
    if (innings.isNotEmpty) {
      final currIdx =
          innings.indexWhere((i) => i.inningsNumber == m.currentInnings);
      if (currIdx >= 0 && !innings[currIdx].isComplete) {
        m = _markActiveInningsComplete(m, declared: false);
      }
    }

    final updatedInnings = resolveInnings(m);
    final int nextInnNum = m.currentInnings + 1;
    final String inn1Key =
        updatedInnings.isNotEmpty ? updatedInnings[0].teamKey : 'team1';
    final String inn2Key = updatedInnings.length >= 2
        ? updatedInnings[1].teamKey
        : otherTeamKey(inn1Key);

    late final String nextBattingKey;
    late final int teamInnNum;
    late final bool isFo;
    int? nextTarget;

    if (nextInnNum == 2) {
      nextBattingKey = otherTeamKey(inn1Key);
      teamInnNum = 1;
      isFo = false;
    } else if (nextInnNum == 3) {
      isFo = m.followOnEnforced;
      nextBattingKey = isFo ? inn2Key : inn1Key;
      teamInnNum = 2;
      m = m.copyWith(followOnDecided: true);
    } else {
      // Innings 4
      final String inn3Key = updatedInnings.length >= 3
          ? updatedInnings[2].teamKey
          : (m.followOnEnforced ? inn2Key : inn1Key);
      nextBattingKey = otherTeamKey(inn3Key);
      teamInnNum = 2;
      isFo = false;

      // Recompute 4th innings target cleanly
      final onceTotal = updatedInnings
          .where((i) => i.teamKey == nextBattingKey)
          .fold<int>(0, (s, i) => s + i.runs);
      final twiceTotal = updatedInnings
          .where((i) => i.teamKey == inn3Key)
          .fold<int>(0, (s, i) => s + i.runs);
      nextTarget = math.max(1, (twiceTotal - onceTotal) + 1);
    }

    final initialized = _initializeNextTestInnings(
      m,
      nextInningsNumber: nextInnNum,
      battingTeamKey: nextBattingKey,
      bowlingTeamKey: otherTeamKey(nextBattingKey),
      teamInningsNumber: teamInnNum,
      isFollowOn: isFo,
      target: nextTarget,
      timestamp: now,
    );

    final newInn = resolveInnings(initialized)
        .firstWhere((i) => i.inningsNumber == nextInnNum);
    return TestTransitionResult(
      match: initialized,
      announcement: '${inningsLabel(newInn)} begins',
    );
  }

  static MatchModel _initializeNextTestInnings(
    MatchModel match, {
    required int nextInningsNumber,
    required String battingTeamKey,
    required String bowlingTeamKey,
    required int teamInningsNumber,
    required bool isFollowOn,
    required int? target,
    required DateTime timestamp,
  }) {
    final existingInnings = List<TestInningsData>.from(resolveInnings(match));
    final freshBattingScore = TeamScore.empty();

    // Preserve previous innings of bowling team on teamXScore? Look:
    // The bowling team's most recent completed innings score stays visible,
    // with its `bowlers` cleared for THIS new innings so per-innings figures start clean.
    final prevBowlingInn = existingInnings.lastWhere(
      (i) => i.teamKey == bowlingTeamKey,
      orElse: () => TestInningsData(
        inningsNumber: nextInningsNumber - 1,
        teamKey: bowlingTeamKey,
        teamId: teamIdForKey(match, bowlingTeamKey),
        teamName: teamNameForKey(match, bowlingTeamKey),
        teamInningsNumber: 1,
      ),
    );
    final bowlingTeamScoreForLive = prevBowlingInn.score.copyWith(bowlers: []);

    final newInnData = TestInningsData(
      inningsNumber: nextInningsNumber,
      teamKey: battingTeamKey,
      teamId: teamIdForKey(match, battingTeamKey),
      teamName: teamNameForKey(match, battingTeamKey),
      teamInningsNumber: teamInningsNumber,
      isFollowOn: isFollowOn,
      status: 'in_progress',
      score: freshBattingScore,
      bowlers: const [],
      partnerships: const [],
      startedDay: match.currentDay,
      startedSession: match.currentSession,
    );

    existingInnings.removeWhere((i) => i.inningsNumber == nextInningsNumber);
    existingInnings.add(newInnData);
    existingInnings.sort((a, b) => a.inningsNumber.compareTo(b.inningsNumber));

    final isTeam1Batting = battingTeamKey == 'team1';
    var nextMatch = match.copyWith(
      currentInnings: nextInningsNumber,
      currentBattingTeam: battingTeamKey,
      bowlingTeam: bowlingTeamKey,
      currentOver: 0,
      currentBall: 0,
      playState: 'in_play',
      partnerships: const [],
      target: target,
      clearTarget: target == null,
      clearCurrentStriker: true,
      clearCurrentNonStriker: true,
      clearCurrentBowler: true,
      clearCurrentPartnership: true,
      clearLastWicket: true,
      team1Score: isTeam1Batting ? freshBattingScore : bowlingTeamScoreForLive,
      team2Score: !isTeam1Batting ? freshBattingScore : bowlingTeamScoreForLive,
      testInnings: existingInnings,
      timelineEvents: [
        ...match.timelineEvents,
        _makeTimeline(
          type: 'innings_start',
          title: inningsLabel(newInnData),
          description: isFollowOn
              ? '${inningsLabel(newInnData)} underway (Follow-on enforced)'
              : target != null
                  ? '${inningsLabel(newInnData)} underway • Target: $target'
                  : '${inningsLabel(newInnData)} underway',
          match: match,
          timestamp: timestamp,
          inningsNumber: nextInningsNumber,
          teamInningsNumber: teamInningsNumber,
          teamId: teamIdForKey(match, battingTeamKey),
          teamName: teamNameForKey(match, battingTeamKey),
          followOnEnforced: isFollowOn ? true : null,
        ),
      ],
    );

    return _withSyncedLegacyScores(nextMatch);
  }

  // =========================================================================
  // DAY & SESSION MANAGEMENT (STUMPS, START NEXT DAY, REOPEN, BREAKS)
  // =========================================================================

  static MatchModel endDayStumps(
    MatchModel match, {
    DateTime? timestamp,
  }) {
    if (match.matchFormat != 'Test') {
      throw StateError('Day / Stumps management only applies to Test matches.');
    }
    if (match.status == 'completed') {
      throw StateError('Match is already completed.');
    }
    final now = timestamp ?? DateTime.now();
    final synced = syncActiveInningsSnapshot(match);
    final sit = computeSituation(synced);
    final day = synced.currentDay;
    final activeInn = resolveInnings(synced)
        .where((i) => i.inningsNumber == synced.currentInnings)
        .toList();
    final activeScoreStr =
        activeInn.isNotEmpty ? '${activeInn.first.teamName} ${activeInn.first.scoreWithDeclared}' : '';

    return synced.copyWith(
      playState: 'stumps',
      stumpsDay: day,
      clearInterruptionReason: true,
      updatedAt: now,
      timelineEvents: [
        ...synced.timelineEvents,
        _makeTimeline(
          type: 'day_end_stumps',
          title: 'Stumps – Day $day',
          description:
              'End of Day $day play (${sessionName(synced.currentSession)}). ${activeScoreStr.isNotEmpty ? "$activeScoreStr. " : ""}${sit.headline}',
          match: synced,
          timestamp: now,
          dayNumber: day,
          sessionNumber: synced.currentSession,
          scoreDisplay: activeInn.isNotEmpty ? activeInn.first.scoreWithDeclared : null,
          leadTrailDisplay: sit.headline,
        ),
      ],
    );
  }

  static MatchModel startNextDay(
    MatchModel match, {
    int? targetDay,
    DateTime? timestamp,
  }) {
    if (match.matchFormat != 'Test') {
      throw StateError('Day management only applies to Test matches.');
    }
    if (match.status == 'completed') {
      throw StateError('Match is already completed.');
    }
    final now = timestamp ?? DateTime.now();
    final int nextDay = targetDay ?? (match.currentDay + 1);
    if (nextDay > match.maxScheduledDays) {
      throw StateError(
          'Cannot exceed scheduled match duration (${match.maxScheduledDays} day${match.maxScheduledDays == 1 ? '' : 's'}). Use End Match / Draw if play has concluded.');
    }

    final restoredState = match.followOnDecisionPending
        ? 'follow_on_decision'
        : 'in_play';
    final sit = computeSituation(match);

    return match.copyWith(
      currentDay: nextDay,
      currentSession: 1,
      playState: restoredState,
      clearStumpsDay: true,
      clearInterruptionReason: true,
      updatedAt: now,
      timelineEvents: [
        ...match.timelineEvents,
        _makeTimeline(
          type: 'day_start',
          title: 'Day $nextDay Begins',
          description: 'Day $nextDay – Session 1 (Morning) underway. ${sit.headline}',
          match: match,
          timestamp: now,
          dayNumber: nextDay,
          sessionNumber: 1,
          leadTrailDisplay: sit.headline,
        ),
      ],
    );
  }

  static MatchModel reopenDay(
    MatchModel match, {
    int? session,
    DateTime? timestamp,
  }) {
    if (match.matchFormat != 'Test' || match.playState != 'stumps') {
      throw StateError('Only a day ended at Stumps can be reopened.');
    }
    final now = timestamp ?? DateTime.now();
    final day = match.stumpsDay ?? match.currentDay;
    final sess = session ?? match.currentSession;

    return match.copyWith(
      currentDay: day,
      currentSession: sess,
      playState: match.followOnDecisionPending ? 'follow_on_decision' : 'in_play',
      clearStumpsDay: true,
      clearInterruptionReason: true,
      updatedAt: now,
      timelineEvents: [
        ...match.timelineEvents,
        _makeTimeline(
          type: 'day_reopened',
          title: 'Day $day Reopened',
          description: 'Scorer reopened Day $day (${sessionName(sess)}) from Stumps.',
          match: match,
          timestamp: now,
          dayNumber: day,
          sessionNumber: sess,
        ),
      ],
    );
  }

  static MatchModel updateSessionState(
    MatchModel match, {
    int? dayNumber,
    int? sessionNumber,
    String? playState,
    String? reason,
    DateTime? timestamp,
  }) {
    if (match.matchFormat != 'Test') return match;
    final now = timestamp ?? DateTime.now();
    final nextDay = (dayNumber ?? match.currentDay).clamp(1, match.maxScheduledDays);
    final nextSession = (sessionNumber ?? match.currentSession).clamp(1, 3);
    final nextPlayState = playState ?? match.playState;

    String eventType = 'session_change';
    String title = 'Day $nextDay – ${sessionName(nextSession)}';
    String desc = 'Updated to Day $nextDay – ${sessionName(nextSession)} (${sessionTimeOfDay(nextSession)})';

    if (nextPlayState == 'lunch' || nextPlayState == 'tea' || nextPlayState == 'drinks') {
      eventType = 'break_start';
      final label = nextPlayState[0].toUpperCase() + nextPlayState.substring(1);
      title = '$label Break – Day $nextDay';
      desc = '$label taken on Day $nextDay (${sessionName(nextSession)})';
    } else if (nextPlayState == 'rain_delay' || nextPlayState == 'bad_light') {
      eventType = 'interruption';
      final label = nextPlayState == 'rain_delay' ? 'Rain Delay' : 'Bad Light';
      title = '$label – Day $nextDay';
      desc = reason != null && reason.isNotEmpty
          ? 'Play suspended: $label ($reason)'
          : 'Play suspended due to ${label.toLowerCase()} on Day $nextDay';
    } else if (nextPlayState == 'in_play' && match.playState != 'in_play') {
      eventType = 'resume_play';
      title = 'Play Resumed – Day $nextDay';
      desc = 'Play resumed in ${sessionName(nextSession)} on Day $nextDay';
    }

    return match.copyWith(
      currentDay: nextDay,
      currentSession: nextSession,
      playState: nextPlayState,
      interruptionReason: reason,
      clearInterruptionReason: reason == null && nextPlayState == 'in_play',
      clearStumpsDay: nextPlayState == 'in_play',
      updatedAt: now,
      timelineEvents: [
        ...match.timelineEvents,
        _makeTimeline(
          type: eventType,
          title: title,
          description: desc,
          match: match,
          timestamp: now,
          dayNumber: nextDay,
          sessionNumber: nextSession,
        ),
      ],
    );
  }

  /// Handles Draw, Tie, Conceded, Forfeited, Abandoned/No Result cleanly for Test matches.
  static MatchModel completeWithManualResult(
    MatchModel match, {
    required String resultType, // 'draw', 'tie', 'conceded', 'forfeited', 'no_result', 'won'
    String? winnerTeamId,
    String? customMargin,
    DateTime? timestamp,
  }) {
    final now = timestamp ?? DateTime.now();
    var m = syncActiveInningsSnapshot(match);

    String winner = 'Match Drawn';
    String margin = customMargin?.trim() ?? '';
    String? winId;

    switch (resultType) {
      case 'draw':
        winner = 'Match Drawn';
        margin = margin.isEmpty ? 'Drawn' : margin;
        winId = null;
        break;
      case 'tie':
        winner = 'Match Tied';
        margin = margin.isEmpty ? 'Tied' : margin;
        winId = 'tied';
        break;
      case 'no_result':
        winner = 'No Result';
        margin = margin.isEmpty ? 'Abandoned / Rain' : margin;
        winId = null;
        break;
      case 'conceded':
      case 'forfeited':
      case 'won':
      default:
        winId = winnerTeamId;
        winner = winnerTeamId == m.team1Id
            ? m.team1Name
            : (winnerTeamId == m.team2Id ? m.team2Name : 'Match Drawn');
        if (margin.isEmpty) {
          margin = resultType == 'conceded'
              ? 'Match Conceded'
              : (resultType == 'forfeited' ? 'Match Forfeited' : 'Completed');
        }
    }

    final resultDesc = (winner == 'Match Drawn' || winner == 'Match Tied' || winner == 'No Result')
        ? (margin.isNotEmpty && margin != 'Drawn' && margin != 'Tied'
            ? '$winner ($margin)'
            : winner)
        : '$winner won ($margin)';

    return m.copyWith(
      status: 'completed',
      playState: 'completed',
      winnerTeamId: winId,
      winningMarginField: margin,
      result: MatchResult(
        winner: winner,
        margin: margin,
        manOfMatch: m.result?.manOfMatch ?? '',
      ),
      clearCurrentStriker: true,
      clearCurrentNonStriker: true,
      clearCurrentBowler: true,
      clearCurrentPartnership: true,
      updatedAt: now,
      timelineEvents: [
        ...m.timelineEvents,
        _makeTimeline(
          type: 'match_completed',
          title: 'Match Concluded',
          description: resultDesc,
          match: m,
          timestamp: now,
          teamId: winId,
          teamName: winner,
          leadTrailDisplay: resultDesc,
        ),
      ],
    );
  }

  // =========================================================================
  // FULL MULTI-INNINGS RECALCULATION (SCORE CORRECTION / UNDO / LEGACY)
  // =========================================================================

  /// Replays every delivery in `ballByBall` partitioned strictly by innings number,
  /// rebuilding per-innings batters, extras, overs, FOW, partnerships, and
  /// fielding-side bowler figures (including maiden overs) without mixing innings.
  static MatchModel recalculateTestMatch(MatchModel match) {
    final existingInnings = resolveInnings(match);

    // Master lookup for player names across all stored squads/innings
    final Map<String, String> playerNames = {};
    void collectNamesFromScore(TeamScore? s) {
      if (s == null) return;
      for (final b in s.batters) {
        if (b.playerId.isNotEmpty && b.playerName.isNotEmpty) {
          playerNames[b.playerId] = b.playerName;
        }
      }
      for (final b in s.bowlers) {
        if (b.playerId.isNotEmpty && b.playerName.isNotEmpty) {
          playerNames[b.playerId] = b.playerName;
        }
      }
    }

    collectNamesFromScore(match.team1Score);
    collectNamesFromScore(match.team2Score);
    collectNamesFromScore(match.team1FirstInningsScore);
    collectNamesFromScore(match.team2FirstInningsScore);
    for (final inn in existingInnings) {
      collectNamesFromScore(inn.score);
      for (final b in inn.bowlers) {
        if (b.playerId.isNotEmpty && b.playerName.isNotEmpty) {
          playerNames[b.playerId] = b.playerName;
        }
      }
    }
    for (final ball in match.ballByBall) {
      if (ball.isSystemEvent || ball.battingTeam == 'SYSTEM') continue;
      if (ball.batsmanId.isNotEmpty && ball.batsmanName.isNotEmpty) {
        playerNames[ball.batsmanId] = ball.batsmanName;
      }
      if (ball.bowlerId.isNotEmpty && ball.bowlerName.isNotEmpty) {
        playerNames[ball.bowlerId] = ball.bowlerName;
      }
    }

    // Group non-system balls by chronological innings number
    final Map<int, List<BallEvent>> ballsByInn = {};
    final Map<int, String> teamKeyByInn = {};
    int inferredInn = 1;
    String? lastKey;
    for (final ball in match.ballByBall) {
      if (ball.isSystemEvent || ball.battingTeam == 'SYSTEM') continue;
      final tKey = teamKeyForIdOrKey(match, ball.battingTeam);
      final int innNum;
      if (ball.inningsNumber != null && ball.inningsNumber! > 0) {
        innNum = ball.inningsNumber!;
        inferredInn = innNum;
        lastKey = tKey;
      } else {
        if (lastKey != null && lastKey != tKey) {
          inferredInn++;
        }
        lastKey = tKey;
        innNum = inferredInn;
      }
      teamKeyByInn.putIfAbsent(innNum, () => tKey);
      ballsByInn.putIfAbsent(innNum, () => []).add(ball);
    }

    // Union of innings present in `existingInnings`, `ballsByInn`, and `match.currentInnings`
    final Set<int> allInnNums = {
      ...existingInnings.map((i) => i.inningsNumber),
      ...ballsByInn.keys,
      if (match.currentInnings > 0) match.currentInnings,
    };
    final sortedInnNums = allInnNums.toList()..sort();

    final Map<int, TestInningsData> rebuiltMap = {};
    int team1Count = 0;
    int team2Count = 0;
    int liveOver = 0;
    int liveBall = 0;

    for (final innNum in sortedInnNums) {
      final prev = existingInnings.where((i) => i.inningsNumber == innNum).toList();
      final String teamKey = prev.isNotEmpty
          ? prev.first.teamKey
          : (teamKeyByInn[innNum] ?? match.currentBattingTeam);
      final int teamInnNum = prev.isNotEmpty
          ? prev.first.teamInningsNumber
          : (teamKey == 'team1' ? ++team1Count : ++team2Count);
      if (prev.isNotEmpty) {
        if (teamKey == 'team1') {
          team1Count = math.max(team1Count, teamInnNum);
        } else {
          team2Count = math.max(team2Count, teamInnNum);
        }
      }

      final List<BallEvent> innBalls = ballsByInn[innNum] ?? const [];
      final bool wasDeclared =
          prev.isNotEmpty && (prev.first.isDeclared || prev.first.score.isDeclared);
      final List<BatterStats> seedBatters =
          prev.isNotEmpty ? prev.first.score.batters : const [];
      final List<BowlerStats> seedBowlers =
          prev.isNotEmpty ? prev.first.bowlers : const [];

      final rebuiltStats = _rebuildSingleInningsFromBalls(
        innBalls: innBalls,
        seedBatters: seedBatters,
        seedBowlers: seedBowlers,
        playerNames: playerNames,
        isDeclared: wasDeclared,
      );

      if (innNum == match.currentInnings) {
        liveOver = rebuiltStats.currentOver;
        liveBall = rebuiltStats.currentBall;
      }

      final String status = wasDeclared
          ? 'declared'
          : (rebuiltStats.score.wickets >= 10 ||
                  (prev.isNotEmpty && prev.first.status == 'completed') ||
                  (innNum < match.currentInnings))
              ? 'completed'
              : 'in_progress';

      final innData = TestInningsData(
        inningsNumber: innNum,
        teamKey: teamKey,
        teamId: teamIdForKey(match, teamKey),
        teamName: teamNameForKey(match, teamKey),
        teamInningsNumber: teamInnNum,
        isFollowOn: prev.isNotEmpty
            ? prev.first.isFollowOn
            : (match.followOnEnforced && innNum == 3),
        status: status,
        score: rebuiltStats.score,
        bowlers: rebuiltStats.bowlers,
        partnerships: rebuiltStats.partnerships,
        startedDay: prev.isNotEmpty ? prev.first.startedDay : match.currentDay,
        startedSession:
            prev.isNotEmpty ? prev.first.startedSession : match.currentSession,
        endedDay: prev.isNotEmpty ? prev.first.endedDay : null,
        endedSession: prev.isNotEmpty ? prev.first.endedSession : null,
      );

      // Compute FOW/partnerships accurately using reconstructed batters
      final computedPartnerships = partnershipsForInnings(match, innData);
      rebuiltMap[innNum] = innData.copyWith(partnerships: computedPartnerships);
    }

    final rebuiltList = rebuiltMap.values.toList()
      ..sort((a, b) => a.inningsNumber.compareTo(b.inningsNumber));

    final activeInn = rebuiltList.firstWhere(
      (i) => i.inningsNumber == match.currentInnings,
      orElse: () => rebuiltList.isNotEmpty
          ? rebuiltList.last
          : TestInningsData(
              inningsNumber: 1,
              teamKey: 'team1',
              teamId: match.team1Id,
              teamName: match.team1Name,
              teamInningsNumber: 1,
            ),
    );

    final activeIsTeam1 = activeInn.teamKey == 'team1';
    final otherKey = otherTeamKey(activeInn.teamKey);
    final latestOtherInn = rebuiltList.lastWhere(
      (i) => i.teamKey == otherKey,
      orElse: () => TestInningsData(
        inningsNumber: 0,
        teamKey: otherKey,
        teamId: teamIdForKey(match, otherKey),
        teamName: teamNameForKey(match, otherKey),
        teamInningsNumber: 1,
      ),
    );

    final team1Live = activeIsTeam1
        ? activeInn.score.copyWith(bowlers: latestOtherInn.bowlers)
        : latestOtherInn.score.copyWith(bowlers: activeInn.bowlers);
    final team2Live = !activeIsTeam1
        ? activeInn.score.copyWith(bowlers: latestOtherInn.bowlers)
        : latestOtherInn.score.copyWith(bowlers: activeInn.bowlers);

    int? updatedTarget = match.target;
    if (match.currentInnings == 4 && rebuiltList.length >= 3) {
      final inn4Key = activeInn.teamKey;
      final inn3Key = otherTeamKey(inn4Key);
      final onceTotal = rebuiltList
          .where((i) => i.inningsNumber < 4 && i.teamKey == inn4Key)
          .fold<int>(0, (s, i) => s + i.runs);
      final twiceTotal = rebuiltList
          .where((i) => i.teamKey == inn3Key)
          .fold<int>(0, (s, i) => s + i.runs);
      updatedTarget = math.max(1, (twiceTotal - onceTotal) + 1);
    }

    return _withSyncedLegacyScores(match.copyWith(
      testInnings: rebuiltList,
      team1Score: team1Live,
      team2Score: team2Live,
      currentOver: liveOver,
      currentBall: liveBall,
      target: updatedTarget,
      partnerships: activeInn.partnerships,
    ));
  }

  static ({
    TeamScore score,
    List<BowlerStats> bowlers,
    List<Partnership> partnerships,
    int currentOver,
    int currentBall,
  }) _rebuildSingleInningsFromBalls({
    required List<BallEvent> innBalls,
    required List<BatterStats> seedBatters,
    required List<BowlerStats> seedBowlers,
    required Map<String, String> playerNames,
    required bool isDeclared,
  }) {
    final Map<String, BatterStats> batterMap = {
      for (final b in seedBatters)
        b.playerId: b.copyWith(
          runs: 0,
          balls: 0,
          fours: 0,
          sixes: 0,
          isOut: false,
          dismissalType: null,
          dismissedBy: null,
          bowlerName: null,
          fielderName: null,
          isPlaying: false,
          isOnStrike: false,
        ),
    };
    final List<String> batterOrder = [
      for (final b in seedBatters) b.playerId,
    ];

    final Map<String, BowlerStats> bowlerMap = {
      for (final b in seedBowlers)
        b.playerId: b.copyWith(
          overs: 0,
          balls: 0,
          maidens: 0,
          runs: 0,
          wickets: 0,
          wides: 0,
          noBalls: 0,
          isBowling: false,
        ),
    };
    final List<String> bowlerOrder = [
      for (final b in seedBowlers) b.playerId,
    ];

    int totalRuns = 0;
    int wickets = 0;
    int wides = 0;
    int noBalls = 0;
    int byes = 0;
    int legByes = 0;
    int currentOver = 0;
    int currentBall = 0;
    double oversDecimal = 0.0;

    final Map<int, ({String? bowlerId, int legalBalls, int bowlerRuns, bool singleBowler})>
        overTracker = {};

    for (final ball in innBalls) {
      totalRuns += ball.totalRuns;
      if (ball.extraType == 'wide') wides += ball.extraRuns;
      if (ball.extraType == 'no-ball') noBalls += ball.extraRuns;
      if (ball.extraType == 'bye') byes += ball.extraRuns;
      if (ball.extraType == 'leg-bye') legByes += ball.extraRuns;
      if (ball.wicket != null) wickets++;

      if (ball.isLegalBall) {
        currentBall++;
        if (currentBall >= 6) {
          currentOver++;
          currentBall = 0;
          oversDecimal = currentOver.toDouble();
        } else {
          oversDecimal = currentOver + (currentBall / 10.0);
        }
      }

      // Ensure batter exists in map
      if (ball.batsmanId.isNotEmpty && !batterMap.containsKey(ball.batsmanId)) {
        batterOrder.add(ball.batsmanId);
        batterMap[ball.batsmanId] = BatterStats(
          playerId: ball.batsmanId,
          playerName: ball.batsmanName.isNotEmpty
              ? ball.batsmanName
              : (playerNames[ball.batsmanId] ?? 'Batter'),
        );
      }
      final striker = batterMap[ball.batsmanId];
      if (striker != null) {
        final bool ballFaced =
            ball.extraType != 'wide' && ball.extraType != 'no-ball';
        final bool strikerOut =
            ball.wicket != null && ball.wicket!.playerId == striker.playerId;
        batterMap[ball.batsmanId] = striker.copyWith(
          runs: striker.runs + ball.runs,
          balls: ballFaced ? striker.balls + 1 : striker.balls,
          fours: ball.runs == 4 ? striker.fours + 1 : striker.fours,
          sixes: ball.runs == 6 ? striker.sixes + 1 : striker.sixes,
          isOut: strikerOut ? true : striker.isOut,
          dismissalType: strikerOut ? ball.wicket!.type : striker.dismissalType,
          dismissedBy:
              strikerOut ? ball.wicket!.fielderId : striker.dismissedBy,
          bowlerName: strikerOut ? ball.bowlerName : striker.bowlerName,
          fielderName:
              strikerOut ? ball.wicket!.fielderId : striker.fielderName,
          isPlaying: !(strikerOut || striker.isOut),
        );
      }

      if (ball.wicket != null && ball.wicket!.playerId != ball.batsmanId) {
        final outId = ball.wicket!.playerId;
        if (!batterMap.containsKey(outId)) {
          batterOrder.add(outId);
          batterMap[outId] = BatterStats(
            playerId: outId,
            playerName: playerNames[outId] ?? 'Batter',
          );
        }
        final outBatter = batterMap[outId]!;
        batterMap[outId] = outBatter.copyWith(
          isOut: true,
          dismissalType: ball.wicket!.type,
          dismissedBy: ball.wicket!.fielderId,
          bowlerName: ball.bowlerName,
          fielderName: ball.wicket!.fielderId,
          isPlaying: false,
        );
      }

      // Update bowler
      if (ball.bowlerId.isNotEmpty && !bowlerMap.containsKey(ball.bowlerId)) {
        bowlerOrder.add(ball.bowlerId);
        bowlerMap[ball.bowlerId] = BowlerStats(
          playerId: ball.bowlerId,
          playerName: ball.bowlerName.isNotEmpty
              ? ball.bowlerName
              : (playerNames[ball.bowlerId] ?? 'Bowler'),
        );
      }
      final int bRuns = (ball.extraType == 'bye' || ball.extraType == 'leg-bye')
          ? 0
          : ball.totalRuns;
      final bool bWicket =
          ball.wicket != null && _isBowlerCredited(ball.wicket!.type);

      final prevOver = overTracker[ball.overNumber];
      overTracker[ball.overNumber] = (
        bowlerId: prevOver?.bowlerId ?? ball.bowlerId,
        legalBalls: (prevOver?.legalBalls ?? 0) + (ball.isLegalBall ? 1 : 0),
        bowlerRuns: (prevOver?.bowlerRuns ?? 0) + bRuns,
        singleBowler: prevOver == null
            ? true
            : (prevOver.singleBowler && prevOver.bowlerId == ball.bowlerId),
      );

      final bowler = bowlerMap[ball.bowlerId];
      if (bowler != null) {
        int bOvers = bowler.overs;
        int bBalls = bowler.balls;
        if (ball.isLegalBall) {
          bBalls++;
          if (bBalls >= 6) {
            bOvers++;
            bBalls = 0;
          }
        }
        bowlerMap[ball.bowlerId] = bowler.copyWith(
          overs: bOvers,
          balls: bBalls,
          runs: bowler.runs + bRuns,
          wickets: bWicket ? bowler.wickets + 1 : bowler.wickets,
          wides: ball.extraType == 'wide' ? bowler.wides + 1 : bowler.wides,
          noBalls:
              ball.extraType == 'no-ball' ? bowler.noBalls + 1 : bowler.noBalls,
          isBowling: true,
        );
      }
    }

    // Credit maiden overs (6+ legal balls in an over by 1 bowler, 0 bowler-charged runs)
    final Map<String, int> maidensByBowler = {};
    for (final entry in overTracker.values) {
      if (entry.singleBowler &&
          entry.bowlerId != null &&
          entry.legalBalls >= 6 &&
          entry.bowlerRuns == 0) {
        maidensByBowler[entry.bowlerId!] =
            (maidensByBowler[entry.bowlerId!] ?? 0) + 1;
      }
    }
    for (final id in bowlerOrder) {
      final b = bowlerMap[id]!;
      bowlerMap[id] = b.copyWith(maidens: maidensByBowler[id] ?? 0);
    }

    final battersList = [
      for (final id in batterOrder)
        isDeclared ? batterMap[id]!.copyWith(isPlaying: false) : batterMap[id]!,
    ];
    final bowlersList = [
      for (final id in bowlerOrder) bowlerMap[id]!,
    ];

    return (
      score: TeamScore(
        runs: totalRuns,
        wickets: wickets,
        overs: oversDecimal,
        batters: battersList,
        bowlers: bowlersList,
        extras: Extras(
          wides: wides,
          noBalls: noBalls,
          byes: byes,
          legByes: legByes,
        ),
        isDeclared: isDeclared,
      ),
      bowlers: bowlersList,
      partnerships: const [],
      currentOver: currentOver,
      currentBall: currentBall,
    );
  }

  static bool _isBowlerCredited(String? wicketType) {
    final type = (wicketType ?? '').toLowerCase().replaceAll('-', ' ').trim();
    if (type.contains('run out') ||
        type.contains('retired') ||
        type.contains('obstruct')) {
      return false;
    }
    return true;
  }

  /// Checks whether the just-completed over (`overIndex`) by `bowlerId` in
  /// `inningsNumber` qualifies as a maiden over (6 legal balls, 0 bowler-charged runs,
  /// bowled entirely by `bowlerId`).
  static bool isOverMaidenForBowler(
    MatchModel match, {
    required int inningsNumber,
    required int overNumber,
    required String bowlerId,
    BallEvent? pendingLastBall,
  }) {
    final balls = [
      ...ballsForInnings(match, inningsNumber)
          .where((b) => b.overNumber == overNumber),
      if (pendingLastBall != null &&
          pendingLastBall.overNumber == overNumber &&
          (pendingLastBall.inningsNumber ?? inningsNumber) == inningsNumber)
        pendingLastBall,
    ];
    int legalCount = 0;
    int bowlerRuns = 0;
    for (final b in balls) {
      if (b.bowlerId != bowlerId) return false;
      if (b.isLegalBall) legalCount++;
      if (b.extraType != 'bye' && b.extraType != 'leg-bye') {
        bowlerRuns += b.totalRuns;
      }
    }
    return legalCount == 6 && bowlerRuns == 0;
  }

  static MatchTimelineEvent _makeTimeline({
    required String type,
    required String title,
    required String description,
    required MatchModel match,
    required DateTime timestamp,
    int? dayNumber,
    int? sessionNumber,
    int? inningsNumber,
    int? teamInningsNumber,
    String? teamId,
    String? teamName,
    String? scoreDisplay,
    String? leadTrailDisplay,
    bool? followOnEnforced,
  }) {
    return MatchTimelineEvent(
      id: '${type}_${timestamp.microsecondsSinceEpoch}',
      type: type,
      title: title,
      description: description,
      timestamp: timestamp,
      dayNumber: dayNumber ?? match.currentDay,
      sessionNumber: sessionNumber ?? match.currentSession,
      inningsNumber: inningsNumber ?? match.currentInnings,
      teamInningsNumber: teamInningsNumber,
      teamId: teamId,
      teamName: teamName,
      scoreDisplay: scoreDisplay,
      leadTrailDisplay: leadTrailDisplay,
      followOnEnforced: followOnEnforced,
    );
  }

  // =========================================================================
  // COMBINED MULTI-INNINGS PLAYER STATS, TOP PERFORMERS & MAN OF THE MATCH
  // =========================================================================

  /// Aggregates every player's batting, bowling, and fielding across all Test
  /// innings (1st + 2nd) so Top Performances, Summary Sheets, and Man of the Match
  /// always evaluate combined match impact rather than a single innings.
  static List<TestPlayerAggregate> aggregatePlayerPerformances(MatchModel match) {
    final innings = resolveInnings(match);
    final Map<String, ({
      String playerId,
      String playerName,
      String teamKey,
      String teamId,
      String teamName,
      List<TestInningsBattingEntry> batting,
      List<TestInningsBowlingEntry> bowling,
      int catches,
      int runOuts,
      int stumpings,
    })> acc = {};

    String keyForPlayer(String id, String name, String teamKey) {
      if (id.isNotEmpty) return id;
      return '${teamKey}_${name.trim().toLowerCase()}';
    }

    void ensure(
      String key,
      String playerId,
      String name,
      String teamKey,
    ) {
      if (acc.containsKey(key)) return;
      acc[key] = (
        playerId: playerId,
        playerName: name,
        teamKey: teamKey,
        teamId: teamIdForKey(match, teamKey),
        teamName: teamNameForKey(match, teamKey),
        batting: <TestInningsBattingEntry>[],
        bowling: <TestInningsBowlingEntry>[],
        catches: 0,
        runOuts: 0,
        stumpings: 0,
      );
    }

    for (final inn in innings) {
      for (final b in inn.score.batters) {
        final hasPlayed = b.runs > 0 || b.balls > 0 || b.isOut || b.isPlaying;
        if (!hasPlayed) continue;
        final k = keyForPlayer(b.playerId, b.playerName, inn.teamKey);
        ensure(k, b.playerId, b.playerName, inn.teamKey);
        acc[k]!.batting.add(TestInningsBattingEntry(
              inningsNumber: inn.inningsNumber,
              teamInningsNumber: inn.teamInningsNumber,
              runs: b.runs,
              balls: b.balls,
              fours: b.fours,
              sixes: b.sixes,
              isOut: b.isOut,
            ));
      }

      final bowlKey = otherTeamKey(inn.teamKey);
      final List<BowlerStats> innBowlers;
      if (inn.bowlers.isNotEmpty) {
        innBowlers = inn.bowlers;
      } else {
        final innBalls = ballsForInnings(match, inn.inningsNumber);
        if (innBalls.isNotEmpty) {
          innBowlers = _rebuildSingleInningsFromBalls(
            innBalls: innBalls,
            seedBatters: inn.score.batters,
            seedBowlers: const [],
            playerNames: const {},
            isDeclared: inn.isDeclared,
          ).bowlers;
        } else {
          innBowlers = const [];
        }
      }

      for (final bw in innBowlers) {
        final hasBowled =
            bw.overs > 0 || bw.balls > 0 || bw.wickets > 0 || bw.runs > 0 || bw.isBowling;
        if (!hasBowled) continue;
        final k = keyForPlayer(bw.playerId, bw.playerName, bowlKey);
        ensure(k, bw.playerId, bw.playerName, bowlKey);
        acc[k]!.bowling.add(TestInningsBowlingEntry(
              inningsNumber: inn.inningsNumber,
              teamInningsNumber: inn.teamInningsNumber,
              overs: bw.overs,
              balls: bw.balls,
              maidens: bw.maidens,
              runs: bw.runs,
              wickets: bw.wickets,
            ));
      }
    }

    for (final ball in match.ballByBall) {
      if (ball.isSystemEvent || ball.battingTeam == 'SYSTEM' || ball.wicket == null) {
        continue;
      }
      final fId = ball.wicket!.fielderId ?? '';
      if (fId.isEmpty) continue;
      final wType = ball.wicket!.type.toLowerCase();
      final battingKey = teamKeyForIdOrKey(match, ball.battingTeam);
      final fieldingKey = otherTeamKey(battingKey);
      final k = keyForPlayer(fId, fId, fieldingKey);
      final cur = acc[k];
      if (cur == null) continue;
      if (wType.contains('caught')) {
        acc[k] = (
          playerId: cur.playerId,
          playerName: cur.playerName,
          teamKey: cur.teamKey,
          teamId: cur.teamId,
          teamName: cur.teamName,
          batting: cur.batting,
          bowling: cur.bowling,
          catches: cur.catches + 1,
          runOuts: cur.runOuts,
          stumpings: cur.stumpings,
        );
      } else if (wType.contains('run out')) {
        acc[k] = (
          playerId: cur.playerId,
          playerName: cur.playerName,
          teamKey: cur.teamKey,
          teamId: cur.teamId,
          teamName: cur.teamName,
          batting: cur.batting,
          bowling: cur.bowling,
          catches: cur.catches,
          runOuts: cur.runOuts + 1,
          stumpings: cur.stumpings,
        );
      } else if (wType.contains('stumped')) {
        acc[k] = (
          playerId: cur.playerId,
          playerName: cur.playerName,
          teamKey: cur.teamKey,
          teamId: cur.teamId,
          teamName: cur.teamName,
          batting: cur.batting,
          bowling: cur.bowling,
          catches: cur.catches,
          runOuts: cur.runOuts,
          stumpings: cur.stumpings + 1,
        );
      }
    }

    return acc.values
        .map((e) => TestPlayerAggregate(
              playerId: e.playerId,
              playerName: e.playerName,
              teamKey: e.teamKey,
              teamId: e.teamId,
              teamName: e.teamName,
              battingInnings: List.unmodifiable(e.batting),
              bowlingInnings: List.unmodifiable(e.bowling),
              catches: e.catches,
              runOuts: e.runOuts,
              stumpings: e.stumpings,
            ))
        .toList();
  }

  /// Selects Man of the Match across BOTH innings (winning team prioritized when
  /// a winner exists; all players across both innings on draws/ties).
  static TestPlayerAggregate? calculateManOfMatch(
    MatchModel match, {
    String? winnerTeamId,
  }) {
    final all = aggregatePlayerPerformances(match);
    if (all.isEmpty) return null;

    final effectiveWinnerId = (winnerTeamId != null &&
            (winnerTeamId == match.team1Id || winnerTeamId == match.team2Id))
        ? winnerTeamId
        : null;

    List<TestPlayerAggregate> pool = effectiveWinnerId != null
        ? all.where((p) => p.teamId == effectiveWinnerId).toList()
        : all;
    if (pool.isEmpty) {
      pool = all;
    }

    pool.sort((a, b) {
      final ptsCmp = b.impactPoints.compareTo(a.impactPoints);
      if (ptsCmp != 0) return ptsCmp;
      final rCmp = b.totalRuns.compareTo(a.totalRuns);
      if (rCmp != 0) return rCmp;
      return b.totalWickets.compareTo(a.totalWickets);
    });
    return pool.first.impactPoints > 0 ? pool.first : null;
  }

  /// Top batters ranked by combined runs across all Test innings.
  static List<TestPlayerAggregate> topBatters(
    MatchModel match, {
    String? teamKey,
  }) {
    final list = aggregatePlayerPerformances(match).where((p) {
      if (teamKey != null && p.teamKey != teamKey) return false;
      return p.battingInnings.isNotEmpty && (p.totalRuns > 0 || p.totalBalls > 0);
    }).toList();
    list.sort((a, b) {
      final rCmp = b.totalRuns.compareTo(a.totalRuns);
      if (rCmp != 0) return rCmp;
      final bCmp = a.totalBalls.compareTo(b.totalBalls);
      if (bCmp != 0) return bCmp;
      return b.strikeRate.compareTo(a.strikeRate);
    });
    return list;
  }

  /// Top bowlers ranked by combined wickets across all Test innings.
  static List<TestPlayerAggregate> topBowlers(
    MatchModel match, {
    String? teamKey,
  }) {
    final list = aggregatePlayerPerformances(match).where((p) {
      if (teamKey != null && p.teamKey != teamKey) return false;
      return p.bowlingInnings.isNotEmpty &&
          (p.totalWickets > 0 || p.totalLegalBalls > 0 || p.totalRunsConceded > 0);
    }).toList();
    list.sort((a, b) {
      final wCmp = b.totalWickets.compareTo(a.totalWickets);
      if (wCmp != 0) return wCmp;
      final rCmp = a.totalRunsConceded.compareTo(b.totalRunsConceded);
      if (rCmp != 0) return rCmp;
      return a.totalLegalBalls.compareTo(b.totalLegalBalls);
    });
    return list;
  }

  /// Looks up combined both-innings performance by player ID or player name.
  static TestPlayerAggregate? findPlayerAggregate(
    MatchModel match,
    String playerNameOrId,
  ) {
    final q = playerNameOrId.trim().toLowerCase();
    if (q.isEmpty) return null;
    final all = aggregatePlayerPerformances(match);
    for (final p in all) {
      if (p.playerId.toLowerCase() == q || p.playerName.trim().toLowerCase() == q) {
        return p;
      }
    }
    for (final p in all) {
      final n = p.playerName.trim().toLowerCase();
      if (n.contains(q) || q.contains(n)) {
        return p;
      }
    }
    return null;
  }
}
