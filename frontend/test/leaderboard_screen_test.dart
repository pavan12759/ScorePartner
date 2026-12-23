import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scorepatner/core/theme/app_theme.dart';
import 'package:scorepatner/core/utils/location_hierarchy.dart';
import 'package:scorepatner/data/models/user_model.dart';
import 'package:scorepatner/presentation/screens/main/leaderboard_screen.dart';

UserModel _makePlayer({
  required String uid,
  required String name,
  String location = 'Hyderabad',
  String district = '',
  String state = '',
  String country = '',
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
    location: location,
    district: district,
    state: state,
    country: country,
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
      location: 'Mahabubnagar, Telangana, India',
      tennis: _stats(matches: 3, runs: 150, balls: 90, wickets: 2, ballsBowled: 24, runsConceded: 28),
      leather: _stats(matches: 2, runs: 100, balls: 80, wickets: 3, ballsBowled: 36, runsConceded: 32),
    ),
    _makePlayer(
      uid: 'p2',
      name: 'Karthik Rao',
      location: 'Hyderabad',
      tennis: _stats(matches: 4, runs: 45, balls: 45, wickets: 11, ballsBowled: 96, runsConceded: 64),
    ),
    _makePlayer(
      uid: 'p3',
      name: 'Surya Nair',
      location: 'Mumbai, Maharashtra, India',
      tennis: _stats(matches: 1, runs: 18, balls: 4, wickets: 1, ballsBowled: 6, runsConceded: 1),
    ),
    _makePlayer(
      uid: 'p4',
      name: 'Vikram Patel',
      location: 'Hyderabad, 500001, Telangana, India',
      tennis: _stats(matches: 2, runs: 90, balls: 50, wickets: 1, ballsBowled: 18, runsConceded: 30),
    ),
    _makePlayer(
      uid: 'p6',
      name: 'Liam Carter',
      district: 'London',
      state: 'Greater London',
      country: 'United Kingdom',
      tennis: _stats(matches: 3, runs: 140, balls: 100, wickets: 0),
    ),
    _makePlayer(
      uid: 'p5',
      name: 'No Match Player',
      location: 'Hyderabad',
      tennis: _stats(matches: 0, runs: 0, wickets: 0),
    ),
  ];

  test('LocationHierarchy resolves explicit fields, comma strings, postal codes, and Indian cities', () {
    final full = LocationHierarchy.resolve(location: 'Mahabubnagar, Telangana, India');
    expect(full.district, 'Mahabubnagar');
    expect(full.state, 'Telangana');
    expect(full.country, 'India');
    expect(full.shortLabel, 'Mahabubnagar, Telangana');

    final withPostal = LocationHierarchy.resolve(location: 'Hyderabad, 500001, Telangana, India');
    expect(withPostal.district, 'Hyderabad');
    expect(withPostal.state, 'Telangana');
    expect(withPostal.country, 'India');

    final singleCity = LocationHierarchy.resolve(location: 'bangalore');
    expect(singleCity.district, 'Bengaluru');
    expect(singleCity.state, 'Karnataka');
    expect(singleCity.country, 'India');

    final explicitOverride = LocationHierarchy.resolve(
      location: 'London',
      district: 'London',
      state: 'Greater London',
      country: 'UK',
    );
    expect(explicitOverride.district, 'London');
    expect(explicitOverride.state, 'Greater London');
    expect(explicitOverride.country, 'United Kingdom');
  });

  test('rankPlayers combines tennis & leather stats, applies thresholds, and filters by scope', () {
    final byRuns = LeaderboardScreen.rankPlayers(players, 'runs');
    expect(byRuns.map((e) => e.user.uid).toList(), ['p1', 'p6', 'p4', 'p2', 'p3']);
    expect(byRuns.first.statValue, '250');
    expect(byRuns.first.subtitle, '5 matches • Avg: 50.0');

    final hyderabadRuns = LeaderboardScreen.rankPlayers(
      players,
      'runs',
      scope: LeaderboardScope.district,
      region: 'Hyderabad',
    );
    expect(hyderabadRuns.map((e) => e.user.uid).toList(), ['p4', 'p2']);

    final telanganaRuns = LeaderboardScreen.rankPlayers(
      players,
      'runs',
      scope: LeaderboardScope.state,
      region: 'Telangana',
    );
    expect(telanganaRuns.map((e) => e.user.uid).toList(), ['p1', 'p4', 'p2']);

    final ukRuns = LeaderboardScreen.rankPlayers(
      players,
      'runs',
      scope: LeaderboardScope.country,
      region: 'United Kingdom',
    );
    expect(ukRuns.map((e) => e.user.uid).toList(), ['p6']);

    final byWickets = LeaderboardScreen.rankPlayers(players, 'wickets');
    expect(byWickets.map((e) => e.user.uid).toList(), ['p2', 'p1', 'p3', 'p4']);
    expect(byWickets.first.statValue, '11');

    // p3 (4 balls) excluded from Best SR because p1/p4/p6/p2 meet 12-ball threshold
    final bySR = LeaderboardScreen.rankPlayers(players, 'strikeRate');
    expect(bySR.map((e) => e.user.uid).toList(), ['p4', 'p1', 'p6', 'p2']);
    expect(bySR.first.statValue, '180.0');

    // p3 (6 balls bowled) excluded from Best Eco because p2/p1/p4 meet 12-ball threshold
    final byEco = LeaderboardScreen.rankPlayers(players, 'economy');
    expect(byEco.map((e) => e.user.uid).toList(), ['p2', 'p1', 'p4']);
    expect(byEco.first.statValue, '4.00');
  });

  testWidgets('LeaderboardScreen displays podium, District/State/Country/Global scopes, and stat tabs', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _wrapApp(
        LeaderboardScreen(
          playersLoader: () async => players,
          currentUser: players[0], // Arjun Reddy in Mahabubnagar, Telangana, India
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Scope selector pills exist in District -> State -> Country -> Global order
    expect(find.byKey(const ValueKey('scope_district')), findsOneWidget);
    expect(find.byKey(const ValueKey('scope_state')), findsOneWidget);
    expect(find.byKey(const ValueKey('scope_country')), findsOneWidget);
    expect(find.byKey(const ValueKey('scope_global')), findsOneWidget);

    // Global Most Runs shows podium + contenders + current user banner
    expect(find.text('Your standing in Global'), findsOneWidget);
    expect(find.text('Arjun Reddy'), findsOneWidget);
    expect(find.text('250 Runs'), findsNWidgets(2)); // banner + #1 podium
    expect(find.text('Liam Carter'), findsOneWidget);
    expect(find.text('Vikram Patel'), findsOneWidget);
    expect(find.text('No Match Player'), findsNothing);
    expect(find.text('Virat Kohli'), findsNothing);
    expect(find.byIcon(Icons.emoji_events), findsNWidgets(3));

    final listScrollable = find.descendant(
      of: find.byType(RefreshIndicator),
      matching: find.byType(Scrollable),
    );
    await tester.scrollUntilVisible(
      find.text('Surya Nair'),
      120,
      scrollable: listScrollable,
    );
    expect(find.text('4'), findsOneWidget);
    expect(find.text('Surya Nair'), findsOneWidget);
    expect(find.text('5'), findsOneWidget);

    // Switch to District -> auto-selects Mahabubnagar for Arjun Reddy
    await tester.tap(find.byKey(const ValueKey('scope_district')));
    await tester.pumpAndSettle();
    expect(find.text('Arjun Reddy'), findsOneWidget);
    expect(find.text('Vikram Patel'), findsNothing);

    // Tap Hyderabad district chip
    final chipScrollable = find.descendant(
      of: find.byKey(const ValueKey('region_chips_list')),
      matching: find.byType(Scrollable),
    );
    await tester.scrollUntilVisible(
      find.text('Hyderabad (2)'),
      100,
      scrollable: chipScrollable,
    );
    await tester.ensureVisible(find.text('Hyderabad (2)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hyderabad (2)'));
    await tester.pumpAndSettle();
    expect(find.text('Vikram Patel'), findsOneWidget);
    expect(find.text('Arjun Reddy'), findsNothing);

    // Switch to State -> auto-selects Telangana
    await tester.tap(find.byKey(const ValueKey('scope_state')));
    await tester.pumpAndSettle();
    expect(find.text('Arjun Reddy'), findsOneWidget);
    expect(find.text('Vikram Patel'), findsOneWidget);
    expect(find.text('Surya Nair'), findsNothing); // Maharashtra excluded

    // Switch to Country -> auto-selects India (excludes UK)
    await tester.tap(find.byKey(const ValueKey('scope_country')));
    await tester.pumpAndSettle();
    expect(find.text('Liam Carter'), findsNothing);
    await tester.scrollUntilVisible(
      find.text('Surya Nair'),
      120,
      scrollable: listScrollable,
    );
    expect(find.text('Surya Nair'), findsOneWidget);

    // Switch to United Kingdom chip inside Country scope
    await tester.scrollUntilVisible(
      find.text('United Kingdom (1)'),
      100,
      scrollable: chipScrollable,
    );
    await tester.ensureVisible(find.text('United Kingdom (1)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('United Kingdom (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Liam Carter'), findsOneWidget);
    expect(find.text('Arjun Reddy'), findsNothing);

    // Back to Global and verify stat tabs
    await tester.tap(find.byKey(const ValueKey('scope_global')));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Most Wickets'));
    await tester.pumpAndSettle();
    expect(find.text('Karthik Rao'), findsOneWidget);
    expect(find.text('11 Wickets'), findsOneWidget);

    await tester.tap(find.text('Best SR'));
    await tester.pumpAndSettle();
    expect(find.text('180.0 SR'), findsOneWidget);

    await tester.tap(find.text('Best Eco'));
    await tester.pumpAndSettle();
    expect(find.text('4.00 Eco'), findsOneWidget);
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
