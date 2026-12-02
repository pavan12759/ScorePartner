import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:scorepatner/core/broadcast/overlay_theme_data.dart';
import 'package:scorepatner/core/theme/app_theme.dart';
import 'package:scorepatner/data/models/match_model.dart';
import 'package:scorepatner/presentation/providers/scoring_provider.dart';
import 'package:scorepatner/presentation/screens/matches/match_summary_screen.dart';
import 'package:scorepatner/presentation/screens/matches/tabs/commentary_tab.dart';
import 'package:scorepatner/presentation/screens/matches/tabs/live_tab.dart';
import 'package:scorepatner/presentation/screens/matches/tabs/match_scoring_tab.dart';
import 'package:scorepatner/presentation/screens/matches/tabs/overs_tab.dart';
import 'package:scorepatner/presentation/screens/matches/tabs/scorecard_tab.dart';
import 'package:scorepatner/presentation/widgets/broadcast/score_overlay_widget.dart';
import 'package:scorepatner/presentation/widgets/broadcast/scorepartner_live_overlay.dart';
import 'package:scorepatner/presentation/widgets/match/match_card.dart';

MatchModel _buildRichTestMatch() {
  final now = DateTime(2026, 11, 22, 10, 0);
  return MatchModel(
    id: 'test-ui-1',
    matchName: 'New Zealand vs India – 2nd Test',
    tournamentName: 'Border-Gavaskar / Test Series',
    team1Id: '',
    team2Id: '',
    team1Name: 'New Zealand',
    team2Name: 'India',
    ground: 'MCA Stadium',
    location: 'Pune',
    matchType: 'leather_ball',
    matchFormat: 'Test',
    oversPerSide: 0,
    scheduledDate: now,
    tossWinnerId: '',
    tossDecision: 'bat',
    status: 'live',
    currentInnings: 3,
    currentBattingTeam: 'team1',
    bowlingTeam: 'team2',
    currentOver: 120,
    currentBall: 0,
    currentDay: 3,
    currentSession: 2,
    playState: 'in_play',
    matchDurationDays: 5,
    followOnEnforced: true,
    followOnDecided: true,
    team1Score: TeamScore(
      runs: 239,
      wickets: 5,
      overs: 120.0,
      isDeclared: true,
      batters: [
        BatterStats(playerId: 'conway', playerName: 'Devon Conway', runs: 76, balls: 110, fours: 9, sixes: 1, isOut: true, dismissalType: 'bowled', bowlerName: 'Jasprit Bumrah'),
        BatterStats(playerId: 'mitchell', playerName: 'Daryl Mitchell', runs: 64, balls: 95, fours: 6, sixes: 2, isOut: false, isPlaying: true, isOnStrike: true),
        BatterStats(playerId: 'blundell', playerName: 'Tom Blundell', runs: 22, balls: 30, fours: 3, isOut: false, isPlaying: true),
      ],
    ),
    team2Score: TeamScore(
      runs: 720,
      wickets: 9,
      overs: 166.0,
      isDeclared: true,
      bowlers: [
        BowlerStats(playerId: 'bumrah', playerName: 'Jasprit Bumrah', overs: 25, balls: 0, maidens: 6, runs: 58, wickets: 3, isBowling: true),
      ],
    ),
    team1FirstInningsScore: const TeamScore(runs: 368, wickets: 10, overs: 121.0),
    team2FirstInningsScore: const TeamScore(runs: 720, wickets: 9, overs: 166.0, isDeclared: true),
    testInnings: [
      TestInningsData(
        inningsNumber: 1,
        teamKey: 'team1',
        teamId: '',
        teamName: 'New Zealand',
        teamInningsNumber: 1,
        status: 'completed',
        score: TeamScore(
          runs: 368,
          wickets: 10,
          overs: 121.0,
          batters: [
            BatterStats(playerId: 'conway', playerName: 'Devon Conway', runs: 105, balls: 160, isOut: true, dismissalType: 'caught', bowlerName: 'Ravichandran Ashwin'),
          ],
        ),
        bowlers: [
          BowlerStats(playerId: 'ashwin', playerName: 'Ravichandran Ashwin', overs: 35, balls: 0, maidens: 5, runs: 112, wickets: 5),
        ],
      ),
      TestInningsData(
        inningsNumber: 2,
        teamKey: 'team2',
        teamId: '',
        teamName: 'India',
        teamInningsNumber: 1,
        status: 'declared',
        score: TeamScore(
          runs: 720,
          wickets: 9,
          overs: 166.0,
          isDeclared: true,
          batters: [
            BatterStats(playerId: 'kohli', playerName: 'Virat Kohli', runs: 185, balls: 240, fours: 20, sixes: 2, isOut: false, isPlaying: true),
          ],
        ),
        bowlers: [
          BowlerStats(playerId: 'santner', playerName: 'Mitchell Santner', overs: 42, balls: 0, maidens: 4, runs: 165, wickets: 4),
        ],
      ),
      TestInningsData(
        inningsNumber: 3,
        teamKey: 'team1',
        teamId: '',
        teamName: 'New Zealand',
        teamInningsNumber: 2,
        isFollowOn: true,
        status: 'declared',
        score: TeamScore(
          runs: 239,
          wickets: 5,
          overs: 120.0,
          isDeclared: true,
          batters: [
            BatterStats(playerId: 'conway', playerName: 'Devon Conway', runs: 76, balls: 110, fours: 9, sixes: 1, isOut: true, dismissalType: 'bowled', bowlerName: 'Jasprit Bumrah'),
            BatterStats(playerId: 'mitchell', playerName: 'Daryl Mitchell', runs: 64, balls: 95, fours: 6, sixes: 2, isOut: false, isPlaying: true, isOnStrike: true),
            BatterStats(playerId: 'blundell', playerName: 'Tom Blundell', runs: 22, balls: 30, fours: 3, isOut: false, isPlaying: true),
          ],
        ),
        bowlers: [
          BowlerStats(playerId: 'bumrah', playerName: 'Jasprit Bumrah', overs: 25, balls: 0, maidens: 6, runs: 58, wickets: 3, isBowling: true),
        ],
      ),
    ],
    timelineEvents: [
      MatchTimelineEvent(
        id: 'ev1',
        type: 'declaration',
        title: 'Innings Declared',
        description: 'India declared their 1st innings at 720/9d (166.0 ov)',
        inningsNumber: 2,
        teamInningsNumber: 1,
        teamName: 'India',
        dayNumber: 2,
        sessionNumber: 3,
        scoreDisplay: '720/9d',
        timestamp: now.add(const Duration(hours: 6)),
      ),
      MatchTimelineEvent(
        id: 'ev2',
        type: 'follow_on_enforced',
        title: 'Follow-On Enforced',
        description: 'India enforced the follow-on. New Zealand to bat 2nd innings.',
        inningsNumber: 3,
        teamInningsNumber: 2,
        teamName: 'New Zealand',
        dayNumber: 3,
        sessionNumber: 1,
        followOnEnforced: true,
        timestamp: now.add(const Duration(hours: 8)),
      ),
    ],
    ballByBall: [
      BallEvent(
        ballNumber: 1,
        overNumber: 0,
        battingTeam: 'team1',
        bowlerId: 'ashwin',
        bowlerName: 'Ravichandran Ashwin',
        batsmanId: 'conway',
        batsmanName: 'Devon Conway',
        runs: 1,
        inningsNumber: 1,
        teamInningsNumber: 1,
        dayNumber: 1,
        sessionNumber: 1,
        commentary: 'Ashwin to Conway, 1 run.',
        scoreSnapshot: '1/0',
        timestamp: now,
      ),
      BallEvent(
        ballNumber: 1,
        overNumber: 0,
        battingTeam: 'team2',
        bowlerId: 'santner',
        bowlerName: 'Mitchell Santner',
        batsmanId: 'kohli',
        batsmanName: 'Virat Kohli',
        runs: 4,
        inningsNumber: 2,
        teamInningsNumber: 1,
        dayNumber: 2,
        sessionNumber: 1,
        commentary: 'Santner to Kohli, FOUR runs.',
        scoreSnapshot: '4/0',
        timestamp: now.add(const Duration(hours: 4)),
      ),
      BallEvent(
        ballNumber: 1,
        overNumber: 0,
        battingTeam: 'team1',
        bowlerId: 'bumrah',
        bowlerName: 'Jasprit Bumrah',
        batsmanId: 'conway',
        batsmanName: 'Devon Conway',
        runs: 0,
        wicket: Wicket(type: 'bowled', playerId: 'conway'),
        inningsNumber: 3,
        teamInningsNumber: 2,
        dayNumber: 3,
        sessionNumber: 2,
        commentary: 'Bumrah to Conway, OUT bowled!',
        scoreSnapshot: '239/5d',
        situationSnapshot: 'New Zealand trail by 113 runs',
        timestamp: now.add(const Duration(hours: 10)),
      ),
    ],
    createdBy: 'scorer-1',
    createdAt: now,
    updatedAt: now,
  );
}

Future<void> _pumpTestApp(
  WidgetTester tester,
  Widget child, {
  Size size = const Size(412, 915),
  double textScale = 1.0,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));

  await tester.pumpWidget(
    ScreenUtilInit(
      designSize: const Size(390, 844),
      minTextAdapt: true,
      splitScreenMode: true,
      builder: (_, __) => MaterialApp(
        theme: AppTheme.lightTheme,
        builder: (context, appChild) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
          ),
          child: appChild ?? const SizedBox.shrink(),
        ),
        home: Scaffold(body: child),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
}

void main() {
  final testMatch = _buildRichTestMatch();

  testWidgets('MatchCard displays Test grouped scores with d, follow-on, Day/Session & trail/lead', (tester) async {
    await _pumpTestApp(
      tester,
      SingleChildScrollView(child: MatchCard(match: testMatch, onTap: () {})),
    );

    expect(find.textContaining('368 & 239/5d'), findsOneWidget);
    expect(find.textContaining('720/9d'), findsOneWidget);
    expect(find.textContaining('Day 3'), findsOneWidget);
    expect(find.textContaining('Session 2'), findsOneWidget);
    expect(find.textContaining('113'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ScorecardTab renders team-specific expandable innings, declaration d, no generic tabs, no DLS/Powerplay', (tester) async {
    await _pumpTestApp(tester, ScorecardTab(match: testMatch));

    // Must display team names alongside innings numbers
    expect(find.textContaining('New Zealand – 1st Innings'), findsWidgets);
    expect(find.textContaining('India – 1st Innings'), findsWidgets);
    expect(find.textContaining('New Zealand – 2nd Innings (f/o)'), findsWidgets);
    expect(find.textContaining('720/9d'), findsWidgets);

    // Must NOT show generic "1ST INNINGS" / DLS / Powerplay on Test scorecard
    expect(find.text('1ST INNINGS'), findsNothing);
    expect(find.text('POWERPLAY'), findsNothing);
    expect(find.textContaining('DLS'), findsNothing);

    // Active 3rd innings is expanded by default and shows not out batters (not fake dismissals)
    expect(find.text('Daryl Mitchell'), findsOneWidget);
    expect(find.text('not out'), findsWidgets);

    // Expand India 1st Innings to verify declared batters without false dismissals
    await tester.tap(find.text('India – 1st Innings').first);
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Virat Kohli'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('OversTab shows abbreviated team-specific follow-on tabs without generic numbers', (tester) async {
    await _pumpTestApp(tester, OversTab(match: testMatch));

    expect(find.textContaining('1st'), findsWidgets);
    expect(find.textContaining('2nd'), findsWidgets);
    expect(find.text('1ST INNINGS'), findsNothing);
    expect(find.text('INNINGS 1'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('CommentaryTab shows chronological timeline events & ball events with filter chips', (tester) async {
    await _pumpTestApp(tester, CommentaryTab(match: testMatch));

    expect(find.text('All'), findsOneWidget);
    expect(find.text('Timeline'), findsOneWidget);
    expect(find.textContaining('Innings Declared'), findsWidgets);
    expect(find.textContaining('Follow-On Enforced'), findsWidgets);
    expect(find.textContaining('Bumrah to Conway'), findsWidgets);

    // Filter to Timeline only
    await tester.tap(find.text('Timeline'));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.textContaining('Follow-On Enforced'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('LiveTab, ScorePartnerLiveOverlay, and ScoreOverlayWidget render Test state without overflow at 320x568 @ 2.0x', (tester) async {
    await _pumpTestApp(
      tester,
      SingleChildScrollView(
        child: Column(
          children: [
            SizedBox(height: 450, child: LiveTab(match: testMatch)),
            SizedBox(height: 220, child: ScorePartnerLiveOverlay(match: testMatch)),
            ScoreOverlayWidget(match: testMatch, theme: OverlayThemes.scorePartnerLivePlus),
          ],
        ),
      ),
      size: const Size(320, 568),
      textScale: 2.0,
    );

    expect(tester.takeException(), isNull);
  });

  testWidgets('MatchScoringTab renders visible dark Day/Session control pill and opens full Session Management sheet', (tester) async {
    final activeTestMatch = _buildRichTestMatch().copyWith(
      status: 'live',
      playState: 'in_play',
      currentInnings: 1,
      currentBattingTeam: 'team1',
      bowlingTeam: 'team2',
      currentOver: 10,
      currentBall: 4,
      team1Score: TeamScore(
        runs: 62,
        wickets: 1,
        overs: 10.4,
        batters: [
          BatterStats(playerId: 'mitchell', playerName: 'Daryl Mitchell', runs: 29, balls: 32, isPlaying: true),
          BatterStats(playerId: 'conway', playerName: 'Devon Conway', runs: 23, balls: 25, isPlaying: true, isOnStrike: true),
        ],
      ),
      team2Score: TeamScore(
        runs: 0,
        wickets: 0,
        overs: 0.0,
        bowlers: [
          BowlerStats(playerId: 'bumrah', playerName: 'Jasprit Bumrah', overs: 5, balls: 4, maidens: 0, runs: 22, wickets: 1, isBowling: true),
        ],
      ),
      testInnings: [
        TestInningsData(
          inningsNumber: 1,
          teamKey: 'team1',
          teamId: '',
          teamName: 'New Zealand',
          teamInningsNumber: 1,
          status: 'in_progress',
          score: const TeamScore(runs: 62, wickets: 1, overs: 10.4),
        ),
      ],
    );

    final provider = ScoringProvider()
      ..setCurrentPlayers(
        strikerId: 'conway',
        nonStrikerId: 'mitchell',
        bowlerId: 'bumrah',
      );

    await _pumpTestApp(
      tester,
      ChangeNotifierProvider<ScoringProvider>.value(
        value: provider,
        child: MatchScoringTab(match: activeTestMatch),
      ),
      size: const Size(393, 852),
    );

    // Strip label must be visible (not white-on-white ActionChip) alongside Declare & End Day
    final pillTextFinder = find.text('Day 3 – Session 2');
    await tester.ensureVisible(pillTextFinder);
    expect(pillTextFinder, findsOneWidget);
    final pillText = tester.widget<Text>(pillTextFinder);
    expect(pillText.style?.color, Colors.white);
    // Ensure it sits inside the dark pill Material, NOT white ActionChip surface
    final pillMaterial = tester.widget<Material>(
      find.ancestor(of: pillTextFinder, matching: find.byType(Material)).first,
    );
    expect(pillMaterial.color, const Color(0xFF23322E));

    expect(find.text('Declare'), findsOneWidget);
    expect(find.text('End Day'), findsOneWidget);

    // Tap Session Management pill and verify all Day, Session, Break & Day action items show cleanly
    await tester.tap(pillTextFinder);
    await tester.pumpAndSettle();

    expect(find.text('Day 3 of 5 • Session Management'), findsOneWidget);
    expect(find.text('Day 1'), findsOneWidget);
    expect(find.text('Day 5'), findsOneWidget);
    expect(find.text('Session 1 (Morning)'), findsOneWidget);
    expect(find.text('Session 2 (Afternoon)'), findsOneWidget);
    expect(find.text('Session 3 (Evening)'), findsOneWidget);
    expect(find.text('In Play / Resume'), findsOneWidget);
    expect(find.text('Lunch Break'), findsOneWidget);
    expect(find.text('Tea Break'), findsOneWidget);
    expect(find.text('Drinks'), findsOneWidget);
    expect(find.text('Rain Delay'), findsOneWidget);
    expect(find.text('Bad Light'), findsOneWidget);
    expect(find.text('End Day 3 – Stumps'), findsOneWidget);
    expect(find.text('Declare Innings'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Completed Test LiveTab and ManhattanChart display combined both-innings MoM, Top Performances, and innings bars cleanly', (tester) async {
    final base = _buildRichTestMatch();
    final twoInnList = [
      base.testInnings[0].copyWith(
        score: base.testInnings[0].score.copyWith(
          batters: [
            BatterStats(playerId: 'conway', playerName: 'Devon Conway', runs: 120, balls: 170, fours: 14, sixes: 1, isOut: true, dismissalType: 'caught', bowlerName: 'Ravichandran Ashwin'),
          ],
        ),
        bowlers: [
          BowlerStats(playerId: 'ashwin', playerName: 'Ravichandran Ashwin', overs: 20, balls: 0, maidens: 4, runs: 50, wickets: 4),
        ],
      ),
      base.testInnings[1],
      base.testInnings[2].copyWith(
        score: base.testInnings[2].score.copyWith(
          batters: [
            BatterStats(playerId: 'conway', playerName: 'Devon Conway', runs: 85, balls: 115, fours: 10, sixes: 1, isOut: true, dismissalType: 'bowled', bowlerName: 'Jasprit Bumrah'),
          ],
        ),
        bowlers: [
          BowlerStats(playerId: 'ashwin', playerName: 'Ravichandran Ashwin', overs: 18, balls: 0, maidens: 3, runs: 40, wickets: 4),
        ],
      ),
    ];
    final completedTest = base.copyWith(
      status: 'completed',
      playState: 'completed',
      winnerTeamId: 'team2_id',
      winningMarginField: 'an innings and 113 runs',
      testInnings: twoInnList,
      result: MatchResult(
        winner: 'India',
        margin: 'an innings and 113 runs',
        manOfMatch: 'Devon Conway',
      ),
    );

    await _pumpTestApp(
      tester,
      SingleChildScrollView(
        child: Column(
          children: [
            SizedBox(height: 600, child: LiveTab(match: completedTest)),
            ManhattanChart(
              ballByBall: completedTest.ballByBall,
              oversPerSide: completedTest.oversPerSide,
              match: completedTest,
            ),
          ],
        ),
      ),
      size: const Size(393, 852),
    );

    // Combined Devon Conway (120 + 85 = 205 runs across both innings) & Ashwin (4/50 & 4/40 = 8/90)
    expect(find.text('PLAYER OF THE MATCH'), findsOneWidget);
    expect(find.textContaining('205 runs (120 & 85)'), findsOneWidget);
    expect(find.text('TOP BATTER (BOTH INNINGS)'), findsOneWidget);
    expect(find.textContaining('205 (285)'), findsOneWidget);
    expect(find.textContaining('120 & 85'), findsWidgets);
    expect(find.text('TOP BOWLER (BOTH INNINGS)'), findsOneWidget);
    expect(find.textContaining('8/90'), findsOneWidget);
    // ManhattanChart Test mode renders innings switcher chips and bars (no "No ball data available")
    expect(find.text('No ball data available'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
