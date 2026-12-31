import 'package:flutter_test/flutter_test.dart';
import 'package:scorepatner/core/utils/match_share_utils.dart';
import 'package:scorepatner/data/models/match_model.dart';

MatchModel _match({
  required String status,
  required int currentInnings,
  required String battingTeam,
  required TeamScore team1Score,
  required TeamScore team2Score,
  int? target,
  String? winnerTeam,
  String? winningMargin,
}) {
  return MatchModel(
    id: 'match_123',
    matchName: 'Strikers vs Titans',
    team1Id: 't1',
    team1Name: 'Strikers',
    team2Id: 't2',
    team2Name: 'Titans',
    team1Score: team1Score,
    team2Score: team2Score,
    matchType: 'T20',
    oversPerSide: 20,
    ground: 'City Oval',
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
            manOfMatch: '',
          )
        : null,
    tournamentName: 'Winter League',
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
}
