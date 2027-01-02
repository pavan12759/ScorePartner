import 'dart:async';
import 'package:flutter/foundation.dart';
import 'api_service.dart';
import 'socket_service.dart';

/// Real-time viewer tracking backed by Socket.IO rooms + backend REST stats.
///
/// Uses zero Firestore reads and zero Firestore writes so large crowds (1,000–50,000
/// fans) watching a match together never exhaust Firebase Spark quotas or cause
/// document write contention.
class ViewerService {
  static ViewerService? _instance;
  static ViewerService get instance => _instance ??= ViewerService._();
  ViewerService._();

  final SocketService _socketService = SocketService();

  // ── Stream viewer stats ──────────────────────────────────────────

  /// Returns a stream of viewer stats (`{liveViewers, totalViews, peakViewers}`)
  /// for [matchId] from Socket.IO live room counts and backend memory stats.
  Stream<Map<String, int>> streamViewerStats(String matchId) {
    final controller = StreamController<Map<String, int>>();
    StreamSubscription<Map<String, dynamic>>? sub;

    Future<void> loadInitial() async {
      try {
        final res = await ApiService.instance
            .getMatchViewers(matchId)
            .timeout(const Duration(seconds: 6));
        if (!controller.isClosed) {
          controller.add({
            'liveViewers': (res['liveViewers'] as num? ?? 0).toInt(),
            'totalViews': (res['totalViews'] as num? ?? 0).toInt(),
            'peakViewers': (res['peakViewers'] as num? ?? 0).toInt(),
          });
        }
      } catch (e) {
        debugPrint('⚠️ Initial viewer stats unavailable: $e');
        if (!controller.isClosed) {
          controller.add({'liveViewers': 0, 'totalViews': 0, 'peakViewers': 0});
        }
      }
    }

    controller.onListen = () {
      _socketService.joinMatch(matchId);
      sub = _socketService.viewerCountUpdates.listen((event) {
        if (controller.isClosed) return;
        if (event['matchId']?.toString() != matchId) return;
        controller.add({
          'liveViewers': (event['liveViewers'] as num? ?? 0).toInt(),
          'totalViews': (event['totalViews'] as num? ?? 0).toInt(),
          'peakViewers': (event['peakViewers'] as num? ?? 0).toInt(),
        });
      });
      loadInitial();
    };

    controller.onCancel = () {
      sub?.cancel();
      sub = null;
    };

    return controller.stream;
  }

  // ── Join / Leave ─────────────────────────────────────────────────

  /// Join the Socket.IO room for [matchId] when opening match details.
  Future<void> joinMatch(String matchId) async {
    try {
      _socketService.joinMatch(matchId);
    } catch (e) {
      debugPrint('⚠️ Error joining match socket room: $e');
    }
  }

  /// Leave the Socket.IO room for [matchId] when closing match details.
  Future<void> leaveMatch(String matchId) async {
    try {
      _socketService.leaveMatch(matchId);
    } catch (e) {
      debugPrint('⚠️ Error leaving match socket room: $e');
    }
  }

  // ── Cleanup stale viewers (no-op for in-memory Socket.IO tracking) ──

  Future<void> cleanupStaleViewers(
    String matchId, {
    Duration threshold = const Duration(minutes: 5),
  }) async {
    // Socket.IO disconnects automatically remove viewers from room state.
  }
}
