import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:scorepatner/core/theme/app_theme.dart';
import 'package:scorepatner/data/models/match_model.dart';
import 'package:scorepatner/data/models/team_model.dart';
import 'package:scorepatner/data/services/playoff_calculator_engine.dart';
import 'package:scorepatner/presentation/providers/scoring_provider.dart';
import 'package:scorepatner/presentation/screens/main/leaderboard_screen.dart';
import 'package:scorepatner/presentation/screens/matches/tabs/live_tab.dart';
import 'package:scorepatner/presentation/screens/matches/tabs/match_scoring_tab.dart';
import 'package:scorepatner/presentation/screens/matches/tabs/scorecard_tab.dart';
import 'package:scorepatner/presentation/screens/settings/about_screen.dart';
import 'package:scorepatner/presentation/widgets/dls_calculator_widget.dart';
import 'package:scorepatner/presentation/widgets/match/match_card.dart';
import 'package:scorepatner/presentation/widgets/match/profile_match_card.dart';
import 'package:scorepatner/presentation/widgets/match_config_dialog.dart';
import 'package:scorepatner/presentation/widgets/match_initialization_dialog.dart';
import 'package:scorepatner/presentation/widgets/mvp_calculator_widget.dart';
import 'package:scorepatner/presentation/widgets/navigation/floating_bottom_nav_bar.dart';
import 'package:scorepatner/presentation/widgets/quick_add_player_dialog.dart';
import 'package:scorepatner/presentation/widgets/tournament/tournament_points_table.dart';

void main() {
  const viewports = <Size>[
    Size(320, 568),
    Size(360, 800),
    Size(393, 852),
    Size(412, 915),
    Size(768, 1024),
    Size(1024, 768),
    Size(1366, 768),
    Size(1440, 900),
  ];

  const textScales = <double>[1.0, 1.3, 1.5, 2.0];

  Future<void> pumpResponsiveWidget(
    WidgetTester tester, {
    required Size viewport,
    required double textScale,
    required Widget child,
  }) async {
    final capturedErrors = <FlutterErrorDetails>[];
    final previousOnError = FlutterError.onError;
    FlutterError.onError = (details) {
      capturedErrors.add(details);
    };

    try {
      tester.view.physicalSize = viewport;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.binding.setSurfaceSize(viewport);
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        LayoutBuilder(
          builder: (context, constraints) {
            final isDesktopWide = constraints.maxWidth > 600;
            final designSize = isDesktopWide
                ? Size(constraints.maxWidth, constraints.maxHeight)
                : const Size(390, 844);

            return ScreenUtilInit(
              designSize: designSize,
              minTextAdapt: true,
              splitScreenMode: true,
              builder: (context, _) {
                return MaterialApp(
                  theme: AppTheme.lightTheme,
                  builder: (context, appChild) {
                    return MediaQuery(
                      data: MediaQuery.of(context).copyWith(
                        textScaler: TextScaler.linear(textScale),
                      ),
                      child: MediaQuery.withClampedTextScaling(
                        minScaleFactor: 1.0,
                        maxScaleFactor: 2.0,
                        child: appChild ?? const SizedBox.shrink(),
                      ),
                    );
                  },
                  home: child,
                );
              },
            );
          },
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      final exception = tester.takeException();
      expect(
        exception,
        isNull,
        reason: 'Unexpected exception at $viewport @ ${textScale}x: $exception',
      );
      expect(
        capturedErrors,
        isEmpty,
        reason:
            'Layout/Flutter errors at $viewport @ ${textScale}x:\n${capturedErrors.map((e) => e.exceptionAsString()).join('\n')}',
      );
    } finally {
      FlutterError.onError = previousOnError;
    }
  }

  final longMatch = MatchModel(
    id: 'match-long',
    matchName: 'Mahabubnagar District Champions Super Premier Trophy Final 2026',
    tournamentId: '',
    tournamentName: 'All India Inter-District Premier League Championship',
    team1Id: '',
    team2Id: '',
    team1Name: 'Royal Challengers Bangalore Super Striker XI',
    team2Name: 'Chennai Super Kings Champions Cricket Club',
    ground: 'Rajiv Gandhi International Cricket Stadium Ground A',
    location: 'Mahabubnagar, Telangana',
    matchType: 'leather_ball',
    matchFormat: 'T20',
    oversPerSide: 20,
    scheduledDate: DateTime(2026, 11, 18),
    status: 'live',
    currentInnings: 2,
    currentBattingTeam: 'team1',
    bowlingTeam: 'team2',
    currentOver: 14,
    currentBall: 4,
    target: 196,
    team1Score: TeamScore(
      runs: 158,
      wickets: 4,
      overs: 14.4,
      extras: const Extras(wides: 6, noBalls: 2, byes: 3, legByes: 4, penalty: 0),
      batters: [
        BatterStats(
          playerId: 'p1',
          playerName: 'Venkatasubramanian Balachander',
          runs: 74,
          balls: 42,
          fours: 8,
          sixes: 3,
          isPlaying: true,
          isOnStrike: true,
        ),
        BatterStats(
          playerId: 'p2',
          playerName: 'Thiruvalluvar Sundaramurthy',
          runs: 41,
          balls: 26,
          fours: 4,
          sixes: 1,
          isPlaying: true,
          isOnStrike: false,
        ),
      ],
      bowlers: [
        BowlerStats(
          playerId: 'p3',
          playerName: 'Krishnamachari Srikkanth',
          overs: 3,
          balls: 2,
          maidens: 0,
          runs: 28,
          wickets: 2,
          isBowling: true,
        ),
      ],
    ),
    team2Score: TeamScore(
      runs: 195,
      wickets: 6,
      overs: 20.0,
      extras: const Extras(wides: 4, noBalls: 1, byes: 0, legByes: 2, penalty: 0),
      batters: [
        BatterStats(
          playerId: 'p4',
          playerName: 'Narasimha Reddy Saicharan',
          runs: 88,
          balls: 49,
          fours: 9,
          sixes: 4,
          isOut: true,
          dismissalType: 'caught',
          fielderName: 'Balachander',
          bowlerName: 'Krishnamachari Srikkanth',
        ),
      ],
      bowlers: [
        BowlerStats(
          playerId: 'p5',
          playerName: 'Sivaramakrishnan Padmanabhan',
          overs: 3,
          balls: 4,
          maidens: 0,
          runs: 34,
          wickets: 2,
          isBowling: true,
        ),
      ],
    ),
    currentPartnership: Partnership(
      batter1Id: 'p1',
      batter1Name: 'Venkatasubramanian Balachander',
      batter2Id: 'p2',
      batter2Name: 'Thiruvalluvar Sundaramurthy',
      runs: 89,
      balls: 51,
      batter1Runs: 48,
      batter1Balls: 25,
      batter2Runs: 41,
      batter2Balls: 26,
      wicketNumber: 5,
    ),
    lastWicket: LastWicket(
      playerName: 'Narasimha Reddy Saicharan',
      playerId: 'p4',
      runs: 52,
      balls: 31,
      dismissalType: 'caught',
      fielderName: 'Thiruvalluvar',
      bowlerName: 'Sivaramakrishnan Padmanabhan',
      teamScore: 142,
      wicketNumber: 4,
      overs: 12.2,
    ),
    ballByBall: [
      BallEvent(
        overNumber: 14,
        ballNumber: 1,
        battingTeam: '',
        bowlerId: 'p5',
        bowlerName: 'Sivaramakrishnan Padmanabhan',
        batsmanId: 'p1',
        batsmanName: 'Venkatasubramanian Balachander',
        runs: 4,
        commentary: 'Sivaramakrishnan Padmanabhan to Balachander, FOUR runs!',
        timestamp: DateTime(2026, 11, 18),
      ),
    ],
    powerplayConfig: const [
      PowerplayPhase(
        name: 'Mandatory Powerplay Phase 1',
        startOver: 1,
        endOver: 6,
        maxFieldersOutside: 2,
        description: 'Max 2 fielders outside 30-yard circle',
      ),
    ],
    result: MatchResult(
      winner: 'Chennai Super Kings Champions Cricket Club',
      margin: 'Super Over (2 wickets)',
      manOfMatch: 'Venkatasubramanian Balachander',
    ),
    createdBy: 'u1',
    createdAt: DateTime(2026, 11, 18),
    updatedAt: DateTime(2026, 11, 18),
  );

  final completedMatch = MatchModel(
    id: longMatch.id,
    matchName: longMatch.matchName,
    tournamentName: longMatch.tournamentName,
    team1Id: '',
    team2Id: '',
    team1Name: longMatch.team1Name,
    team2Name: longMatch.team2Name,
    ground: longMatch.ground,
    location: longMatch.location,
    matchType: longMatch.matchType,
    matchFormat: longMatch.matchFormat,
    oversPerSide: longMatch.oversPerSide,
    scheduledDate: longMatch.scheduledDate,
    status: 'completed',
    currentInnings: 2,
    currentBattingTeam: 'team2',
    bowlingTeam: 'team1',
    currentOver: 20,
    currentBall: 0,
    team1Score: longMatch.team1Score,
    team2Score: longMatch.team2Score,
    ballByBall: longMatch.ballByBall,
    result: longMatch.result,
    winnerTeamId: '',
    createdBy: 'u1',
    createdAt: longMatch.createdAt,
    updatedAt: longMatch.updatedAt,
  );

  group('Responsive Viewport & Text Scale Matrix (no overflows)', () {
    for (final viewport in viewports) {
      for (final scale in textScales) {
        testWidgets(
          'Core cards, nav bar, and scoring views render cleanly at ${viewport.width.toInt()}x${viewport.height.toInt()} @ ${scale}x',
          (tester) async {
            await pumpResponsiveWidget(
              tester,
              viewport: viewport,
              textScale: scale,
              child: Scaffold(
                bottomNavigationBar: FloatingBottomNavBar(
                  currentIndex: 2,
                  onTap: (_) {},
                  items: const [
                    FloatingNavItem(icon: Icons.home_outlined, activeIcon: Icons.home, label: 'Home'),
                    FloatingNavItem(icon: Icons.search_outlined, activeIcon: Icons.search, label: 'Search'),
                    FloatingNavItem(icon: Icons.emoji_events_outlined, activeIcon: Icons.emoji_events, label: 'My Cricket'),
                    FloatingNavItem(icon: Icons.person_outline, activeIcon: Icons.person, label: 'Profile'),
                  ],
                ),
                body: SingleChildScrollView(
                  padding: const EdgeInsets.only(bottom: 100),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      MatchCard(match: completedMatch, onTap: () {}),
                      ProfileMatchCard(
                        match: completedMatch,
                        targetUserId: 'p1',
                        targetUserName: 'Venkatasubramanian Balachander',
                        onTap: () {},
                      ),
                      DlsCalculatorCard(match: longMatch),
                      MvpRatingCard(match: longMatch),
                      SizedBox(
                        height: 450,
                        child: LiveTab(match: longMatch),
                      ),
                      SizedBox(
                        height: 450,
                        child: ScorecardTab(match: longMatch),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      }
    }
  });

  group('Full Screens & Dialogs at boundary viewports (320x568 @ 2.0x and 1440x900 @ 1.0x)', () {
    final boundaryCases = <(Size, double)>[
      (const Size(320, 568), 2.0),
      (const Size(360, 800), 1.5),
      (const Size(768, 1024), 1.3),
      (const Size(1440, 900), 1.0),
    ];

    for (final c in boundaryCases) {
      final viewport = c.$1;
      final scale = c.$2;

      testWidgets(
        'AboutScreen, LeaderboardScreen, MatchConfigDialog at ${viewport.width.toInt()}x${viewport.height.toInt()} @ ${scale}x',
        (tester) async {
          await pumpResponsiveWidget(
            tester,
            viewport: viewport,
            textScale: scale,
            child: const AboutScreen(),
          );

          await pumpResponsiveWidget(
            tester,
            viewport: viewport,
            textScale: scale,
            child: const LeaderboardScreen(),
          );

          await pumpResponsiveWidget(
            tester,
            viewport: viewport,
            textScale: scale,
            child: Scaffold(
              body: Center(
                child: MatchConfigDialog(
                  team1Name: longMatch.team1Name,
                  team2Name: longMatch.team2Name,
                  defaultOvers: 20,
                  matchFormat: 'Test',
                ),
              ),
            ),
          );

          final testOverflowMatch = MatchModel(
            id: 'test-overflow-1',
            matchName: '${longMatch.team1Name} vs ${longMatch.team2Name} – 2nd Test',
            team1Id: '',
            team2Id: '',
            team1Name: longMatch.team1Name,
            team2Name: longMatch.team2Name,
            ground: longMatch.ground,
            location: longMatch.location,
            matchType: 'leather_ball',
            matchFormat: 'Test',
            oversPerSide: 0,
            scheduledDate: DateTime(2026, 11, 20),
            status: 'live',
            currentInnings: 3,
            currentBattingTeam: 'team2',
            bowlingTeam: 'team1',
            currentOver: 45,
            currentBall: 0,
            currentDay: 4,
            currentSession: 3,
            followOnEnforced: true,
            team1Score: const TeamScore(runs: 720, wickets: 9, overs: 166.0, isDeclared: true),
            team2Score: const TeamScore(runs: 239, wickets: 5, overs: 120.0, isDeclared: true),
            ballByBall: const [],
            testInnings: [
              TestInningsData(
                inningsNumber: 1,
                teamKey: 'team1',
                teamId: '',
                teamName: longMatch.team1Name,
                teamInningsNumber: 1,
                status: 'declared',
                score: const TeamScore(runs: 720, wickets: 9, overs: 166.0, isDeclared: true),
              ),
              TestInningsData(
                inningsNumber: 2,
                teamKey: 'team2',
                teamId: '',
                teamName: longMatch.team2Name,
                teamInningsNumber: 1,
                status: 'completed',
                score: const TeamScore(runs: 368, wickets: 10, overs: 121.0),
              ),
              TestInningsData(
                inningsNumber: 3,
                teamKey: 'team2',
                teamId: '',
                teamName: longMatch.team2Name,
                teamInningsNumber: 2,
                isFollowOn: true,
                status: 'declared',
                score: const TeamScore(runs: 239, wickets: 5, overs: 120.0, isDeclared: true),
              ),
            ],
            createdBy: 'u1',
            createdAt: DateTime(2026, 11, 20),
            updatedAt: DateTime(2026, 11, 20),
          );

          await pumpResponsiveWidget(
            tester,
            viewport: viewport,
            textScale: scale,
            child: Scaffold(
              body: SingleChildScrollView(
                child: Column(
                  children: [
                    MatchCard(match: testOverflowMatch, onTap: () {}),
                    SizedBox(height: 450, child: ScorecardTab(match: testOverflowMatch)),
                  ],
                ),
              ),
            ),
          );
        },
      );
    }

    for (final c in const [(Size(320, 568), 2.0), (Size(360, 800), 1.5)]) {
      final viewport = c.$1;
      final scale = c.$2;

      testWidgets(
        'MatchScoringTab, TournamentPointsTable, and Scoring Dialogs at ${viewport.width.toInt()}x${viewport.height.toInt()} @ ${scale}x',
        (tester) async {
          SharedPreferences.setMockInitialValues({});
          final scoringProvider = ScoringProvider()
            ..setCurrentPlayers(
              strikerId: 'p1',
              nonStrikerId: 'p2',
              bowlerId: 'p5',
            );

          await pumpResponsiveWidget(
            tester,
            viewport: viewport,
            textScale: scale,
            child: ChangeNotifierProvider<ScoringProvider>.value(
              value: scoringProvider,
              child: Scaffold(body: MatchScoringTab(match: longMatch)),
            ),
          );

          final teamA = TeamModel(
            id: 'ta',
            name: 'Royal Challengers Bangalore Super Striker XI',
            captainId: 'u1',
            captainName: 'Captain Long',
            players: const [],
            createdAt: DateTime(2026, 1, 1),
          );
          final teamB = TeamModel(
            id: 'tb',
            name: 'Chennai Super Kings Champions Cricket Club',
            captainId: 'u2',
            captainName: 'Captain Two',
            players: const [],
            createdAt: DateTime(2026, 1, 1),
          );
          final pointsData = <TeamPoints>[
            TeamPoints(
              teamId: 'ta',
              teamName: teamA.name,
              played: 5,
              won: 4,
              lost: 1,
              tied: 0,
              noResult: 0,
              points: 8,
              runsFor: 850,
              ballsFor: 600,
              runsAgainst: 720,
              ballsAgainst: 600,
              nrr: 1.300,
            ),
            TeamPoints(
              teamId: 'tb',
              teamName: teamB.name,
              played: 5,
              won: 3,
              lost: 2,
              tied: 0,
              noResult: 0,
              points: 6,
              runsFor: 790,
              ballsFor: 600,
              runsAgainst: 780,
              ballsAgainst: 600,
              nrr: 0.100,
            ),
          ];

          await pumpResponsiveWidget(
            tester,
            viewport: viewport,
            textScale: scale,
            child: Scaffold(
              body: SingleChildScrollView(
                child: TournamentPointsTable(
                  pointsData: pointsData,
                  teamsMap: {'ta': teamA, 'tb': teamB},
                  availableGroups: const ['Group A', 'Group B'],
                  selectedGroupFilter: 'All',
                  qualificationCutoff: 1,
                  expandedTeamId: null,
                  onGroupSelected: (_) {},
                  onToggleTeamExpand: (_) {},
                  onOpenTeamProfile: (_) {},
                  recentFormForTeam: (_) => const ['W', 'L', 'W'],
                ),
              ),
            ),
          );

          for (final dialog in <Widget>[
            const QuickAddPlayerDialog(title: 'Add Batsman'),
            NextBatsmanDialog(
              availableBatters: const [],
              teamName: longMatch.team1Name,
            ),
            EndOfOverBowlerDialog(
              bowlers: longMatch.team2Score.bowlers,
              lastBowlerId: 'other',
            ),
          ]) {
            await pumpResponsiveWidget(
              tester,
              viewport: viewport,
              textScale: scale,
              child: Scaffold(body: Center(child: dialog)),
            );
          }
        },
      );
    }
  });
}
