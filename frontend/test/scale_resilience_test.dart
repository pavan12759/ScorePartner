import 'package:flutter_test/flutter_test.dart';
import 'package:scorepatner/data/models/match_model.dart';
import 'package:scorepatner/data/models/team_model.dart';
import 'package:scorepatner/data/services/firebase_data_service.dart';

void main() {
  test('TeamModel.buildMemberIds includes leadership and real players while skipping temp IDs', () {
    final team = TeamModel(
      id: 't1',
      spTId: 'SPT12345678',
      name: 'Hyderabad Strikers',
      captainId: 'cap_uid',
      captainName: 'Captain',
      viceCaptainId: 'vc_uid',
      viceCaptainName: 'Vice',
      createdBy: 'creator_uid',
      adminIds: const ['admin_uid', 'cap_uid'],
      players: [
        TeamPlayer(userId: 'p_temp1', name: 'Guest 1', role: 'batsman'),
        TeamPlayer(userId: 'manual_123', name: 'Guest 2', role: 'bowler'),
        TeamPlayer(userId: 'temp_9', name: 'Guest 3', role: 'all-rounder'),
        TeamPlayer(userId: 'real_player_1', name: 'Rohit', role: 'batsman'),
        TeamPlayer(userId: 'cap_uid', name: 'Captain', role: 'all-rounder'),
      ],
      createdAt: DateTime(2026, 12, 31),
    );

    final map = team.toMap();
    final memberIds = List<String>.from(map['memberIds'] as List);

    expect(
      memberIds,
      containsAll(<String>[
        'creator_uid',
        'cap_uid',
        'vc_uid',
        'admin_uid',
        'real_player_1',
      ]),
    );
    expect(memberIds, hasLength(5));
    expect(memberIds.any((id) => id.startsWith('p_') || id.startsWith('manual_') || id.startsWith('temp_')), isFalse);

    final rawExtracted = FirebaseDataService.extractTeamMemberIds(map);
    expect(rawExtracted.toSet(), memberIds.toSet());
  });

  test('MatchModel.fromMap parses backend JSON Timestamp maps and ISO timestamps', () {
    final createdEpochSec = 1798800000;
    final updatedEpochSec = 1798803600;
    final matchMap = <String, dynamic>{
      'id': 'match_cached_1',
      'matchName': 'Village XI vs Youth Club',
      'team1Id': 't1',
      'team1Name': 'Village XI',
      'team2Id': 't2',
      'team2Name': 'Youth Club',
      'team1Score': {'runs': 112, 'wickets': 4, 'overs': 12.3},
      'team2Score': {'runs': 0, 'wickets': 0, 'overs': 0.0},
      'matchType': 'T20',
      'oversPerSide': 20,
      'ground': 'Panchayat Ground',
      'location': 'Telangana',
      'scheduledDate': '2027-01-01T09:00:00.000Z',
      'status': 'live',
      'currentInnings': 1,
      'currentBattingTeam': 'team1',
      'bowlingTeam': 'team2',
      'currentOver': 12,
      'currentBall': 3,
      'ballByBall': [
        {
          'over': 12,
          'ball': 3,
          'runs': 4,
          'extraRuns': 0,
          'isWicket': false,
          'batsmanId': 'b1',
          'batsmanName': 'Raju',
          'bowlerId': 'bw1',
          'bowlerName': 'Kiran',
          'timestamp': {'_seconds': updatedEpochSec, '_nanoseconds': 250000000},
        },
      ],
      'createdBy': 'scorer_uid',
      'createdAt': {'_seconds': createdEpochSec, '_nanoseconds': 0},
      'updatedAt': {'seconds': updatedEpochSec, 'nanoseconds': 500000000},
    };

    final parsed = MatchModel.fromMap(matchMap);
    expect(parsed.id, 'match_cached_1');
    expect(parsed.status, 'live');
    expect(parsed.team1Score.runs, 112);
    expect(
      parsed.scheduledDate.toUtc(),
      DateTime.utc(2027, 1, 1, 9, 0, 0),
    );
    expect(
      parsed.createdAt.millisecondsSinceEpoch,
      createdEpochSec * 1000,
    );
    expect(
      parsed.updatedAt.millisecondsSinceEpoch,
      updatedEpochSec * 1000 + 500,
    );
    expect(parsed.ballByBall, hasLength(1));
    expect(
      parsed.ballByBall.first.timestamp.millisecondsSinceEpoch,
      updatedEpochSec * 1000 + 250,
    );
  });
}
