import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scorepatner/data/models/match_model.dart';
import 'package:scorepatner/data/models/match_summary_poster_data.dart';
import 'package:scorepatner/presentation/screens/matches/tabs/live_tab.dart';
import 'package:scorepatner/presentation/widgets/mvp_calculator_widget.dart';

MatchModel _buildCombinedAllRounderMatch({String manOfMatch = 'Dasari Vinay'}) {
  final now = DateTime(2026, 6, 1, 15, 0);
  return MatchModel(
    id: 'm_dup',
    matchName: 'ROYAL CHALLENGERS BANGALORE vs SRIRANGAPUR',
    team1Id: 'rcb_id',
    team2Id: 'sr_id',
    team1Name: 'Royal Challengers Bangalore',
    team2Name: 'srirangapur',
    ground: 'Central Ground',
    location: 'India',
    matchType: 'T20',
    oversPerSide: 20,
    scheduledDate: now,
    status: 'completed',
    currentInnings: 2,
    currentBattingTeam: 'team2',
    bowlingTeam: 'team1',
    currentOver: 20,
    currentBall: 0,
    target: 208,
    winnerTeamId: 'sr_id',
    winningMarginField: '10 wickets',
    result: MatchResult(
      winner: 'srirangapur',
      margin: '10 wickets',
      manOfMatch: manOfMatch,
    ),
    team1Score: TeamScore(
      runs: 207,
      wickets: 7,
      overs: 20.0,
      batters: [
        BatterStats(
          playerId: 'shared_uid_vinay',
          playerName: 'Dasari Vinay',
          runs: 43,
          balls: 28,
          isOut: true,
        ),
      ],
      // team1Score.bowlers belong to Team 1 (RCB) — bowled while srirangapur batted.
      bowlers: [
        BowlerStats(
          playerId: 'shared_uid_vinay',
          playerName: 'Dasari Vinay',
          overs: 4,
          balls: 5,
          runs: 57,
          wickets: 0,
        ),
      ],
    ),
    team2Score: TeamScore(
      runs: 212,
      wickets: 0,
      overs: 20.0,
      batters: [
        BatterStats(
          playerId: 'shared_uid_vinay',
          playerName: 'Dasari Vinay',
          runs: 111,
          balls: 59,
          fours: 2,
          sixes: 5,
          isOut: false,
          isPlaying: true,
        ),
        BatterStats(
          playerId: 'uid_bat_tharun',
          playerName: 'Tharun kumar',
          runs: 92,
          balls: 60,
          isOut: false,
          isPlaying: true,
        ),
      ],
      // team2Score.bowlers belong to Team 2 (srirangapur) — bowled while RCB batted.
      // Different temp playerId + (C) suffix verifies same-team bat+bowl merge.
      bowlers: [
        BowlerStats(
          playerId: 'temp_bowl_tharun',
          playerName: 'Tharun kumar (C)',
          overs: 4,
          balls: 0,
          runs: 66,
          wickets: 3,
        ),
      ],
    ),
    ballByBall: [
      BallEvent(
        overNumber: 1,
        ballNumber: 1,
        battingTeam: 'rcb_id',
        bowlerId: 'temp_bowl_tharun',
        bowlerName: 'Tharun kumar',
        batsmanId: 'b1',
        batsmanName: 'Batter 1',
        runs: 0,
        wicket: Wicket(
          type: 'caught',
          playerId: 'b1',
          fielderId: 'uid_bat_tharun',
          fielderName: 'Tharun kumar',
        ),
        commentary: '',
        timestamp: now,
      ),
      BallEvent(
        overNumber: 2,
        ballNumber: 2,
        battingTeam: 'rcb_id',
        bowlerId: 'other_bowler',
        bowlerName: 'Other',
        batsmanId: 'b2',
        batsmanName: 'Batter 2',
        runs: 0,
        wicket: Wicket(
          type: 'caught',
          playerId: 'b2',
          fielderId: 'uid_bat_tharun',
          fielderName: 'Tharun kumar',
        ),
        commentary: '',
        timestamp: now,
      ),
      BallEvent(
        overNumber: 3,
        ballNumber: 3,
        battingTeam: 'rcb_id',
        bowlerId: 'other_bowler',
        bowlerName: 'Other',
        batsmanId: 'b3',
        batsmanName: 'Batter 3',
        runs: 0,
        wicket: Wicket(
          type: 'run out',
          playerId: 'b3',
          fielderId: 'temp_field_tharun',
          fielderName: 'Tharun kumar',
        ),
        commentary: '',
        timestamp: now,
      ),
    ],
    createdBy: 'u1',
    createdAt: now,
    updatedAt: now,
  );
}

void main() {
  test('merges bat + bowl + field on same team even across mismatched IDs and compares combined MVP for MoM', () {
    final m = _buildCombinedAllRounderMatch(manOfMatch: 'Dasari Vinay');

    // 1. calculateMvpRatings must merge Tharun kumar into ONE single entry (92 + 3*20 + 2*2 + 1*5 = 161 pts)
    final ratings = calculateMvpRatings(m);
    final tharunEntries = ratings.where((e) => e.playerName == 'Tharun kumar').toList();
    expect(tharunEntries.length, 1);

    final tharun = tharunEntries.first;
    expect(tharun.teamName, 'srirangapur');
    expect(tharun.runs, 92);
    expect(tharun.wickets, 3);
    expect(tharun.catches, 2);
    expect(tharun.runOuts, 1);
    expect(tharun.mvpPoints, 161.0);
    expect(tharun.isManOfMatch, isTrue);

    // 2. Duplicate player Dasari Vinay across RCB & srirangapur stays separate and loses MoM (111 < 161).
    final srVinay = ratings.firstWhere(
      (e) => e.playerName == 'Dasari Vinay' && e.teamName == 'srirangapur',
    );
    final rcbVinay = ratings.firstWhere(
      (e) => e.playerName == 'Dasari Vinay' && e.teamName == 'Royal Challengers Bangalore',
    );
    expect(srVinay.mvpPoints, 111.0);
    expect(srVinay.isManOfMatch, isFalse);
    expect(rcbVinay.runs, 43);
    expect(rcbVinay.runsConceded, 57);
    expect(rcbVinay.isManOfMatch, isFalse);

    // 3. resolvePlayerOfTheMatch, MvpRatingCard, and Poster all agree on Tharun kumar (161 pts).
    final pom = resolvePlayerOfTheMatch(m);
    expect(pom?.playerName, 'Tharun kumar');
    expect(pom?.teamName, 'srirangapur');
    expect(pom?.runs, 92);
    expect(pom?.wickets, 3);

    final poster = MatchSummaryPosterData.fromMatch(m);
    expect(poster.manOfMatchName, 'Tharun kumar');
    expect(poster.manOfMatchTeam, 'srirangapur');
    expect(poster.manOfMatchBatting?.runs, 92);
    expect(poster.manOfMatchBowling?.wickets, 3);
  });

  testWidgets('LiveTab and MvpRatingCard agree on combined all-rounder MoM without duplicate player rows', (tester) async {
    final m = _buildCombinedAllRounderMatch(manOfMatch: 'Dasari Vinay');
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(393, 852),
        minTextAdapt: true,
        builder: (_, _) => MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: [
                  SizedBox(height: 550, child: LiveTab(match: m)),
                  MvpRatingCard(match: m),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    // Only one Tharun kumar entry in MVP card + combined 161 points, and LiveTab POM + Top Bowler agree
    expect(find.text('PLAYER OF THE MATCH'), findsOneWidget);
    expect(find.text('TOP BOWLER'), findsOneWidget);
    expect(find.text('MVP STARS'), findsOneWidget);
    expect(find.text('92*(60)'), findsWidgets);
    expect(find.text('3/66 (4.0)'), findsOneWidget);
    expect(find.text('2 ct • 1 ro'), findsOneWidget);
    expect(find.text('161'), findsOneWidget);
    expect(find.text('92* (60)'), findsOneWidget);
    expect(find.text('3/66 (4.0 ov)'), findsOneWidget);
    expect(find.text('43 (28)'), findsNothing);
    expect(find.text('MOM'), findsOneWidget);
    // LiveTab TOP BOWLER + POM both attribute Tharun kumar to srirangapur (not RCB)
    expect(find.text('Tharun kumar (C)'), findsOneWidget);
    expect(find.text('Tharun kumar'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
