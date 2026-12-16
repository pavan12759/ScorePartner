import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scorepatner/data/models/team_model.dart';
import 'package:scorepatner/presentation/widgets/tournament/performer_poster_widget.dart';

TournamentModel _makeTournament({
  List<TournamentLeaderboardEntry> topRunScorers = const [],
  List<TournamentLeaderboardEntry> topWicketTakers = const [],
  List<TournamentLeaderboardEntry> topSixHitters = const [],
  List<TournamentLeaderboardEntry> topFourHitters = const [],
  List<TournamentLeaderboardEntry> bestEconomy = const [],
  List<TournamentPerformerPoster> performerPosters = const [],
}) {
  return TournamentModel(
    id: 'tour_1',
    name: 'Premier Cup',
    organizerId: 'org_1',
    organizerName: 'Organizer',
    location: 'Bengaluru',
    startDate: DateTime(2026, 12, 16),
    endDate: DateTime(2026, 12, 25),
    registeredTeamIds: const ['t1', 't2'],
    topRunScorers: topRunScorers,
    topWicketTakers: topWicketTakers,
    topSixHitters: topSixHitters,
    topFourHitters: topFourHitters,
    bestEconomy: bestEconomy,
    performerPosters: performerPosters,
  );
}

void main() {
  group('Performer Awards & Posters', () {
    test('extractTournamentPerformerAwards returns TBA slots when stats are empty', () {
      final awards = extractTournamentPerformerAwards(_makeTournament());
      expect(awards.length, 6);
      expect(awards.first.key, 'mvp');
      expect(awards.every((a) => !a.isAssigned && a.playerName == 'TBA'), isTrue);
    });

    test('extractTournamentPerformerAwards ranks MVP by weighted impact formula', () {
      final tournament = _makeTournament(
        topRunScorers: const [
          TournamentLeaderboardEntry(
            playerId: 'p_bat',
            playerName: 'Aarav',
            teamId: 't1',
            teamName: 'Strikers',
            value: 200,
          ),
          TournamentLeaderboardEntry(
            playerId: 'p_all',
            playerName: 'Kabir',
            teamId: 't2',
            teamName: 'Royals',
            value: 150,
          ),
        ],
        topWicketTakers: const [
          TournamentLeaderboardEntry(
            playerId: 'p_all',
            playerName: 'Kabir',
            teamId: 't2',
            teamName: 'Royals',
            value: 8,
          ),
        ],
        topSixHitters: const [
          TournamentLeaderboardEntry(
            playerId: 'p_bat',
            playerName: 'Aarav',
            teamId: 't1',
            teamName: 'Strikers',
            value: 10,
          ),
        ],
        topFourHitters: const [
          TournamentLeaderboardEntry(
            playerId: 'p_bat',
            playerName: 'Aarav',
            teamId: 't1',
            teamName: 'Strikers',
            value: 12,
          ),
        ],
        bestEconomy: const [
          TournamentLeaderboardEntry(
            playerId: 'p_econ',
            playerName: 'Rohan',
            teamId: 't1',
            teamName: 'Strikers',
            average: 4.25,
          ),
        ],
      );

      final awards = extractTournamentPerformerAwards(tournament);
      // Kabir MVP = 150 + 8*25 = 350 vs Aarav MVP = 200 + 10*6 + 12*4 = 308
      expect(awards.first.playerId, 'p_all');
      expect(awards.first.statText, '350 MVP PTS');

      final orangeCap = awards.firstWhere((a) => a.key == 'best_batsman');
      expect(orangeCap.playerName, 'Aarav');
      expect(orangeCap.statText, '200 RUNS');

      final econAce = awards.firstWhere((a) => a.key == 'best_economy');
      expect(econAce.playerName, 'Rohan');
      expect(econAce.statText, '4.25 ECON');
    });

    test('TournamentPerformerPoster round-trips through TournamentModel map', () {
      final poster = TournamentPerformerPoster(
        id: 'poster_1',
        playerId: 'uid_1',
        playerName: 'Virat',
        teamName: 'RCB',
        awardKey: 'best_batsman',
        awardTitle: 'Orange Cap',
        statText: '512 RUNS',
        style: 'collectible_3d',
        imageUrl: 'https://example.com/poster.png',
        isAiGenerated: true,
        createdBy: 'org_1',
        createdAt: DateTime(2026, 12, 16, 12, 30),
      );

      final tournament = _makeTournament(performerPosters: [poster]);
      final restored = TournamentModel.fromMap(tournament.toMap());

      expect(restored.performerPosters.length, 1);
      final roundTripped = restored.performerPosters.first;
      expect(roundTripped.id, 'poster_1');
      expect(roundTripped.playerName, 'Virat');
      expect(roundTripped.awardTitle, 'Orange Cap');
      expect(roundTripped.style, 'collectible_3d');
      expect(roundTripped.isAiGenerated, isTrue);
    });

    test('posterImageProviderFromUrl and PerformerPosterStyle handle inputs safely', () {
      expect(
        PerformerPosterStyle.fromId('unknown_style'),
        PerformerPosterStyle.magazine,
      );
      expect(
        PerformerPosterStyle.fromId('royal_trophy'),
        PerformerPosterStyle.royalTrophy,
      );

      final encoded = base64Encode(Uint8List.fromList([1, 2, 3, 4]));
      expect(
        posterImageProviderFromUrl('data:image/png;base64,$encoded'),
        isA<MemoryImage>(),
      );
      expect(
        posterImageProviderFromUrl('https://example.com/p.png'),
        isA<NetworkImage>(),
      );
      expect(posterImageProviderFromUrl(''), isNull);
    });
  });
}
