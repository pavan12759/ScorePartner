import '../models/match_model.dart';
import '../models/match_performance.dart';
import '../../presentation/widgets/mvp_calculator_widget.dart';
import 'test_match_engine.dart';

class MatchStatsCalculator {
  /// Extracts performance data for all players involved in the match
  static List<MatchPerformance> calculateAllPerformances(MatchModel match) {
    final Map<String, MatchPerformance> performances = {};
    
    final String ballType = match.matchType.toLowerCase().contains('leather') ? 'leather' : 'tennis';
    final String manualMomName = (match.result?.manOfMatch ?? '').trim().toLowerCase();

    // Determine winner team ID
    final String? winnerTeamId = match.result?.winner != null &&
            match.result!.winner != 'Match Tied' &&
            match.result!.winner != 'Match Drawn' &&
            match.result!.winner != 'No Result'
        ? (match.winnerTeamId ??
            (match.result!.winner == match.team1Name
                ? match.team1Id
                : (match.result!.winner == match.team2Name ? match.team2Id : null)))
        : null;

    // Collect team1 player IDs and team2 player IDs for winner assignment
    final Set<String> team1PlayerIds = {};
    final Set<String> team2PlayerIds = {};
    if (match.matchFormat == 'Test') {
      for (final inn in TestMatchEngine.resolveInnings(match)) {
        final batSet = inn.teamKey == 'team1' ? team1PlayerIds : team2PlayerIds;
        final bowlSet = inn.teamKey == 'team1' ? team2PlayerIds : team1PlayerIds;
        for (final b in inn.score.batters) {
          batSet.add(b.playerId);
        }
        for (final bw in inn.bowlers) {
          bowlSet.add(bw.playerId);
        }
      }
    } else {
      for (var b in match.team1Score.batters) { team1PlayerIds.add(b.playerId); }
      for (var b in match.team1Score.bowlers) { team1PlayerIds.add(b.playerId); }
      for (var b in match.team2Score.batters) { team2PlayerIds.add(b.playerId); }
      for (var b in match.team2Score.bowlers) { team2PlayerIds.add(b.playerId); }
    }

    bool isPlayerWinner(String playerId) {
      if (winnerTeamId == null) return false;
      if (winnerTeamId == match.team1Id) return team1PlayerIds.contains(playerId);
      if (winnerTeamId == match.team2Id) return team2PlayerIds.contains(playerId);
      return false;
    }

    // Extract per-team stats merging bat, bowl, and field cleanly per player.
    final Map<String, String> perfTeamMap = {};

    String normTeam(String t) => t.trim().toLowerCase();
    bool isWeakId(String id) =>
        id.isEmpty || id.startsWith('temp_') || id.startsWith('p_');

    String findOrAllocateKey(String pid, String name, String teamName) {
      final normName = normalizeMvpPlayerName(name);
      final targetTeam = normTeam(teamName);
      for (final entry in performances.entries) {
        if (targetTeam.isNotEmpty &&
            (perfTeamMap[entry.key] ?? '').isNotEmpty &&
            perfTeamMap[entry.key] != targetTeam) {
          continue;
        }
        final existing = entry.value;
        final idMatch = pid.isNotEmpty && existing.playerId == pid;
        final nameMatch =
            normName.isNotEmpty && normalizeMvpPlayerName(existing.playerName) == normName;
        if (idMatch || nameMatch) {
          if (pid.isNotEmpty && isWeakId(existing.playerId) && !isWeakId(pid)) {
            performances[entry.key] = _copyWithIdAndName(existing, pid, name);
          }
          if (targetTeam.isNotEmpty && (perfTeamMap[entry.key] ?? '').isEmpty) {
            perfTeamMap[entry.key] = targetTeam;
          }
          return entry.key;
        }
      }
      final key = '${targetTeam.isEmpty ? 'any' : targetTeam}::${pid.isNotEmpty ? pid : normName}';
      performances[key] = MatchPerformance(
        playerId: pid.isNotEmpty ? pid : name,
        playerName: name,
        matchId: match.id,
        ballType: ballType,
        playedAt: match.createdAt,
        isWinner: isPlayerWinner(pid) ||
            (winnerTeamId != null &&
                ((winnerTeamId == match.team1Id && targetTeam == normTeam(match.team1Name)) ||
                    (winnerTeamId == match.team2Id && targetTeam == normTeam(match.team2Name)))),
      );
      if (targetTeam.isNotEmpty) perfTeamMap[key] = targetTeam;
      return key;
    }

    if (match.matchFormat == 'Test') {
      for (final inn in TestMatchEngine.resolveInnings(match)) {
        final batTeam = inn.teamName;
        final bowlTeam = inn.teamKey == 'team1' ? match.team2Name : match.team1Name;
        for (final b in inn.score.batters) {
          if (b.playerId.isEmpty && b.playerName.trim().isEmpty) continue;
          final k = findOrAllocateKey(b.playerId, b.playerName, batTeam);
          performances[k] = _updateWithBatting(performances[k]!, b);
        }
        for (final bw in inn.bowlers) {
          if (bw.playerId.isEmpty && bw.playerName.trim().isEmpty) continue;
          final k = findOrAllocateKey(bw.playerId, bw.playerName, bowlTeam);
          performances[k] = _updateWithBowling(performances[k]!, bw);
        }
      }
    } else {
      for (var b in match.team1Score.batters) {
        if (b.playerId.isEmpty && b.playerName.trim().isEmpty) continue;
        final k = findOrAllocateKey(b.playerId, b.playerName, match.team1Name);
        performances[k] = _updateWithBatting(performances[k]!, b);
      }
      for (var b in match.team1Score.bowlers) {
        if (b.playerId.isEmpty && b.playerName.trim().isEmpty) continue;
        final k = findOrAllocateKey(b.playerId, b.playerName, match.team1Name);
        performances[k] = _updateWithBowling(performances[k]!, b);
      }
      for (var b in match.team2Score.batters) {
        if (b.playerId.isEmpty && b.playerName.trim().isEmpty) continue;
        final k = findOrAllocateKey(b.playerId, b.playerName, match.team2Name);
        performances[k] = _updateWithBatting(performances[k]!, b);
      }
      for (var b in match.team2Score.bowlers) {
        if (b.playerId.isEmpty && b.playerName.trim().isEmpty) continue;
        final k = findOrAllocateKey(b.playerId, b.playerName, match.team2Name);
        performances[k] = _updateWithBowling(performances[k]!, b);
      }
    }

    // ── Extract Fielding Stats from ball-by-ball ──
    for (var ball in match.ballByBall) {
      if (ball.isSystemEvent || ball.battingTeam == 'SYSTEM') continue;
      if (ball.wicket != null) {
        final fielderId = ball.wicket!.fielderId ?? '';
        final fielderName = (ball.wicket!.fielderName ?? '').trim();
        final wicketType = normalizeWicketType(ball.wicket!.type);
        if (fielderId.isEmpty && fielderName.isEmpty) continue;

        final batKey = TestMatchEngine.teamKeyForIdOrKey(match, ball.battingTeam);
        final fieldingTeam = ball.battingTeam.isNotEmpty
            ? (batKey == 'team1' ? match.team2Name : match.team1Name)
            : '';

        final k = findOrAllocateKey(
          fielderId,
          fielderName.isNotEmpty ? fielderName : 'Fielder',
          fieldingTeam,
        );
        if (wicketType == 'caught' || wicketType == 'caught behind' || wicketType == 'catch') {
          performances[k] = _updateWithFielding(performances[k]!, 1, 0, 0);
        } else if (wicketType == 'run out' || wicketType == 'runout') {
          performances[k] = _updateWithFielding(performances[k]!, 0, 1, 0);
        } else if (wicketType == 'stumped' || wicketType == 'stumping') {
          performances[k] = _updateWithFielding(performances[k]!, 0, 0, 1);
        }
      }
    }

    // Assign Man of the Match strictly matching unified resolved MoM.
    final resolvedPom = resolvePlayerOfTheMatch(match);
    final effectiveMomName = normalizeMvpPlayerName(
      resolvedPom?.playerName ?? manualMomName,
    );
    final effectiveMomTeam = normTeam(resolvedPom?.teamName ?? '');

    if (effectiveMomName.isNotEmpty) {
      String? bestKey;
      for (final entry in performances.entries) {
        if (normalizeMvpPlayerName(entry.value.playerName) == effectiveMomName &&
            (effectiveMomTeam.isEmpty || perfTeamMap[entry.key] == effectiveMomTeam)) {
          bestKey = entry.key;
          break;
        }
      }
      bestKey ??= performances.entries
          .where((e) => normalizeMvpPlayerName(e.value.playerName) == effectiveMomName)
          .map((e) => e.key)
          .firstOrNull;
      if (bestKey != null) {
        performances[bestKey] = _updateWithMom(performances[bestKey]!);
      }
    }

    return performances.values.toList();
  }

  static MatchPerformance _copyWithIdAndName(
    MatchPerformance p,
    String playerId,
    String name,
  ) {
    final cleanName = p.playerName.trim().isEmpty || p.playerName == 'Fielder'
        ? name
        : p.playerName;
    return MatchPerformance(
      playerId: playerId,
      playerName: cleanName,
      matchId: p.matchId,
      ballType: p.ballType,
      playedAt: p.playedAt,
      runsScored: p.runsScored,
      ballsFaced: p.ballsFaced,
      fours: p.fours,
      sixes: p.sixes,
      isOut: p.isOut,
      isDuck: p.isDuck,
      isFifty: p.isFifty,
      isHundred: p.isHundred,
      wickets: p.wickets,
      runsConceded: p.runsConceded,
      ballsBowled: p.ballsBowled,
      isFiveWicketHaul: p.isFiveWicketHaul,
      catches: p.catches,
      runOuts: p.runOuts,
      stumpings: p.stumpings,
      isManOfMatch: p.isManOfMatch,
      isWinner: p.isWinner,
    );
  }

  static MatchPerformance _updateWithBatting(MatchPerformance p, BatterStats b) {
    return MatchPerformance(
      playerId: p.playerId,
      playerName: p.playerName,
      matchId: p.matchId,
      ballType: p.ballType,
      playedAt: p.playedAt,
      runsScored: p.runsScored + b.runs,
      ballsFaced: p.ballsFaced + b.balls,
      fours: p.fours + b.fours,
      sixes: p.sixes + b.sixes,
      isOut: p.isOut || b.isOut,
      isDuck: p.isDuck || (b.isOut && b.runs == 0),
      isFifty: p.isFifty || (b.runs >= 50 && b.runs < 100),
      isHundred: p.isHundred || (b.runs >= 100),
      wickets: p.wickets,
      runsConceded: p.runsConceded,
      ballsBowled: p.ballsBowled,
      isFiveWicketHaul: p.isFiveWicketHaul,
      catches: p.catches,
      runOuts: p.runOuts,
      stumpings: p.stumpings,
      isManOfMatch: p.isManOfMatch,
      isWinner: p.isWinner,
    );
  }

  static MatchPerformance _updateWithBowling(MatchPerformance p, BowlerStats b) {
    return MatchPerformance(
      playerId: p.playerId,
      playerName: p.playerName,
      matchId: p.matchId,
      ballType: p.ballType,
      playedAt: p.playedAt,
      wickets: p.wickets + b.wickets,
      runsConceded: p.runsConceded + b.runs,
      ballsBowled: p.ballsBowled + (b.overs * 6) + b.balls,
      isFiveWicketHaul: p.isFiveWicketHaul || (b.wickets >= 5),
      runsScored: p.runsScored,
      ballsFaced: p.ballsFaced,
      fours: p.fours,
      sixes: p.sixes,
      isOut: p.isOut,
      isDuck: p.isDuck,
      isFifty: p.isFifty,
      isHundred: p.isHundred,
      catches: p.catches,
      runOuts: p.runOuts,
      stumpings: p.stumpings,
      isManOfMatch: p.isManOfMatch,
      isWinner: p.isWinner,
    );
  }

  static MatchPerformance _updateWithFielding(MatchPerformance p, int newCatches, int newRunOuts, int newStumpings) {
    return MatchPerformance(
      playerId: p.playerId,
      playerName: p.playerName,
      matchId: p.matchId,
      ballType: p.ballType,
      playedAt: p.playedAt,
      runsScored: p.runsScored,
      ballsFaced: p.ballsFaced,
      fours: p.fours,
      sixes: p.sixes,
      isOut: p.isOut,
      isDuck: p.isDuck,
      isFifty: p.isFifty,
      isHundred: p.isHundred,
      wickets: p.wickets,
      runsConceded: p.runsConceded,
      ballsBowled: p.ballsBowled,
      isFiveWicketHaul: p.isFiveWicketHaul,
      catches: p.catches + newCatches,
      runOuts: p.runOuts + newRunOuts,
      stumpings: p.stumpings + newStumpings,
      isManOfMatch: p.isManOfMatch,
      isWinner: p.isWinner,
    );
  }

  static MatchPerformance _updateWithMom(MatchPerformance p) {
    return MatchPerformance(
      playerId: p.playerId,
      playerName: p.playerName,
      matchId: p.matchId,
      ballType: p.ballType,
      playedAt: p.playedAt,
      isManOfMatch: true,
      runsScored: p.runsScored,
      ballsFaced: p.ballsFaced,
      fours: p.fours,
      sixes: p.sixes,
      isOut: p.isOut,
      isDuck: p.isDuck,
      isFifty: p.isFifty,
      isHundred: p.isHundred,
      wickets: p.wickets,
      runsConceded: p.runsConceded,
      ballsBowled: p.ballsBowled,
      isFiveWicketHaul: p.isFiveWicketHaul,
      catches: p.catches,
      runOuts: p.runOuts,
      stumpings: p.stumpings,
      isWinner: p.isWinner,
    );
  }
}
