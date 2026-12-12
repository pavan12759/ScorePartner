import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scorepatner/core/theme/app_theme.dart';
import 'package:scorepatner/data/models/ai_models.dart';
import 'package:scorepatner/data/models/match_model.dart';
import 'package:scorepatner/presentation/screens/home/home_screen.dart';
import 'package:scorepatner/presentation/screens/main/leaderboard_screen.dart';
import 'package:scorepatner/presentation/screens/matches/tabs/live_tab.dart';
import 'package:scorepatner/presentation/screens/matches/tabs/scorecard_tab.dart';
import 'package:scorepatner/presentation/screens/settings/about_screen.dart';
import 'package:scorepatner/presentation/screens/settings/help_support_screen.dart';
import 'package:scorepatner/presentation/widgets/common/match_card.dart'
    as common;
import 'package:scorepatner/presentation/widgets/dls_calculator_widget.dart';
import 'package:scorepatner/presentation/widgets/match_config_dialog.dart';
import 'package:scorepatner/presentation/widgets/mvp_calculator_widget.dart';
import 'package:scorepatner/presentation/widgets/state/scorepartner_empty_state.dart';
import 'package:scorepatner/presentation/widgets/state/scorepartner_error_state.dart';
import 'package:scorepatner/presentation/widgets/state/scorepartner_skeleton.dart';
import 'package:scorepatner/presentation/widgets/toss_selection_dialog.dart';

Widget _wrapDarkApp(Widget child) {
  return ScreenUtilInit(
    designSize: const Size(390, 844),
    minTextAdapt: true,
    splitScreenMode: true,
    builder: (context, _) {
      return MaterialApp(
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        themeMode: ThemeMode.dark,
        home: child,
      );
    },
  );
}

MatchModel _sampleMatch() {
  return MatchModel(
    id: 'match-dark-1',
    matchName: 'Alpha XI vs Beta XI',
    tournamentName: 'Night Premier League',
    team1Id: 't1',
    team2Id: 't2',
    team1Name: 'Alpha XI',
    team2Name: 'Beta XI',
    ground: 'Central Ground',
    location: 'Hyderabad',
    matchType: 'leather_ball',
    matchFormat: 'T20',
    oversPerSide: 20,
    scheduledDate: DateTime(2026, 12, 12),
    status: 'live',
    currentInnings: 2,
    currentBattingTeam: 'team1',
    bowlingTeam: 'team2',
    currentOver: 12,
    currentBall: 2,
    target: 180,
    team1Score: TeamScore(
      runs: 112,
      wickets: 3,
      overs: 12.2,
      batters: [
        BatterStats(
          playerId: 'p1',
          playerName: 'Aarav Sharma',
          runs: 54,
          balls: 33,
          fours: 6,
          sixes: 2,
          isPlaying: true,
          isOnStrike: true,
        ),
        BatterStats(
          playerId: 'p2',
          playerName: 'Rohan Verma',
          runs: 29,
          balls: 21,
          fours: 3,
          sixes: 1,
          isPlaying: true,
          isOnStrike: false,
        ),
      ],
      bowlers: const [],
    ),
    team2Score: TeamScore(
      runs: 179,
      wickets: 5,
      overs: 20.0,
      batters: [
        BatterStats(
          playerId: 'p3',
          playerName: 'Vikram Nair',
          runs: 78,
          balls: 44,
          fours: 7,
          sixes: 4,
          isOut: true,
          dismissalType: 'caught',
          fielderName: 'Sharma',
          bowlerName: 'Kiran',
        ),
      ],
      bowlers: [
        BowlerStats(
          playerId: 'p4',
          playerName: 'Kiran Rao',
          overs: 4,
          balls: 0,
          maidens: 0,
          runs: 28,
          wickets: 2,
          isBowling: true,
        ),
      ],
    ),
    currentPartnership: Partnership(
      batter1Id: 'p1',
      batter1Name: 'Aarav Sharma',
      batter2Id: 'p2',
      batter2Name: 'Rohan Verma',
      runs: 64,
      balls: 38,
      batter1Runs: 35,
      batter1Balls: 19,
      batter2Runs: 29,
      batter2Balls: 19,
      wicketNumber: 4,
    ),
    ballByBall: [
      BallEvent(
        overNumber: 12,
        ballNumber: 1,
        battingTeam: 't1',
        bowlerId: 'p4',
        bowlerName: 'Kiran Rao',
        batsmanId: 'p1',
        batsmanName: 'Aarav Sharma',
        runs: 4,
        commentary: 'Crisp cover drive for four.',
        timestamp: DateTime(2026, 12, 12),
      ),
    ],
    createdBy: 'u1',
    createdAt: DateTime(2026, 12, 12),
    updatedAt: DateTime(2026, 12, 12),
  );
}

void main() {
  testWidgets('Settings and Leaderboard screens use dark scaffold/appbar surfaces',
      (tester) async {
    await tester.pumpWidget(_wrapDarkApp(const AboutScreen()));
    await tester.pump();
    expect(tester.takeException(), isNull);
    final aboutScaffold = tester.widget<Scaffold>(find.byType(Scaffold));
    final aboutBar = tester.widget<AppBar>(find.byType(AppBar));
    expect(aboutScaffold.backgroundColor, AppTheme.darkScaffold);
    expect(aboutBar.backgroundColor, AppTheme.darkAppBar);

    await tester.pumpWidget(_wrapDarkApp(const HelpSupportScreen()));
    await tester.pump();
    expect(tester.takeException(), isNull);
    final helpScaffold = tester.widget<Scaffold>(find.byType(Scaffold));
    final helpBar = tester.widget<AppBar>(find.byType(AppBar));
    expect(helpScaffold.backgroundColor, AppTheme.darkScaffold);
    expect(helpBar.backgroundColor, AppTheme.darkAppBar);

    await tester.pumpWidget(_wrapDarkApp(const LeaderboardScreen()));
    await tester.pump();
    expect(tester.takeException(), isNull);
    final leaderboardScaffold = tester.widget<Scaffold>(find.byType(Scaffold));
    expect(leaderboardScaffold.backgroundColor, AppTheme.darkScaffold);
  });

  testWidgets('State widgets, cards, tabs, dialogs, and news render with dark palette',
      (tester) async {
    final match = _sampleMatch();

    await tester.pumpWidget(
      _wrapDarkApp(
        Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [
                const ScorePartnerEmptyState(
                  title: 'No Matches Yet',
                  description: 'Start a match to see live stats.',
                  icon: Icons.sports_cricket,
                ),
                const ScorePartnerErrorState(
                  message: 'Could not reach server.',
                ),
                ScorePartnerSkeleton.matchCard(),
                common.MatchCard(match: match, onTap: () {}),
                DlsCalculatorCard(match: match),
                MvpRatingCard(match: match),
                SizedBox(height: 360, child: LiveTab(match: match)),
                SizedBox(height: 360, child: ScorecardTab(match: match)),
                MatchConfigDialog(
                  team1Name: match.team1Name,
                  team2Name: match.team2Name,
                  defaultOvers: 20,
                ),
                TossSelectionDialog(
                  team1Name: match.team1Name,
                  team2Name: match.team2Name,
                ),
                ScorePartnerNewsSection(
                  newsFetcher: ({String? query, int limit = 8}) async => [
                    NewsArticle(
                      id: 'n1',
                      title: 'Test cricket thriller wraps up at MCG',
                      summary: 'Close finish on day five.',
                      source: 'Cricket Wire',
                      url: 'https://example.com/news',
                      publishedAt: DateTime(2026, 12, 12).toIso8601String(),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(tester.takeException(), isNull);

    final expectedTextPrimary = AppTheme.darkTheme.colorScheme.onSurface;
    final emptyTitle = tester.widget<Text>(find.text('No Matches Yet'));
    expect(emptyTitle.style?.color, expectedTextPrimary);

    final errorTitle = tester.widget<Text>(find.text('Something went wrong'));
    expect(errorTitle.style?.color, expectedTextPrimary);

    final matchCardWidget = tester.widget<Card>(find.byType(Card).first);
    expect(matchCardWidget.color, AppTheme.darkCard);

    final batterHeaders = find.text('BATTER');
    expect(batterHeaders, findsNWidgets(2));
    for (final element in batterHeaders.evaluate()) {
      final text = element.widget as Text;
      expect(text.style?.color, isNot(const Color(0xFF1A3365)));
    }
  });
}
