import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:scorepatner/core/theme/app_theme.dart';
import 'package:scorepatner/data/models/match_model.dart';
import 'package:scorepatner/presentation/providers/scoring_provider.dart';
import 'package:scorepatner/presentation/screens/matches/tabs/match_scoring_tab.dart';
import 'package:scorepatner/presentation/screens/matches/tabs/scoring_theme.dart';

MatchModel _sampleLiveMatch() {
  final now = DateTime(2026, 12, 25);
  return MatchModel(
    id: 'scoring-theme-match-1',
    matchName: 'Strikers vs Titans',
    team1Id: 't1',
    team2Id: 't2',
    team1Name: 'Strikers',
    team2Name: 'Titans',
    ground: 'Main Ground',
    location: 'Hyderabad',
    matchType: 'Tennis Ball',
    matchFormat: 'T20',
    oversPerSide: 20,
    scheduledDate: now,
    status: 'live',
    currentInnings: 2,
    currentBattingTeam: 'team2',
    bowlingTeam: 'team1',
    currentOver: 4,
    currentBall: 2,
    ballByBall: const [],
    target: 145,
    createdBy: 'u1',
    createdAt: now,
    updatedAt: now,
    team1Score: TeamScore(
      runs: 144,
      wickets: 6,
      overs: 20.0,
      bowlers: [
        BowlerStats(
          playerId: 'b1',
          playerName: 'Arjun',
          overs: 2,
          balls: 2,
          runs: 18,
          wickets: 1,
          isBowling: true,
        ),
      ],
    ),
    team2Score: TeamScore(
      runs: 42,
      wickets: 1,
      overs: 4.2,
      batters: [
        BatterStats(
          playerId: 'p1',
          playerName: 'Rahul',
          runs: 24,
          balls: 14,
          fours: 3,
          sixes: 1,
          isPlaying: true,
          isOnStrike: true,
        ),
        BatterStats(
          playerId: 'p2',
          playerName: 'Vikram',
          runs: 15,
          balls: 12,
          isPlaying: true,
          isOnStrike: false,
        ),
      ],
    ),
  );
}

Widget _wrapWithApp(Widget child) {
  return ScreenUtilInit(
    designSize: const Size(390, 844),
    minTextAdapt: true,
    builder: (_, _) => MaterialApp(
      theme: AppTheme.lightTheme,
      home: Scaffold(body: child),
    ),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ScoringThemeController.instance.resetForTest();
  });

  test('ScoringThemes provides 6 unique themes with valid lookup fallback', () {
    final ids = ScoringThemes.all.map((t) => t.id).toSet();
    expect(ids.length, 6);
    expect(ScoringThemes.byId('daylight_sun').id, 'daylight_sun');
    expect(ScoringThemes.byId('broadcast_dark').id, 'broadcast_dark');
    expect(ScoringThemes.byId('midnight_neon').id, 'midnight_neon');
    expect(ScoringThemes.byId('royal_pavilion').id, 'royal_pavilion');
    expect(ScoringThemes.byId('sunset_turf').id, 'sunset_turf');
    expect(ScoringThemes.byId('unknown_id').id, ScoringThemes.stadiumTurf.id);
  });

  test('ScoringThemeController switches and persists selected theme', () async {
    final controller = ScoringThemeController.instance;
    expect(controller.current.id, ScoringThemes.stadiumTurf.id);

    await controller.setTheme(ScoringThemes.midnightNeon);
    expect(controller.current.id, 'midnight_neon');

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(ScoringThemeController.prefsKey), 'midnight_neon');
  });

  testWidgets('MatchScoringTab renders cleanly across all scoring themes',
      (tester) async {
    final match = _sampleLiveMatch();
    final provider = ScoringProvider()
      ..setCurrentPlayers(
        strikerId: 'p1',
        nonStrikerId: 'p2',
        bowlerId: 'b1',
      );

    await tester.pumpWidget(
      _wrapWithApp(
        ChangeNotifierProvider<ScoringProvider>.value(
          value: provider,
          child: MatchScoringTab(match: match),
        ),
      ),
    );
    await tester.pump();

    for (final theme in ScoringThemes.all) {
      await ScoringThemeController.instance.setTheme(theme);
      await tester.pump();

      expect(find.text('WICKET'), findsOneWidget);
      expect(find.text('4'), findsOneWidget);
      expect(find.text('6'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets(
      'More options sheet opens Scoring Theme picker and updates active theme',
      (tester) async {
    final match = _sampleLiveMatch();
    final provider = ScoringProvider()
      ..setCurrentPlayers(
        strikerId: 'p1',
        nonStrikerId: 'p2',
        bowlerId: 'b1',
      );

    await tester.pumpWidget(
      _wrapWithApp(
        ChangeNotifierProvider<ScoringProvider>.value(
          value: provider,
          child: MatchScoringTab(match: match),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();

    expect(find.text('Scoring Theme'), findsOneWidget);
    expect(find.text('Active: Stadium Turf'), findsOneWidget);

    await tester.tap(find.text('Scoring Theme'));
    await tester.pumpAndSettle();

    expect(find.text('Scoring Section Theme'), findsOneWidget);
    expect(find.text('Broadcast Dark'), findsOneWidget);

    await tester.tap(find.text('Broadcast Dark'));
    await tester.pumpAndSettle();

    expect(ScoringThemeController.instance.current.id, 'broadcast_dark');
    expect(tester.takeException(), isNull);
  });
}
