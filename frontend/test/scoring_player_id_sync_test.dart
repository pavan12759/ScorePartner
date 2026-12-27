import 'package:flutter_test/flutter_test.dart';
import 'package:scorepatner/data/models/match_model.dart';
import 'package:scorepatner/presentation/providers/scoring_provider.dart';

MatchModel _sampleMatch({
  required List<BatterStats> batters,
  required List<BowlerStats> bowlers,
  String currentStrikerId = '',
  String currentNonStrikerId = '',
  String currentBowlerId = '',
}) {
  final now = DateTime(2026, 12, 27);
  return MatchModel(
    id: 'match_sync_1',
    matchName: 'Alpha vs Beta',
    team1Id: 'team1_id',
    team1Name: 'Alpha',
    team2Id: 'team2_id',
    team2Name: 'Beta',
    matchFormat: 'T20',
    matchType: 'tennis',
    oversPerSide: 20,
    ground: 'Local Ground',
    location: 'Hyderabad',
    scheduledDate: now,
    status: 'live',
    currentInnings: 1,
    currentBattingTeam: 'team1',
    bowlingTeam: 'team2',
    currentOver: 0,
    currentBall: 0,
    currentStrikerId: currentStrikerId,
    currentNonStrikerId: currentNonStrikerId,
    currentBowlerId: currentBowlerId,
    team1Score: TeamScore(
      runs: 0,
      wickets: 0,
      overs: 0.0,
      batters: batters,
    ),
    team2Score: TeamScore(
      runs: 0,
      wickets: 0,
      overs: 0.0,
      bowlers: bowlers,
    ),
    ballByBall: const [],
    createdBy: 'creator_uid',
    createdAt: now,
    updatedAt: now,
  );
}

void main() {
  test('scoreBall preserves manual batter & bowler scorecard stats when _resolveAndLink finds matching Firebase UID', () async {
    const manualBatterId = 'p_Virat_1766824000000';
    const manualPartnerId = 'p_Rohit_1766824000001';
    const manualBowlerId = 'manual_bowler_Bumrah_1766824000002';

    final linkedCalls = <String, String>{};
    Map<String, dynamic>? savedUpdate;

    final provider = ScoringProvider(
      resolveAndLinkOverride: (matchId, playerId, playerName) async {
        linkedCalls[playerId] = playerName;
        // Simulate Firebase finding registered accounts for exact typed names
        return 'uid_registered_$playerName';
      },
      updateMatchOverride: (matchId, data) async {
        savedUpdate = data;
      },
    );

    final match = _sampleMatch(
      batters: [
        BatterStats(
          playerId: manualBatterId,
          playerName: 'Virat',
          isPlaying: true,
          isOnStrike: true,
        ),
        BatterStats(
          playerId: manualPartnerId,
          playerName: 'Rohit',
          isPlaying: true,
          isOnStrike: false,
        ),
      ],
      bowlers: [
        BowlerStats(
          playerId: manualBowlerId,
          playerName: 'Bumrah',
          isBowling: true,
        ),
      ],
    );

    await provider.setCurrentPlayers(
      strikerId: manualBatterId,
      strikerName: 'Virat',
      nonStrikerId: manualPartnerId,
      nonStrikerName: 'Rohit',
      bowlerId: manualBowlerId,
      bowlerName: 'Bumrah',
      matchId: match.id,
    );

    // Flush microtasks so async resolveAndLink future completes before scoring
    await Future<void>.delayed(Duration.zero);

    expect(linkedCalls.keys, containsAll([manualBatterId, manualPartnerId, manualBowlerId]));
    expect(provider.currentStrikerId, manualBatterId);
    expect(provider.currentNonStrikerId, manualPartnerId);
    expect(provider.currentBowlerId, manualBowlerId);

    await provider.scoreBall(match, runs: 4);

    expect(savedUpdate, isNotNull);
    final t1Score = TeamScore.fromMap(Map<String, dynamic>.from(savedUpdate!['team1Score'] as Map));
    final t2Score = TeamScore.fromMap(Map<String, dynamic>.from(savedUpdate!['team2Score'] as Map));
    final virat = t1Score.batters.firstWhere((b) => b.playerId == manualBatterId);
    final bumrah = t2Score.bowlers.firstWhere((b) => b.playerId == manualBowlerId);
    final balls = (savedUpdate!['ballByBall'] as List).map((e) => BallEvent.fromMap(Map<String, dynamic>.from(e as Map))).toList();

    expect(t1Score.runs, 4);
    expect(virat.runs, 4);
    expect(virat.balls, 1);
    expect(virat.fours, 1);
    expect(bumrah.runs, 4);
    expect(bumrah.balls, 1);
    expect(balls.last.batsmanName, 'Virat');
    expect(balls.last.bowlerName, 'Bumrah');
  });

  test('scoreBall self-heals pre-existing desynced currentStrikerId / currentBowlerId against scorecard rows', () async {
    const manualBatterId = 'p_Rahul_1766824000123';
    const partnerId = 'uid_partner_456';
    const manualBowlerId = 'manual_bowler_Shami_1766824000124';

    Map<String, dynamic>? savedUpdate;

    final provider = ScoringProvider(
      updateMatchOverride: (matchId, data) async {
        savedUpdate = data;
      },
    );

    // Match left in desynced state from before fix (UIDs stored as current*, p_/manual_ on scorecard)
    final desyncedMatch = _sampleMatch(
      batters: [
        BatterStats(
          playerId: manualBatterId,
          playerName: 'Rahul',
          isPlaying: true,
          isOnStrike: true,
        ),
        BatterStats(
          playerId: partnerId,
          playerName: 'Partner',
          isPlaying: true,
          isOnStrike: false,
        ),
      ],
      bowlers: [
        BowlerStats(
          playerId: manualBowlerId,
          playerName: 'Shami',
          isBowling: true,
        ),
      ],
      currentStrikerId: 'uid_mismatched_rahul',
      currentNonStrikerId: partnerId,
      currentBowlerId: 'uid_mismatched_shami',
    );

    await provider.scoreBall(desyncedMatch, runs: 6, isWicket: true, wicketType: 'caught');

    expect(savedUpdate, isNotNull);
    final t1Score = TeamScore.fromMap(Map<String, dynamic>.from(savedUpdate!['team1Score'] as Map));
    final t2Score = TeamScore.fromMap(Map<String, dynamic>.from(savedUpdate!['team2Score'] as Map));
    final rahul = t1Score.batters.firstWhere((b) => b.playerId == manualBatterId);
    final shami = t2Score.bowlers.firstWhere((b) => b.playerId == manualBowlerId);

    expect(rahul.runs, 6);
    expect(rahul.balls, 1);
    expect(rahul.sixes, 1);
    expect(rahul.isOut, isTrue);
    expect(shami.wickets, 1);
    expect(shami.balls, 1);
    expect(provider.currentStrikerId, manualBatterId);
    expect(provider.currentBowlerId, manualBowlerId);
    expect(savedUpdate!['currentStrikerId'], manualBatterId);
    expect(savedUpdate!['currentBowlerId'], manualBowlerId);
  });
}
