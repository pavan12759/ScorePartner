import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scorepatner/core/theme/app_theme.dart';
import 'package:scorepatner/data/models/team_model.dart';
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

Future<void> _pumpPointsTable(
  WidgetTester tester, {
  required Widget child,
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
            home: Scaffold(body: child),
          ),
        );
      },
    ),
  );
  await tester.pump();
}

void main() {
  final samplePoints = [
    const TeamPoints(
      teamId: 't1',
      teamName: 'Royal Challengers Bangalore',
      played: 1,
      won: 1,
      lost: 0,
      points: 2,
      runsFor: 16,
      ballsFor: 6,
      runsAgainst: 10,
      ballsAgainst: 6,
      nrr: 6.0,
    ),
    const TeamPoints(
      teamId: 't2',
      teamName: 'srirangapur',
      played: 0,
      won: 0,
      lost: 0,
      points: 0,
      nrr: 0.0,
    ),
    const TeamPoints(
      teamId: 't3',
      teamName: 'DELHI CAPITALS',
      played: 0,
      won: 0,
      lost: 0,
      points: 0,
      nrr: 0.0,
    ),
    const TeamPoints(
      teamId: 't4',
      teamName: 'Chennai Super Kings',
      played: 1,
      won: 0,
      lost: 1,
      points: 0,
      runsFor: 10,
      ballsFor: 6,
      runsAgainst: 16,
      ballsAgainst: 6,
      nrr: -6.0,
    ),
  ];

  final teamsMap = {
    't1': _makeTeam('t1', 'Royal Challengers Bangalore'),
    't2': _makeTeam('t2', 'srirangapur'),
    't3': _makeTeam('t3', 'DELHI CAPITALS'),
    't4': _makeTeam('t4', 'Chennai Super Kings'),
  };

  testWidgets('renders all team names with uniform font size and no FittedBox shrinking', (
    tester,
  ) async {
    String? expandedId;
    String selectedGroup = 'All';
    TeamModel? openedTeam;

    await _pumpPointsTable(
      tester,
      child: StatefulBuilder(
        builder: (context, setState) {
          return TournamentPointsTable(
            pointsData: samplePoints,
            teamsMap: teamsMap,
            availableGroups: const ['All', 'Group A', 'Group B'],
            selectedGroupFilter: selectedGroup,
            qualificationCutoff: 2,
            expandedTeamId: expandedId,
            onGroupSelected: (g) => setState(() => selectedGroup = g),
            onToggleTeamExpand: (id) => setState(
              () => expandedId = expandedId == id ? null : id,
            ),
            onOpenTeamProfile: (team) => openedTeam = team,
            recentFormForTeam: (id) => id == 't1' ? ['W'] : (id == 't4' ? ['L'] : []),
          );
        },
      ),
    );

    // Every team name must share the exact same fontSize (no FittedBox mismatch)
    final rcbText = tester.widget<Text>(find.text('Royal Challengers Bangalore'));
    final srirangapurText = tester.widget<Text>(find.text('srirangapur'));
    final delhiText = tester.widget<Text>(find.text('DELHI CAPITALS'));
    final cskText = tester.widget<Text>(find.text('Chennai Super Kings'));

    expect(rcbText.style?.fontSize, srirangapurText.style?.fontSize);
    expect(delhiText.style?.fontSize, srirangapurText.style?.fontSize);
    expect(cskText.style?.fontSize, srirangapurText.style?.fontSize);

    // Verify Team Text is NOT inside a FittedBox
    expect(
      find.ancestor(
        of: find.text('Royal Challengers Bangalore'),
        matching: find.byType(FittedBox),
      ),
      findsNothing,
    );

    // Qualification badges & NRR values displayed cleanly
    expect(find.text('Q'), findsNWidgets(2));
    expect(find.text('+6.000'), findsOneWidget);
    expect(find.text('-6.000'), findsOneWidget);

    // Tap first row to expand form & runs breakdown
    await tester.tap(find.text('Royal Challengers Bangalore'));
    await tester.pump();
    expect(find.text('Recent Form:'), findsOneWidget);
    expect(find.textContaining('Scored: 16'), findsOneWidget);

    await tester.ensureVisible(find.text('View Team Profile'));
    await tester.tap(find.text('View Team Profile'));
    expect(openedTeam?.id, 't1');

    // Group chip interaction
    await tester.tap(find.text('Group A'));
    await tester.pump();
    expect(selectedGroup, 'Group A');
    expect(tester.takeException(), isNull);
  });

  testWidgets('renders with zero overflow across narrow mobile, phone, and Web desktop viewports', (
    tester,
  ) async {
    for (final vp in [
      (size: const Size(320, 568), dpr: 2.0, mode: ThemeMode.light),
      (size: const Size(390, 844), dpr: 1.0, mode: ThemeMode.light),
      (size: const Size(412, 915), dpr: 1.0, mode: ThemeMode.dark),
      (size: const Size(1280, 800), dpr: 1.0, mode: ThemeMode.dark),
    ]) {
      await _pumpPointsTable(
        tester,
        viewport: vp.size,
        dpr: vp.dpr,
        themeMode: vp.mode,
        child: TournamentPointsTable(
          pointsData: samplePoints,
          teamsMap: teamsMap,
          availableGroups: const ['All', 'Group A'],
          selectedGroupFilter: 'All',
          qualificationCutoff: 2,
          expandedTeamId: 't1',
          onGroupSelected: (_) {},
          onToggleTeamExpand: (_) {},
          onOpenTeamProfile: (_) {},
          recentFormForTeam: (id) => id == 't1' ? ['W'] : const [],
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Royal Challengers Bangalore'), findsOneWidget);
    }
  });

  testWidgets('Download and Share open the official ScorePartner points table export sheet', (
    tester,
  ) async {
    await _pumpPointsTable(
      tester,
      viewport: const Size(390, 844),
      child: TournamentPointsTable(
        pointsData: samplePoints,
        teamsMap: teamsMap,
        availableGroups: const ['All', 'Group A'],
        selectedGroupFilter: 'All',
        qualificationCutoff: 2,
        expandedTeamId: null,
        tournamentName: 'Champions Cup',
        tournamentLocation: 'Hyderabad',
        tournamentId: 'tour_1',
        onGroupSelected: (_) {},
        onToggleTeamExpand: (_) {},
        onOpenTeamProfile: (_) {},
        recentFormForTeam: (_) => const [],
      ),
    );

    expect(find.text('Download'), findsOneWidget);
    expect(find.text('Share'), findsOneWidget);

    await tester.tap(find.text('Share'));
    await tester.pumpAndSettle();

    expect(find.text('Points Table Sheet'), findsOneWidget);
    expect(find.text('SCOREPARTNER'), findsOneWidget);
    expect(find.text('Champions Cup'), findsOneWidget);
    expect(find.text('OFFICIAL STANDINGS'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
