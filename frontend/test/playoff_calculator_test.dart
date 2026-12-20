import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scorepatner/core/theme/app_theme.dart';
import 'package:scorepatner/data/models/team_model.dart';
import 'package:scorepatner/data/services/playoff_calculator_engine.dart';
import 'package:scorepatner/presentation/widgets/tournament/playoff_calculator_panel.dart';
import 'package:scorepatner/presentation/widgets/tournament/tournament_points_table.dart';

TeamModel _makeTeam(String id, String name) {
  return TeamModel(
    id: id,
    name: name,
    captainId: 'cap-$id',
    captainName: 'Captain $name',
    players: const [],
    createdAt: DateTime(2026, 1, 1),
  );
}

Future<void> _pumpCalculatorTable(
  WidgetTester tester, {
  required List<TeamPoints> pointsData,
  required Map<String, TeamModel> teamsMap,
  required List<TournamentFixture> fixtures,
  int oversPerMatch = 20,
  Size viewport = const Size(412, 915),
  double dpr = 1.0,
  ThemeMode themeMode = ThemeMode.light,
}) async {
  tester.view.physicalSize = Size(viewport.width * dpr, viewport.height * dpr);
  tester.view.devicePixelRatio = dpr;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    LayoutBuilder(
      builder: (context, constraints) {
        final maxW = constraints.maxWidth > 0 ? constraints.maxWidth : viewport.width;
        final maxH = constraints.maxHeight > 0 ? constraints.maxHeight : viewport.height;
        final designSize = maxW > 600 ? Size(maxW, maxH) : const Size(390, 844);
        return ScreenUtilInit(
          designSize: designSize,
          minTextAdapt: true,
          splitScreenMode: true,
          builder: (_, _) => MaterialApp(
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: themeMode,
            home: Scaffold(
              body: TournamentPointsTable(
                pointsData: pointsData,
                teamsMap: teamsMap,
                availableGroups: const ['All'],
                selectedGroupFilter: 'All',
                qualificationCutoff: 2,
                expandedTeamId: null,
                fixtures: fixtures,
                oversPerMatch: oversPerMatch,
                onGroupSelected: (_) {},
                onToggleTeamExpand: (_) {},
                onOpenTeamProfile: (_) {},
                recentFormForTeam: (_) => const [],
              ),
            ),
          ),
        );
      },
    ),
  );
  await tester.pump();
}

void main() {
  final teams = [
    const TeamPoints(
      teamId: 't1',
      teamName: 'Royal Challengers Bangalore',
      played: 2,
      won: 2,
      lost: 0,
      points: 4,
      runsFor: 320,
      ballsFor: 240,
      runsAgainst: 280,
      ballsAgainst: 240,
      nrr: 1.0,
    ),
    const TeamPoints(
      teamId: 't2',
      teamName: 'DELHI CAPITALS',
      played: 2,
      won: 1,
      lost: 1,
      points: 2,
      runsFor: 300,
      ballsFor: 240,
      runsAgainst: 300,
      ballsAgainst: 240,
      nrr: 0.0,
    ),
    const TeamPoints(
      teamId: 't3',
      teamName: 'Chennai Super Kings',
      played: 2,
      won: 0,
      lost: 2,
      points: 0,
      runsFor: 260,
      ballsFor: 240,
      runsAgainst: 310,
      ballsAgainst: 240,
      nrr: -1.25,
    ),
    const TeamPoints(
      teamId: 't4',
      teamName: 'srirangapur',
      played: 2,
      won: 1,
      lost: 1,
      points: 2,
      runsFor: 295,
      ballsFor: 240,
      runsAgainst: 305,
      ballsAgainst: 240,
      nrr: -0.25,
    ),
  ];

  final teamsMap = {
    't1': _makeTeam('t1', 'Royal Challengers Bangalore'),
    't2': _makeTeam('t2', 'DELHI CAPITALS'),
    't3': _makeTeam('t3', 'Chennai Super Kings'),
    't4': _makeTeam('t4', 'srirangapur'),
  };

  final fixtures = [
    const TournamentFixture(
      id: 'f-done',
      team1Id: 't1',
      team1Name: 'Royal Challengers Bangalore',
      team2Id: 't3',
      team2Name: 'Chennai Super Kings',
      round: 'League',
      status: 'completed',
      winnerId: 't1',
    ),
    const TournamentFixture(
      id: 'f-sf',
      team1Id: 'TBD',
      team1Name: 'Rank #1',
      team2Id: 'TBD',
      team2Name: 'Rank #4',
      round: 'Semi-Final 1',
      status: 'pending',
    ),
    const TournamentFixture(
      id: 'f1',
      team1Id: 't3',
      team1Name: 'Chennai Super Kings',
      team2Id: 't2',
      team2Name: 'DELHI CAPITALS',
      round: 'Group A',
      status: 'scheduled',
    ),
    const TournamentFixture(
      id: 'f2',
      team1Id: 't4',
      team1Name: 'srirangapur',
      team2Id: 't1',
      team2Name: 'Royal Challengers Bangalore',
      round: 'Group A',
      status: 'pending',
    ),
  ];

  group('PlayoffCalculatorEngine (ICC / Cricbuzz / CricHeroes rules)', () {
    test('remainingLeagueFixtures filters completed, knockout, TBD uppercase, and groups', () {
      final remaining = PlayoffCalculatorEngine.remainingLeagueFixtures(fixtures);
      expect(remaining.map((f) => f.id).toList(), ['f1', 'f2']);

      final groupOnly = PlayoffCalculatorEngine.remainingLeagueFixtures(
        fixtures,
        allowedTeamIds: {'t3', 't2'},
      );
      expect(groupOnly.map((f) => f.id).toList(), ['f1']);
    });

    test('simulateStandings updates Points/W/L/NR accurately without fabricating fake NRR', () {
      final projected = PlayoffCalculatorEngine.simulateStandings(
        baseStandings: teams,
        remainingFixtures: fixtures.where((f) => f.id == 'f1' || f.id == 'f2').toList(),
        simulatedOutcomes: {
          'f1': 't3',
          'f2': PlayoffCalculatorEngine.noResultChoice,
        },
      );

      final rcb = projected.firstWhere((t) => t.teamId == 't1');
      final csk = projected.firstWhere((t) => t.teamId == 't3');
      final dc = projected.firstWhere((t) => t.teamId == 't2');
      final sri = projected.firstWhere((t) => t.teamId == 't4');

      // Real NRR is untouched when no runs/balls margin was played
      expect(rcb.points, 5);
      expect(rcb.nrr, 1.0);
      expect(csk.points, 2);
      expect(csk.won, 1);
      expect(csk.nrr, -1.25);
      expect(dc.points, 2);
      expect(dc.lost, 2);
      expect(sri.points, 3);
      expect(sri.noResult, 1);

      expect(projected[0].teamId, 't1');
      expect(projected[1].teamId, 't4');
    });

    test('ICC NRR math computes exact run margin & chase overs to pass cutoff NRR', () {
      // CSK (260/240bf vs 310/240ba, NRR -1.250) wants to beat DC (NRR 0.000) in 20 Ov defending 160:
      // New RF = 420/60ov = 7.00; needs RA/60ov < 7.00 -> opp <= 109 (margin >= 51 runs)!
      final minMargin = PlayoffCalculatorEngine.minRunsMarginToBeatNRR(
        team: teams[2],
        targetNrr: 0.0,
        oversPerMatch: 20,
        firstInningsScore: 160,
      );
      expect(minMargin, 51);

      // Chasing 160 (opp 159 in 20 Ov -> new RA = 469/60ov = 7.8167):
      // Needs (260 + 160)/(40 + chaseOvers) > 7.8167 -> chaseOvers < 13.73 -> max 82 balls (13.4 Ov)!
      final maxBalls = PlayoffCalculatorEngine.maxChaseBallsToBeatNRR(
        team: teams[2],
        targetNrr: 0.0,
        oversPerMatch: 20,
        targetScore: 160,
      );
      expect(maxBalls, 82);
      expect(PlayoffAnalysis.formatBallsAsOvers(maxBalls!), '13.4');

      // 1-over tournament safety
      final oneOverBalls = PlayoffCalculatorEngine.maxChaseBallsToBeatNRR(
        team: teams[2],
        targetNrr: -1.5,
        oversPerMatch: 1,
        targetScore: 16,
      );
      expect(oneOverBalls, isNotNull);
    });

    test('analyzeTeam handles mutual-fixture schedule pairings accurately', () {
      // Suppose A=4 pts (1 left vs D=0), B=2 pts (1 left vs C=2)!
      // B plays C directly, so ONLY ONE of B or C can reach 4 pts; therefore A is guaranteed Top 2 (clinched)!
      final pairingStandings = [
        const TeamPoints(teamId: 'A', teamName: 'A', played: 2, won: 2, points: 4, nrr: 1.0),
        const TeamPoints(teamId: 'B', teamName: 'B', played: 2, won: 1, points: 2, nrr: 0.2),
        const TeamPoints(teamId: 'C', teamName: 'C', played: 2, won: 1, points: 2, nrr: -0.2),
        const TeamPoints(teamId: 'D', teamName: 'D', played: 2, won: 0, points: 0, nrr: -1.0),
      ];
      final pairFixtures = [
        const TournamentFixture(
          id: 'p1',
          team1Id: 'A',
          team1Name: 'A',
          team2Id: 'D',
          team2Name: 'D',
          round: 'League',
          status: 'scheduled',
        ),
        const TournamentFixture(
          id: 'p2',
          team1Id: 'B',
          team1Name: 'B',
          team2Id: 'C',
          team2Name: 'C',
          round: 'League',
          status: 'scheduled',
        ),
      ];

      final aAnalysis = PlayoffCalculatorEngine.analyzeTeam(
        currentStandings: pairingStandings,
        remainingFixtures: pairFixtures,
        simulatedOutcomes: const {},
        targetTeamId: 'A',
        qualificationCutoff: 2,
      );
      // Even if A loses to D (A=4 pts), either B=4 & C=2 or C=4 & B=2 -> at most 1 team ties/passes A (< cutoff 2)!
      expect(aAnalysis.verdict, QualificationVerdict.clinched);
      expect(aAnalysis.cleanQualifyScenarios, 4); // 4/4 outcomes!

      // Finished league final NRR determination (zero pending games)
      final bDone = PlayoffCalculatorEngine.analyzeTeam(
        currentStandings: pairingStandings,
        remainingFixtures: const [],
        simulatedOutcomes: const {},
        targetTeamId: 'B',
        qualificationCutoff: 2,
      );
      expect(bDone.verdict, QualificationVerdict.clinched);

      final cDone = PlayoffCalculatorEngine.analyzeTeam(
        currentStandings: pairingStandings,
        remainingFixtures: const [],
        simulatedOutcomes: const {},
        targetTeamId: 'C',
        qualificationCutoff: 2,
      );
      expect(cDone.verdict, QualificationVerdict.eliminated);
    });
  });

  group('Bottom Playoff Calculator placement & responsive UI', () {
    testWidgets('places Playoff Calculator below Points Table, shows ICC rules, and simulates cleanly', (
      tester,
    ) async {
      await _pumpCalculatorTable(
        tester,
        pointsData: teams,
        teamsMap: teamsMap,
        fixtures: fixtures,
      );

      final tableFinder = find.text('TEAM');
      final calcButtonFinder = find.text('Playoff Calculator');
      expect(tableFinder, findsOneWidget);
      expect(calcButtonFinder, findsOneWidget);
      expect(find.text('2 left'), findsOneWidget);

      // Verify Playoff Calculator is placed AFTER / BELOW the Points Table
      final tableDy = tester.getTopLeft(tableFinder).dy;
      final calcDy = tester.getTopLeft(calcButtonFinder).dy;
      expect(calcDy, greaterThan(tableDy));

      await tester.ensureVisible(calcButtonFinder);
      await tester.tap(calcButtonFinder);
      await tester.pump();

      expect(find.text('Playoff Qualification Calculator'), findsOneWidget);
      expect(find.textContaining('ICC / CricHeroes Rule'), findsOneWidget);
      expect(find.textContaining('To surpass #2 DELHI CAPITALS'), findsOneWidget);
      expect(find.textContaining('+51 runs', findRichText: true), findsOneWidget);
      expect(find.textContaining('13.4 ov', findRichText: true), findsOneWidget);

      // Switch to Chase mode
      await tester.ensureVisible(find.text('Chase 160 (In Overs)'));
      await tester.tap(find.text('Chase 160 (In Overs)'));
      await tester.pump();
      expect(find.text('15.0 ov'), findsOneWidget);

      // Simulate Chennai Super Kings winning f1 against DELHI CAPITALS
      final matchPredictorButton = find.descendant(
        of: find.byType(PlayoffCalculatorPanel),
        matching: find.widgetWithText(InkWell, 'Chennai Super Kings'),
      );
      await tester.ensureVisible(matchPredictorButton.last);
      await tester.tap(matchPredictorButton.last);
      await tester.pump();

      expect(find.text('SIMULATED'), findsOneWidget);
      expect(find.text('TEAM (SIM)'), findsOneWidget);

      // Reset clears simulated state cleanly
      await tester.ensureVisible(find.text('Reset'));
      await tester.tap(find.text('Reset'));
      await tester.pump();

      expect(find.text('SIMULATED'), findsNothing);
      expect(find.text('TEAM'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('renders cleanly across narrow 320px phone, 1-over box cricket, Dark & Web desktop', (
      tester,
    ) async {
      for (final vp in [
        (size: const Size(320, 568), dpr: 2.0, mode: ThemeMode.light, overs: 1),
        (size: const Size(412, 915), dpr: 1.0, mode: ThemeMode.dark, overs: 20),
        (size: const Size(1280, 800), dpr: 1.0, mode: ThemeMode.dark, overs: 20),
      ]) {
        await _pumpCalculatorTable(
          tester,
          pointsData: teams,
          teamsMap: teamsMap,
          fixtures: fixtures,
          oversPerMatch: vp.overs,
          viewport: vp.size,
          dpr: vp.dpr,
          themeMode: vp.mode,
        );
        await tester.ensureVisible(find.text('Playoff Calculator'));
        await tester.tap(find.text('Playoff Calculator'));
        await tester.pump();

        final chaseChip = find.textContaining('Chase ');
        await tester.ensureVisible(chaseChip.first);
        await tester.tap(chaseChip.first);
        await tester.pump();

        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      }
    });
  });
}
