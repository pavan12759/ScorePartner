import 'package:flutter_test/flutter_test.dart';
import 'package:scorepatner/data/models/match_model.dart';
import 'package:scorepatner/data/models/team_model.dart';
import 'package:scorepatner/presentation/screens/matches/tabs/squads_tab.dart';

TeamModel _buildTeam({
  required String id,
  required String name,
  required List<TeamPlayer> players,
  String captainId = '',
  String viceCaptainId = '',
}) {
  return TeamModel(
    id: id,
    name: name,
    captainId: captainId,
    captainName: captainId.isNotEmpty ? 'Captain' : '',
    viceCaptainId: viceCaptainId,
    players: players,
    createdAt: DateTime(2026, 12, 16),
  );
}

void main() {
  group('buildMatchTeamSquad', () {
    test('includes full team roster before any innings is played', () {
      final team = _buildTeam(
        id: 'team_1',
        name: 'Royal Strikers',
        captainId: 'uid_1',
        viceCaptainId: 'uid_2',
        players: const [
          TeamPlayer(userId: 'uid_1', name: 'Aarav Sharma', role: 'Batter'),
          TeamPlayer(userId: 'uid_2', name: 'Rohan Verma', role: 'Bowler'),
          TeamPlayer(userId: 'uid_3', name: 'Kabir Mehta', role: 'All-Rounder'),
          TeamPlayer(userId: 'uid_4', name: 'Dev Patel', role: 'Wicket-Keeper'),
        ],
      );

      final match = MatchModel.empty().copyWith(
        team1Id: 'team_1',
        team1Name: 'Royal Strikers',
      );

      final squad = buildMatchTeamSquad(
        match: match,
        isTeam1: true,
        team: team,
      );

      expect(squad.length, 4);
      expect(squad.map((p) => p.name).toList(), [
        'Aarav Sharma',
        'Rohan Verma',
        'Kabir Mehta',
        'Dev Patel',
      ]);
      expect(squad.first.isCaptain, isTrue);
      expect(squad[1].isViceCaptain, isTrue);
      expect(squad[2].role, 'All-Rounder');
    });

    test('deduplicates temp p_ IDs against registered roster players by name', () {
      final team = _buildTeam(
        id: 'team_1',
        name: 'Challengers',
        players: const [
          TeamPlayer(userId: 'uid_virat', name: 'Virat Kohli', role: 'Batter'),
          TeamPlayer(userId: 'uid_bumrah', name: 'Jasprit Bumrah', role: 'Bowler'),
          TeamPlayer(userId: 'uid_jadeja', name: 'Ravindra Jadeja', role: 'All-Rounder'),
        ],
      );

      final match = MatchModel.empty().copyWith(
        team1Id: 'team_1',
        team1Score: TeamScore(
          batters: [
            BatterStats(playerId: 'p_temp_99', playerName: '  virat kohli  '),
          ],
          bowlers: [
            BowlerStats(playerId: 'uid_bumrah', playerName: 'Jasprit Bumrah'),
          ],
        ),
      );

      final squad = buildMatchTeamSquad(
        match: match,
        isTeam1: true,
        team: team,
      );

      expect(squad.length, 3);
      expect(squad.first.id, 'uid_virat');
      expect(squad.first.name, 'Virat Kohli');
      expect(squad.any((p) => p.id == 'uid_jadeja'), isTrue);
    });

    test('keeps distinct walk-in guest players alongside registered roster', () {
      final team = _buildTeam(
        id: 'team_2',
        name: 'Kings',
        players: const [
          TeamPlayer(userId: 'uid_ms', name: 'MS Dhoni', role: 'Wicket-Keeper'),
          TeamPlayer(userId: 'uid_siraj', name: 'Mohammed Siraj', role: 'Bowler'),
        ],
      );

      final match = MatchModel.empty().copyWith(
        team2Id: 'team_2',
        team2Score: TeamScore(
          batters: [
            BatterStats(playerId: 'manual_1', playerName: 'Guest Batter'),
          ],
          bowlers: [
            BowlerStats(playerId: 'p_guest_2', playerName: 'Guest Bowler'),
          ],
        ),
      );

      final squad = buildMatchTeamSquad(
        match: match,
        isTeam1: false,
        team: team,
      );

      expect(squad.length, 4);
      expect(
        squad.map((p) => p.name),
        containsAll(['MS Dhoni', 'Mohammed Siraj', 'Guest Batter', 'Guest Bowler']),
      );
    });
  });
}
