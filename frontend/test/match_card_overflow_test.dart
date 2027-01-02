import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scorepatner/core/theme/app_theme.dart';
import 'package:scorepatner/core/utils/app_responsive.dart';
import 'package:scorepatner/data/models/match_model.dart';
import 'package:scorepatner/presentation/widgets/match/match_card.dart';
import 'package:scorepatner/presentation/widgets/match/profile_match_card.dart';
import 'package:scorepatner/presentation/widgets/team_logo_widget.dart';

MatchModel _makeWorstCaseCompletedMatch() {
  final now = DateTime(2026, 12, 20, 19, 30);
  return MatchModel(
    id: 'm-overflow-1',
    matchName: 'Qualifier 1 - Evening Floodlights',
    tournamentId: 't1',
    tournamentName: 'T20 PREMIER CHAMPIONSHIP 2026',
    team1Id: '',
    team1Name: 'Royal Challengers Bangalore',
    team2Id: '',
    team2Name: 'Chennai Super Kings',
    matchType: 'leather_ball',
    matchFormat: 'T20',
    oversPerSide: 20,
    status: 'completed',
    currentInnings: 2,
    currentBattingTeam: 'team2',
    bowlingTeam: 'team1',
    currentOver: 20,
    currentBall: 0,
    team1Score: TeamScore(runs: 214, wickets: 4, overs: 20.0),
    team2Score: TeamScore(runs: 198, wickets: 8, overs: 20.0),
    ground: 'M. Chinnaswamy Stadium',
    location: 'Bengaluru',
    scheduledDate: now,
    ballByBall: const [],
    result: MatchResult(
      winner: 'Royal Challengers Bangalore',
      margin: '16 runs in thriller finish',
      manOfMatch: 'Virat Kohli',
    ),
    createdBy: 'u1',
    createdAt: now,
    updatedAt: now,
  );
}

MatchModel _makeLiveMatch() {
  final now = DateTime(2026, 12, 20, 15, 0);
  return MatchModel(
    id: 'm-overflow-2',
    matchName: 'Match 12',
    tournamentName: 'Super League',
    team1Id: '',
    team1Name: 'Mumbai Indians',
    team2Id: '',
    team2Name: 'Sunrisers Hyderabad',
    matchType: 'tennis_ball',
    matchFormat: 'T20',
    oversPerSide: 20,
    status: 'live',
    currentInnings: 1,
    currentBattingTeam: 'team1',
    bowlingTeam: 'team2',
    currentOver: 14,
    currentBall: 4,
    team1Score: TeamScore(runs: 142, wickets: 3, overs: 14.4),
    team2Score: TeamScore(runs: 0, wickets: 0, overs: 0.0),
    ground: 'Wankhede Stadium',
    location: 'Mumbai',
    scheduledDate: now,
    ballByBall: const [],
    createdBy: 'u1',
    createdAt: now,
    updatedAt: now,
  );
}

Future<void> _pumpBoundedMatchCards(
  WidgetTester tester, {
  required List<MatchModel> matches,
  required Size viewport,
  double textScale = 1.0,
}) async {
  tester.view.physicalSize = viewport;
  tester.view.devicePixelRatio = 1.0;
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
            builder: (ctx, child) => MediaQuery(
              data: MediaQuery.of(ctx).copyWith(
                textScaler: TextScaler.linear(textScale),
              ),
              child: child ?? const SizedBox.shrink(),
            ),
            home: Builder(
              builder: (innerCtx) {
                final responsive = AppResponsive.of(innerCtx);
                return Scaffold(
                  body: SizedBox(
                    height: responsive.matchListHeight,
                    child: ListView.builder(
                      scrollDirection: Axis.horizontal,
                      padding: EdgeInsets.symmetric(horizontal: 16.w),
                      itemCount: matches.length,
                      itemBuilder: (_, i) => MatchCard(
                        match: matches[i],
                        onTap: () {},
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        );
      },
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets(
      'MatchCard fits cleanly in matchListHeight across tall narrow Web, mobile, desktop, and large text scales', (
    tester,
  ) async {
    final matches = [
      _makeWorstCaseCompletedMatch(),
      _makeLiveMatch(),
    ];

    final cases = <({String label, Size size, double textScale})>[
      (
        label: 'Tall narrow Web window 513x990 (repro case)',
        size: const Size(513, 990),
        textScale: 1.0,
      ),
      (
        label: 'Standard Android 412x915',
        size: const Size(412, 915),
        textScale: 1.0,
      ),
      (
        label: 'Small phone 320x568',
        size: const Size(320, 568),
        textScale: 1.0,
      ),
      (
        label: 'Large accessibility text 412x915 @1.35x',
        size: const Size(412, 915),
        textScale: 1.35,
      ),
      (
        label: 'Desktop Web 1280x800',
        size: const Size(1280, 800),
        textScale: 1.0,
      ),
    ];

    for (final c in cases) {
      await _pumpBoundedMatchCards(
        tester,
        matches: matches,
        viewport: c.size,
        textScale: c.textScale,
      );
      expect(tester.takeException(), isNull, reason: 'Overflow on ${c.label}');
      expect(
        find.text('Royal Challengers Bangalore'),
        findsOneWidget,
        reason: 'Missing card on ${c.label}',
      );
    }
  });

  testWidgets('tapping team name or logo in MatchCard and ProfileMatchCard opens Match Details', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final match = _makeWorstCaseCompletedMatch();
    int matchCardTaps = 0;
    int profileCardTaps = 0;

    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(390, 844),
        minTextAdapt: true,
        splitScreenMode: true,
        builder: (_, _) => MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: Column(
              children: [
                MatchCard(
                  match: match,
                  onTap: () => matchCardTaps++,
                ),
                ProfileMatchCard(
                  match: match,
                  onTap: () => profileCardTaps++,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.text('Royal Challengers Bangalore').first);
    await tester.pump();
    expect(matchCardTaps, 1);

    await tester.tap(find.text('Chennai Super Kings').first);
    await tester.pump();
    expect(matchCardTaps, 2);

    await tester.tap(find.byType(TeamLogoWidget).first);
    await tester.pump();
    expect(matchCardTaps, 3);

    await tester.tap(find.text('Royal Challengers Bangalore').last);
    await tester.pump();
    expect(profileCardTaps, 1);

    await tester.tap(find.byType(TeamLogoWidget).last);
    await tester.pump();
    expect(profileCardTaps, 2);

    // Only the outer card InkWell has an active GestureDetector around the team name
    expect(
      find.ancestor(
        of: find.text('Royal Challengers Bangalore').first,
        matching: find.byWidgetPredicate(
          (w) => w is GestureDetector && w.onTap != null,
        ),
      ),
      findsOneWidget,
    );
    expect(
      find.ancestor(
        of: find.text('Royal Challengers Bangalore').last,
        matching: find.byWidgetPredicate(
          (w) => w is GestureDetector && w.onTap != null,
        ),
      ),
      findsOneWidget,
    );
  });

  testWidgets(
      'MatchCard shows tournament name once when matchName already includes it',
      (tester) async {
    final match = _makeWorstCaseCompletedMatch().copyWith(
      tournamentName: 'T20 WORLD CUP 2029',
      matchName: 'T20 WORLD CUP 2029 - Semi-Final 1',
    );

    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(390, 844),
        minTextAdapt: true,
        splitScreenMode: true,
        builder: (_, _) => MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: MatchCard(
              match: match,
              onTap: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('T20 WORLD CUP 2029 • Semi-Final 1'), findsOneWidget);
    expect(
      find.text('T20 WORLD CUP 2029 • T20 WORLD CUP 2029 - Semi-Final 1'),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'MatchCard and ProfileMatchCard do not throw clamp ArgumentError when scaled width drops below 40',
      (tester) async {
    // Simulates opening DevTools on a 1920px desktop window (125.w = 32.55 < 40).
    tester.view.physicalSize = const Size(500, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final match = _makeWorstCaseCompletedMatch();

    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(1920, 1080),
        minTextAdapt: true,
        splitScreenMode: true,
        builder: (_, _) => MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: [
                  MatchCard(match: match, onTap: () {}),
                  ProfileMatchCard(match: match, onTap: () {}),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
  });
}
