import 'package:flutter_test/flutter_test.dart';
import 'package:scorepatner/data/models/match_model.dart';
import 'package:scorepatner/data/services/match_stats_calculator.dart';
import 'package:scorepatner/data/services/test_match_engine.dart';
import 'package:scorepatner/data/models/match_summary_poster_data.dart';

MatchModel _createTestMatch({
  String id = 'test-match-1',
  String team1Name = 'India',
  String team2Name = 'New Zealand',
  int durationDays = 5,
  int reserveDays = 0,
  int? firstPlayDay,
  int currentDay = 1,
  int currentSession = 1,
  String playState = 'in_play',
  int currentInnings = 1,
  String currentBattingTeam = 'team1',
  String bowlingTeam = 'team2',
  TeamScore? team1Score,
  TeamScore? team2Score,
  List<TestInningsData> testInnings = const [],
  bool followOnEnforced = false,
  bool followOnDecided = false,
  bool followOnDecisionPending = false,
  List<BallEvent> ballByBall = const [],
  String status = 'live',
  int? target,
}) {
  return MatchModel(
    id: id,
    matchName: '$team1Name vs $team2Name – 2nd Test',
    team1Id: 'team1_id',
    team2Id: 'team2_id',
    team1Name: team1Name,
    team2Name: team2Name,
    ground: 'Wankhede Stadium',
    location: 'Mumbai',
    matchType: 'leather_ball',
    matchFormat: 'Test',
    oversPerSide: 0,
    scheduledDate: DateTime(2026, 11, 20),
    tossWinnerId: 'team1_id',
    tossDecision: 'bat',
    status: status,
    currentInnings: currentInnings,
    currentBattingTeam: currentBattingTeam,
    bowlingTeam: bowlingTeam,
    currentOver: 0,
    currentBall: 0,
    target: target,
    team1Score: team1Score ?? const TeamScore(),
    team2Score: team2Score ?? const TeamScore(),
    ballByBall: ballByBall,
    createdBy: 'scorer-1',
    createdAt: DateTime(2026, 11, 20),
    updatedAt: DateTime(2026, 11, 20),
    matchDurationDays: durationDays,
    reserveDays: reserveDays,
    firstPlayDay: firstPlayDay,
    currentDay: currentDay,
    currentSession: currentSession,
    playState: playState,
    followOnEnforced: followOnEnforced,
    followOnDecided: followOnDecided,
    followOnDecisionPending: followOnDecisionPending,
    testInnings: testInnings,
  );
}

TestInningsData _inn({
  required int num,
  required String teamKey,
  required int teamInn,
  required int runs,
  required int wickets,
  double overs = 50.0,
  bool isDeclared = false,
  bool isFollowOn = false,
  String? status,
  List<BatterStats> batters = const [],
  List<BowlerStats> bowlers = const [],
}) {
  final isTeam1 = teamKey == 'team1';
  return TestInningsData(
    inningsNumber: num,
    teamKey: teamKey,
    teamId: isTeam1 ? 'team1_id' : 'team2_id',
    teamName: isTeam1 ? 'India' : 'New Zealand',
    teamInningsNumber: teamInn,
    isFollowOn: isFollowOn,
    status: status ?? (isDeclared ? 'declared' : (wickets >= 10 ? 'completed' : 'in_progress')),
    score: TeamScore(
      runs: runs,
      wickets: wickets,
      overs: overs,
      isDeclared: isDeclared,
      batters: batters,
    ),
    bowlers: bowlers,
  );
}

void main() {
  group('1. Innings Naming & 4-Innings Sequence', () {
    test('always pairs team name with innings number and never uses generic labels', () {
      final match = _createTestMatch(
        currentInnings: 4,
        currentBattingTeam: 'team2',
        bowlingTeam: 'team1',
        team1Score: const TeamScore(runs: 200, wickets: 10, overs: 60.0),
        team2Score: const TeamScore(runs: 50, wickets: 2, overs: 15.0),
        testInnings: [
          _inn(num: 1, teamKey: 'team1', teamInn: 1, runs: 456, wickets: 10, overs: 120.0, status: 'completed'),
          _inn(num: 2, teamKey: 'team2', teamInn: 1, runs: 350, wickets: 10, overs: 105.0, status: 'completed'),
          _inn(num: 3, teamKey: 'team1', teamInn: 2, runs: 200, wickets: 10, overs: 60.0, status: 'completed'),
          _inn(num: 4, teamKey: 'team2', teamInn: 2, runs: 50, wickets: 2, overs: 15.0, status: 'in_progress'),
        ],
      );

      final resolved = TestMatchEngine.resolveInnings(match);
      expect(resolved.length, 4);
      expect(TestMatchEngine.inningsLabel(resolved[0]), 'India – 1st Innings');
      expect(TestMatchEngine.inningsLabel(resolved[1]), 'New Zealand – 1st Innings');
      expect(TestMatchEngine.inningsLabel(resolved[2]), 'India – 2nd Innings');
      expect(TestMatchEngine.inningsLabel(resolved[3]), 'New Zealand – 2nd Innings');
      expect(TestMatchEngine.currentInningsLabel(match), 'New Zealand – 2nd Innings');
      expect(TestMatchEngine.currentInningsLabel(match, abbreviated: true), 'NZ – 2nd Innings');
    });
  });

  group('2. Declaration Logic', () {
    test('marks innings declared as 456/7d without creating fake outs, preserves timeline & stats', () {
      final batters = [
        for (int i = 1; i <= 7; i++)
          BatterStats(playerId: 'b$i', playerName: 'Batter $i', runs: 50, balls: 60, isOut: true, dismissalType: 'bowled'),
        BatterStats(playerId: 'b8', playerName: 'Batter 8', runs: 60, balls: 90, isOut: false, isPlaying: true, isOnStrike: true),
        BatterStats(playerId: 'b9', playerName: 'Batter 9', runs: 46, balls: 55, isOut: false, isPlaying: true),
      ];
      final match = _createTestMatch(
        currentInnings: 1,
        currentBattingTeam: 'team1',
        bowlingTeam: 'team2',
        team1Score: TeamScore(runs: 456, wickets: 7, overs: 120.4, batters: batters),
        testInnings: [
          _inn(num: 1, teamKey: 'team1', teamInn: 1, runs: 456, wickets: 7, overs: 120.4, batters: batters),
        ],
      );

      expect(TestMatchEngine.declarationValidationError(match), isNull);

      final res = TestMatchEngine.declareCurrentInnings(match, timestamp: DateTime(2026, 11, 20, 15, 0));
      expect(res.inningsEnded, isTrue);
      expect(res.matchCompleted, isFalse);

      final inn1 = TestMatchEngine.resolveInnings(res.match).first;
      expect(inn1.isDeclared, isTrue);
      expect(inn1.status, 'declared');
      expect(inn1.score.scoreDisplay, '456/7d');
      expect(inn1.score.wickets, 7);
      // Verify remaining wickets were NOT fabricated into outs
      expect(inn1.score.batters.where((b) => b.isOut).length, 7);
      expect(inn1.score.batters.where((b) => !b.isOut).length, 2);
      expect(TestMatchEngine.groupedTeamScoreDisplay(res.match, 'team1'), '456/7d');

      // Declaration event recorded in timeline
      expect(res.match.timelineEvents.any((e) => e.type == 'declaration' && e.scoreDisplay == '456/7d'), isTrue);
      expect(res.match.playState, 'innings_break');

      // Advance to New Zealand 1st Innings
      final next = TestMatchEngine.advanceToNextInnings(res.match);
      expect(next.match.currentInnings, 2);
      expect(next.match.currentBattingTeam, 'team2');
      expect(TestMatchEngine.currentInningsLabel(next.match), 'New Zealand – 1st Innings');
    });

    test('forbids declaration at Stumps, during innings break, when follow-on pending, or non-Test', () {
      expect(
        TestMatchEngine.declarationValidationError(_createTestMatch(playState: 'stumps')),
        isNotNull,
      );
      expect(
        TestMatchEngine.declarationValidationError(_createTestMatch(playState: 'innings_break')),
        isNotNull,
      );
      expect(
        TestMatchEngine.declarationValidationError(_createTestMatch(followOnDecisionPending: true)),
        isNotNull,
      );
      expect(
        TestMatchEngine.declarationValidationError(_createTestMatch(status: 'completed', playState: 'completed')),
        isNotNull,
      );
      // Break (lunch/tea/drinks/rain) is dead ball and DOES allow declaration
      expect(TestMatchEngine.declarationValidationError(_createTestMatch(playState: 'tea')), isNull);
    });
  });

  group('3. Law 14 Follow-On Thresholds & Irreversibility', () {
    test('calculates follow-on threshold dynamically across match durations and lost opening days', () {
      expect(_createTestMatch(durationDays: 5).followOnThreshold, 200);
      expect(_createTestMatch(durationDays: 4).followOnThreshold, 150);
      expect(_createTestMatch(durationDays: 3).followOnThreshold, 150);
      expect(_createTestMatch(durationDays: 2).followOnThreshold, 100);
      expect(_createTestMatch(durationDays: 1).followOnThreshold, 75);
      // 5-day Test with entire Day 1 washed out (firstPlayDay = 2 -> 4 playing days)
      expect(_createTestMatch(durationDays: 5, firstPlayDay: 2).followOnThreshold, 150);
      // 5-day Test with Days 1-3 washed out (firstPlayDay = 4 -> 2 playing days)
      expect(_createTestMatch(durationDays: 5, firstPlayDay: 4).followOnThreshold, 100);
    });

    test('prompts follow-on when lead >= threshold, supports enforce & irreversible confirmation', () {
      final afterInn2 = _createTestMatch(
        durationDays: 5,
        currentInnings: 2,
        currentBattingTeam: 'team2',
        bowlingTeam: 'team1',
        team1Score: const TeamScore(runs: 456, wickets: 7, overs: 120.0, isDeclared: true),
        team2Score: const TeamScore(runs: 200, wickets: 10, overs: 68.0),
        testInnings: [
          _inn(num: 1, teamKey: 'team1', teamInn: 1, runs: 456, wickets: 7, overs: 120.0, isDeclared: true),
          _inn(num: 2, teamKey: 'team2', teamInn: 1, runs: 200, wickets: 9, overs: 68.0),
        ],
      );

      // Simulate 10th wicket falling in 2nd innings -> lead = 256 >= 200 -> prompt follow-on!
      final mAllOut = afterInn2.copyWith(
        team2Score: const TeamScore(runs: 200, wickets: 10, overs: 68.1),
      );
      final evalRes = TestMatchEngine.evaluateAfterBall(mAllOut);
      expect(evalRes.followOnPromptRequired, isTrue);
      expect(evalRes.match.followOnDecisionPending, isTrue);
      expect(evalRes.match.playState, 'follow_on_decision');
      expect(TestMatchEngine.canOfferFollowOnDecision(evalRes.match), isTrue);

      // Enforce follow-on -> Team B bats 2nd innings immediately!
      final foRes = TestMatchEngine.applyFollowOnDecision(evalRes.match, enforce: true);
      expect(foRes.match.followOnEnforced, isTrue);
      expect(foRes.match.followOnDecided, isTrue);
      expect(foRes.match.followOnDecisionPending, isFalse);
      expect(foRes.match.currentInnings, 3);
      expect(foRes.match.currentBattingTeam, 'team2');
      expect(TestMatchEngine.currentInningsLabel(foRes.match), 'New Zealand – 2nd Innings (f/o)');
      expect(
        foRes.match.timelineEvents.any((e) => e.type == 'follow_on_enforced' && e.followOnEnforced == true),
        isTrue,
      );

      // Captain cannot reverse decision after confirmation!
      expect(
        () => TestMatchEngine.applyFollowOnDecision(foRes.match, enforce: false),
        throwsStateError,
      );
    });

    test('declines follow-on -> restores Team A 2nd Innings next', () {
      final pending = _createTestMatch(
        currentInnings: 2,
        currentBattingTeam: 'team2',
        bowlingTeam: 'team1',
        playState: 'follow_on_decision',
        followOnDecisionPending: true,
        team1Score: const TeamScore(runs: 400, wickets: 10, overs: 100.0),
        team2Score: const TeamScore(runs: 150, wickets: 10, overs: 50.0),
        testInnings: [
          _inn(num: 1, teamKey: 'team1', teamInn: 1, runs: 400, wickets: 10, status: 'completed'),
          _inn(num: 2, teamKey: 'team2', teamInn: 1, runs: 150, wickets: 10, status: 'completed'),
        ],
      );
      final declined = TestMatchEngine.applyFollowOnDecision(pending, enforce: false);
      expect(declined.match.followOnEnforced, isFalse);
      expect(declined.match.followOnDecided, isTrue);
      expect(declined.match.currentInnings, 3);
      expect(declined.match.currentBattingTeam, 'team1');
      expect(TestMatchEngine.currentInningsLabel(declined.match), 'India – 2nd Innings');
    });

    test('does not trigger 5-day follow-on when lead is 199, triggers at 200', () {
      final lead199 = _createTestMatch(
        durationDays: 5,
        currentInnings: 2,
        currentBattingTeam: 'team2',
        bowlingTeam: 'team1',
        team2Score: const TeamScore(runs: 201, wickets: 10, overs: 60.0),
        testInnings: [
          _inn(num: 1, teamKey: 'team1', teamInn: 1, runs: 400, wickets: 10, status: 'completed'),
          _inn(num: 2, teamKey: 'team2', teamInn: 1, runs: 201, wickets: 10, status: 'completed'),
        ],
      );
      final res199 = TestMatchEngine.evaluateAfterBall(lead199);
      expect(res199.followOnPromptRequired, isFalse);

      final lead200 = _createTestMatch(
        durationDays: 5,
        currentInnings: 2,
        currentBattingTeam: 'team2',
        bowlingTeam: 'team1',
        team2Score: const TeamScore(runs: 200, wickets: 10, overs: 60.0),
        testInnings: [
          _inn(num: 1, teamKey: 'team1', teamInn: 1, runs: 400, wickets: 10, status: 'completed'),
          _inn(num: 2, teamKey: 'team2', teamInn: 1, runs: 200, wickets: 10, status: 'completed'),
        ],
      );
      final res200 = TestMatchEngine.evaluateAfterBall(lead200);
      expect(res200.followOnPromptRequired, isTrue);
    });
  });

  group('4. Lead / Trail / Level & Target / Innings Victory Calculations', () {
    test('Scenario A: 2nd innings trail, scores level, and 1-run lead', () {
      MatchModel buildScenarioA(int nzRuns) => _createTestMatch(
            currentInnings: 2,
            currentBattingTeam: 'team2',
            bowlingTeam: 'team1',
            team1Score: const TeamScore(runs: 456, wickets: 7, isDeclared: true),
            team2Score: TeamScore(runs: nzRuns, wickets: 4),
            testInnings: [
              _inn(num: 1, teamKey: 'team1', teamInn: 1, runs: 456, wickets: 7, isDeclared: true),
              _inn(num: 2, teamKey: 'team2', teamInn: 1, runs: nzRuns, wickets: 4),
            ],
          );

      expect(TestMatchEngine.computeSituation(buildScenarioA(200)).headline, 'New Zealand trail by 256 runs');
      expect(TestMatchEngine.computeSituation(buildScenarioA(456)).headline, 'Scores level');
      expect(TestMatchEngine.computeSituation(buildScenarioA(457)).headline, 'New Zealand lead by 1 run');
    });

    test('Scenario B: Team A 2nd innings uses aggregate (456 + 100 - 350 = 206)', () {
      final m = _createTestMatch(
        currentInnings: 3,
        currentBattingTeam: 'team1',
        bowlingTeam: 'team2',
        team1Score: const TeamScore(runs: 100, wickets: 2),
        testInnings: [
          _inn(num: 1, teamKey: 'team1', teamInn: 1, runs: 456, wickets: 10, status: 'completed'),
          _inn(num: 2, teamKey: 'team2', teamInn: 1, runs: 350, wickets: 10, status: 'completed'),
          _inn(num: 3, teamKey: 'team1', teamInn: 2, runs: 100, wickets: 2),
        ],
      );
      final sit = TestMatchEngine.computeSituation(m);
      expect(sit.team1Total, 556);
      expect(sit.team2Total, 350);
      expect(sit.headline, 'India lead by 206 runs');
    });

    test('Scenario C: Team B 2nd innings chase target & live deficit', () {
      final m = _createTestMatch(
        currentInnings: 4,
        currentBattingTeam: 'team2',
        bowlingTeam: 'team1',
        target: 307,
        team2Score: const TeamScore(runs: 50, wickets: 1),
        testInnings: [
          _inn(num: 1, teamKey: 'team1', teamInn: 1, runs: 456, wickets: 10, status: 'completed'),
          _inn(num: 2, teamKey: 'team2', teamInn: 1, runs: 350, wickets: 10, status: 'completed'),
          _inn(num: 3, teamKey: 'team1', teamInn: 2, runs: 200, wickets: 10, status: 'completed'),
          _inn(num: 4, teamKey: 'team2', teamInn: 2, runs: 50, wickets: 1),
        ],
      );
      final sit = TestMatchEngine.computeSituation(m);
      expect(sit.team1Total, 656);
      expect(sit.team2Total, 400);
      expect(sit.leadTrailText, 'India lead by 256 runs');
      expect(sit.targetForFourthInnings, 307);
      expect(sit.runsNeededToWin, 257);
      expect(sit.chaseText, 'New Zealand need 257 runs to win');
    });

    test('Scenario D: Follow-on trail, level, lead, innings defeat, and level tie', () {
      MatchModel buildFo(int nzSecondRuns, {int wkts = 4}) => _createTestMatch(
            currentInnings: 3,
            currentBattingTeam: 'team2',
            bowlingTeam: 'team1',
            followOnEnforced: true,
            followOnDecided: true,
            team2Score: TeamScore(runs: nzSecondRuns, wickets: wkts),
            testInnings: [
              _inn(num: 1, teamKey: 'team1', teamInn: 1, runs: 456, wickets: 10, status: 'completed'),
              _inn(num: 2, teamKey: 'team2', teamInn: 1, runs: 200, wickets: 10, status: 'completed'),
              _inn(num: 3, teamKey: 'team2', teamInn: 2, runs: nzSecondRuns, wickets: wkts, isFollowOn: true),
            ],
          );

      expect(TestMatchEngine.computeSituation(buildFo(150)).headline, 'New Zealand trail by 106 runs');
      expect(TestMatchEngine.computeSituation(buildFo(256)).headline, 'Scores level');
      expect(TestMatchEngine.computeSituation(buildFo(300)).headline, 'New Zealand lead by 44 runs');

      // Innings defeat when Team B is bowled out for 250 (aggregate 450 < 456)
      final inningsDefeat = TestMatchEngine.evaluateAfterBall(buildFo(250, wkts: 10));
      expect(inningsDefeat.matchCompleted, isTrue);
      expect(inningsDefeat.match.winnerTeam, 'India');
      expect(TestMatchEngine.formatMatchResult(inningsDefeat.match), 'India won by an innings and 6 runs');

      // Edge case: Follow-on side all out EXACTLY level (200 + 256 == 456) -> 4th innings target 1 run!
      final levelAllOut = TestMatchEngine.evaluateAfterBall(buildFo(256, wkts: 10));
      expect(levelAllOut.matchCompleted, isFalse);
      expect(levelAllOut.inningsEnded, isTrue);
      final inn4 = TestMatchEngine.advanceToNextInnings(levelAllOut.match);
      expect(inn4.match.currentInnings, 4);
      expect(inn4.match.currentBattingTeam, 'team1');
      expect(inn4.match.target, 1);

      // 4th innings all out for 0 (level at 456) -> Match Tied!
      final tiedRes = TestMatchEngine.evaluateAfterBall(
        inn4.match.copyWith(team1Score: const TeamScore(runs: 0, wickets: 10)),
      );
      expect(tiedRes.matchCompleted, isTrue);
      expect(tiedRes.match.result?.winner, 'Match Tied');
    });

    test('groupedTeamScoreDisplay formats multi-innings with declaration d cleanly', () {
      final m = _createTestMatch(
        currentInnings: 3,
        testInnings: [
          _inn(num: 1, teamKey: 'team2', teamInn: 1, runs: 368, wickets: 10, status: 'completed'),
          _inn(num: 2, teamKey: 'team1', teamInn: 1, runs: 720, wickets: 9, isDeclared: true),
          _inn(num: 3, teamKey: 'team2', teamInn: 2, runs: 239, wickets: 5, isDeclared: true),
        ],
      );
      expect(TestMatchEngine.groupedTeamScoreDisplay(m, 'team2'), '368 & 239/5d');
      expect(TestMatchEngine.groupedTeamScoreDisplay(m, 'team1'), '720/9d');
    });
  });

  group('5. Day, Session, Stumps, Reopen & Breaks', () {
    test('supports Stumps, Start Next Day, Reopen Day, Lunch/Tea/Rain pauses, and Draw completion', () {
      var m = _createTestMatch(durationDays: 5, reserveDays: 1, currentDay: 1, currentSession: 2);

      // Session break
      m = TestMatchEngine.updateSessionState(m, playState: 'tea');
      expect(m.isPlaySuspended, isTrue);
      expect(m.isBallDeadForDeclaration, isTrue);
      m = TestMatchEngine.updateSessionState(m, sessionNumber: 3, playState: 'in_play');
      expect(m.isPlaySuspended, isFalse);
      expect(m.currentSession, 3);

      // End Day - Stumps
      m = TestMatchEngine.endDayStumps(m);
      expect(m.playState, 'stumps');
      expect(m.isPlayBlockedAtStumps, isTrue);
      expect(m.isPlaySuspended, isTrue);
      expect(m.stumpsDay, 1);

      // Reopen accidental Stumps
      m = TestMatchEngine.reopenDay(m, session: 3);
      expect(m.playState, 'in_play');
      expect(m.currentDay, 1);
      expect(m.stumpsDay, isNull);

      // End Day again -> Start Next Day
      m = TestMatchEngine.endDayStumps(m);
      m = TestMatchEngine.startNextDay(m);
      expect(m.currentDay, 2);
      expect(m.currentSession, 1);
      expect(m.playState, 'in_play');

      // Reserve day lets match reach Day 6 (5 + 1), rejects Day 7
      final day5Stumps = m.copyWith(currentDay: 5, playState: 'stumps', stumpsDay: 5);
      final day6 = TestMatchEngine.startNextDay(day5Stumps);
      expect(day6.currentDay, 6);
      expect(() => TestMatchEngine.startNextDay(day6), throwsStateError);

      // Complete as Draw
      final drawn = TestMatchEngine.completeWithManualResult(day6, resultType: 'draw');
      expect(drawn.status, 'completed');
      expect(drawn.winnerTeam, 'Match Drawn');
      expect(TestMatchEngine.formatMatchResult(drawn), 'Match Drawn');
    });
  });

  group('6. Replay, Bowler Maidens, FOW Isolation & Stats Aggregation', () {
    test('recalculateTestMatch isolates innings FOW/dismissals and computes maidens accurately', () {
      final now = DateTime(2026, 11, 20, 10, 0);
      final balls = <BallEvent>[
        // Innings 1 (India): Over 1 - 6 dot balls by Boult -> 1 maiden
        for (int b = 1; b <= 6; b++)
          BallEvent(
            ballNumber: b,
            overNumber: 0,
            battingTeam: 'team1_id',
            bowlerId: 'boult',
            bowlerName: 'Trent Boult',
            batsmanId: 'rohit',
            batsmanName: 'Rohit Sharma',
            runs: 0,
            inningsNumber: 1,
            teamInningsNumber: 1,
            commentary: 'dot',
            timestamp: now.add(Duration(minutes: b)),
          ),
        // Innings 1 wicket for Rohit in over 2
        BallEvent(
          ballNumber: 1,
          overNumber: 1,
          battingTeam: 'team1_id',
          bowlerId: 'southee',
          bowlerName: 'Tim Southee',
          batsmanId: 'rohit',
          batsmanName: 'Rohit Sharma',
          runs: 0,
          wicket: Wicket(type: 'bowled', playerId: 'rohit'),
          inningsNumber: 1,
          teamInningsNumber: 1,
          commentary: 'OUT bowled',
          timestamp: now.add(const Duration(minutes: 10)),
        ),
        // Innings 3 (India 2nd Innings): Rohit scores 4 runs and is NOT OUT!
        BallEvent(
          ballNumber: 1,
          overNumber: 0,
          battingTeam: 'team1_id',
          bowlerId: 'boult',
          bowlerName: 'Trent Boult',
          batsmanId: 'rohit',
          batsmanName: 'Rohit Sharma',
          runs: 4,
          inningsNumber: 3,
          teamInningsNumber: 2,
          commentary: 'FOUR',
          timestamp: now.add(const Duration(hours: 10)),
        ),
      ];

      final raw = _createTestMatch(
        currentInnings: 3,
        currentBattingTeam: 'team1',
        bowlingTeam: 'team2',
        ballByBall: balls,
        testInnings: [
          _inn(num: 1, teamKey: 'team1', teamInn: 1, runs: 0, wickets: 1, overs: 1.1, status: 'declared', isDeclared: true),
          _inn(num: 2, teamKey: 'team2', teamInn: 1, runs: 0, wickets: 10, overs: 0.0, status: 'completed'),
          _inn(num: 3, teamKey: 'team1', teamInn: 2, runs: 4, wickets: 0, overs: 0.1, status: 'in_progress'),
        ],
      );

      final rebuilt = TestMatchEngine.recalculateTestMatch(raw);
      final inn1 = rebuilt.testInnings[0];
      final inn3 = rebuilt.testInnings[2];

      // Boult bowled 1 maiden in Innings 1
      expect(inn1.bowlers.firstWhere((b) => b.playerId == 'boult').maidens, 1);
      // Rohit out in Innings 1, NOT OUT with 4 runs in Innings 3
      expect(inn1.score.batters.firstWhere((b) => b.playerId == 'rohit').isOut, isTrue);
      expect(inn3.score.batters.firstWhere((b) => b.playerId == 'rohit').isOut, isFalse);
      expect(inn3.score.batters.firstWhere((b) => b.playerId == 'rohit').runs, 4);

      // FOW isolated strictly per innings
      expect(TestMatchEngine.fallOfWicketsForInnings(rebuilt, inn1).length, 1);
      expect(TestMatchEngine.fallOfWicketsForInnings(rebuilt, inn3).length, 0);

      // MVP / Stats Calculator aggregates across all Test innings without overwriting 1st innings
      final perfs = MatchStatsCalculator.calculateAllPerformances(rebuilt);
      final rohitPerf = perfs.firstWhere((p) => p.playerId == 'rohit');
      expect(rohitPerf.runsScored, 4);
      expect(rohitPerf.ballsFaced, 8);

      // Poster data renders grouped multi-innings string
      final posterData = MatchSummaryPosterData.fromMatch(rebuilt);
      expect(posterData.team1TestScoreLine, '0/1d & 4/0');
    });

    test('MoM, Top Performances, and Summary Poster aggregate BOTH innings cleanly', () {
      // Rohit scores 80 (Inn 1) + 75* (Inn 3) = 155 runs across both innings
      // Virat scores 110 (Inn 1) + 10 (Inn 3) = 120 runs
      // Bumrah takes 4/50 (Inn 2) + 4/40 (Inn 4) = 8/90 with 4 maidens
      final m = _createTestMatch(
        status: 'completed',
        playState: 'completed',
        currentInnings: 4,
        currentBattingTeam: 'team2',
        bowlingTeam: 'team1',
        testInnings: [
          _inn(
            num: 1,
            teamKey: 'team1',
            teamInn: 1,
            runs: 350,
            wickets: 10,
            overs: 95.0,
            status: 'completed',
            batters: [
              BatterStats(playerId: 'rohit', playerName: 'Rohit Sharma', runs: 80, balls: 110, fours: 10, sixes: 1, isOut: true),
              BatterStats(playerId: 'virat', playerName: 'Virat Kohli', runs: 110, balls: 150, fours: 12, sixes: 0, isOut: true),
            ],
            bowlers: [
              BowlerStats(playerId: 'henry', playerName: 'Matt Henry', overs: 22, balls: 0, maidens: 3, runs: 75, wickets: 5),
            ],
          ),
          _inn(
            num: 2,
            teamKey: 'team2',
            teamInn: 1,
            runs: 280,
            wickets: 10,
            overs: 82.0,
            status: 'completed',
            batters: [
              BatterStats(playerId: 'kane', playerName: 'Kane Williamson', runs: 95, balls: 140, fours: 11, sixes: 0, isOut: true),
            ],
            bowlers: [
              BowlerStats(playerId: 'bumrah', playerName: 'Jasprit Bumrah', overs: 18, balls: 0, maidens: 2, runs: 50, wickets: 4),
            ],
          ),
          _inn(
            num: 3,
            teamKey: 'team1',
            teamInn: 2,
            runs: 210,
            wickets: 4,
            overs: 58.0,
            isDeclared: true,
            batters: [
              BatterStats(playerId: 'rohit', playerName: 'Rohit Sharma', runs: 75, balls: 90, fours: 8, sixes: 2, isOut: false, isPlaying: true),
              BatterStats(playerId: 'virat', playerName: 'Virat Kohli', runs: 10, balls: 18, fours: 1, sixes: 0, isOut: true),
            ],
            bowlers: [
              BowlerStats(playerId: 'henry', playerName: 'Matt Henry', overs: 15, balls: 0, maidens: 1, runs: 60, wickets: 2),
            ],
          ),
          _inn(
            num: 4,
            teamKey: 'team2',
            teamInn: 2,
            runs: 220,
            wickets: 10,
            overs: 65.0,
            status: 'completed',
            batters: [
              BatterStats(playerId: 'kane', playerName: 'Kane Williamson', runs: 60, balls: 95, fours: 7, sixes: 0, isOut: true),
            ],
            bowlers: [
              BowlerStats(playerId: 'bumrah', playerName: 'Jasprit Bumrah', overs: 16, balls: 2, maidens: 2, runs: 40, wickets: 4),
            ],
          ),
        ],
      ).copyWith(
        winnerTeamId: 'team1_id',
        winningMarginField: '60 runs',
        result: MatchResult(winner: 'India', margin: '60 runs', manOfMatch: ''),
      );

      // Top Batters combines BOTH innings: Rohit 155 (80 & 75*) beats Virat 120 (110 & 10)
      final topBat = TestMatchEngine.topBatters(m);
      expect(topBat.first.playerName, 'Rohit Sharma');
      expect(topBat.first.totalRuns, 155);
      expect(topBat.first.totalBalls, 200);
      expect(topBat.first.battingBreakdown, '80 & 75*');

      // Top Bowlers combines BOTH innings: Bumrah 8/90 beats Henry 7/135
      final topBowl = TestMatchEngine.topBowlers(m);
      expect(topBowl.first.playerName, 'Jasprit Bumrah');
      expect(topBowl.first.totalWickets, 8);
      expect(topBowl.first.totalRunsConceded, 90);
      expect(topBowl.first.bowlingBreakdown, '4/50 & 4/40');
      expect(topBowl.first.oversDisplay, '34.2');

      // MoM combines BOTH innings on winning team: Bumrah 8 wkts*20 + 4m*10 = 200 pts > Rohit 155 + 18 + 6 = 179
      final mom = TestMatchEngine.calculateManOfMatch(m, winnerTeamId: 'team1_id');
      expect(mom, isNotNull);
      expect(mom!.playerName, 'Jasprit Bumrah');
      expect(mom.momBowlingSummary, '8/90 (4/50 & 4/40)');

      // Drawn Test evaluates BOTH innings across BOTH teams (winnerTeamId null / 'drawn')
      final drawnMom = TestMatchEngine.calculateManOfMatch(
        m.copyWith(winnerTeamId: 'drawn'),
        winnerTeamId: 'drawn',
      );
      expect(drawnMom, isNotNull);
      expect(drawnMom!.playerName, 'Jasprit Bumrah');

      // Summary Poster aggregates ONE entry per player with combined figures & breakdown
      final poster = MatchSummaryPosterData.fromMatch(m);
      expect(poster.team1TopBatters.where((b) => b.playerName == 'Rohit Sharma').length, 1);
      expect(poster.team1TopBatters.first.runs, 155);
      expect(poster.team1TopBatters.first.inningsBreakdown, '80 & 75*');
      expect(poster.team1TopBowlers.where((b) => b.playerName == 'Jasprit Bumrah').length, 1);
      expect(poster.team1TopBowlers.first.figuresDisplay, '8/90');
      expect(poster.team1TopBowlers.first.inningsBreakdown, '4/50 & 4/40');
      expect(poster.manOfMatchName, 'Jasprit Bumrah');
      expect(poster.manOfMatchBowling?.figuresDisplay, '8/90');
      expect(poster.manOfMatchBowling?.inningsBreakdown, '4/50 & 4/40');
      expect(poster.testInnings.length, 4);
    });
  });
}
