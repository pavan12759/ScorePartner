import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/match_model.dart';
import 'api_service.dart';

class StatsService {
  static const String _pendingKey = 'pending_match_stats_completions_v1';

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

  Future<void> _queuePending(String matchId, Map<String, dynamic> payload) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_pendingKey);
      final Map<String, dynamic> pending =
          raw != null && raw.isNotEmpty ? Map<String, dynamic>.from(jsonDecode(raw) as Map) : {};
      pending[matchId] = payload;
      await prefs.setString(_pendingKey, jsonEncode(pending));
    } catch (_) {
      // Ignore storage errors (e.g. unit test bindings not initialized).
    }
  }

  Future<void> _removePending(String matchId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_pendingKey);
      if (raw == null || raw.isEmpty) return;
      final Map<String, dynamic> pending =
          Map<String, dynamic>.from(jsonDecode(raw) as Map);
      if (pending.remove(matchId) != null) {
        await prefs.setString(_pendingKey, jsonEncode(pending));
      }
    } catch (_) {}
  }

  /// Replay any queued match completions that previously failed (e.g. offline/cold start).
  static Future<void> syncPendingCompletions() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_pendingKey);
      if (raw == null || raw.isEmpty) return;
      final Map<String, dynamic> pending =
          Map<String, dynamic>.from(jsonDecode(raw) as Map);
      if (pending.isEmpty) return;

      for (final entry in pending.entries.toList()) {
        try {
          final payload = Map<String, dynamic>.from(entry.value as Map);
          await ApiService.instance.completeMatch(entry.key, payload);
          pending.remove(entry.key);
        } catch (e) {
          debugPrint('⏳ Pending stats sync deferred for ${entry.key}: $e');
        }
      }
      await prefs.setString(_pendingKey, jsonEncode(pending));
    } catch (_) {}
  }

  /// Process match completion on the backend so career stats, stars, ranks,
  /// and badges are updated atomically under Firestore security rules.
  Future<bool> processMatchCompletion(
    MatchModel match, {
    bool recalculate = false,
    Future<Map<String, dynamic>> Function(String matchId, Map<String, dynamic> payload)?
        completeMatchApi,
  }) async {
    final payload = buildCompleteMatchPayload(match, recalculate: recalculate);
    try {
      debugPrint('📊 Updating player stats via backend for match: ${match.id}');
      final caller = completeMatchApi ?? ApiService.instance.completeMatch;
      final res = await caller(match.id, payload);
      await _removePending(match.id);
      final updated = (res['updatedPlayerIds'] as List?)?.length ?? 0;
      debugPrint('✅ Backend stats updated for match ${match.id} ($updated players).');
      return true;
    } catch (e) {
      debugPrint('❌ Failed to update player stats via backend for ${match.id}: $e');
      if (completeMatchApi == null) {
        await _queuePending(match.id, payload);
      }
      return false;
    }
  }

  /// Roll back processed player stats for a completed match on undo.
  Future<bool> rollbackMatchStats(String matchId) async {
    try {
      await ApiService.instance.rollbackMatchStats(matchId);
      await _removePending(matchId);
      debugPrint('🔄 Rolled back stats via backend for match: $matchId');
      return true;
    } catch (e) {
      debugPrint('❌ Failed to roll back stats via backend for $matchId: $e');
      return false;
    }
  }
}
