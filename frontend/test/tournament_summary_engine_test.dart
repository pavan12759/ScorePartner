import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scorepatner/data/models/match_model.dart';
import 'package:scorepatner/data/models/team_model.dart';
import 'package:scorepatner/data/services/tournament_summary_engine.dart';
import 'package:scorepatner/presentation/widgets/tournament/tournament_summary_sheet.dart';

MatchModel _makeMatch({
  required String id,
  required String tournamentId,
  required String status,
  required String team1Id,
  required String team1Name,
  required String team2Id,
  required String team2Name,
  String? winnerTeamId,
  String? winnerTeam,
  List<BatterStats> t1Batters = const [],
  List<BowlerStats> t1Bowlers = const [],
  List<BatterStats> t2Batters = const [],
  List<BowlerStats> t2Bowlers = const [],
}) {
  return MatchModel(
    id: id,
    matchName: '$team1Name vs $team2Name',
    tournamentId: tournamentId,
    team1Id: team1Id,
    team1Name: team1Name,
    team2Id: team2Id,
    team2Name: team2Name,
    team1Score: TeamScore(
      runs: t1Batters.fold(0, (s, b) => s + b.runs),
      wickets: t2Bowlers.fold(0, (s, b) => s + b.wickets),
      overs: 10.0,
      batters: t1Batters,
      bowlers: t1Bowlers,
    ),
    team2Score: TeamScore(
      runs: t2Batters.fold(0, (s, b) => s + b.runs),
      wickets: t1Bowlers.fold(0, (s, b) => s + b.wickets),
      overs: 10.0,
      batters: t2Batters,
      bowlers: t2Bowlers,
    ),
    matchType: 'T10',
    oversPerSide: 10,
    ground: 'Main Ground',
    location: 'Hyderabad',
    scheduledDate: DateTime(2026, 12, 20),
    status: status,
    currentInnings: 2,
    currentBattingTeam: 'team2',
    bowlingTeam: 'team1',
    currentOver: 10,
    currentBall: 0,
    ballByBall: const [],
    createdBy: 'org1',
    createdAt: DateTime(2026, 12, 20),
    updatedAt: DateTime(2026, 12, 20),
    winnerTeamId: winnerTeamId,
    result: winnerTeam != null
        ? MatchResult(winner: winnerTeam, margin: '10 runs', manOfMatch: '')
        : null,
  );
}

TournamentModel _makeTournament({
  String id = 'tour_1',
  String status = 'ongoing',
  List<TournamentFixture> fixtures = const [],
}) {
  return TournamentModel(
    id: id,
    name: 'ScorePartner Cup',
    organizerId: 'org1',
    organizerName: 'Organizer',
    location: 'Hyderabad',
    startDate: DateTime(2026, 12, 10),
    endDate: DateTime(2026, 12, 25),
    registeredTeamIds: const ['t1', 't2'],
    status: status,
    fixtures: fixtures,
  );
}

void main() {
  test('isFinalMatchCompleted detects Final fixture completion and blocks ongoing finals', () {
    final ongoing = _makeTournament(
      fixtures: const [
        TournamentFixture(
          id: 'f1',
          matchId: 'm_sf',
          team1Id: 't1',
          team1Name: 'Alpha',
          team2Id: 't2',
          team2Name: 'Beta',
          round: 'Semi-Final',
          status: 'completed',
        ),
        TournamentFixture(
          id: 'f2',
          matchId: 'm_final',
          team1Id: 't1',
          team1Name: 'Alpha',
          team2Id: 't3',
          team2Name: 'Gamma',
          round: 'Final',
          status: 'scheduled',
        ),
      ],
    );
    expect(TournamentSummaryEngine.isFinalMatchCompleted(ongoing, const []), isFalse);

    // Completing Final in match document alone should unlock summary sheet.
    final finalMatchCompleted = _makeMatch(
      id: 'm_final',
      tournamentId: 'tour_1',
      status: 'completed',
      team1Id: 't1',
      team1Name: 'Alpha',
      team2Id: 't3',
      team2Name: 'Gamma',
      winnerTeamId: 't1',
    );
    expect(
      TournamentSummaryEngine.isFinalMatchCompleted(ongoing, [finalMatchCompleted]),
      isTrue,
    );
  });

  test('computes accurate MVP, top 5, best SR, economy, sixes, fours, bowler teams, and ties', () {
    final match1 = _makeMatch(
      id: 'm1',
      tournamentId: 'tour_1',
      status: 'completed',
      team1Id: 't1',
      team1Name: 'Alpha XI',
      team2Id: 't2',
      team2Name: 'Beta XI',
      winnerTeamId: 't1',
      winnerTeam: 'Alpha XI',
      t1Batters: [
        BatterStats(playerId: 'a1', playerName: 'Aarav', runs: 50, balls: 25, fours: 4, sixes: 3), // SR 200.0
        BatterStats(playerId: 'a2', playerName: 'Bharat', runs: 50, balls: 25, fours: 4, sixes: 3), // tied w/ Aarav!
        BatterStats(playerId: 'a3', playerName: 'Chetan', runs: 30, balls: 20, fours: 2, sixes: 1),
        BatterStats(playerId: 'a4', playerName: 'Deep', runs: 20, balls: 20, fours: 2, sixes: 0),
        BatterStats(playerId: 'a5', playerName: 'Eshan', runs: 15, balls: 15, fours: 1, sixes: 0),
        BatterStats(playerId: 'a6', playerName: 'Farhan', runs: 15, balls: 12, fours: 1, sixes: 0), // tied for 5th runs!
      ],
      // team1Score.bowlers MUST be assigned to Alpha XI (team1), NOT Beta XI.
      t1Bowlers: [
        BowlerStats(playerId: 'ab1', playerName: 'Gopal', overs: 2, balls: 0, runs: 8, wickets: 3), // econ 4.00
        BowlerStats(playerId: 'ab2', playerName: 'Hari', overs: 2, balls: 0, runs: 8, wickets: 3), // tied econ & wkts
        BowlerStats(playerId: 'ab3', playerName: 'Imran', overs: 2, balls: 0, runs: 12, wickets: 2),
      ],
      t2Batters: [
        BatterStats(playerId: 'b1', playerName: 'Jay', runs: 10, balls: 2, fours: 1, sixes: 1), // SR 500 but < 10 balls
      ],
      // team2Score.bowlers MUST be assigned to Beta XI (team2).
      t2Bowlers: [
        BowlerStats(playerId: 'bb1', playerName: 'Karan', overs: 2, balls: 0, runs: 16, wickets: 2), // econ 8.00
        BowlerStats(playerId: 'bb2', playerName: 'Lalit', overs: 2, balls: 0, runs: 20, wickets: 1), // econ 10.00
        BowlerStats(playerId: 'bb3', playerName: 'Mohit', overs: 2, balls: 0, runs: 20, wickets: 1), // tied 5th econ
      ],
    );

    final tournament = _makeTournament(
      fixtures: const [
        TournamentFixture(
          id: 'fin',
          matchId: 'm1',
          team1Id: 't1',
          team1Name: 'Alpha XI',
          team2Id: 't2',
          team2Name: 'Beta XI',
          round: 'Final',
          status: 'completed',
          winnerId: 't1',
        ),
      ],
    );

    final summary = TournamentSummaryEngine.compute(
      tournament: tournament,
      matches: [match1, match1], // duplicate must be ignored
    );

    // Champion / Runner-up
    expect(summary.championTeamName, 'Alpha XI');
    expect(summary.runnerUpTeamName, 'Beta XI');
    expect(summary.completedMatchCount, 1);

    // Co-MVP tie: Aarav & Bharat (50 + 0 + 18 + 16 = 84) vs Gopal & Hari (75)
    expect(summary.mvps.map((p) => p.playerName), ['Aarav', 'Bharat']);
    expect(summary.mvps.first.mvpPoints, 84);
    expect(summary.mvps.first.teamName, 'Alpha XI');

    // Top 5 batsmen includes Eshan & Farhan tied at T5 (15 runs each)
    expect(summary.topBatsmen.length, 6);
    expect(summary.topBatsmen[0].rankLabel, 'T1');
    expect(summary.topBatsmen[1].rankLabel, 'T1');
    expect(summary.topBatsmen[2].rankLabel, '3');
    expect(summary.topBatsmen[4].rankLabel, 'T5');
    expect(summary.topBatsmen[5].rankLabel, 'T5');

    // Best Strike Rate excludes Jay (only 2 balls faced; min 10 applies)
    expect(summary.minBallsForStrikeRate, 10);
    expect(summary.bestStrikeRateLeaders.map((p) => p.playerName), ['Aarav', 'Bharat']);
    expect(summary.bestStrikeRateLeaders.first.strikeRate, closeTo(200.0, 0.01));

    // Bowler team names must be mapped accurately (team1Score.bowlers -> Alpha XI)
    expect(summary.topBowlers.first.player.teamName, 'Alpha XI');
    expect(summary.topBowlers[0].rankLabel, 'T1');
    expect(summary.topBowlers[1].rankLabel, 'T1');
    expect(summary.topBowlers[0].player.wickets, 3);
    final karanEntry = summary.topBowlers.firstWhere((e) => e.player.playerName == 'Karan');
    expect(karanEntry.player.teamName, 'Beta XI');

    // Economy includes tied 5th bowlers (Lalit & Mohit at 10.00)
    expect(summary.minBallsForEconomy, 12);
    expect(summary.topEconomyBowlers.length, 6);
    expect(summary.topEconomyBowlers[0].rankLabel, 'T1');
    expect(summary.topEconomyBowlers[4].rankLabel, 'T5');
    expect(summary.topEconomyBowlers[5].rankLabel, 'T5');

    // Most sixes & fours handle ties properly
    expect(summary.mostSixesLeaders.map((p) => p.playerName), ['Aarav', 'Bharat']);
    expect(summary.mostFoursLeaders.map((p) => p.playerName), ['Aarav', 'Bharat']);
  });

  testWidgets('TournamentSummarySheetCard renders MVP, all 7 stat sections, and tie badges without overflow', (
    tester,
  ) async {
    final summary = TournamentSummaryData(
      tournamentId: 'tour_1',
      tournamentName: 'ScorePartner Premier League',
      location: 'Hyderabad',
      completedMatchCount: 6,
      championTeamName: 'Alpha XI',
      runnerUpTeamName: 'Beta XI',
      mvps: const [
        TournamentPlayerAggregate(
          playerKey: 'a1',
          playerId: 'a1',
          playerName: 'Aarav',
          teamId: 't1',
          teamName: 'Alpha XI',
          runs: 120,
          ballsFaced: 60,
          fours: 10,
          sixes: 6,
          wickets: 4,
          ballsBowled: 24,
          runsConceded: 20,
        ),
        TournamentPlayerAggregate(
          playerKey: 'b1',
          playerId: 'b1',
          playerName: 'Bharat',
          teamId: 't2',
          teamName: 'Beta XI',
          runs: 120,
          ballsFaced: 60,
          fours: 10,
          sixes: 6,
          wickets: 4,
          ballsBowled: 24,
          runsConceded: 20,
        ),
      ],
      topBatsmen: const [],
      topBowlers: const [],
      bestStrikeRateLeaders: const [],
      minBallsForStrikeRate: 10,
      topEconomyBowlers: const [],
      minBallsForEconomy: 12,
      mostSixesLeaders: const [],
      mostFoursLeaders: const [],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Center(
              child: TournamentSummarySheetCard(summary: summary),
            ),
          ),
        ),
      ),
    );

    expect(find.text('TOURNAMENT CO-MVP (TIE)'), findsOneWidget);
    expect(find.text('Aarav'), findsOneWidget);
    expect(find.text('Alpha XI'), findsOneWidget);
    expect(find.text('Bharat'), findsOneWidget);
    expect(find.text('Beta XI'), findsOneWidget);
    expect(find.text('BEST STRIKE RATE'), findsOneWidget);
    expect(find.text('MOST SIXES'), findsOneWidget);
    expect(find.text('MOST FOURS'), findsOneWidget);
    expect(find.text('TOP 5 BATSMEN • RUNS'), findsOneWidget);
    expect(find.text('TOP 5 BOWLERS • WICKETS'), findsOneWidget);
    expect(find.textContaining('TOP 5 BOWLERS • ECONOMY'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
