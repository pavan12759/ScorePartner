import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scorepatner/core/theme/app_theme.dart';
import 'package:scorepatner/data/models/user_model.dart';
import 'package:scorepatner/presentation/screens/main/leaderboard_screen.dart';

UserModel _makePlayer({
  required String uid,
  required String name,
  PlayerStats? tennis,
  PlayerStats? leather,
}) {
  final zero = PlayerStats(
    matches: 0,
    runs: 0,
    wickets: 0,
    strikeRate: 0,
    economy: 0,
    bestScore: 0,
    bestBowling: '0/0',
    manOfMatches: 0,
    tournamentWins: 0,
  );
  return UserModel(
    uid: uid,
    phoneNumber: '',
    name: name,
    role: 'all-rounder',
    battingStyle: 'right-hand',
    bowlingStyle: 'medium',
    age: 24,
    location: 'Hyderabad',
    profileImageUrl: '',
    instagramUrl: '',
    isVerified: true,
    createdAt: DateTime(2026, 1, 1),
    lastActiveAt: DateTime(2026, 1, 1),
    tennisBallStats: tennis ?? zero,
    leatherBallStats: leather ?? zero,
  );
}

PlayerStats _stats({
  int matches = 1,
  int runs = 0,
  int balls = 0,
  int wickets = 0,
  int ballsBowled = 0,
  int runsConceded = 0,
}) {
  return PlayerStats(
    matches: matches,
    runs: runs,
    wickets: wickets,
    strikeRate: balls > 0 ? (runs * 100.0) / balls : 0.0,
    economy: ballsBowled > 0 ? (runsConceded * 6.0) / ballsBowled : 0.0,
    bestScore: runs,
    bestBowling: '$wickets/$runsConceded',
    manOfMatches: 0,
    tournamentWins: 0,
    balls: balls,
    ballsBowled: ballsBowled,
    runsConceded: runsConceded,
  );
}

Widget _wrapApp(Widget child) {
  return ScreenUtilInit(
    designSize: const Size(390, 844),
    minTextAdapt: true,
    splitScreenMode: true,
    builder: (_, _) => MaterialApp(
      theme: AppTheme.lightTheme,
      home: child,
    ),
  );
}

void main() {
  final players = [
    _makePlayer(
      uid: 'p1',
      name: 'Arjun Reddy',
      tennis: _stats(matches: 3, runs: 150, balls: 90, wickets: 2, ballsBowled: 24, runsConceded: 28),
      leather: _stats(matches: 2, runs: 100, balls: 80, wickets: 3, ballsBowled: 36, runsConceded: 32),
    ),
    _makePlayer(
      uid: 'p2',
      name: 'Karthik Rao',
      tennis: _stats(matches: 4, runs: 45, balls: 45, wickets: 11, ballsBowled: 96, runsConceded: 64),
    ),
    _makePlayer(
      uid: 'p3',
      name: 'Surya Nair',
      tennis: _stats(matches: 1, runs: 18, balls: 4, wickets: 1, ballsBowled: 6, runsConceded: 1),
    ),
    _makePlayer(
      uid: 'p4',
      name: 'Vikram Patel',
      tennis: _stats(matches: 2, runs: 90, balls: 50, wickets: 1, ballsBowled: 18, runsConceded: 30),
    ),
    _makePlayer(
      uid: 'p5',
      name: 'No Match Player',
      tennis: _stats(matches: 0, runs: 0, wickets: 0),
    ),
  ];

  test('rankPlayers combines tennis & leather stats and applies qualification thresholds', () {
    final byRuns = LeaderboardScreen.rankPlayers(players, 'runs');
    expect(byRuns.map((e) => e.user.uid).toList(), ['p1', 'p4', 'p2', 'p3']);
    expect(byRuns.first.statValue, '250');
    expect(byRuns.first.subtitle, '5 matches • Avg: 50.0');

    final byWickets = LeaderboardScreen.rankPlayers(players, 'wickets');
    expect(byWickets.map((e) => e.user.uid).toList(), ['p2', 'p1', 'p3', 'p4']);
    expect(byWickets.first.statValue, '11');

    // p3 (4 balls) excluded from Best SR because p1/p4/p2 meet 12-ball threshold
    final bySR = LeaderboardScreen.rankPlayers(players, 'strikeRate');
    expect(bySR.map((e) => e.user.uid).toList(), ['p4', 'p1', 'p2']);
    expect(bySR.first.statValue, '180.0');

    // p3 (6 balls bowled) excluded from Best Eco because p2/p1/p4 meet 12-ball threshold
    final byEco = LeaderboardScreen.rankPlayers(players, 'economy');
    expect(byEco.map((e) => e.user.uid).toList(), ['p2', 'p1', 'p4']);
    expect(byEco.first.statValue, '4.00');
  });

  testWidgets('LeaderboardScreen displays real Firestore-loaded rankings across tabs without mock data', (tester) async {
    await tester.pumpWidget(
      _wrapApp(
        LeaderboardScreen(playersLoader: () async => players),
      ),
    );
    await tester.pumpAndSettle();

    // Most Runs tab shows real combined stats and rank badges
    expect(find.text('Arjun Reddy'), findsOneWidget);
    expect(find.text('250'), findsOneWidget);
    expect(find.text('Vikram Patel'), findsOneWidget);
    expect(find.text('Surya Nair'), findsOneWidget);
    expect(find.text('No Match Player'), findsNothing);
    // Mock international players are completely gone
    expect(find.text('Virat Kohli'), findsNothing);
    expect(find.text('Jasprit Bumrah'), findsNothing);
    // Ranks 1-3 show trophies, rank 4 shows '4'
    expect(find.byIcon(Icons.emoji_events), findsNWidgets(3));
    expect(find.text('4'), findsOneWidget);

    // Switch to Most Wickets tab
    await tester.tap(find.text('Most Wickets'));
    await tester.pumpAndSettle();
    expect(find.text('Karthik Rao'), findsOneWidget);
    expect(find.text('11'), findsOneWidget);

    // Switch to Best SR tab
    await tester.tap(find.text('Best SR'));
    await tester.pumpAndSettle();
    expect(find.text('180.0'), findsOneWidget);

    // Switch to Best Eco tab
    await tester.tap(find.text('Best Eco'));
    await tester.pumpAndSettle();
    expect(find.text('4.00'), findsOneWidget);
  });

  testWidgets('LeaderboardScreen shows empty state when no players have match stats', (tester) async {
    await tester.pumpWidget(
      _wrapApp(
        LeaderboardScreen(playersLoader: () async => [players.last]),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('No rankings yet'), findsOneWidget);
  });
}
