import '../models/match_model.dart';
import '../models/team_model.dart';
import 'test_match_engine.dart';

/// Aggregated statistics for a single player across completed tournament matches.
class TournamentPlayerAggregate {
  final String playerKey;
  final String playerId;
  final String playerName;
  final String teamId;
  final String teamName;
  final int matchesPlayed;
  final int runs;
  final int ballsFaced;
  final int fours;
  final int sixes;
  final int wickets;
  final int ballsBowled;
  final int runsConceded;
  final int maidens;

  const TournamentPlayerAggregate({
    required this.playerKey,
    required this.playerId,
    required this.playerName,
    required this.teamId,
    required this.teamName,
    this.matchesPlayed = 0,
    this.runs = 0,
    this.ballsFaced = 0,
    this.fours = 0,
    this.sixes = 0,
    this.wickets = 0,
    this.ballsBowled = 0,
    this.runsConceded = 0,
    this.maidens = 0,
  });

  double get strikeRate => ballsFaced > 0 ? (runs / ballsFaced) * 100.0 : 0.0;

  double get economyRate =>
      ballsBowled > 0 ? runsConceded / (ballsBowled / 6.0) : 0.0;

  String get oversBowledDisplay => '${ballsBowled ~/ 6}.${ballsBowled % 6}';

  /// Standard ScorePartner tournament MVP formula.
  int get mvpPoints => runs + (wickets * 25) + (sixes * 6) + (fours * 4);
}

/// Ranked entry preserving competition ranks and explicit tie flags.
class RankedPlayerEntry {
  final int rank;
  final bool isTied;
  final TournamentPlayerAggregate player;

  const RankedPlayerEntry({
    required this.rank,
    required this.isTied,
    required this.player,
  });

  String get rankLabel => isTied ? 'T$rank' : '$rank';
}

/// Complete, tie-aware statistical snapshot for a finished tournament.
class TournamentSummaryData {
  final String tournamentId;
  final String tournamentName;
  final String location;
  final int completedMatchCount;
  final String? championTeamName;
  final String? runnerUpTeamName;
  final List<TournamentPlayerAggregate> mvps;
  final List<RankedPlayerEntry> topBatsmen;
  final List<RankedPlayerEntry> topBowlers;
  final List<TournamentPlayerAggregate> bestStrikeRateLeaders;
  final int minBallsForStrikeRate;
  final List<RankedPlayerEntry> topEconomyBowlers;
  final int minBallsForEconomy;
  final List<TournamentPlayerAggregate> mostSixesLeaders;
  final List<TournamentPlayerAggregate> mostFoursLeaders;

  const TournamentSummaryData({
    required this.tournamentId,
    required this.tournamentName,
    required this.location,
    required this.completedMatchCount,
    this.championTeamName,
    this.runnerUpTeamName,
    required this.mvps,
    required this.topBatsmen,
    required this.topBowlers,
    required this.bestStrikeRateLeaders,
    required this.minBallsForStrikeRate,
    required this.topEconomyBowlers,
    required this.minBallsForEconomy,
    required this.mostSixesLeaders,
    required this.mostFoursLeaders,
  });

  bool get hasAnyStats =>
      mvps.isNotEmpty ||
      topBatsmen.isNotEmpty ||
      topBowlers.isNotEmpty ||
      bestStrikeRateLeaders.isNotEmpty ||
      topEconomyBowlers.isNotEmpty ||
      mostSixesLeaders.isNotEmpty ||
      mostFoursLeaders.isNotEmpty;
}

class _MutablePlayerStats {
  final String playerKey;
  final String playerId;
  String playerName;
  String teamId;
  String teamName;
  final Set<String> matchIds = {};
  int runs = 0;
  int ballsFaced = 0;
  int fours = 0;
  int sixes = 0;
  int wickets = 0;
  int ballsBowled = 0;
  int runsConceded = 0;
  int maidens = 0;

  _MutablePlayerStats({
    required this.playerKey,
    required this.playerId,
    required this.playerName,
    required this.teamId,
    required this.teamName,
  });

  TournamentPlayerAggregate toAggregate() => TournamentPlayerAggregate(
        playerKey: playerKey,
        playerId: playerId,
        playerName: playerName,
        teamId: teamId,
        teamName: teamName,
        matchesPlayed: matchIds.length,
        runs: runs,
        ballsFaced: ballsFaced,
        fours: fours,
        sixes: sixes,
        wickets: wickets,
        ballsBowled: ballsBowled,
        runsConceded: runsConceded,
        maidens: maidens,
      );
}

/// Pure calculation engine that builds a tie-aware tournament summary sheet
/// directly from actual completed tournament matches (zero Firestore coupling).
class TournamentSummaryEngine {
  TournamentSummaryEngine._();

  static const int defaultMinStrikeRateBalls = 10;
  static const int defaultMinEconomyBalls = 12;

  static bool _isCompletedStatus(String status) {
    final lower = status.trim().toLowerCase();
    return lower == 'completed' || lower == 'past' || lower == 'finished';
  }

  static bool _isFinalRound(String round) {
    final lower = round.trim().toLowerCase();
    return lower == 'final' || lower == 'grand final' || lower == 'match final';
  }

  /// Returns true when the tournament's final match is completed (or for pure
  /// league tournaments without a Final fixture, when all fixtures or the
  /// tournament itself are marked completed with at least one completed match).
  static bool isFinalMatchCompleted(
    TournamentModel tournament,
    List<MatchModel> matches,
  ) {
    final matchesById = {for (final m in matches) m.id: m};
    final fixtureMatchIds = tournament.fixtures
        .map((f) => f.matchId)
        .whereType<String>()
        .where((id) => id.isNotEmpty)
        .toSet();

    final completedMatches = matches.where((m) {
      final belongs = m.tournamentId == tournament.id ||
          fixtureMatchIds.contains(m.id);
      return belongs && _isCompletedStatus(m.status);
    }).toList();

    final finalFixtures =
        tournament.fixtures.where((f) => _isFinalRound(f.round)).toList();

    if (finalFixtures.isNotEmpty) {
      return finalFixtures.any((f) {
        if (_isCompletedStatus(f.status)) return true;
        final linkedId = f.matchId;
        if (linkedId != null && linkedId.isNotEmpty) {
          final linked = matchesById[linkedId];
          if (linked != null && _isCompletedStatus(linked.status)) {
            return true;
          }
        }
        return false;
      });
    }

    if (tournament.fixtures.isNotEmpty) {
      final realFixtures = tournament.fixtures
          .where((f) => !f.id.startsWith('__preview_'))
          .toList();
      if (realFixtures.isNotEmpty &&
          realFixtures.every((f) {
            if (_isCompletedStatus(f.status)) return true;
            final linked =
                f.matchId != null ? matchesById[f.matchId!] : null;
            return linked != null && _isCompletedStatus(linked.status);
          })) {
        return true;
      }
    }

    return _isCompletedStatus(tournament.status) && completedMatches.isNotEmpty;
  }

  /// Computes complete tournament statistics from actual completed matches.
  static TournamentSummaryData compute({
    required TournamentModel tournament,
    required List<MatchModel> matches,
    Map<String, TeamModel> teamsMap = const {},
  }) {
    final fixtureMatchIds = tournament.fixtures
        .map((f) => f.matchId)
        .whereType<String>()
        .where((id) => id.isNotEmpty)
        .toSet();

    final seenMatchIds = <String>{};
    final completedMatches = <MatchModel>[];
    for (final m in matches) {
      final belongs = m.tournamentId == tournament.id ||
          fixtureMatchIds.contains(m.id);
      if (!belongs || !_isCompletedStatus(m.status)) continue;
      if (seenMatchIds.add(m.id)) {
        completedMatches.add(m);
      }
    }

    String resolveTeamName(String teamId, String fallback) {
      final fromMap = teamsMap[teamId]?.name.trim() ?? '';
      if (fromMap.isNotEmpty) return fromMap;
      return fallback.trim().isNotEmpty ? fallback.trim() : 'Team';
    }

    final players = <String, _MutablePlayerStats>{};

    _MutablePlayerStats touch({
      required String playerId,
      required String playerName,
      required String teamId,
      required String teamName,
      required String matchId,
    }) {
      final cleanId = playerId.trim();
      final cleanName = playerName.trim();
      final normName = cleanName.toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
      final key = cleanId.isNotEmpty ? cleanId : 'name:$teamId:$normName';
      final resolvedTeam = resolveTeamName(teamId, teamName);
      final entry = players.putIfAbsent(
        key,
        () => _MutablePlayerStats(
          playerKey: key,
          playerId: cleanId,
          playerName: cleanName.isNotEmpty ? cleanName : 'Player',
          teamId: teamId,
          teamName: resolvedTeam,
        ),
      );
      if (cleanName.isNotEmpty) entry.playerName = cleanName;
      if (resolvedTeam.isNotEmpty && resolvedTeam != 'Team') {
        entry.teamName = resolvedTeam;
      }
      entry.matchIds.add(matchId);
      return entry;
    }

    void addBatter(BatterStats b, String teamId, String teamName, String matchId) {
      if (b.playerId.trim().isEmpty && b.playerName.trim().isEmpty) return;
      final didParticipate = b.runs > 0 || b.balls > 0 || b.fours > 0 || b.sixes > 0 || b.isOut;
      if (!didParticipate) return;
      final p = touch(
        playerId: b.playerId,
        playerName: b.playerName,
        teamId: teamId,
        teamName: teamName,
        matchId: matchId,
      );
      p.runs += b.runs;
      p.ballsFaced += b.balls;
      p.fours += b.fours;
      p.sixes += b.sixes;
    }

    void addBowler(BowlerStats bw, String teamId, String teamName, String matchId) {
      if (bw.playerId.trim().isEmpty && bw.playerName.trim().isEmpty) return;
      final balls = (bw.overs * 6) + bw.balls;
      if (balls <= 0 && bw.wickets <= 0 && bw.runs <= 0) return;
      final p = touch(
        playerId: bw.playerId,
        playerName: bw.playerName,
        teamId: teamId,
        teamName: teamName,
        matchId: matchId,
      );
      p.ballsBowled += balls;
      p.runsConceded += bw.runs;
      p.wickets += bw.wickets;
      p.maidens += bw.maidens;
    }

    for (final match in completedMatches) {
      if (match.matchFormat == 'Test') {
        for (final inn in TestMatchEngine.resolveInnings(match)) {
          for (final b in inn.score.batters) {
            addBatter(b, inn.teamId, inn.teamName, match.id);
          }
          // In Test innings, inn.bowlers belong to the fielding (opposite) team.
          final bowlTeamId =
              inn.teamKey == 'team1' ? match.team2Id : match.team1Id;
          final bowlTeamName =
              inn.teamKey == 'team1' ? match.team2Name : match.team1Name;
          for (final bw in inn.bowlers) {
            addBowler(bw, bowlTeamId, bowlTeamName, match.id);
          }
        }
      } else {
        // Limited-overs: team1Score.bowlers belong to team1; team2Score.bowlers belong to team2.
        for (final b in match.team1Score.batters) {
          addBatter(b, match.team1Id, match.team1Name, match.id);
        }
        for (final bw in match.team1Score.bowlers) {
          addBowler(bw, match.team1Id, match.team1Name, match.id);
        }
        for (final b in match.team2Score.batters) {
          addBatter(b, match.team2Id, match.team2Name, match.id);
        }
        for (final bw in match.team2Score.bowlers) {
          addBowler(bw, match.team2Id, match.team2Name, match.id);
        }
      }
    }

    final allPlayers = players.values.map((e) => e.toAggregate()).toList();

    // Champion / Runner-up from completed Final fixture (or tournament.winnerId).
    String? championName;
    String? runnerUpName;
    final matchesById = {for (final m in completedMatches) m.id: m};
    final finalFixture = tournament.fixtures
        .where((f) => _isFinalRound(f.round))
        .cast<TournamentFixture?>()
        .firstWhere((_) => true, orElse: () => null);
    if (finalFixture != null) {
      final finalMatch =
          finalFixture.matchId != null ? matchesById[finalFixture.matchId!] : null;
      final winnerId = (finalMatch?.winnerTeamId?.isNotEmpty ?? false)
          ? finalMatch!.winnerTeamId!
          : (finalFixture.winnerId ?? '');
      if (winnerId.isNotEmpty) {
        if (winnerId == finalFixture.team1Id) {
          championName = resolveTeamName(finalFixture.team1Id, finalFixture.team1Name);
          runnerUpName = resolveTeamName(finalFixture.team2Id, finalFixture.team2Name);
        } else if (winnerId == finalFixture.team2Id) {
          championName = resolveTeamName(finalFixture.team2Id, finalFixture.team2Name);
          runnerUpName = resolveTeamName(finalFixture.team1Id, finalFixture.team1Name);
        }
      } else if (finalMatch?.winnerTeam != null &&
          finalMatch!.winnerTeam!.isNotEmpty &&
          finalMatch.winnerTeam != 'Match Tied' &&
          finalMatch.winnerTeam != 'Match Drawn') {
        championName = finalMatch.winnerTeam;
        runnerUpName = finalMatch.winnerTeam == finalMatch.team1Name
            ? resolveTeamName(finalMatch.team2Id, finalMatch.team2Name)
            : resolveTeamName(finalMatch.team1Id, finalMatch.team1Name);
      }
    }
    if (championName == null && tournament.winnerId.isNotEmpty) {
      championName = resolveTeamName(tournament.winnerId, tournament.winnerId);
    }
    if (runnerUpName == null && tournament.runnerUpId.isNotEmpty) {
      runnerUpName = resolveTeamName(tournament.runnerUpId, tournament.runnerUpId);
    }

    // Helper: pick all leaders tied for the top metric value.
    List<TournamentPlayerAggregate> topLeaders(
      List<TournamentPlayerAggregate> candidates,
      int Function(TournamentPlayerAggregate, TournamentPlayerAggregate) compareMetric,
      int Function(TournamentPlayerAggregate, TournamentPlayerAggregate) tieBreaker,
    ) {
      if (candidates.isEmpty) return const [];
      final sorted = List<TournamentPlayerAggregate>.from(candidates)
        ..sort((a, b) {
          final m = compareMetric(a, b);
          if (m != 0) return m;
          return tieBreaker(a, b);
        });
      final best = sorted.first;
      return sorted.where((p) => compareMetric(p, best) == 0).toList();
    }

    // Helper: build competition-ranked top N list including anyone tied at the Nth cutoff.
    List<RankedPlayerEntry> rankedTop(
      List<TournamentPlayerAggregate> candidates,
      int Function(TournamentPlayerAggregate, TournamentPlayerAggregate) compareMetric,
      int Function(TournamentPlayerAggregate, TournamentPlayerAggregate) tieBreaker, {
      int topN = 5,
    }) {
      if (candidates.isEmpty) return const [];
      final sorted = List<TournamentPlayerAggregate>.from(candidates)
        ..sort((a, b) {
          final m = compareMetric(a, b);
          if (m != 0) return m;
          return tieBreaker(a, b);
        });

      final included = <TournamentPlayerAggregate>[];
      for (int i = 0; i < sorted.length; i++) {
        if (i < topN) {
          included.add(sorted[i]);
        } else if (compareMetric(sorted[i], sorted[topN - 1]) == 0) {
          included.add(sorted[i]);
        } else {
          break;
        }
      }

      // Compute competition ranks (1, 1, 3, ...).
      final ranks = <int>[];
      for (int i = 0; i < included.length; i++) {
        if (i > 0 && compareMetric(included[i], included[i - 1]) == 0) {
          ranks.add(ranks[i - 1]);
        } else {
          ranks.add(i + 1);
        }
      }
      final rankCounts = <int, int>{};
      for (final r in ranks) {
        rankCounts[r] = (rankCounts[r] ?? 0) + 1;
      }

      return [
        for (int i = 0; i < included.length; i++)
          RankedPlayerEntry(
            rank: ranks[i],
            isTied: (rankCounts[ranks[i]] ?? 0) > 1,
            player: included[i],
          ),
      ];
    }

    int compareDoubleDesc(double a, double b) {
      if ((a - b).abs() < 1e-6) return 0;
      return b.compareTo(a);
    }

    int compareDoubleAsc(double a, double b) {
      if ((a - b).abs() < 1e-6) return 0;
      return a.compareTo(b);
    }

    int byName(TournamentPlayerAggregate a, TournamentPlayerAggregate b) =>
        a.playerName.toLowerCase().compareTo(b.playerName.toLowerCase());

    // 1. MVP(s)
    final mvps = topLeaders(
      allPlayers.where((p) => p.mvpPoints > 0).toList(),
      (a, b) => b.mvpPoints.compareTo(a.mvpPoints),
      (a, b) {
        final r = b.runs.compareTo(a.runs);
        if (r != 0) return r;
        final w = b.wickets.compareTo(a.wickets);
        if (w != 0) return w;
        return byName(a, b);
      },
    );

    // 2. Top 5 Batsmen (Runs)
    final topBatsmen = rankedTop(
      allPlayers.where((p) => p.runs > 0).toList(),
      (a, b) => b.runs.compareTo(a.runs),
      (a, b) {
        final sr = compareDoubleDesc(a.strikeRate, b.strikeRate);
        if (sr != 0) return sr;
        final m = a.matchesPlayed.compareTo(b.matchesPlayed);
        return m != 0 ? m : byName(a, b);
      },
    );

    // 3. Top 5 Bowlers (Wickets)
    final topBowlers = rankedTop(
      allPlayers.where((p) => p.wickets > 0).toList(),
      (a, b) => b.wickets.compareTo(a.wickets),
      (a, b) {
        final econ = compareDoubleAsc(a.economyRate, b.economyRate);
        if (econ != 0) return econ;
        final rc = a.runsConceded.compareTo(b.runsConceded);
        return rc != 0 ? rc : byName(a, b);
      },
    );

    // 4. Best Strike Rate (min 10 balls, fallback to >0 balls for very short tournaments)
    final srWithMin = allPlayers
        .where((p) => p.ballsFaced >= defaultMinStrikeRateBalls && p.runs > 0)
        .toList();
    final minBallsForSr = srWithMin.isNotEmpty ? defaultMinStrikeRateBalls : 1;
    final srCandidates = srWithMin.isNotEmpty
        ? srWithMin
        : allPlayers.where((p) => p.ballsFaced > 0 && p.runs > 0).toList();
    final bestStrikeRateLeaders = topLeaders(
      srCandidates,
      (a, b) => compareDoubleDesc(a.strikeRate, b.strikeRate),
      (a, b) {
        final r = b.runs.compareTo(a.runs);
        return r != 0 ? r : byName(a, b);
      },
    );

    // 5. Top 5 Bowlers by Economy Rate (min 12 balls, fallback to 6, then 1)
    final econ12 =
        allPlayers.where((p) => p.ballsBowled >= defaultMinEconomyBalls).toList();
    final econ6 = allPlayers.where((p) => p.ballsBowled >= 6).toList();
    final int minBallsForEcon;
    final List<TournamentPlayerAggregate> econCandidates;
    if (econ12.isNotEmpty) {
      minBallsForEcon = defaultMinEconomyBalls;
      econCandidates = econ12;
    } else if (econ6.isNotEmpty) {
      minBallsForEcon = 6;
      econCandidates = econ6;
    } else {
      minBallsForEcon = 1;
      econCandidates = allPlayers.where((p) => p.ballsBowled > 0).toList();
    }
    final topEconomyBowlers = rankedTop(
      econCandidates,
      (a, b) => compareDoubleAsc(a.economyRate, b.economyRate),
      (a, b) {
        final w = b.wickets.compareTo(a.wickets);
        if (w != 0) return w;
        final bb = b.ballsBowled.compareTo(a.ballsBowled);
        return bb != 0 ? bb : byName(a, b);
      },
    );

    // 6. Most Sixes
    final mostSixesLeaders = topLeaders(
      allPlayers.where((p) => p.sixes > 0).toList(),
      (a, b) => b.sixes.compareTo(a.sixes),
      (a, b) {
        final r = b.runs.compareTo(a.runs);
        return r != 0 ? r : byName(a, b);
      },
    );

    // 7. Most Fours
    final mostFoursLeaders = topLeaders(
      allPlayers.where((p) => p.fours > 0).toList(),
      (a, b) => b.fours.compareTo(a.fours),
      (a, b) {
        final r = b.runs.compareTo(a.runs);
        return r != 0 ? r : byName(a, b);
      },
    );

    return TournamentSummaryData(
      tournamentId: tournament.id,
      tournamentName: tournament.name,
      location: tournament.location,
      completedMatchCount: completedMatches.length,
      championTeamName: championName,
      runnerUpTeamName: runnerUpName,
      mvps: mvps,
      topBatsmen: topBatsmen,
      topBowlers: topBowlers,
      bestStrikeRateLeaders: bestStrikeRateLeaders,
      minBallsForStrikeRate: minBallsForSr,
      topEconomyBowlers: topEconomyBowlers,
      minBallsForEconomy: minBallsForEcon,
      mostSixesLeaders: mostSixesLeaders,
      mostFoursLeaders: mostFoursLeaders,
    );
  }
}
