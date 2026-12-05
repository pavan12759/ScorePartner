import 'package:flutter_test/flutter_test.dart';
import 'package:scorepatner/data/models/notification_model.dart';
import 'package:scorepatner/data/services/notification_service.dart';

void main() {
  test('routes tournament registration request notification to tournament requests screen', () {
    final target = resolveNotificationRouteTarget('teamJoinRequest', {
      'tournamentId': 'tour123',
      'teamId': 'team456',
      'requestId': 'req789',
    });

    expect(target?.kind, NotificationRouteKind.tournamentJoinRequests);
    expect(target?.id, 'tour123');
  });

  test('routes team join request notification to team requests screen', () {
    final target = resolveNotificationRouteTarget('teamJoinRequest', {
      'teamId': 'team456',
      'requestId': 'req789',
      'playerId': 'user1',
    });

    expect(target?.kind, NotificationRouteKind.teamJoinRequests);
    expect(target?.id, 'team456');
  });

  test('routes accepted/rejected notifications to tournament or team details', () {
    final tourDecision = resolveNotificationRouteTarget('teamJoinAccepted', {
      'tournamentId': 'tour123',
      'teamId': 'team456',
    });
    expect(tourDecision?.kind, NotificationRouteKind.tournamentDetails);
    expect(tourDecision?.id, 'tour123');

    final teamDecision = resolveNotificationRouteTarget('teamJoinRejected', {
      'teamId': 'team456',
    });
    expect(teamDecision?.kind, NotificationRouteKind.teamDetails);
    expect(teamDecision?.id, 'team456');
  });

  test('collectNewUnreadNotification skips initial load and triggers only on new unread items', () {
    final known = <String>{};
    final initial = [
      NotificationModel(
        id: 'n1',
        userId: 'u1',
        type: NotificationType.matchStart,
        title: 'Old unread',
        body: 'Old',
        createdAt: DateTime(2026),
        isRead: false,
      ),
    ];

    expect(
      collectNewUnreadNotification(known, initial, isInitialSnapshot: true),
      isFalse,
    );
    expect(known, contains('n1'));

    // Re-emitting existing or adding already-read notification stays silent
    expect(
      collectNewUnreadNotification(
        known,
        [
          ...initial,
          NotificationModel(
            id: 'n2',
            userId: 'u1',
            type: NotificationType.follow,
            title: 'Already read',
            body: 'Read',
            createdAt: DateTime(2026),
            isRead: true,
          ),
        ],
        isInitialSnapshot: false,
      ),
      isFalse,
    );

    // Brand new unread notification triggers alert sound
    expect(
      collectNewUnreadNotification(
        known,
        [
          ...initial,
          NotificationModel(
            id: 'n3',
            userId: 'u1',
            type: NotificationType.teamJoinRequest,
            title: 'New request',
            body: 'Body',
            createdAt: DateTime(2026),
            isRead: false,
          ),
        ],
        isInitialSnapshot: false,
      ),
      isTrue,
    );
  });
}
