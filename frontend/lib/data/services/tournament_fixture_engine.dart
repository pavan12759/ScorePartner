import 'dart:math' as math;

import '../models/match_model.dart';
import '../models/team_model.dart';

/// Pure fixture-generation and knockout-progression engine shared across
/// tournament creation, Firestore generation, match completion, and the
/// interactive flowchart viewer.
class TournamentFixtureEngine {
  TournamentFixtureEngine._();

  /// Returns pool names `['Group A', 'Group B', ...]` for [count] (1..8).
  static List<String> poolNames(int count) {
    final safe = count.clamp(1, 8);
    return List.generate(safe, (i) => 'Group ${String.fromCharCode(65 + i)}');
  }

  /// Distributes [teamIds] evenly across [groupCount] pools (clamped so each
  /// pool has at least 2 teams when [teamIds] has 4+ teams and [groupCount] > 1).
  static Map<String, List<String>> rebalanceGroups(
    List<String> teamIds,
    int groupCount, {
    bool shuffle = false,
    int? seed,
  }) {
    if (teamIds.isEmpty) return const {};
    final ordered = List<String>.from(teamIds);
    if (shuffle) {
      ordered.shuffle(seed == null ? math.Random() : math.Random(seed));
    }
    final maxPools = (ordered.length ~/ 2).clamp(1, 8);
    final effectiveCount =
        ordered.length < 4 ? 1 : groupCount.clamp(1, maxPools);
    final names = poolNames(effectiveCount);
    final map = <String, List<String>>{for (final n in names) n: <String>[]};
    for (int i = 0; i < ordered.length; i++) {
      map[names[i % effectiveCount]]!.add(ordered[i]);
    }
    return map;
  }

  /// Returns the pool name containing [teamId], or `null` if unassigned.
  static String? groupOfTeam(
    Map<String, List<String>>? groups,
    String teamId,
  ) {
    if (groups == null) return null;
    for (final entry in groups.entries) {
      if (entry.value.contains(teamId)) return entry.key;
    }
    return null;
  }

  /// Moves [teamId] into [targetPool] while keeping every team in [allTeamIds]
  /// assigned cleanly across pools up to [poolCount].
  static Map<String, List<String>> moveTeamToPool({
    required Map<String, List<String>>? currentGroups,
    required String teamId,
    required String targetPool,
    required List<String> allTeamIds,
    required int poolCount,
  }) {
    final names = poolNames(poolCount);
    final validPools = {...names, targetPool};
    final result = <String, List<String>>{
      for (final p in names) p: <String>[],
    };
    result.putIfAbsent(targetPool, () => <String>[]);

    final assigned = <String>{};
    if (currentGroups != null) {
      for (final entry in currentGroups.entries) {
        if (!validPools.contains(entry.key)) continue;
        for (final id in entry.value) {
          if (id == teamId || !allTeamIds.contains(id) || !assigned.add(id)) {
            continue;
          }
          result.putIfAbsent(entry.key, () => <String>[]).add(id);
        }
      }
    }

    if (allTeamIds.contains(teamId)) {
      result[targetPool]!.add(teamId);
      assigned.add(teamId);
    }

    // Place any remaining unassigned teams into the smallest pool
    for (final id in allTeamIds) {
      if (assigned.contains(id)) continue;
      var minPool = names.first;
      for (final p in names) {
        if (result[p]!.length < result[minPool]!.length) minPool = p;
      }
      result[minPool]!.add(id);
      assigned.add(id);
    }

    result.removeWhere((_, ids) => ids.isEmpty);
    return result;
  }

  /// Builds complete fixtures, initial points-table rows, and group buckets
  /// for [format] (`'knockout'`, `'group'`, or `'league'`).
  static ({
    List<TournamentFixture> fixtures,
    List<TeamPoints> pointsTable,
    Map<String, List<String>>? groups,
  }) buildFixtures({
    required String format,
    required List<TeamModel> teams,
    required DateTime startDate,
    bool shuffle = false,
    int? seed,
    int startIndex = 0,
    int? groupCount,
    Map<String, List<String>>? customGroups,
  }) {
    if (teams.length < 2) {
      return (
        fixtures: const <TournamentFixture>[],
        pointsTable: const <TeamPoints>[],
        groups: null,
      );
    }

    final orderedTeams = List<TeamModel>.from(teams);
    if (shuffle) {
      orderedTeams.shuffle(seed == null ? math.Random() : math.Random(seed));
    }

    final normalizedFormat = format.toLowerCase().trim();
    final List<TournamentFixture> fixtures;
    final List<TeamPoints> pointsTable;
    Map<String, List<String>>? resolvedGroups;

    if (normalizedFormat == 'knockout') {
      fixtures = _buildKnockoutFixtures(orderedTeams, startDate, startIndex);
      pointsTable = const [];
    } else if (normalizedFormat == 'group') {
      final groupResult = _buildGroupFixtures(
        orderedTeams,
        startDate,
        startIndex,
        groupCount: groupCount,
        customGroups: shuffle ? null : customGroups,
      );
      fixtures = groupResult.fixtures;
      resolvedGroups = groupResult.groups;
      pointsTable = _buildInitialPointsTable(orderedTeams);
    } else {
      fixtures = _buildLeagueFixtures(orderedTeams, startDate, startIndex);
      pointsTable = _buildInitialPointsTable(orderedTeams);
    }

    return (
      fixtures: fixtures,
      pointsTable: pointsTable,
      groups: resolvedGroups,
    );
  }

  static List<TeamPoints> _buildInitialPointsTable(List<TeamModel> teams) {
    return teams
        .map((team) => TeamPoints(teamId: team.id, teamName: team.name))
        .toList();
  }

  /// Builds a single-elimination bracket spanning `N - 1` real matches without
  /// dummy BYE matches (teams with a Round-1 bye enter directly into Round 2).
  static List<TournamentFixture> _buildKnockoutFixtures(
    List<TeamModel> teams,
    DateTime startDate,
    int startIndex,
  ) {
    final slots = [
      for (final t in teams) _BracketSlot(teamId: t.id, teamName: t.name),
    ];
    return _buildBracketFromSlots(
      slots,
      startDate: startDate,
      startIndex: startIndex,
      startRoundNumber: 1,
    );
  }

  static List<TournamentFixture> _buildBracketFromSlots(
    List<_BracketSlot> entrants, {
    required DateTime startDate,
    required int startIndex,
    required int startRoundNumber,
  }) {
    final n = entrants.length;
    if (n < 2) return const [];

    int bracketSize = 2;
    while (bracketSize < n) {
      bracketSize *= 2;
    }

    final halfSlots = bracketSize ~/ 2;
    final playInMatches = n - halfSlots;
    final playInSlots = _balancedSlotOrder(halfSlots).take(playInMatches).toSet();

    final fixtures = <TournamentFixture>[];
    int fixtureIdx = startIndex;
    int dayOffset = 0;

    final nextRoundEntrants = List<_BracketSlot?>.filled(halfSlots, null);
    int cursor = 0;

    final round1LabelBase = _knockoutRoundTitle(bracketSize);
    int r1Number = 0;
    for (int s = 0; s < halfSlots; s++) {
      if (playInSlots.contains(s)) {
        r1Number++;
        final e1 = entrants[cursor++];
        final e2 = entrants[cursor++];
        final matchLabel =
            halfSlots == 1 ? round1LabelBase : '$round1LabelBase $r1Number';
        final bothReady = e1.teamId != 'TBD' && e2.teamId != 'TBD';
        fixtures.add(TournamentFixture(
          id: 'fixture_${fixtureIdx++}',
          team1Id: e1.teamId,
          team1Name: e1.teamName,
          team2Id: e2.teamId,
          team2Name: e2.teamName,
          round: matchLabel,
          roundNumber: startRoundNumber,
          scheduledDate: startDate.add(Duration(days: dayOffset)),
          status: bothReady ? 'scheduled' : 'pending',
        ));
        nextRoundEntrants[s] = _BracketSlot(
          teamId: 'TBD',
          teamName: 'Winner $matchLabel',
        );
      }
    }

    for (int s = 0; s < halfSlots; s++) {
      if (nextRoundEntrants[s] == null) {
        nextRoundEntrants[s] = entrants[cursor++];
      }
    }

    if (playInMatches > 0) {
      dayOffset++;
    }

    List<_BracketSlot> currentEntrants = nextRoundEntrants.cast<_BracketSlot>();
    int roundNumber = startRoundNumber + 1;
    while (currentEntrants.length > 1) {
      final matchesInRound = currentEntrants.length ~/ 2;
      final labelBase = _knockoutRoundTitle(currentEntrants.length);
      final nextEntrants = <_BracketSlot>[];

      for (int i = 0; i < matchesInRound; i++) {
        final e1 = currentEntrants[i * 2];
        final e2 = currentEntrants[i * 2 + 1];
        final matchLabel =
            matchesInRound == 1 ? labelBase : '$labelBase ${i + 1}';
        final bothReady = e1.teamId != 'TBD' && e2.teamId != 'TBD';
        fixtures.add(TournamentFixture(
          id: 'fixture_${fixtureIdx++}',
          team1Id: e1.teamId,
          team1Name: e1.teamName,
          team2Id: e2.teamId,
          team2Name: e2.teamName,
          round: matchLabel,
          roundNumber: roundNumber,
          scheduledDate: startDate.add(Duration(days: dayOffset)),
          status: bothReady ? 'scheduled' : 'pending',
        ));
        nextEntrants.add(_BracketSlot(
          teamId: 'TBD',
          teamName: 'Winner $matchLabel',
        ));
      }

      currentEntrants = nextEntrants;
      roundNumber++;
      dayOffset++;
    }

    return fixtures;
  }

  static List<int> _balancedSlotOrder(int count) {
    if (count <= 1) return List.generate(count, (i) => i);
    final half = (count / 2).ceil();
    final result = <int>[];
    for (int i = 0; i < half; i++) {
      result.add(i);
      if (i + half < count) result.add(i + half);
    }
    return result;
  }

  static String _knockoutRoundTitle(int entrantsCount) {
    switch (entrantsCount) {
      case 2:
        return 'Final';
      case 4:
        return 'Semi-Final';
      case 8:
        return 'Quarter-Final';
      default:
        return 'Round of $entrantsCount';
    }
  }

  /// Balanced circle round-robin so no team plays twice in the same round.
  static List<TournamentFixture> _buildLeagueFixtures(
    List<TeamModel> teams,
    DateTime startDate,
    int startIndex,
  ) {
    final rotation = List<TeamModel?>.from(teams);
    if (rotation.length.isOdd) {
      rotation.add(null);
    }

    final n = rotation.length;
    final roundsCount = n - 1;
    final fixtures = <TournamentFixture>[];
    int fixtureIdx = startIndex;
    int dayOffset = 0;

    for (int r = 0; r < roundsCount; r++) {
      for (int i = 0; i < n ~/ 2; i++) {
        final t1 = rotation[i];
        final t2 = rotation[n - 1 - i];
        if (t1 == null || t2 == null) continue;
        fixtures.add(TournamentFixture(
          id: 'fixture_${fixtureIdx++}',
          team1Id: t1.id,
          team1Name: t1.name,
          team2Id: t2.id,
          team2Name: t2.name,
          round: 'Round ${r + 1}',
          roundNumber: r + 1,
          scheduledDate: startDate.add(Duration(days: dayOffset)),
          status: 'scheduled',
        ));
      }
      dayOffset++;

      final last = rotation.removeLast();
      rotation.insert(1, last);
    }

    // Append Championship Playoffs so League tournaments form a full Final tree
    if (teams.length >= 4) {
      fixtures.add(TournamentFixture(
        id: 'fixture_${fixtureIdx++}',
        team1Id: 'TBD',
        team1Name: 'Rank #1',
        team2Id: 'TBD',
        team2Name: 'Rank #4',
        round: 'Semi-Final 1',
        roundNumber: roundsCount + 1,
        scheduledDate: startDate.add(Duration(days: dayOffset++)),
        status: 'pending',
      ));
      fixtures.add(TournamentFixture(
        id: 'fixture_${fixtureIdx++}',
        team1Id: 'TBD',
        team1Name: 'Rank #2',
        team2Id: 'TBD',
        team2Name: 'Rank #3',
        round: 'Semi-Final 2',
        roundNumber: roundsCount + 1,
        scheduledDate: startDate.add(Duration(days: dayOffset++)),
        status: 'pending',
      ));
      fixtures.add(TournamentFixture(
        id: 'fixture_${fixtureIdx++}',
        team1Id: 'TBD',
        team1Name: 'Winner Semi-Final 1',
        team2Id: 'TBD',
        team2Name: 'Winner Semi-Final 2',
        round: 'Final',
        roundNumber: roundsCount + 2,
        scheduledDate: startDate.add(Duration(days: dayOffset)),
        status: 'pending',
      ));
    } else if (teams.length == 3) {
      fixtures.add(TournamentFixture(
        id: 'fixture_${fixtureIdx++}',
        team1Id: 'TBD',
        team1Name: 'Rank #1',
        team2Id: 'TBD',
        team2Name: 'Rank #2',
        round: 'Final',
        roundNumber: roundsCount + 1,
        scheduledDate: startDate.add(Duration(days: dayOffset)),
        status: 'pending',
      ));
    }

    return fixtures;
  }

  /// Group / pool stage (`Group A` .. `Group H`) feeding into Playoffs and Final.
  static ({
    List<TournamentFixture> fixtures,
    Map<String, List<String>> groups,
  }) _buildGroupFixtures(
    List<TeamModel> teams,
    DateTime startDate,
    int startIndex, {
    int? groupCount,
    Map<String, List<String>>? customGroups,
  }) {
    final fixtures = <TournamentFixture>[];
    int fixtureIdx = startIndex;
    int dayOffset = 0;

    final groupEntries = _resolveGroupBuckets(
      teams,
      groupCount: groupCount,
      customGroups: customGroups,
    );
    final groupsMap = <String, List<String>>{
      for (final entry in groupEntries)
        entry.name: [for (final t in entry.teams) t.id],
    };

    for (final entry in groupEntries) {
      final groupName = entry.name;
      final gTeams = entry.teams;
      for (int i = 0; i < gTeams.length; i++) {
        for (int j = i + 1; j < gTeams.length; j++) {
          fixtures.add(TournamentFixture(
            id: 'fixture_${fixtureIdx++}',
            team1Id: gTeams[i].id,
            team1Name: gTeams[i].name,
            team2Id: gTeams[j].id,
            team2Name: gTeams[j].name,
            round: groupName,
            roundNumber: 1,
            groupName: groupName,
            scheduledDate: startDate.add(Duration(days: dayOffset++)),
            status: 'scheduled',
          ));
        }
      }
    }

    final activeGroups =
        groupEntries.where((entry) => entry.teams.length >= 2).toList();
    final numGroups = activeGroups.length;

    if (numGroups == 2) {
      final g0 = activeGroups[0].name;
      final g1 = activeGroups[1].name;
      fixtures.add(TournamentFixture(
        id: 'fixture_${fixtureIdx++}',
        team1Id: 'TBD',
        team1Name: 'Winner $g0',
        team2Id: 'TBD',
        team2Name: 'Runner-up $g1',
        round: 'Semi-Final 1',
        roundNumber: 2,
        scheduledDate: startDate.add(Duration(days: dayOffset++)),
        status: 'pending',
      ));
      fixtures.add(TournamentFixture(
        id: 'fixture_${fixtureIdx++}',
        team1Id: 'TBD',
        team1Name: 'Winner $g1',
        team2Id: 'TBD',
        team2Name: 'Runner-up $g0',
        round: 'Semi-Final 2',
        roundNumber: 2,
        scheduledDate: startDate.add(Duration(days: dayOffset++)),
        status: 'pending',
      ));
      fixtures.add(TournamentFixture(
        id: 'fixture_${fixtureIdx++}',
        team1Id: 'TBD',
        team1Name: 'Winner Semi-Final 1',
        team2Id: 'TBD',
        team2Name: 'Winner Semi-Final 2',
        round: 'Final',
        roundNumber: 3,
        scheduledDate: startDate.add(Duration(days: dayOffset)),
        status: 'pending',
      ));
    } else if (numGroups == 3) {
      fixtures.addAll(_buildBracketFromSlots(
        [
          _BracketSlot(teamId: 'TBD', teamName: 'Winner ${activeGroups[0].name}'),
          _BracketSlot(teamId: 'TBD', teamName: 'Winner ${activeGroups[1].name}'),
          _BracketSlot(teamId: 'TBD', teamName: 'Winner ${activeGroups[2].name}'),
          const _BracketSlot(teamId: 'TBD', teamName: 'Best Runner-up'),
        ],
        startDate: startDate.add(Duration(days: dayOffset)),
        startIndex: fixtureIdx,
        startRoundNumber: 2,
      ));
    } else if (numGroups == 4) {
      fixtures.addAll(_buildBracketFromSlots(
        [
          _BracketSlot(teamId: 'TBD', teamName: 'Winner ${activeGroups[0].name}'),
          _BracketSlot(teamId: 'TBD', teamName: 'Winner ${activeGroups[2].name}'),
          _BracketSlot(teamId: 'TBD', teamName: 'Winner ${activeGroups[1].name}'),
          _BracketSlot(teamId: 'TBD', teamName: 'Winner ${activeGroups[3].name}'),
        ],
        startDate: startDate.add(Duration(days: dayOffset)),
        startIndex: fixtureIdx,
        startRoundNumber: 2,
      ));
    } else if (numGroups >= 5) {
      fixtures.addAll(_buildBracketFromSlots(
        [
          for (final g in activeGroups)
            _BracketSlot(teamId: 'TBD', teamName: 'Winner ${g.name}'),
        ],
        startDate: startDate.add(Duration(days: dayOffset)),
        startIndex: fixtureIdx,
        startRoundNumber: 2,
      ));
    } else if (numGroups == 1 && activeGroups[0].teams.length >= 3) {
      final g0 = activeGroups[0].name;
      fixtures.add(TournamentFixture(
        id: 'fixture_${fixtureIdx++}',
        team1Id: 'TBD',
        team1Name: 'Winner $g0',
        team2Id: 'TBD',
        team2Name: 'Runner-up $g0',
        round: 'Final',
        roundNumber: 2,
        scheduledDate: startDate.add(Duration(days: dayOffset)),
        status: 'pending',
      ));
    }

    return (fixtures: fixtures, groups: groupsMap);
  }

  static List<({String name, List<TeamModel> teams})> _resolveGroupBuckets(
    List<TeamModel> teams, {
    int? groupCount,
    Map<String, List<String>>? customGroups,
  }) {
    if (customGroups != null && customGroups.isNotEmpty) {
      final teamById = {for (final t in teams) t.id: t};
      final assignedIds = <String>{};
      final buckets = <({String name, List<TeamModel> teams})>[];

      for (final entry in customGroups.entries) {
        final name = entry.key.trim();
        if (name.isEmpty) continue;
        final list = <TeamModel>[];
        for (final id in entry.value) {
          final team = teamById[id];
          if (team != null && assignedIds.add(id)) {
            list.add(team);
          }
        }
        if (list.isNotEmpty) {
          buckets.add((name: name, teams: list));
        }
      }

      if (buckets.isNotEmpty) {
        // Place any newly added teams not in customGroups into the smallest pool
        for (final team in teams) {
          if (assignedIds.contains(team.id)) continue;
          var minIdx = 0;
          for (int i = 1; i < buckets.length; i++) {
            if (buckets[i].teams.length < buckets[minIdx].teams.length) {
              minIdx = i;
            }
          }
          buckets[minIdx].teams.add(team);
          assignedIds.add(team.id);
        }
        return buckets;
      }
    }

    final maxPools = (teams.length ~/ 2).clamp(1, 8);
    final requested = groupCount ?? (teams.length >= 4 ? 2 : 1);
    final effectiveCount =
        teams.length < 4 ? 1 : requested.clamp(1, maxPools);

    final buckets = List.generate(
      effectiveCount,
      (g) => (
        name: 'Group ${String.fromCharCode(65 + g)}',
        teams: <TeamModel>[],
      ),
    );
    for (int i = 0; i < teams.length; i++) {
      buckets[i % effectiveCount].teams.add(teams[i]);
    }
    return buckets;
  }

  /// Propagates completed stage standings (`Rank #1..#4`, `Winner Group A`, ...)
  /// and match winners forward into downstream `'TBD'` bracket slots.
  static List<TournamentFixture> resolveKnockoutProgression(
    List<TournamentFixture> fixtures, {
    Map<String, MatchModel>? liveMatchesById,
    List<TeamPoints> pointsTable = const [],
  }) {
    if (fixtures.isEmpty) return fixtures;

    final resolved = List<TournamentFixture>.from(fixtures);
    final Map<String, ({String id, String name})> standingsTokens =
        _resolveStandingsTokens(
      resolved,
      pointsTable: pointsTable,
      liveMatchesById: liveMatchesById,
    );

    for (int pass = 0; pass < 6; pass++) {
      bool changed = false;
      final Map<String, ({String id, String name})> winnerByPlaceholder = {
        ...standingsTokens,
      };

      for (int i = 0; i < resolved.length; i++) {
        final f = resolved[i];
        final linkedMatch = _matchForFixture(f, liveMatchesById);
        final winnerId = _effectiveWinnerId(f, linkedMatch);
        if (winnerId == null || winnerId.isEmpty) continue;

        final String winnerName;
        if (winnerId == f.team1Id) {
          winnerName = f.team1Name;
        } else if (winnerId == f.team2Id) {
          winnerName = f.team2Name;
        } else if (linkedMatch != null &&
            linkedMatch.result != null &&
            linkedMatch.result!.winner.trim().isNotEmpty) {
          winnerName = linkedMatch.result!.winner.trim();
        } else {
          continue;
        }

        final keyBase = f.round.trim().toLowerCase();
        winnerByPlaceholder['winner $keyBase'] =
            (id: winnerId, name: winnerName);
        winnerByPlaceholder['winner match ${i + 1}'] =
            (id: winnerId, name: winnerName);

        final compact = keyBase
            .replaceAll('semi-final ', 'sf')
            .replaceAll('quarter-final ', 'qf');
        winnerByPlaceholder['winner $compact'] =
            (id: winnerId, name: winnerName);
      }

      if (winnerByPlaceholder.isEmpty) break;

      for (int i = 0; i < resolved.length; i++) {
        final f = resolved[i];
        String t1Id = f.team1Id;
        String t1Name = f.team1Name;
        String t2Id = f.team2Id;
        String t2Name = f.team2Name;
        bool slotUpdated = false;

        if (t1Id == 'TBD') {
          final match = winnerByPlaceholder[t1Name.trim().toLowerCase()];
          if (match != null) {
            t1Id = match.id;
            t1Name = match.name;
            slotUpdated = true;
          }
        }
        if (t2Id == 'TBD') {
          final match = winnerByPlaceholder[t2Name.trim().toLowerCase()];
          if (match != null) {
            t2Id = match.id;
            t2Name = match.name;
            slotUpdated = true;
          }
        }

        if (slotUpdated) {
          final nextStatus =
              (f.status == 'pending' && t1Id != 'TBD' && t2Id != 'TBD')
                  ? 'scheduled'
                  : f.status;
          resolved[i] = f.copyWith(
            team1Id: t1Id,
            team1Name: t1Name,
            team2Id: t2Id,
            team2Name: t2Name,
            status: nextStatus,
          );
          changed = true;
        }
      }

      if (!changed) break;
    }

    return resolved;
  }

  static MatchModel? _matchForFixture(
    TournamentFixture f,
    Map<String, MatchModel>? matchesById,
  ) {
    if (matchesById == null || matchesById.isEmpty) return null;
    if (f.matchId != null && f.matchId!.isNotEmpty) {
      final direct = matchesById[f.matchId!];
      if (direct != null) return direct;
    }
    if (f.team1Id != 'TBD' && f.team2Id != 'TBD') {
      for (final m in matchesById.values) {
        if ((m.team1Id == f.team1Id && m.team2Id == f.team2Id) ||
            (m.team1Id == f.team2Id && m.team2Id == f.team1Id)) {
          return m;
        }
      }
    }
    return null;
  }

  static Map<String, ({String id, String name})> _resolveStandingsTokens(
    List<TournamentFixture> fixtures, {
    required List<TeamPoints> pointsTable,
    Map<String, MatchModel>? liveMatchesById,
  }) {
    bool isDone(TournamentFixture f) {
      if (f.winnerId != null && f.winnerId!.isNotEmpty) return true;
      final st = f.status.toLowerCase();
      if (st == 'completed' || st == 'finished') return true;
      final m = _matchForFixture(f, liveMatchesById);
      final mst = m?.status.toLowerCase() ?? '';
      return mst == 'completed' || mst == 'finished';
    }

    // Seed map from provided pointsTable; supplement from completed fixtures when
    // pointsTable is empty or hasn't recorded a just-completed match yet.
    final statsById = <String, TeamPoints>{
      for (final tp in pointsTable) tp.teamId: tp,
    };

    bool hasRecordedStats(TeamPoints? tp) =>
        tp != null &&
        (tp.played > 0 ||
            tp.points > 0 ||
            tp.won > 0 ||
            tp.lost > 0 ||
            tp.tied > 0);

    void ensureFallbackStatsFor(List<TournamentFixture> stageFixtures) {
      final anyRecorded = stageFixtures.any((f) =>
          hasRecordedStats(statsById[f.team1Id]) ||
          hasRecordedStats(statsById[f.team2Id]));
      if (anyRecorded) return;

      final derived = <String, TeamPoints>{};
      for (final f in stageFixtures) {
        if (f.team1Id == 'TBD' || f.team2Id == 'TBD') continue;
        derived.putIfAbsent(
          f.team1Id,
          () => TeamPoints(teamId: f.team1Id, teamName: f.team1Name),
        );
        derived.putIfAbsent(
          f.team2Id,
          () => TeamPoints(teamId: f.team2Id, teamName: f.team2Name),
        );
        if (!isDone(f)) continue;

        final m = _matchForFixture(f, liveMatchesById);
        final wId = _effectiveWinnerId(f, m);
        var s1 = derived[f.team1Id]!;
        var s2 = derived[f.team2Id]!;
        s1 = s1.copyWith(played: s1.played + 1);
        s2 = s2.copyWith(played: s2.played + 1);
        if (wId == f.team1Id) {
          s1 = s1.copyWith(won: s1.won + 1, points: s1.points + 2);
          s2 = s2.copyWith(lost: s2.lost + 1);
        } else if (wId == f.team2Id) {
          s2 = s2.copyWith(won: s2.won + 1, points: s2.points + 2);
          s1 = s1.copyWith(lost: s1.lost + 1);
        } else {
          s1 = s1.copyWith(tied: s1.tied + 1, points: s1.points + 1);
          s2 = s2.copyWith(tied: s2.tied + 1, points: s2.points + 1);
        }
        derived[f.team1Id] = s1;
        derived[f.team2Id] = s2;
      }
      statsById.addAll(derived);
    }

    List<TeamPoints> sortedFor(Iterable<String> teamIds) {
      final list = teamIds
          .map((id) => statsById[id])
          .whereType<TeamPoints>()
          .toList()
        ..sort((a, b) {
          final pts = b.points.compareTo(a.points);
          if (pts != 0) return pts;
          final nrr = b.nrr.compareTo(a.nrr);
          if (nrr != 0) return nrr;
          return b.won.compareTo(a.won);
        });
      return list;
    }

    final tokens = <String, ({String id, String name})>{};

    // 1. Group stage qualifiers (Winner Group A, Runner-up Group A, ..., Best Runner-up)
    final byGroup = <String, List<TournamentFixture>>{};
    for (final f in fixtures) {
      final g = f.groupName?.trim() ?? '';
      if (g.isNotEmpty) {
        byGroup.putIfAbsent(g, () => []).add(f);
      }
    }
    final runnerUps = <TeamPoints>[];
    bool allGroupsComplete = byGroup.isNotEmpty;
    for (final entry in byGroup.entries) {
      if (entry.value.isEmpty || !entry.value.every(isDone)) {
        allGroupsComplete = false;
        continue;
      }
      ensureFallbackStatsFor(entry.value);
      final groupIds = <String>{};
      for (final f in entry.value) {
        if (f.team1Id != 'TBD') groupIds.add(f.team1Id);
        if (f.team2Id != 'TBD') groupIds.add(f.team2Id);
      }
      final ranked = sortedFor(groupIds);
      final gKey = entry.key.toLowerCase();
      if (ranked.isNotEmpty) {
        tokens['winner $gKey'] =
            (id: ranked[0].teamId, name: ranked[0].teamName);
      }
      if (ranked.length >= 2) {
        tokens['runner-up $gKey'] =
            (id: ranked[1].teamId, name: ranked[1].teamName);
        runnerUps.add(ranked[1]);
      }
    }
    if (allGroupsComplete && runnerUps.isNotEmpty) {
      runnerUps.sort((a, b) {
        final pts = b.points.compareTo(a.points);
        if (pts != 0) return pts;
        final nrr = b.nrr.compareTo(a.nrr);
        if (nrr != 0) return nrr;
        return b.won.compareTo(a.won);
      });
      tokens['best runner-up'] =
          (id: runnerUps[0].teamId, name: runnerUps[0].teamName);
    }

    // 2. League stage qualifiers (Rank #1 .. Rank #4)
    final leagueMatches = fixtures.where((f) {
      if (f.groupName != null && f.groupName!.trim().isNotEmpty) return false;
      if (f.team1Id == 'TBD' || f.team2Id == 'TBD') return false;
      final r = f.round.toLowerCase();
      return !r.contains('final') &&
          !r.contains('qualifier') &&
          !r.contains('eliminator');
    }).toList();

    if (leagueMatches.isNotEmpty && leagueMatches.every(isDone)) {
      ensureFallbackStatsFor(leagueMatches);
      final leagueIds = <String>{
        for (final f in leagueMatches) ...[f.team1Id, f.team2Id],
      };
      final ranked = sortedFor(leagueIds);
      for (int i = 0; i < math.min(4, ranked.length); i++) {
        final tp = ranked[i];
        tokens['rank #${i + 1}'] = (id: tp.teamId, name: tp.teamName);
        tokens['top ${i + 1}'] = (id: tp.teamId, name: tp.teamName);
      }
    }

    return tokens;
  }

  /// Ensures legacy/partial tournaments still display a complete championship
  /// tree ending at `'Final'` by appending non-destructive `__preview_` nodes.
  static List<TournamentFixture> ensureDisplayTree(
    List<TournamentFixture> fixtures,
    String format,
  ) {
    if (fixtures.isEmpty) return fixtures;
    final hasFinal =
        fixtures.any((f) => f.round.toLowerCase().trim() == 'final');
    if (hasFinal) return fixtures;

    final out = List<TournamentFixture>.from(fixtures);
    final fmt = format.toLowerCase().trim();
    int previewIdx = 0;

    if (fmt == 'knockout') {
      int maxRound = out.fold<int>(1, (p, f) => math.max(p, f.roundNumber));
      var frontier = out
          .where((f) => f.roundNumber == maxRound)
          .map((f) => f.round)
          .toList();
      while (frontier.length > 1) {
        maxRound++;
        final nextFrontier = <String>[];
        final matchesCount = (frontier.length / 2).ceil();
        final labelBase = _knockoutRoundTitle(matchesCount * 2);
        for (int i = 0; i < matchesCount; i++) {
          final leftLabel = frontier[i * 2];
          final hasRight = i * 2 + 1 < frontier.length;
          final rightLabel = hasRight ? frontier[i * 2 + 1] : null;
          final matchLabel =
              matchesCount == 1 ? labelBase : '$labelBase ${i + 1}';
          out.add(TournamentFixture(
            id: '__preview_${previewIdx++}',
            team1Id: 'TBD',
            team1Name: 'Winner $leftLabel',
            team2Id: 'TBD',
            team2Name: rightLabel != null ? 'Winner $rightLabel' : 'TBD / BYE',
            round: matchLabel,
            roundNumber: maxRound,
            status: 'pending',
          ));
          nextFrontier.add(matchLabel);
        }
        frontier = nextFrontier;
      }
      return out;
    }

    final distinctTeamIds = <String>{};
    for (final f in out) {
      if (f.team1Id != 'TBD') distinctTeamIds.add(f.team1Id);
      if (f.team2Id != 'TBD') distinctTeamIds.add(f.team2Id);
    }
    final maxRound = out.fold<int>(1, (p, f) => math.max(p, f.roundNumber));
    if (distinctTeamIds.length >= 4) {
      final hasSf =
          out.any((f) => f.round.toLowerCase().contains('semi-final'));
      if (!hasSf) {
        final isGroup = out.any((f) => f.groupName != null);
        out.add(TournamentFixture(
          id: '__preview_${previewIdx++}',
          team1Id: 'TBD',
          team1Name: isGroup ? 'Winner Group A' : 'Rank #1',
          team2Id: 'TBD',
          team2Name: isGroup ? 'Runner-up Group B' : 'Rank #4',
          round: 'Semi-Final 1',
          roundNumber: maxRound + 1,
          status: 'pending',
        ));
        out.add(TournamentFixture(
          id: '__preview_${previewIdx++}',
          team1Id: 'TBD',
          team1Name: isGroup ? 'Winner Group B' : 'Rank #2',
          team2Id: 'TBD',
          team2Name: isGroup ? 'Runner-up Group A' : 'Rank #3',
          round: 'Semi-Final 2',
          roundNumber: maxRound + 1,
          status: 'pending',
        ));
      }
      out.add(TournamentFixture(
        id: '__preview_${previewIdx++}',
        team1Id: 'TBD',
        team1Name: 'Winner Semi-Final 1',
        team2Id: 'TBD',
        team2Name: 'Winner Semi-Final 2',
        round: 'Final',
        roundNumber: maxRound + (hasSf ? 1 : 2),
        status: 'pending',
      ));
    } else if (distinctTeamIds.length == 3) {
      out.add(TournamentFixture(
        id: '__preview_${previewIdx++}',
        team1Id: 'TBD',
        team1Name: 'Rank #1',
        team2Id: 'TBD',
        team2Name: 'Rank #2',
        round: 'Final',
        roundNumber: maxRound + 1,
        status: 'pending',
      ));
    }

    return out;
  }

  static String? _effectiveWinnerId(TournamentFixture f, MatchModel? match) {
    if (f.winnerId != null && f.winnerId!.isNotEmpty) return f.winnerId;
    if (match == null) return null;
    final st = match.status.toLowerCase();
    if (st != 'completed' && st != 'finished') return null;
    if (match.winnerTeamId != null && match.winnerTeamId!.isNotEmpty) {
      return match.winnerTeamId;
    }
    final resultWinner = match.result?.winner.trim() ?? '';
    if (resultWinner.isNotEmpty) {
      final lower = resultWinner.toLowerCase();
      if (lower == match.team1Name.toLowerCase()) return match.team1Id;
      if (lower == match.team2Name.toLowerCase()) return match.team2Id;
    }
    return null;
  }

  /// Checks whether [candidate] feeds into [downstream] in the flowchart.
  static bool isFeederMatch(
    TournamentFixture candidate,
    TournamentFixture downstream, {
    int? candidateRoundPos,
  }) {
    final cRound = candidate.round.trim().toLowerCase();
    final t1 = downstream.team1Name.trim().toLowerCase();
    final t2 = downstream.team2Name.trim().toLowerCase();

    bool matchesToken(String slotName, String slotId) {
      if (slotId != 'TBD' &&
          (slotId == candidate.team1Id || slotId == candidate.team2Id)) {
        return true;
      }
      if (slotName == 'winner $cRound') return true;
      final compact = cRound
          .replaceAll('semi-final ', 'sf')
          .replaceAll('quarter-final ', 'qf');
      if (slotName == 'winner $compact') return true;
      if (candidateRoundPos != null &&
          slotName == 'winner match ${candidateRoundPos + 1}') {
        return true;
      }
      if (candidate.groupName != null &&
          candidate.groupName!.isNotEmpty &&
          (slotName.contains(candidate.groupName!.trim().toLowerCase()) ||
              slotName == 'best runner-up')) {
        return true;
      }
      if ((candidate.groupName == null || candidate.groupName!.isEmpty) &&
          (slotName.startsWith('rank #') || slotName.startsWith('top '))) {
        if (!cRound.contains('final') &&
            !cRound.contains('qualifier') &&
            !cRound.contains('eliminator')) {
          return true;
        }
      }
      return false;
    }

    return matchesToken(t1, downstream.team1Id) ||
        matchesToken(t2, downstream.team2Id);
  }
}

class _BracketSlot {
  final String teamId;
  final String teamName;

  const _BracketSlot({required this.teamId, required this.teamName});
}
