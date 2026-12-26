import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:scorepatner/data/models/match_model.dart';
import 'package:scorepatner/data/services/live_commentary_engine.dart';
import 'package:scorepatner/data/services/tts_commentary_service.dart';

MatchModel _buildMatch({
  String format = 'T20',
  int oversPerSide = 20,
  int currentInnings = 1,
  int runs = 84,
  int wickets = 2,
  double overs = 9.2,
  int? target,
  String status = 'live',
  List<BallEvent> ballByBall = const [],
}) {
  final now = DateTime(2026, 5, 10, 19, 30);
  return MatchModel(
    id: 'm1',
    matchName: 'Titans vs Royals',
    team1Id: 't1',
    team2Id: 't2',
    team1Name: 'Titans',
    team2Name: 'Royals',
    ground: 'Central Ground',
    location: 'Bengaluru',
    matchType: format,
    matchFormat: format,
    oversPerSide: oversPerSide,
    scheduledDate: now,
    status: status,
    currentInnings: currentInnings,
    currentBattingTeam: 'team1',
    bowlingTeam: 'team2',
    currentOver: overs.floor(),
    currentBall: ((overs - overs.floor()) * 10).round(),
    team1Score: TeamScore(runs: runs, wickets: wickets, overs: overs),
    team2Score: const TeamScore(),
    ballByBall: ballByBall,
    target: target,
    createdBy: 'u1',
    createdAt: now,
    updatedAt: now,
  );
}

BallEvent _ball({
  int over = 0,
  int ball = 1,
  String bowlerId = 'b1',
  String bowlerName = 'Bumrah',
  String batsmanId = 'bat1',
  String batsmanName = 'Kohli',
  int runs = 0,
  int extraRuns = 0,
  String? extraType,
  Wicket? wicket,
  String commentary = '',
  String? eventType,
  String battingTeam = 't1',
  int inningsNumber = 1,
  int msOffset = 0,
}) {
  return BallEvent(
    ballNumber: ball,
    overNumber: over,
    battingTeam: battingTeam,
    bowlerId: bowlerId,
    bowlerName: bowlerName,
    batsmanId: batsmanId,
    batsmanName: batsmanName,
    runs: runs,
    extraRuns: extraRuns,
    extraType: extraType,
    wicket: wicket,
    commentary: commentary,
    timestamp: DateTime(2026, 5, 10, 19, 30).add(Duration(seconds: msOffset)),
    inningsNumber: inningsNumber,
    eventType: eventType,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('LiveCommentaryEngine', () {
    test('written commentary avoids repeating consecutive phrases for same run value', () {
      final history = <BallEvent>[];
      final seen = <String>[];

      for (int i = 1; i <= 5; i++) {
        final line = LiveCommentaryEngine.buildWrittenCommentary(
          overNumber: 1,
          ballNumber: i,
          bowlerName: 'Bumrah',
          batsmanName: 'Kohli',
          runs: 4,
          recentBalls: history,
        );
        seen.add(line);
        history.add(_ball(over: 1, ball: i, runs: 4, commentary: line));
      }

      // Adjacent deliveries must differ in phrasing (excluding coordinate prefix)
      for (int i = 1; i < seen.length; i++) {
        final prevBody = seen[i - 1].split(', ').sublist(1).join(', ');
        final currBody = seen[i].split(', ').sublist(1).join(', ');
        expect(currBody, isNot(equals(prevBody)));
      }
      expect(seen[1], contains('Back-to-back boundaries!'));
      expect(seen[2], contains('Hat-trick of boundaries'));
    });

    test('accurate wicket calls include dismissal type and fielder without mislabeling bowled', () {
      final caughtBall = _ball(
        over: 4,
        ball: 3,
        runs: 0,
        wicket: Wicket(
          type: 'caught',
          playerId: 'bat1',
          fielderName: 'Jadeja',
        ),
      );
      final caughtSpoken = LiveCommentaryEngine.buildSpokenCommentary(caughtBall);
      expect(caughtSpoken.toLowerCase(), isNot(contains('bowled')));
      expect(caughtSpoken, contains('Jadeja'));
      expect(caughtSpoken, isNot(startsWith('4.3')));

      final cAndBBall = _ball(
        over: 5,
        ball: 1,
        bowlerName: 'Ashwin',
        batsmanName: 'Smith',
        wicket: Wicket(
          type: 'caught',
          playerId: 'bat1',
          fielderName: 'Ashwin',
        ),
      );
      expect(
        LiveCommentaryEngine.buildSpokenCommentary(cAndBBall),
        contains('CAUGHT AND BOWLED'),
      );

      final runOutWritten = LiveCommentaryEngine.buildWrittenCommentary(
        overNumber: 6,
        ballNumber: 2,
        bowlerName: 'Starc',
        batsmanName: 'Rahul',
        runs: 0,
        isWicket: true,
        wicketType: 'run_out',
        fielderName: 'Maxwell',
      );
      expect(runOutWritten, contains('RUN OUT'));
      expect(runOutWritten, contains('Maxwell'));
    });

    test('detects hat-trick buildup and completion, free hits on no-balls, and chase crunch', () {
      final w1 = _ball(
        over: 18,
        ball: 1,
        bowlerId: 'b1',
        bowlerName: 'Bumrah',
        batsmanName: 'A',
        wicket: Wicket(type: 'bowled', playerId: 'a'),
        msOffset: 10,
      );
      final w2 = _ball(
        over: 18,
        ball: 2,
        bowlerId: 'b1',
        bowlerName: 'Bumrah',
        batsmanName: 'B',
        wicket: Wicket(type: 'lbw', playerId: 'b'),
        msOffset: 20,
      );

      final twoInTwoLine = LiveCommentaryEngine.buildWrittenCommentary(
        overNumber: 18,
        ballNumber: 2,
        bowlerId: 'b1',
        bowlerName: 'Bumrah',
        batsmanName: 'B',
        runs: 0,
        isWicket: true,
        wicketType: 'lbw',
        recentBalls: [w1],
      );
      expect(twoInTwoLine, contains('on a hat-trick next ball'));

      final hatTrickLine = LiveCommentaryEngine.buildWrittenCommentary(
        overNumber: 18,
        ballNumber: 3,
        bowlerId: 'b1',
        bowlerName: 'Bumrah',
        batsmanName: 'C',
        runs: 0,
        isWicket: true,
        wicketType: 'bowled',
        recentBalls: [w1, w2],
      );
      expect(hatTrickLine, contains('HAT-TRICK FOR BUMRAH'));

      final chaseMatch = _buildMatch(
        oversPerSide: 20,
        currentInnings: 2,
        runs: 162,
        wickets: 5,
        overs: 18.4,
        target: 170,
      );
      final crunchFour = LiveCommentaryEngine.buildWrittenCommentary(
        overNumber: 18,
        ballNumber: 4,
        bowlerName: 'Curran',
        batsmanName: 'Hardik',
        runs: 4,
        match: chaseMatch,
      );
      expect(crunchFour, contains('8 needed off 8 balls!'));

      final noBallFour = LiveCommentaryEngine.buildWrittenCommentary(
        overNumber: 3,
        ballNumber: 1,
        bowlerName: 'Siraj',
        batsmanName: 'Gill',
        runs: 4,
        extraType: 'no-ball',
        extraRuns: 1,
        match: chaseMatch,
      );
      expect(noBallFour, contains('NO BALL AND FOUR'));
      expect(noBallFour, contains('Free Hit'));
    });

    test('celebrates IPL-style 50, 100, 3-wicket haul, and match win in both written and spoken commentary', () {
      // Written 50 & 100
      final fiftyWritten = LiveCommentaryEngine.buildWrittenCommentary(
        overNumber: 12,
        ballNumber: 3,
        bowlerName: 'Zampa',
        batsmanName: 'Surya',
        runs: 6,
        strikerId: 's1',
        updatedBatters: [
          BatterStats(playerId: 's1', playerName: 'Surya', runs: 54, balls: 27),
        ],
      );
      expect(fiftyWritten, contains('BRILLIANT FIFTY for SURYA off 27 balls'));

      final hundredWritten = LiveCommentaryEngine.buildWrittenCommentary(
        overNumber: 17,
        ballNumber: 2,
        bowlerName: 'Starc',
        batsmanName: 'Surya',
        runs: 4,
        strikerId: 's1',
        updatedBatters: [
          BatterStats(playerId: 's1', playerName: 'Surya', runs: 102, balls: 49),
        ],
      );
      expect(hundredWritten, contains('SENSATIONAL CENTURY! 100 up for SURYA off 49 balls'));

      // Spoken 50 & 100 inferred from prior balls in match
      final fiftyBall = _ball(over: 10, ball: 1, batsmanId: 's1', batsmanName: 'Surya', runs: 4, msOffset: 2);
      final matchAt50 = _buildMatch(
        ballByBall: [
          _ball(over: 5, ball: 1, batsmanId: 's1', batsmanName: 'Surya', runs: 48, msOffset: 1),
          fiftyBall,
        ],
      );
      expect(
        LiveCommentaryEngine.buildSpokenCommentary(fiftyBall, match: matchAt50),
        contains('Fifty up for Surya'),
      );

      final hundredBall = _ball(over: 16, ball: 4, batsmanId: 's1', batsmanName: 'Surya', runs: 6, msOffset: 3);
      final matchAt100 = _buildMatch(
        ballByBall: [
          _ball(over: 8, ball: 1, batsmanId: 's1', batsmanName: 'Surya', runs: 96, msOffset: 1),
          hundredBall,
        ],
      );
      expect(
        LiveCommentaryEngine.buildSpokenCommentary(hundredBall, match: matchAt100),
        contains('Sensational century for Surya'),
      );

      // Written & Spoken 3-wicket haul
      final threeWktWritten = LiveCommentaryEngine.buildWrittenCommentary(
        overNumber: 14,
        ballNumber: 5,
        bowlerId: 'rashid',
        bowlerName: 'Rashid Khan',
        batsmanName: 'Russell',
        runs: 0,
        isWicket: true,
        wicketType: 'bowled',
        bowlerGetsWicket: true,
        updatedBowlers: [
          BowlerStats(playerId: 'rashid', playerName: 'Rashid Khan', wickets: 3, runs: 18),
        ],
      );
      expect(threeWktWritten, contains('THREE-WICKET HAUL! RASHID KHAN'));
      expect(threeWktWritten, contains('3 for 18'));

      final w3 = _ball(
        over: 14,
        ball: 5,
        bowlerId: 'rashid',
        bowlerName: 'Rashid Khan',
        batsmanName: 'Russell',
        wicket: Wicket(type: 'bowled', playerId: 'r1'),
        msOffset: 30,
      );
      final matchAt3Wkts = _buildMatch(
        ballByBall: [
          _ball(over: 6, ball: 1, bowlerId: 'rashid', bowlerName: 'Rashid Khan', wicket: Wicket(type: 'lbw', playerId: 'p1'), msOffset: 10),
          _ball(over: 10, ball: 2, bowlerId: 'rashid', bowlerName: 'Rashid Khan', wicket: Wicket(type: 'caught', playerId: 'p2'), msOffset: 20),
          w3,
        ],
      );
      expect(
        LiveCommentaryEngine.buildSpokenCommentary(w3, match: matchAt3Wkts),
        contains('Three wickets for Rashid Khan!'),
      );

      // Winning team written + spoken on final delivery
      final winWritten = LiveCommentaryEngine.buildMatchResultCommentary(
        winnerTeamName: 'Titans',
        margin: '6 wickets',
        manOfMatch: 'Surya',
      );
      expect(winWritten, contains('VICTORY FOR TITANS'));
      expect(winWritten, contains('6 wickets'));
      expect(winWritten, contains('Player of the Match: Surya'));

      final winningBall = _ball(over: 19, ball: 3, batsmanName: 'Dhoni', bowlerName: 'Patel', runs: 6, msOffset: 40);
      final completedMatch = MatchModel(
        id: 'm2',
        matchName: 'Final',
        team1Id: 't1',
        team2Id: 't2',
        team1Name: 'Titans',
        team2Name: 'Royals',
        ground: 'Wankhede',
        location: 'Mumbai',
        matchType: 'T20',
        oversPerSide: 20,
        scheduledDate: DateTime(2026, 5, 10),
        status: 'completed',
        currentInnings: 2,
        currentBattingTeam: 'team1',
        bowlingTeam: 'team2',
        currentOver: 19,
        currentBall: 3,
        team1Score: const TeamScore(runs: 185, wickets: 4, overs: 19.3),
        team2Score: const TeamScore(runs: 180, wickets: 7, overs: 20.0),
        ballByBall: [
          winningBall,
          _ball(over: 19, ball: 3, battingTeam: 'SYSTEM', eventType: 'system', commentary: winWritten, msOffset: 41),
        ],
        target: 181,
        result: MatchResult(winner: 'Titans', margin: '6 wickets', manOfMatch: 'Surya'),
        createdBy: 'u1',
        createdAt: DateTime(2026, 5, 10),
        updatedAt: DateTime(2026, 5, 10),
      );
      final winSpoken = LiveCommentaryEngine.buildSpokenCommentary(winningBall, match: completedMatch);
      expect(winSpoken, contains('Victory for Titans!'));
      expect(winSpoken, contains('win by 6 wickets!'));

      final intro = LiveCommentaryEngine.buildMatchIntro(
        _buildMatch(
          currentInnings: 2,
          runs: 120,
          wickets: 3,
          overs: 15.0,
          target: 160,
        ),
      );
      expect(intro, contains('Titans are 120 for 3 wickets'));
      expect(intro, contains('needing 40 runs off 30 balls'));
    });
  });

  group('TtsCommentaryService lag & deduplication', () {
    const channel = MethodChannel('flutter_tts');
    late List<MethodCall> calls;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      calls = [];
      TtsCommentaryService.instance.resetForTest();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        if (call.method == 'getVoices') {
          return [
            {'name': 'en-in-voice', 'locale': 'en-IN'},
          ];
        }
        return 1;
      });
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    test('skips stop() when idle, interrupts only when speaking, deduplicates & ignores system events', () async {
      final tts = TtsCommentaryService.instance;
      await tts.enable();

      final b1 = _ball(over: 0, ball: 1, runs: 4, msOffset: 1);
      await tts.commentOnBall(b1);

      // Idle speak should NOT issue a redundant stop() call before speak().
      expect(calls.where((c) => c.method == 'stop'), isEmpty);
      expect(calls.where((c) => c.method == 'speak').length, 1);

      // Duplicate emission of the exact same ball is ignored.
      await tts.commentOnBall(b1);
      expect(calls.where((c) => c.method == 'speak').length, 1);

      // System events are ignored by commentOnBall.
      final sys = _ball(
        over: 1,
        ball: 0,
        battingTeam: 'SYSTEM',
        eventType: 'system',
        commentary: 'INNINGS BREAK',
        msOffset: 2,
      );
      await tts.commentOnBall(sys);
      expect(calls.where((c) => c.method == 'speak').length, 1);

      // While first utterance is still active (no completion callback yet),
      // a new ball calls stop() once before speaking the new delivery.
      final b2 = _ball(over: 0, ball: 2, runs: 6, msOffset: 3);
      await tts.commentOnBall(b2);
      expect(calls.where((c) => c.method == 'stop').length, 1);
      expect(calls.where((c) => c.method == 'speak').length, 2);

      // After platform fires speak.onComplete, next ball again speaks with zero stop() lag.
      final codec = const StandardMethodCodec();
      await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(
        channel.name,
        codec.encodeMethodCall(const MethodCall('speak.onComplete')),
        (_) {},
      );
      final b3 = _ball(over: 0, ball: 3, runs: 0, msOffset: 4);
      await tts.commentOnBall(b3);
      expect(calls.where((c) => c.method == 'stop').length, 1);
      expect(calls.where((c) => c.method == 'speak').length, 3);
    });

    test('prefers natural male Indian English voice over robotic defaults and preserves speech pauses', () {
      final androidBest = TtsCommentaryService.pickBestVoice([
        {'name': 'en-us-x-sfg-local', 'locale': 'en-US'},
        {'name': 'en-in-x-ena-local', 'locale': 'en-IN'},
        {'name': 'en-in-x-end-local', 'locale': 'en-IN'},
        {'name': 'en-in-x-ene-network', 'locale': 'en-IN'},
        {'name': 'hi-in-x-hia-local', 'locale': 'hi-IN'},
      ]);
      expect(androidBest?['name'], 'en-in-x-ene-network');

      final edgeBest = TtsCommentaryService.pickBestVoice([
        {'name': 'Microsoft David - English (United States)', 'locale': 'en-US'},
        {'name': 'Microsoft Heera - English (India)', 'locale': 'en-IN'},
        {'name': 'Microsoft Prabhat Online (Natural) - English (India)', 'locale': 'en-IN'},
      ]);
      expect(
        edgeBest?['name'],
        'Microsoft Prabhat Online (Natural) - English (India)',
      );

      final edgeFemaleBest = TtsCommentaryService.pickBestVoice([
        {'name': 'Microsoft Prabhat Online (Natural) - English (India)', 'locale': 'en-IN'},
        {'name': 'Microsoft Heera - English (India)', 'locale': 'en-IN'},
        {'name': 'Microsoft Neerja Online (Natural) - English (India)', 'locale': 'en-IN'},
      ], gender: CommentaryVoiceGender.female);
      expect(
        edgeFemaleBest?['name'],
        'Microsoft Neerja Online (Natural) - English (India)',
      );

      final androidFemaleBest = TtsCommentaryService.pickBestVoice([
        {'name': 'en-in-x-ene-network', 'locale': 'en-IN'},
        {'name': 'en-in-x-ena-local', 'locale': 'en-IN'},
        {'name': 'en-in-x-enc-local', 'locale': 'en-IN'},
      ], gender: CommentaryVoiceGender.female);
      expect(androidFemaleBest?['name'], 'en-in-x-enc-local');

      expect(
        TtsCommentaryService.sanitizeForSpeech('Gone! 🙌 Clean strike — what a shot!'),
        'Gone! Clean strike, what a shot!',
      );
    });

    test('setVoiceGender switches between male and female Indian voices and updates pitch', () async {
      TtsCommentaryService.instance.resetForTest();
      final recorded = <MethodCall>[];

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        recorded.add(call);
        if (call.method == 'getVoices') {
          return [
            {'name': 'en-in-x-ene-network', 'locale': 'en-IN'},
            {'name': 'en-in-x-enc-network', 'locale': 'en-IN'},
          ];
        }
        return 1;
      });

      final tts = TtsCommentaryService.instance;
      await tts.init();
      expect((recorded.lastWhere((c) => c.method == 'setVoice').arguments as Map)['name'], 'en-in-x-ene-network');

      await tts.setVoiceGender(CommentaryVoiceGender.female);
      expect(tts.voiceGender, CommentaryVoiceGender.female);
      expect((recorded.lastWhere((c) => c.method == 'setVoice').arguments as Map)['name'], 'en-in-x-enc-network');
      expect((recorded.lastWhere((c) => c.method == 'setPitch').arguments as double), greaterThan(1.0));
    });

    test('retries Indian English voice selection when getVoices is initially empty on Web', () async {
      TtsCommentaryService.instance.resetForTest();
      int voiceQueries = 0;
      final recorded = <MethodCall>[];

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        recorded.add(call);
        if (call.method == 'getVoices') {
          voiceQueries++;
          if (voiceQueries == 1) return <dynamic>[];
          return [
            {'name': 'Google US English', 'locale': 'en-US'},
            {'name': 'Rishi', 'locale': 'en-IN'},
          ];
        }
        return 1;
      });

      final tts = TtsCommentaryService.instance;
      await tts.init();
      expect(recorded.where((c) => c.method == 'setVoice'), isEmpty);

      await tts.enable();
      await tts.speak('Sixer! Into the stands!');
      final setVoiceCalls = recorded.where((c) => c.method == 'setVoice').toList();
      expect(setVoiceCalls.length, 1);
      expect((setVoiceCalls.first.arguments as Map)['name'], 'Rishi');
    });
  });
}
