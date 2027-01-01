import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scorepatner/core/utils/match_share_utils.dart';
import 'package:scorepatner/data/models/match_model.dart';
import 'package:scorepatner/presentation/widgets/match/match_live_share_card.dart';

MatchModel _match({
  String id = 'match_123',
  String team1Name = 'Strikers',
  String team2Name = 'Titans',
  String matchType = 'T20',
  String ground = 'City Oval',
  required String status,
  required int currentInnings,
  required String battingTeam,
  required TeamScore team1Score,
  required TeamScore team2Score,
  int? target,
  String? winnerTeam,
  String? winningMargin,
  String manOfMatch = '',
  String? tournamentName = 'Winter League',
  String matchFormat = 'T20',
  int oversPerSide = 20,
}) {
  return MatchModel(
    id: id,
    matchName: '$team1Name vs $team2Name',
    team1Id: 't1',
    team1Name: team1Name,
    team2Id: 't2',
    team2Name: team2Name,
    team1Score: team1Score,
    team2Score: team2Score,
    matchType: matchType,
    matchFormat: matchFormat,
    oversPerSide: oversPerSide,
    ground: ground,
    location: 'Hyderabad',
    scheduledDate: DateTime(2026, 12, 31),
    status: status,
    currentInnings: currentInnings,
    currentBattingTeam: battingTeam,
    bowlingTeam: battingTeam == 'team1' ? 'team2' : 'team1',
    currentOver: 10,
    currentBall: 0,
    ballByBall: const [],
    createdBy: 'u1',
    createdAt: DateTime(2026, 12, 31),
    updatedAt: DateTime(2026, 12, 31),
    target: target,
    result: winnerTeam != null
        ? MatchResult(
            winner: winnerTeam,
            margin: winningMargin ?? '',
            manOfMatch: manOfMatch,
          )
        : null,
    tournamentName: tournamentName,
  );
}

void main() {
  test('formatMatchShareText includes live scores, overs, CRR, target, RRR, and auto-update link', () {
    final liveChase = _match(
      status: 'live',
      currentInnings: 2,
      battingTeam: 'team2',
      team1Score: TeamScore(runs: 150, wickets: 6, overs: 20.0),
      team2Score: TeamScore(runs: 90, wickets: 3, overs: 10.0),
      target: 151,
    );

    final text = formatMatchShareText(liveChase);
    expect(text, contains('LIVE • Strikers vs Titans'));
    expect(text, contains('Tournament: Winter League'));
    expect(text, contains('Strikers: 150/6 (20.0 ov)'));
    expect(text, contains('Titans: 90/3 (10.0 ov)'));
    expect(text, contains('CRR: 9.00'));
    expect(text, contains('Target: 151'));
    expect(text, contains('RRR: 6.10'));
    expect(text, contains('Titans need 61 runs in 60 balls'));
    expect(text, contains('Venue: City Oval'));
    expect(text, contains('/match/match_123'));
  });

  test('formatMatchShareText handles completed result and first-innings yet to bat', () {
    final firstInnings = _match(
      status: 'live',
      currentInnings: 1,
      battingTeam: 'team1',
      team1Score: TeamScore(runs: 48, wickets: 1, overs: 6.0),
      team2Score: TeamScore(runs: 0, wickets: 0, overs: 0.0),
    );
    final liveText = formatMatchShareText(firstInnings);
    expect(liveText, contains('Strikers: 48/1 (6.0 ov)'));
    expect(liveText, contains('Titans: Yet to bat'));
    expect(liveText, contains('CRR: 8.00'));

    final completed = _match(
      status: 'completed',
      currentInnings: 2,
      battingTeam: 'team2',
      team1Score: TeamScore(runs: 150, wickets: 6, overs: 20.0),
      team2Score: TeamScore(runs: 151, wickets: 4, overs: 18.2),
      winnerTeam: 'Titans',
      winningMargin: '6 wickets',
    );
    final resultText = formatMatchShareText(completed);
    expect(resultText, contains('RESULT • Strikers vs Titans'));
    expect(resultText, contains('Titans won by 6 wickets'));
    expect(resultText, contains('/match/match_123'));
  });

  test('sanitizeMatchShareFileName neutralizes path traversal and blanks', () {
    expect(
      sanitizeMatchShareFileName('../bad/match?id=1'),
      'scorepartner_match____bad_match_id_1.png',
    );
    expect(sanitizeMatchShareFileName('  '), 'scorepartner_match_live.png');
  });

  testWidgets('MatchLiveShareCard renders completed match with tournament and Player of the Match cleanly', (tester) async {
    final completed = _match(
      team1Name: 'RCB',
      team2Name: 'XL TIGERS',
      matchType: 'Tennis Ball',
      ground: 'Srirangapur',
      status: 'completed',
      currentInnings: 2,
      battingTeam: 'team2',
      team1Score: TeamScore(runs: 78, wickets: 1, overs: 5.0),
      team2Score: TeamScore(
        runs: 79,
        wickets: 1,
        overs: 4.5,
        batters: [
          BatterStats(
            playerId: 'p_kishor',
            playerName: 'Kishor',
            runs: 35,
            balls: 13,
            fours: 4,
            sixes: 2,
            isOut: false,
          ),
        ],
      ),
      winnerTeam: 'XL TIGERS',
      winningMargin: '9 wickets',
      manOfMatch: 'Kishor',
      tournamentName: 'Srirangapur Premier League(SPL-16)',
    );

    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: MatchLiveShareCard(
            match: completed,
            totalViews: 1,
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Srirangapur Premier League(SPL-16)'), findsOneWidget);
    expect(find.text('RCB  vs  XL TIGERS'), findsOneWidget);
    expect(find.text('COMPLETED'), findsOneWidget);
    expect(find.text('79/1'), findsOneWidget);
    expect(find.text('(4.5)'), findsOneWidget);
    expect(find.text('78/1 (5.0)'), findsOneWidget);
    expect(find.text('XL TIGERS won by 9 wickets'), findsOneWidget);
    expect(find.text('PLAYER OF THE MATCH'), findsOneWidget);
    expect(find.text('Kishor'), findsOneWidget);
    expect(find.text('35*(13)'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('MatchLiveShareCard renders live chase metrics and equation without overflow', (tester) async {
    final liveChase = _match(
      status: 'live',
      currentInnings: 2,
      battingTeam: 'team2',
      team1Score: TeamScore(runs: 150, wickets: 6, overs: 20.0),
      team2Score: TeamScore(runs: 90, wickets: 3, overs: 10.0),
      target: 151,
    );

    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: MatchLiveShareCard(
            match: liveChase,
            liveViewers: 42,
            totalViews: 1200,
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('LIVE'), findsOneWidget);
    expect(find.text('42'), findsOneWidget);
    expect(find.text('1,200'), findsOneWidget);
    expect(find.text('CRR'), findsOneWidget);
    expect(find.text('9.00'), findsOneWidget);
    expect(find.text('RRR'), findsOneWidget);
    expect(find.text('6.10'), findsOneWidget);
    expect(find.text('TARGET'), findsOneWidget);
    expect(find.text('151'), findsOneWidget);
    expect(find.text('Auto-updating'), findsOneWidget);
    expect(find.text('TITANS NEED 61 RUNS IN 60 BALLS'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('captureMatchShareCardPng generates valid PNG bytes and shareMatchLive sends image + link', (tester) async {
    final liveChase = _match(
      status: 'live',
      currentInnings: 2,
      battingTeam: 'team2',
      team1Score: TeamScore(runs: 150, wickets: 6, overs: 20.0),
      team2Score: TeamScore(runs: 90, wickets: 3, overs: 10.0),
      target: 151,
    );

    final pngBytes = await tester.runAsync(() async {
      return captureMatchShareCardPng(
        liveChase,
        liveViewers: 5,
        totalViews: 12,
        pixelRatio: 2.0,
      );
    });

    expect(pngBytes, isNotNull);
    expect(pngBytes!.length, greaterThan(100));
    // PNG magic header: 89 50 4E 47 0D 0A 1A 0A
    expect(pngBytes.sublist(0, 8), [137, 80, 78, 71, 13, 10, 26, 10]);

    Uint8List? sharedBytes;
    String? sharedText;
    String? sharedSubject;
    String? sharedFileName;

    await tester.runAsync(() async {
      await shareMatchLive(
        liveChase,
        liveViewers: 5,
        totalViews: 12,
        onCapturePng: (m, {tournamentName, liveViewers, totalViews}) async =>
            pngBytes,
        onShare: (bytes, text, subject, fileName) async {
          sharedBytes = bytes;
          sharedText = text;
          sharedSubject = subject;
          sharedFileName = fileName;
        },
      );
    });

    expect(sharedBytes, isNotNull);
    expect(sharedBytes!.length, pngBytes.length);
    expect(sharedText, contains('/match/match_123'));
    expect(sharedText, contains('Titans need 61 runs in 60 balls'));
    expect(sharedSubject, 'Strikers vs Titans • ScorePartner');
    expect(sharedFileName, 'scorepartner_match_match_123.png');

    // Fallback check when image capture returns null
    Uint8List? fallbackBytes = Uint8List(1);
    String? fallbackText;
    await tester.runAsync(() async {
      await shareMatchLive(
        liveChase,
        onCapturePng: (m, {tournamentName, liveViewers, totalViews}) async =>
            null,
        onShare: (bytes, text, subject, fileName) async {
          fallbackBytes = bytes;
          fallbackText = text;
        },
      );
    });
    expect(fallbackBytes, isNull);
    expect(fallbackText, contains('/match/match_123'));
  });
}
