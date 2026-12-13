import 'package:flutter/foundation.dart';
import '../models/match_model.dart';
import 'api_service.dart';

class StatsService {
  /// Builds the completion payload sent to `/api/matches/:id/complete`.
  @visibleForTesting
  static Map<String, dynamic> buildCompleteMatchPayload(
    MatchModel match, {
    bool recalculate = false,
  }) {
    return {
      'winnerId': match.winnerTeamId,
      'winnerName': match.result?.winner ?? match.winnerTeam ?? '',
      'margin': match.result?.margin ?? match.winningMargin,
      'manOfMatch': match.result?.manOfMatch ?? '',
      'recalculate': recalculate,
    };
  }

  /// Process match completion on the backend so career stats, stars, ranks,
  /// and badges are updated atomically under Firestore security rules.
  Future<void> processMatchCompletion(
    MatchModel match, {
    bool recalculate = false,
    Future<Map<String, dynamic>> Function(String matchId, Map<String, dynamic> payload)?
        completeMatchApi,
  }) async {
    try {
      debugPrint('📊 Updating player stats via backend for match: ${match.id}');
      final caller = completeMatchApi ?? ApiService.instance.completeMatch;
      final res = await caller(
        match.id,
        buildCompleteMatchPayload(match, recalculate: recalculate),
      );
      final updated = (res['updatedPlayerIds'] as List?)?.length ?? 0;
      debugPrint('✅ Backend stats updated for match ${match.id} ($updated players).');
    } catch (e) {
      debugPrint('❌ Failed to update player stats via backend for ${match.id}: $e');
    }
  }

  /// Roll back processed player stats for a completed match on undo.
  Future<void> rollbackMatchStats(String matchId) async {
    try {
      await ApiService.instance.rollbackMatchStats(matchId);
      debugPrint('🔄 Rolled back stats via backend for match: $matchId');
    } catch (e) {
      debugPrint('❌ Failed to roll back stats via backend for $matchId: $e');
    }
  }
}
