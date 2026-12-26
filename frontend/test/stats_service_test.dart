import 'package:flutter_test/flutter_test.dart';
import 'package:scorepatner/data/models/match_model.dart';
import 'package:scorepatner/data/models/user_model.dart';
import 'package:scorepatner/data/services/api_service.dart';
import 'package:scorepatner/data/services/firebase_data_service.dart';
import 'package:scorepatner/data/services/match_stats_calculator.dart';
import 'package:scorepatner/data/services/stats_service.dart';

MatchModel _sampleMatch() {
  final now = DateTime(2026, 12, 13);
  return MatchModel(
    id: 'match-1',
    matchName: 'Alpha vs Beta',
    team1Id: 'team1',
    team2Id: 'team2',
    team1Name: 'Alpha',
    team2Name: 'Beta',
    ground: 'Local Ground',
    location: 'Pune',
    matchType: 'tennis_ball',
    matchFormat: 'T20',
    oversPerSide: 20,
    scheduledDate: now,
    tossWinnerId: 'team1',
    tossDecision: 'bat',
    status: 'completed',
    currentInnings: 2,
    currentBattingTeam: 'team2',
    bowlingTeam: 'team1',
    currentOver: 0,
    currentBall: 0,
    team1Score: TeamScore(
      runs: 150,
      wickets: 4,
      overs: 20.0,
      batters: [
        BatterStats(playerId: 'p_t1_guest', playerName: 'Guest Batter', runs: 32, balls: 20, fours: 3, sixes: 1),
        BatterStats(playerId: 'uid_alpha', playerName: 'Alpha Star', runs: 75, balls: 40, fours: 6, sixes: 4),
      ],
      bowlers: [
        BowlerStats(playerId: 'uid_alpha', playerName: 'Alpha Star', overs: 4, balls: 0, maidens: 0, runs: 22, wickets: 2),
      ],
    ),
    team2Score: TeamScore(
      runs: 130,
      wickets: 8,
      overs: 20.0,
      batters: [
        BatterStats(playerId: 'uid_beta', playerName: 'Beta Bat', runs: 45, balls: 30, fours: 4, sixes: 2, isOut: true),
      ],
      bowlers: [
        BowlerStats(playerId: 'p_t2_bowler', playerName: 'T2 Bowler', overs: 3, balls: 2, maidens: 0, runs: 28, wickets: 1),
      ],
    ),
    ballByBall: [
      BallEvent(
        ballNumber: 1,
        overNumber: 1,
        battingTeam: 'team2',
        bowlerId: 'uid_alpha',
        bowlerName: 'Alpha Star',
        batsmanId: 'uid_beta',
        batsmanName: 'Beta Bat',
        runs: 0,
        wicket: Wicket(type: 'caught', playerId: 'uid_beta', fielderId: 'p_t1_guest'),
        commentary: 'Caught!',
        timestamp: now,
      ),
      BallEvent(
        ballNumber: 2,
        overNumber: 2,
        battingTeam: 'team2',
        bowlerId: 'uid_alpha',
        bowlerName: 'Alpha Star',
        batsmanId: 'uid_beta',
        batsmanName: 'Beta Bat',
        runs: 0,
        wicket: Wicket(type: 'stumped', playerId: 'uid_beta', fielderId: 'uid_alpha'),
        commentary: 'Stumped!',
        timestamp: now,
      ),
    ],
    createdBy: 'uid_alpha',
    createdAt: now,
    updatedAt: now,
    winnerTeamId: 'team1',
    result: MatchResult(
      winner: 'Alpha',
      margin: '20 runs',
      manOfMatch: 'Alpha Star',
    ),
  );
}

void main() {
  group('PlayerStats and UserModel.combinedStats', () {
    test('PlayerStats.fromMap supports legacy totalBalls* fields', () {
      final stats = PlayerStats.fromMap({
        'matches': 3,
        'runs': 120,
        'totalBallsBatted': 80,
        'wickets': 4,
        'totalBallsBowled': 72,
        'totalRunsConceded': 60,
        'strikeRate': 150,
        'economy': 5,
        'catches': 3,
        'runOuts': 1,
        'stumpings': 2,
      });

      expect(stats.matches, 3);
      expect(stats.balls, 80);
      expect(stats.ballsBowled, 72);
      expect(stats.runsConceded, 60);
      expect(stats.strikeRate, 150.0);
      expect(stats.economy, 5.0);
      expect(stats.catches, 3);
      expect(stats.runOuts, 1);
      expect(stats.stumpings, 2);
    });

    test('UserModel.combinedStats sums Tennis + Leather formats and picks better bestBowling', () {
      final now = DateTime(2026, 12, 13);
      final user = UserModel(
        uid: 'u1',
        phoneNumber: '+919999999999',
        name: 'Player One',
        role: 'All-Rounder',
        battingStyle: 'Right-Handed',
        bowlingStyle: 'Right-arm Fast',
        age: 24,
        location: 'Pune',
        profileImageUrl: '',
        instagramUrl: '',
        isVerified: true,
        createdAt: now,
        lastActiveAt: now,
        tennisBallStats: PlayerStats(
          matches: 4,
          runs: 120,
          balls: 60,
          wickets: 5,
          ballsBowled: 48,
          runsConceded: 40,
          strikeRate: 200.0,
          economy: 5.0,
          bestScore: 55,
          bestBowling: '3/18',
          manOfMatches: 1,
          tournamentWins: 0,
          catches: 4,
          runOuts: 1,
        ),
        leatherBallStats: PlayerStats(
          matches: 2,
          runs: 60,
          balls: 60,
          wickets: 4,
          ballsBowled: 72,
          runsConceded: 44,
          strikeRate: 100.0,
          economy: 3.67,
          bestScore: 48,
          bestBowling: '3/12',
          manOfMatches: 1,
          tournamentWins: 1,
          catches: 2,
          stumpings: 1,
        ),
      );

      final combined = user.combinedStats;
      expect(combined.matches, 6);
      expect(combined.runs, 180);
      expect(combined.balls, 120);
      expect(combined.strikeRate, closeTo(150.0, 0.01));
      expect(combined.wickets, 9);
      expect(combined.ballsBowled, 120);
      expect(combined.runsConceded, 84);
      expect(combined.economy, closeTo(4.2, 0.01));
      expect(combined.bestScore, 55);
      expect(combined.bestBowling, '3/12');
      expect(combined.manOfMatches, 2);
      expect(combined.tournamentWins, 1);
      expect(combined.catches, 6);
      expect(combined.runOuts, 1);
      expect(combined.stumpings, 1);
    });
  });

  group('StatsService and MatchStatsCalculator', () {
    test('buildCompleteMatchPayload and processMatchCompletion delegate to API and survive errors', () async {
      final match = _sampleMatch();
      final payload = StatsService.buildCompleteMatchPayload(match, recalculate: true);
      expect(payload['winnerId'], 'team1');
      expect(payload['winnerName'], 'Alpha');
      expect(payload['margin'], '20 runs');
      expect(payload['manOfMatch'], 'Alpha Star');
      expect(payload['recalculate'], isTrue);

      String? capturedId;
      Map<String, dynamic>? capturedPayload;
      final service = StatsService();
      final ok = await service.processMatchCompletion(
        match,
        recalculate: true,
        completeMatchApi: (matchId, p) async {
          capturedId = matchId;
          capturedPayload = p;
          return {
            'updatedPlayerIds': ['uid_alpha', 'uid_beta'],
          };
        },
      );
      expect(ok, isTrue);
      expect(capturedId, 'match-1');
      expect(capturedPayload?['recalculate'], isTrue);

      // Should return false cleanly without throwing during scoring
      final failedOk = await service.processMatchCompletion(
        match,
        completeMatchApi: (_, _) async => throw Exception('offline'),
      );
      expect(failedOk, isFalse);
    });

    test('MatchStatsCalculator includes Team 1 p_ players and aggregates fielding stats', () {
      final match = _sampleMatch();
      final perfs = MatchStatsCalculator.calculateAllPerformances(match);

      final pGuest = perfs.firstWhere((p) => p.playerId == 'p_t1_guest');
      expect(pGuest.runsScored, 32);
      expect(pGuest.catches, 1);
      expect(pGuest.isWinner, isTrue);

      final alpha = perfs.firstWhere((p) => p.playerId == 'uid_alpha');
      expect(alpha.runsScored, 75);
      expect(alpha.isFifty, isTrue);
      expect(alpha.wickets, 2);
      expect(alpha.stumpings, 1);
      expect(alpha.isManOfMatch, isTrue);
      expect(alpha.isWinner, isTrue);
    });

    test('executeMatchDeletion deletes via backend first and aborts on non-404 error', () async {
      final match = _sampleMatch().copyWith(tournamentId: 'tour-1');
      final events = <String>[];

      final deleted = await FirebaseDataService.executeMatchDeletion(
        match,
        deleteOnBackend: (id) async => events.add('backend:$id'),
        recalculateTeam: (teamId) async => events.add('team:$teamId'),
        updateStandings: (tid) async => events.add('standings:$tid'),
        cleanupStorage: (id) async => events.add('storage:$id'),
      );

      expect(deleted, isTrue);
      expect(events, [
        'backend:match-1',
        'team:team1',
        'team:team2',
        'standings:tour-1',
        'storage:match-1',
      ]);

      final abortedEvents = <String>[];
      final aborted = await FirebaseDataService.executeMatchDeletion(
        match,
        deleteOnBackend: (_) async => throw ApiException('Forbidden', statusCode: 403),
        recalculateTeam: (teamId) async => abortedEvents.add('team:$teamId'),
        updateStandings: (tid) async => abortedEvents.add('standings:$tid'),
        cleanupStorage: (id) async => abortedEvents.add('storage:$id'),
      );

      expect(aborted, isFalse);
      expect(abortedEvents, isEmpty);

      final staleCleaned = await FirebaseDataService.executeMatchDeletion(
        match,
        deleteOnBackend: (_) async => throw ApiException('Match not found', statusCode: 404),
        recalculateTeam: (teamId) async {},
        updateStandings: (tid) async {},
        cleanupStorage: (id) async {},
      );
      expect(staleCleaned, isTrue);
    });

    test('MatchStatsCalculator merges mismatched bat/bowl IDs per team and assigns MoM strictly to winning all-rounder', () {
      final now = DateTime(2026, 6, 1);
      final match = MatchModel(
        id: 'm-calc-mom',
        matchName: 'RCB vs srirangapur',
        team1Id: 'rcb',
        team2Id: 'sr',
        team1Name: 'Royal Challengers Bangalore',
        team2Name: 'srirangapur',
        ground: 'Ground',
        location: 'City',
        matchType: 'tennis_ball',
        matchFormat: 'T20',
        oversPerSide: 20,
        scheduledDate: now,
        status: 'completed',
        currentInnings: 2,
        currentBattingTeam: 'team2',
        bowlingTeam: 'team1',
        currentOver: 20,
        currentBall: 0,
        winnerTeamId: 'sr',
        result: MatchResult(winner: 'srirangapur', margin: '10 wickets', manOfMatch: 'Dasari Vinay'),
        team1Score: TeamScore(
          runs: 207,
          wickets: 7,
          overs: 20.0,
          batters: [
            BatterStats(playerId: 'uid_rcb_vinay', playerName: 'Dasari Vinay', runs: 43, balls: 28, isOut: true),
          ],
          bowlers: [
            BowlerStats(playerId: 'uid_rcb_vinay', playerName: 'Dasari Vinay', overs: 4, balls: 5, runs: 57, wickets: 0),
          ],
        ),
        team2Score: TeamScore(
          runs: 212,
          wickets: 0,
          overs: 20.0,
          batters: [
            BatterStats(playerId: 'uid_sr_vinay', playerName: 'Dasari Vinay', runs: 111, balls: 59, fours: 2, sixes: 5),
            BatterStats(playerId: 'uid_tharun', playerName: 'Tharun kumar', runs: 92, balls: 60),
          ],
          bowlers: [
            BowlerStats(playerId: 'temp_bowl_tharun', playerName: 'Tharun kumar (C)', overs: 4, balls: 0, runs: 66, wickets: 3),
          ],
        ),
        ballByBall: [
          BallEvent(
            overNumber: 1,
            ballNumber: 1,
            battingTeam: 'rcb',
            bowlerId: 'temp_bowl_tharun',
            bowlerName: 'Tharun kumar (C)',
            batsmanId: 'b1',
            batsmanName: 'B1',
            runs: 0,
            wicket: Wicket(type: 'caught', playerId: 'b1', fielderId: 'uid_tharun', fielderName: 'Tharun kumar'),
            commentary: '',
            timestamp: now,
          ),
        ],
        createdBy: 'u1',
        createdAt: now,
        updatedAt: now,
      );

      final perfs = MatchStatsCalculator.calculateAllPerformances(match);
      final tharunPerfs = perfs.where((p) => p.playerId == 'uid_tharun' || p.playerName.startsWith('Tharun')).toList();
      expect(tharunPerfs.length, 1);
      final tharun = tharunPerfs.first;
      expect(tharun.runsScored, 92);
      expect(tharun.wickets, 3);
      expect(tharun.catches, 1);
      expect(tharun.isWinner, isTrue);
      expect(tharun.isManOfMatch, isTrue);

      final srVinay = perfs.firstWhere((p) => p.playerId == 'uid_sr_vinay');
      final rcbVinay = perfs.firstWhere((p) => p.playerId == 'uid_rcb_vinay');
      expect(srVinay.isManOfMatch, isFalse);
      expect(srVinay.isWinner, isTrue);
      expect(rcbVinay.isManOfMatch, isFalse);
      expect(rcbVinay.isWinner, isFalse);
    });
  });
}
