import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scorepatner/core/theme/app_theme.dart';
import 'package:scorepatner/data/models/match_model.dart';
import 'package:scorepatner/presentation/screens/matches/district_matches_screen.dart';

MatchModel _makeMatch({
  required String id,
  required String team1Name,
  required String team2Name,
  required String location,
  String ground = 'Village Ground',
  String status = 'completed',
}) {
  return MatchModel(
    id: id,
    matchName: '$team1Name vs $team2Name',
    team1Id: '',
    team1Name: team1Name,
    team2Id: '',
    team2Name: team2Name,
    team1Score: TeamScore(runs: 142, wickets: 5, overs: 20.0),
    team2Score: TeamScore(runs: 120, wickets: 8, overs: 20.0),
    matchType: 'T20',
    oversPerSide: 20,
    ground: ground,
    location: location,
    scheduledDate: DateTime(2027, 1, 2),
    status: status,
    currentInnings: 2,
    currentBattingTeam: 'team2',
    bowlingTeam: 'team1',
    currentOver: 20,
    currentBall: 0,
    ballByBall: const [],
    createdBy: 'scorer_1',
    createdAt: DateTime(2027, 1, 2),
    updatedAt: DateTime(2027, 1, 2),
    result: status == 'completed'
        ? MatchResult(winner: team1Name, margin: '22 runs', manOfMatch: '')
        : null,
  );
}

Future<void> _pumpScreen(WidgetTester tester, Widget child) async {
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    LayoutBuilder(
      builder: (context, constraints) {
        final maxW = constraints.maxWidth > 0 ? constraints.maxWidth : 412.0;
        final maxH = constraints.maxHeight > 0 ? constraints.maxHeight : 915.0;
        return ScreenUtilInit(
          designSize: maxW > 600 ? Size(maxW, maxH) : const Size(390, 844),
          minTextAdapt: true,
          splitScreenMode: true,
          builder: (_, _) => MaterialApp(
            theme: AppTheme.lightTheme,
            home: child,
          ),
        );
      },
    ),
  );
  await tester.pump();
}

void main() {
  test('resolveMatchDistrict extracts district from location and ground fallback', () {
    expect(
      resolveMatchDistrict(
        _makeMatch(
          id: 'm1',
          team1Name: 'A',
          team2Name: 'B',
          location: 'Gachibowli, Hyderabad, Telangana',
        ),
      ),
      'Hyderabad',
    );
    expect(
      resolveMatchDistrict(
        _makeMatch(
          id: 'm2',
          team1Name: 'A',
          team2Name: 'B',
          location: 'Karimnagar, Telangana, India',
        ),
      ),
      'Karimnagar',
    );
    expect(
      resolveMatchDistrict(
        _makeMatch(
          id: 'm3',
          team1Name: 'A',
          team2Name: 'B',
          location: '',
          ground: 'Warangal Stadium, Warangal',
        ),
      ),
      'Warangal',
    );
    expect(
      resolveMatchDistrict(
        _makeMatch(
          id: 'm4',
          team1Name: 'A',
          team2Name: 'B',
          location: '',
          ground: 'Village Ground',
        ),
      ),
      kOtherDistrictLabel,
    );
    expect(
      resolveMatchDistrict(
        _makeMatch(
          id: 'm5',
          team1Name: 'A',
          team2Name: 'B',
          location: '',
          ground: '',
        ),
      ),
      kOtherDistrictLabel,
    );
  });

  test('groupMatchesByDistrict puts preferred district first, sorts by count, and places Other Districts last', () {
    final matches = [
      _makeMatch(id: '1', team1Name: 'A', team2Name: 'B', location: 'Karimnagar'),
      _makeMatch(id: '2', team1Name: 'C', team2Name: 'D', location: 'Hyderabad, Telangana'),
      _makeMatch(id: '3', team1Name: 'E', team2Name: 'F', location: 'Gachibowli, hyderabad'),
      _makeMatch(id: '4', team1Name: 'G', team2Name: 'H', location: ''),
      _makeMatch(id: '5', team1Name: 'I', team2Name: 'J', location: 'Warangal'),
    ];

    final groups = groupMatchesByDistrict(matches, preferredDistrict: 'Warangal');

    expect(groups.map((g) => g.district).toList(), [
      'Warangal',
      'Hyderabad',
      'Karimnagar',
      kOtherDistrictLabel,
    ]);
    expect(groups.first.isUserDistrict, isTrue);
    expect(groups[1].matches, hasLength(2));
  });

  testWidgets('DistrictMatchesScreen groups matches by district, supports chip filtering and search', (tester) async {
    final matches = [
      _makeMatch(
        id: 'm_hyd_1',
        team1Name: 'Deccan Royals',
        team2Name: 'Banjara XI',
        location: 'Hyderabad, Telangana',
      ),
      _makeMatch(
        id: 'm_wgl_1',
        team1Name: 'Warangal Warriors',
        team2Name: 'Kakatiya Kings',
        location: 'Warangal, Telangana',
      ),
    ];

    await _pumpScreen(
      tester,
      DistrictMatchesScreen(
        isLive: false,
        preferredDistrictOverride: 'Warangal',
        matchesStreamOverride: Stream.value(matches),
        refreshFetcherOverride: () async => matches,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Past Matches'), findsOneWidget);
    expect(find.text('District-wise matches'), findsOneWidget);
    expect(find.text('YOUR DISTRICT'), findsOneWidget);
    expect(find.text('All (2)'), findsOneWidget);
    expect(find.text('Warangal (1)'), findsOneWidget);
    expect(find.text('Hyderabad (1)'), findsOneWidget);
    expect(find.text('Warangal Warriors'), findsOneWidget);
    expect(find.text('Deccan Royals'), findsOneWidget);

    // Filter by Hyderabad chip
    await tester.ensureVisible(find.text('Hyderabad (1)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hyderabad (1)'));
    await tester.pumpAndSettle();

    expect(find.text('Deccan Royals'), findsOneWidget);
    expect(find.text('Warangal Warriors'), findsNothing);

    // Clear back to All and test search box
    await tester.ensureVisible(find.text('All (2)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('All (2)'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Kakatiya');
    await tester.pumpAndSettle();

    expect(find.text('Warangal Warriors'), findsOneWidget);
    expect(find.text('Deccan Royals'), findsNothing);
  });
}
