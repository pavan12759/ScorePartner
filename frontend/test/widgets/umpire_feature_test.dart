import 'package:flutter_test/flutter_test.dart';
import 'package:scorepatner/data/models/match_model.dart';
import 'package:scorepatner/data/services/player_search_service.dart';
import 'package:scorepatner/presentation/screens/profile/umpire_profile_screen.dart';

void main() {
  group('Match Umpires & Player Star Reviews', () {
    test('MatchModel serializes umpires and umpireReviews cleanly', () {
      final umpire = const MatchUmpire(
        userId: 'ump_uid_1',
        name: 'Ramesh Rao',
        spPId: 'SPP12345678',
        role: 'On-Field Umpire',
      );
      final review = MatchUmpireReview(
        id: 'ump_uid_1__p1',
        umpireId: 'ump_uid_1',
        reviewerId: 'p1',
        reviewerName: 'Aarav',
        rating: 5,
        comment: 'Very fair LBW decisions',
        createdAt: DateTime(2026, 12, 16, 14, 0),
      );

      final match = MatchModel.empty().copyWith(
        id: 'm1',
        needsUmpire: true,
        umpires: [umpire],
        umpireReviews: [review],
      );

      final restored = MatchModel.fromMap(match.toMap());
      expect(restored.needsUmpire, isTrue);
      expect(restored.umpires.length, 1);
      expect(restored.umpires.first.userId, 'ump_uid_1');
      expect(restored.umpires.first.spPId, 'SPP12345678');
      expect(restored.umpires.first.role, 'On-Field Umpire');
      expect(restored.umpireReviews.length, 1);
      expect(restored.umpireReviews.first.rating, 5);
      expect(restored.umpireReviews.first.comment, 'Very fair LBW decisions');
    });

    test('mergeUmpireReviews deduplicates by (umpireId, reviewerId) and averages stars', () {
      final older = MatchUmpireReview(
        id: 'u1__p1',
        umpireId: 'u1',
        reviewerId: 'p1',
        reviewerName: 'Player 1',
        rating: 3,
        createdAt: DateTime(2026, 12, 16, 10, 0),
      );
      final newer = MatchUmpireReview(
        id: 'u1__p1',
        umpireId: 'u1',
        reviewerId: 'p1',
        reviewerName: 'Player 1',
        rating: 5,
        comment: 'Updated',
        createdAt: DateTime(2026, 12, 16, 12, 0),
      );
      final p2Review = MatchUmpireReview(
        id: 'u1__p2',
        umpireId: 'u1',
        reviewerId: 'p2',
        reviewerName: 'Player 2',
        rating: 4,
        createdAt: DateTime(2026, 12, 16, 11, 0),
      );

      final merged = MatchModel.mergeUmpireReviews([older], [newer, p2Review]);
      expect(merged.length, 2);
      expect(merged.first.rating, 5);
      expect(MatchModel.averageRatingForUmpireFrom('u1', merged), 4.5);
      expect(MatchModel.averageRatingForUmpireFrom('u_other', merged), 0.0);
    });

    test('PlayerSearchService detects both SP-P ID and 10-digit mobile numbers', () {
      expect(
        PlayerSearchService.detectSearchMethod('SPP12345678'),
        PlayerSearchMethod.sppId,
      );
      expect(
        PlayerSearchService.detectSearchMethod('9876543210'),
        PlayerSearchMethod.mobileNumber,
      );
      expect(
        PlayerSearchService.detectSearchMethod('+91 98765-43210'),
        PlayerSearchMethod.mobileNumber,
      );
    });

    test('computeUmpireCareerSummary aggregates matches, ratings, and formats', () {
      const targetUmpire = MatchUmpire(
        userId: 'u_ramesh',
        name: 'Ramesh',
        spPId: 'SPP11112222',
        role: 'On-Field Umpire',
      );
      const otherUmpire = MatchUmpire(
        userId: 'u_other',
        name: 'Other',
        spPId: 'SPP99990000',
      );

      final m1 = MatchModel.empty().copyWith(
        id: 'm1',
        team1Name: 'Strikers',
        team2Name: 'Royals',
        matchFormat: 'T20',
        status: 'completed',
        scheduledDate: DateTime(2026, 12, 10),
        umpires: const [targetUmpire],
        umpireReviews: [
          MatchUmpireReview(
            id: 'u_ramesh__p1',
            umpireId: 'u_ramesh',
            reviewerId: 'p1',
            reviewerName: 'Virat',
            rating: 5,
            comment: 'Spot on',
            createdAt: DateTime(2026, 12, 10, 18, 0),
          ),
          MatchUmpireReview(
            id: 'u_other__p2',
            umpireId: 'u_other',
            reviewerId: 'p2',
            reviewerName: 'Rohit',
            rating: 1,
            createdAt: DateTime(2026, 12, 10, 19, 0),
          ),
        ],
      );

      final m2 = MatchModel.empty().copyWith(
        id: 'm2',
        team1Name: 'Titans',
        team2Name: 'Kings',
        matchFormat: 'ODI',
        status: 'live',
        scheduledDate: DateTime(2026, 12, 16),
        umpires: const [
          MatchUmpire(
            userId: '',
            name: 'Ramesh',
            spPId: 'spp11112222',
            role: 'Third Umpire',
          ),
        ],
        umpireReviews: [
          MatchUmpireReview(
            id: 'spp11112222__p3',
            umpireId: 'spp11112222',
            reviewerId: 'p3',
            reviewerName: 'Gill',
            rating: 4,
            createdAt: DateTime(2026, 12, 16, 15, 0),
          ),
        ],
      );

      final m3Unrelated = MatchModel.empty().copyWith(
        id: 'm3',
        umpires: const [otherUmpire],
      );

      expect(m1.toMap()['umpireIds'], ['u_ramesh']);

      final summary = computeUmpireCareerSummary(
        umpire: targetUmpire,
        matches: [m1, m2, m3Unrelated],
      );

      expect(summary.totalMatches, 2);
      expect(summary.completedMatches, 1);
      expect(summary.liveMatches, 1);
      expect(summary.totalReviews, 2);
      expect(summary.averageRating, 4.5);
      expect(summary.starBreakdown[5], 1);
      expect(summary.starBreakdown[4], 1);
      expect(summary.recentMatches.first.id, 'm2');
      expect(summary.recentReviews.first.review.reviewerName, 'Gill');
    });
  });
}
