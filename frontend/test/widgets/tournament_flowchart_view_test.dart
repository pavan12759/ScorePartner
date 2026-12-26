import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scorepatner/data/models/match_model.dart';
import 'package:scorepatner/data/models/team_model.dart';
import 'package:scorepatner/data/services/tournament_fixture_engine.dart';
import 'package:scorepatner/presentation/widgets/tournament/tournament_flowchart_view.dart';

List<TeamModel> _makeTeams(int count) {
  final now = DateTime(2026, 12, 15);
  return List.generate(
    count,
    (i) => TeamModel(
      id: 'team_${i + 1}',
      name: 'Team ${i + 1}',
      captainId: 'cap_${i + 1}',
      captainName: 'Captain ${i + 1}',
      players: const [],
      createdAt: now,
    ),
  );
}

void main() {
  group('TournamentFixtureEngine', () {
    test('knockout creates N-1 real matches for 2..8 teams without BYE fixtures', () {
      final start = DateTime(2026, 12, 20);
      for (int count = 2; count <= 8; count++) {
        final result = TournamentFixtureEngine.buildFixtures(
          format: 'knockout',
          teams: _makeTeams(count),
          startDate: start,
        );
        expect(
          result.fixtures.length,
          count - 1,
          reason: 'Expected ${count - 1} knockout matches for $count teams',
        );
        expect(result.pointsTable, isEmpty);

        final seededIds = <String>{};
        for (final f in result.fixtures) {
          expect(f.team1Name.toUpperCase(), isNot('BYE'));
          expect(f.team2Name.toUpperCase(), isNot('BYE'));
          if (f.team1Id != 'TBD') seededIds.add(f.team1Id);
          if (f.team2Id != 'TBD') seededIds.add(f.team2Id);
        }
        expect(seededIds.length, count, reason: 'All $count teams seeded');
      }
    });

    test('resolveKnockoutProgression advances winners forward into Final', () {
      final start = DateTime(2026, 12, 20);
      final generated = TournamentFixtureEngine.buildFixtures(
        format: 'knockout',
        teams: _makeTeams(4),
        startDate: start,
      ).fixtures;

      final afterSf = [
        generated[0].copyWith(status: 'completed', winnerId: 'team_1'),
        generated[1].copyWith(status: 'completed', winnerId: 'team_4'),
        generated[2],
      ];

      final progressed = TournamentFixtureEngine.resolveKnockoutProgression(afterSf);
      expect(progressed[2].team1Id, 'team_1');
      expect(progressed[2].team1Name, 'Team 1');
      expect(progressed[2].team2Id, 'team_4');
      expect(progressed[2].team2Name, 'Team 4');
      expect(progressed[2].status, 'scheduled');
    });

    test('league creates round-robin rounds plus Semi-Finals and Final playoffs', () {
      final start = DateTime(2026, 12, 20);
      for (final count in [4, 5, 6]) {
        final result = TournamentFixtureEngine.buildFixtures(
          format: 'league',
          teams: _makeTeams(count),
          startDate: start,
        );
        final leagueMatches = result.fixtures
            .where((f) => f.round.startsWith('Round '))
            .toList();
        expect(leagueMatches.length, count * (count - 1) ~/ 2);
        expect(result.fixtures.where((f) => f.round.startsWith('Semi-Final')).length, 2);
        expect(result.fixtures.where((f) => f.round == 'Final').length, 1);
        expect(result.pointsTable.length, count);

        final byRound = <int, Set<String>>{};
        for (final f in leagueMatches) {
          final seen = byRound.putIfAbsent(f.roundNumber, () => <String>{});
          expect(seen.add(f.team1Id), isTrue);
          expect(seen.add(f.team2Id), isTrue);
        }
      }
    });

    test('resolveKnockoutProgression seeds League Semi-Finals from completed standings', () {
      final start = DateTime(2026, 12, 20);
      final fixtures = TournamentFixtureEngine.buildFixtures(
        format: 'league',
        teams: _makeTeams(4),
        startDate: start,
      ).fixtures;

      final doneLeague = [
        for (final f in fixtures)
          f.round.startsWith('Round ')
              ? f.copyWith(status: 'completed', winnerId: f.team1Id)
              : f,
      ];

      final points = const [
        TeamPoints(teamId: 'team_4', teamName: 'Team 4', points: 6, nrr: 1.5, won: 3),
        TeamPoints(teamId: 'team_2', teamName: 'Team 2', points: 4, nrr: 0.4, won: 2),
        TeamPoints(teamId: 'team_1', teamName: 'Team 1', points: 2, nrr: -0.2, won: 1),
        TeamPoints(teamId: 'team_3', teamName: 'Team 3', points: 0, nrr: -1.7, won: 0),
      ];

      final resolved = TournamentFixtureEngine.resolveKnockoutProgression(
        doneLeague,
        pointsTable: points,
      );
      final sf1 = resolved.firstWhere((f) => f.round == 'Semi-Final 1');
      final sf2 = resolved.firstWhere((f) => f.round == 'Semi-Final 2');
      expect(sf1.team1Id, 'team_4');
      expect(sf1.team2Id, 'team_3');
      expect(sf2.team1Id, 'team_2');
      expect(sf2.team2Id, 'team_1');
    });

    test('group creates Group A/B plus Semi-Finals and Final for 6 teams', () {
      final result = TournamentFixtureEngine.buildFixtures(
        format: 'group',
        teams: _makeTeams(6),
        startDate: DateTime(2026, 12, 20),
      );
      expect(result.fixtures.where((f) => f.groupName == 'Group A').length, 3);
      expect(result.fixtures.where((f) => f.groupName == 'Group B').length, 3);
      expect(result.fixtures.where((f) => f.roundNumber == 2).length, 2);
      expect(result.fixtures.where((f) => f.round == 'Final').length, 1);
      expect(result.pointsTable.length, 6);
      expect(result.groups?.keys.toList(), ['Group A', 'Group B']);
    });

    test('group supports 1, 3, 4, and 6 pools with custom assignments and progression', () {
      final start = DateTime(2026, 12, 20);

      // 1 pool (4 teams) creates single Group A round-robin + Final
      final onePool = TournamentFixtureEngine.buildFixtures(
        format: 'group',
        teams: _makeTeams(4),
        startDate: start,
        groupCount: 1,
      );
      expect(onePool.groups?.keys.toList(), ['Group A']);
      expect(onePool.fixtures.where((f) => f.groupName == 'Group A').length, 6);
      expect(onePool.fixtures.where((f) => f.round == 'Final').length, 1);

      // 3 pools (6 teams) with Best Runner-up resolution
      final threePool = TournamentFixtureEngine.buildFixtures(
        format: 'group',
        teams: _makeTeams(6),
        startDate: start,
        groupCount: 3,
      );
      expect(threePool.groups?.keys.toList(), ['Group A', 'Group B', 'Group C']);
      expect(threePool.fixtures.where((f) => f.groupName != null).length, 3);
      expect(
        threePool.fixtures.any((f) => f.team2Name == 'Best Runner-up'),
        isTrue,
      );

      final done3 = [
        for (final f in threePool.fixtures)
          f.groupName != null
              ? f.copyWith(status: 'completed', winnerId: f.team1Id)
              : f,
      ];
      final resolved3 = TournamentFixtureEngine.resolveKnockoutProgression(
        done3,
        pointsTable: const [
          TeamPoints(teamId: 'team_1', teamName: 'Team 1', points: 2, nrr: 0.5, won: 1),
          TeamPoints(teamId: 'team_4', teamName: 'Team 4', points: 0, nrr: -0.5, won: 0),
          TeamPoints(teamId: 'team_2', teamName: 'Team 2', points: 2, nrr: 0.4, won: 1),
          TeamPoints(teamId: 'team_5', teamName: 'Team 5', points: 0, nrr: -0.1, won: 0),
          TeamPoints(teamId: 'team_3', teamName: 'Team 3', points: 2, nrr: 0.6, won: 1),
          TeamPoints(teamId: 'team_6', teamName: 'Team 6', points: 0, nrr: -0.6, won: 0),
        ],
      );
      final sf2Three = resolved3.firstWhere((f) => f.round == 'Semi-Final 2');
      expect(sf2Three.team1Id, 'team_3');
      expect(sf2Three.team2Id, 'team_5');
      expect(sf2Three.status, 'scheduled');

      // 4 pools with custom manual team assignments
      final customMap = {
        'Group A': ['team_1', 'team_2'],
        'Group B': ['team_3', 'team_4'],
        'Group C': ['team_5', 'team_6'],
        'Group D': ['team_7', 'team_8'],
      };
      final fourPool = TournamentFixtureEngine.buildFixtures(
        format: 'group',
        teams: _makeTeams(8),
        startDate: start,
        groupCount: 4,
        customGroups: customMap,
      );
      expect(fourPool.groups, customMap);
      expect(fourPool.fixtures.where((f) => f.groupName == 'Group A').single.team2Id, 'team_2');
      expect(fourPool.fixtures.where((f) => f.roundNumber == 2).length, 2);
      expect(fourPool.fixtures.where((f) => f.round == 'Final').length, 1);

      // 6 pools (12 teams) creates Quarter-Finals -> Semi-Finals -> Final
      final sixPool = TournamentFixtureEngine.buildFixtures(
        format: 'group',
        teams: _makeTeams(12),
        startDate: start,
        groupCount: 6,
      );
      expect(sixPool.groups?.length, 6);
      expect(sixPool.fixtures.where((f) => f.round.startsWith('Quarter-Final')).length, 2);
      expect(sixPool.fixtures.where((f) => f.round.startsWith('Semi-Final')).length, 2);
      expect(sixPool.fixtures.where((f) => f.round == 'Final').length, 1);

      // Shared pool editing helpers
      final balanced = TournamentFixtureEngine.rebalanceGroups(
        ['t1', 't2', 't3', 't4', 't5', 't6'],
        3,
      );
      expect(balanced['Group A'], ['t1', 't4']);
      expect(TournamentFixtureEngine.groupOfTeam(balanced, 't5'), 'Group B');
      final moved = TournamentFixtureEngine.moveTeamToPool(
        currentGroups: balanced,
        teamId: 't5',
        targetPool: 'Group A',
        allTeamIds: ['t1', 't2', 't3', 't4', 't5', 't6'],
        poolCount: 3,
      );
      expect(moved['Group A'], contains('t5'));
      expect(moved['Group B'], isNot(contains('t5')));
    });

    test('ensureDisplayTree projects missing Final for legacy playoff-less League fixtures', () {
      final legacyLeague = [
        TournamentFixture(
          id: 'l1',
          team1Id: 't1',
          team1Name: 'A',
          team2Id: 't2',
          team2Name: 'B',
          round: 'League Match 1',
          roundNumber: 1,
        ),
        TournamentFixture(
          id: 'l2',
          team1Id: 't3',
          team1Name: 'C',
          team2Id: 't4',
          team2Name: 'D',
          round: 'League Match 2',
          roundNumber: 1,
        ),
      ];
      final projected =
          TournamentFixtureEngine.ensureDisplayTree(legacyLeague, 'league');
      expect(projected.any((f) => f.round == 'Semi-Final 1'), isTrue);
      expect(projected.any((f) => f.round == 'Final'), isTrue);
    });

    test('resolves Group A winner and runner-up immediately even when pointsTable is empty', () {
      final result = TournamentFixtureEngine.buildFixtures(
        format: 'group',
        teams: _makeTeams(4),
        startDate: DateTime(2026, 12, 20),
      ).fixtures;

      final afterGroupA = [
        for (final f in result)
          f.groupName == 'Group A'
              ? f.copyWith(status: 'completed', winnerId: f.team1Id)
              : f,
      ];

      final resolved = TournamentFixtureEngine.resolveKnockoutProgression(
        afterGroupA,
        pointsTable: const [],
      );
      final sf1 = resolved.firstWhere((f) => f.round == 'Semi-Final 1');
      final sf2 = resolved.firstWhere((f) => f.round == 'Semi-Final 2');
      expect(sf1.team1Id, afterGroupA.first.team1Id);
      expect(sf1.team1Name, afterGroupA.first.team1Name);
      expect(sf2.team2Id, afterGroupA.first.team2Id);
      expect(sf2.team2Name, afterGroupA.first.team2Name);
    });

    test('MatchModel.resolvedTournamentName recovers name when tournamentName is null', () {
      final legacyMatch = MatchModel.empty().copyWith(
        tournamentId: 'tour_1',
        matchName: 'T20 WORLD CUP 2029 - Group A',
      );
      expect(legacyMatch.resolvedTournamentName, 'T20 WORLD CUP 2029');

      final directMatch = legacyMatch.copyWith(tournamentName: 'Explicit Cup');
      expect(directMatch.resolvedTournamentName, 'Explicit Cup');
    });

    test('MatchModel.resolvedTournamentDisplayLabel deduplicates repeated tournament names', () {
      final repeatedPrefixMatch = MatchModel.empty().copyWith(
        tournamentId: 'tour_1',
        tournamentName: 'T20 WORLD CUP 2029',
        matchName: 'T20 WORLD CUP 2029 - Semi-Final 1',
        team1Name: 'Royal Challengers',
        team2Name: 'Srirangapur',
      );
      expect(
        repeatedPrefixMatch.resolvedTournamentDisplayLabel,
        'T20 WORLD CUP 2029 • Semi-Final 1',
      );

      final identicalMatch = repeatedPrefixMatch.copyWith(
        matchName: 't20 world cup 2029',
      );
      expect(identicalMatch.resolvedTournamentDisplayLabel, 'T20 WORLD CUP 2029');

      final teamVsMatch = repeatedPrefixMatch.copyWith(
        matchName: 'Royal Challengers vs Srirangapur',
      );
      expect(teamVsMatch.resolvedTournamentDisplayLabel, 'T20 WORLD CUP 2029');

      final distinctRoundMatch = repeatedPrefixMatch.copyWith(
        matchName: 'Final',
      );
      expect(
        distinctRoundMatch.resolvedTournamentDisplayLabel,
        'T20 WORLD CUP 2029 • Final',
      );
    });
  });

  group('TournamentFlowchartView widget', () {
    testWidgets('renders knockout (with BYEs), group, and league trees cleanly',
        (tester) async {
      final start = DateTime(2026, 12, 20);
      final configs = [
        (format: 'knockout', count: 5),
        (format: 'group', count: 6),
        (format: 'league', count: 5),
      ];

      for (final cfg in configs) {
        final fixtures = TournamentFixtureEngine.buildFixtures(
          format: cfg.format,
          teams: _makeTeams(cfg.count),
          startDate: start,
        ).fixtures;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: TournamentFlowchartView(
                tournamentName: 'Premier Cup (${cfg.format})',
                format: cfg.format,
                teamsCount: cfg.count,
                fixtures: fixtures,
                canManage: true,
                onFixtureTap: (_, _) {},
                onRegenerateTap: () {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(TournamentFlowchartView), findsOneWidget);
        expect(find.text('Champion'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('renders multi-pool (1, 3, 4, 6 groups) flowcharts cleanly',
        (tester) async {
      final start = DateTime(2026, 12, 20);
      for (final cfg in [
        (teams: 4, pools: 1),
        (teams: 6, pools: 3),
        (teams: 8, pools: 4),
        (teams: 12, pools: 6),
      ]) {
        final fixtures = TournamentFixtureEngine.buildFixtures(
          format: 'group',
          teams: _makeTeams(cfg.teams),
          startDate: start,
          groupCount: cfg.pools,
        ).fixtures;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: TournamentFlowchartView(
                tournamentName: '${cfg.pools}-Pool Cup',
                format: 'group',
                teamsCount: cfg.teams,
                fixtures: fixtures,
                canManage: true,
                onFixtureTap: (_, _) {},
                onRegenerateTap: () {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(TournamentFlowchartView), findsOneWidget);
        expect(find.text('Champion'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    });
  });
}
