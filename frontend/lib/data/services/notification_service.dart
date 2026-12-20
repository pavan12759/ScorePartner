import 'dart:async' show StreamSubscription;
import 'package:audioplayers/audioplayers.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import '../models/notification_model.dart';
import 'firebase_data_service.dart';
import '../../core/theme/app_theme.dart';
import '../../presentation/screens/profile/player_profile_screen.dart';
import '../../presentation/screens/matches/match_detail_screen.dart';
import '../../presentation/screens/teams/join_requests_screen.dart';
import '../../presentation/screens/teams/team_details_screen.dart';
import '../../presentation/screens/tournament/tournament_details_screen.dart';
import '../../presentation/screens/tournament/tournament_join_requests_screen.dart';

enum NotificationRouteKind {
  playerProfile,
  matchDetail,
  teamJoinRequests,
  tournamentJoinRequests,
  teamDetails,
  tournamentDetails,
}

class NotificationRouteTarget {
  final NotificationRouteKind kind;
  final String id;

  const NotificationRouteTarget(this.kind, this.id);
}

NotificationRouteTarget? resolveNotificationRouteTarget(
  String type,
  Map<String, dynamic> data,
) {
  final tournamentId = data['tournamentId']?.toString() ?? '';
  final teamId = data['teamId']?.toString() ?? '';
  final matchId = (data['matchId'] ?? data['match_id'])?.toString() ?? '';
  final followerId = data['followerId']?.toString() ?? '';

  switch (type) {
    case 'follow':
      return followerId.isNotEmpty
          ? NotificationRouteTarget(NotificationRouteKind.playerProfile, followerId)
          : null;
    case 'matchStart':
    case 'achievement':
      return matchId.isNotEmpty
          ? NotificationRouteTarget(NotificationRouteKind.matchDetail, matchId)
          : null;
    case 'teamJoinRequest':
    case 'tournamentJoinRequest':
      if (tournamentId.isNotEmpty) {
        return NotificationRouteTarget(
          NotificationRouteKind.tournamentJoinRequests,
          tournamentId,
        );
      }
      if (teamId.isNotEmpty) {
        return NotificationRouteTarget(
          NotificationRouteKind.teamJoinRequests,
          teamId,
        );
      }
      return null;
    case 'teamJoinAccepted':
    case 'teamJoinRejected':
    case 'tournamentJoinAccepted':
    case 'tournamentJoinRejected':
      if (tournamentId.isNotEmpty) {
        return NotificationRouteTarget(
          NotificationRouteKind.tournamentDetails,
          tournamentId,
        );
      }
      if (teamId.isNotEmpty) {
        return NotificationRouteTarget(
          NotificationRouteKind.teamDetails,
          teamId,
        );
      }
      return null;
    default:
      return null;
  }
}

bool collectNewUnreadNotification(
  Set<String> knownIds,
  Iterable<NotificationModel> notifications, {
  required bool isInitialSnapshot,
}) {
  if (isInitialSnapshot) {
    for (final n in notifications) {
      knownIds.add(n.id);
    }
    return false;
  }
  bool hasNewUnread = false;
  for (final n in notifications) {
    if (knownIds.add(n.id) && !n.isRead) {
      hasNewUnread = true;
    }
  }
  return hasNewUnread;
}

class NotificationService {
  static final NotificationService _instance = NotificationService._internal();

  factory NotificationService() {
    return _instance;
  }

  NotificationService._internal();

  final FirebaseMessaging _fcm = FirebaseMessaging.instance;
  bool _listenersInitialized = false;
  String? _currentUserUid;
  AudioPlayer? _soundPlayer;
  DateTime? _lastSoundPlayedAt;
  StreamSubscription<List<NotificationModel>>? _inAppNotifSub;
  Set<String> _knownNotificationIds = {};
  bool _hasInitialNotifSnapshot = false;

  /// Plays the custom Fast Yorker Timber Smash notification alert (debounced).
  Future<void> playNotificationSound() async {
    final now = DateTime.now();
    if (_lastSoundPlayedAt != null &&
        now.difference(_lastSoundPlayedAt!).inMilliseconds < 1200) {
      return;
    }
    _lastSoundPlayedAt = now;
    try {
      final player = _soundPlayer ??= AudioPlayer();
      await player.stop();
      await player.play(AssetSource('sounds/scorepartner_notification.wav'));
    } catch (e) {
      debugPrint('⚠️ Could not play notification sound: $e');
    }
  }

  /// Initialize Firebase Messaging
  Future<void> init(
    BuildContext context, {
    GlobalKey<NavigatorState>? navigatorKey,
    GlobalKey<ScaffoldMessengerState>? scaffoldMessengerKey,
  }) async {
    if (_listenersInitialized) return;
    _listenersInitialized = true;

    BuildContext? navContext() =>
        navigatorKey?.currentContext ?? (context.mounted ? context : null);
    ScaffoldMessengerState? messenger() =>
        scaffoldMessengerKey?.currentState ??
        (navContext() != null ? ScaffoldMessenger.maybeOf(navContext()!) : null);

    // Request permissions for iOS and Web
    NotificationSettings settings = await _fcm.requestPermission(
      alert: true,
      announcement: false,
      badge: true,
      carPlay: false,
      criticalAlert: false,
      provisional: false,
      sound: true,
    );

    if (settings.authorizationStatus == AuthorizationStatus.authorized) {
      debugPrint('✅ User granted push permission');
    } else if (settings.authorizationStatus == AuthorizationStatus.provisional) {
      debugPrint('✅ User granted provisional push permission');
    } else {
      debugPrint('❌ User declined or has not accepted push permission');
    }

    // Configure foreground message handling
    FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      debugPrint('Got a message whilst in the foreground!');
      debugPrint('Message data: ${message.data}');

      if (message.notification != null) {
        debugPrint('Message also contained a notification: ${message.notification}');
        playNotificationSound();

        // Show local snackbar for foreground notification via ScaffoldMessengerKey
        final sm = messenger();
        if (sm != null) {
          sm.showSnackBar(
            SnackBar(
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(message.notification!.title ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
                  Text(message.notification!.body ?? ''),
                ],
              ),
              action: SnackBarAction(
                label: 'View',
                onPressed: () {
                  final ctx = navContext();
                  if (ctx != null) {
                    _handleNotificationTap(ctx, message);
                  }
                },
              ),
              duration: const Duration(seconds: 4),
            ),
          );
        }
      }
    });

    // Handle when app is opened via a notification
    FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
      debugPrint('A new onMessageOpenedApp event was published!');
      final ctx = navContext();
      if (ctx != null) {
        _handleNotificationTap(ctx, message);
      }
    });

    // Check if app was opened from terminated state via notification
    RemoteMessage? initialMessage = await FirebaseMessaging.instance.getInitialMessage();
    if (initialMessage != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = navContext();
        if (ctx != null) {
          _handleNotificationTap(ctx, initialMessage);
        }
      });
    }

    // Listen for token refresh
    _fcm.onTokenRefresh.listen((newToken) {
       if (_currentUserUid != null) {
          _saveTokenToFirestore(_currentUserUid!, newToken);
       }
    });
  }

  /// Called when user logs in to attach their FCM token and listen for new alerts
  Future<void> setupForUser(String uid) async {
    if (_currentUserUid == uid) return;
    _currentUserUid = uid;

    _inAppNotifSub?.cancel();
    _hasInitialNotifSnapshot = false;
    _knownNotificationIds = {};
    _inAppNotifSub = FirebaseDataService.instance.getNotifications(uid).listen(
      (notifications) {
        final isInitial = !_hasInitialNotifSnapshot;
        _hasInitialNotifSnapshot = true;
        if (collectNewUnreadNotification(
          _knownNotificationIds,
          notifications,
          isInitialSnapshot: isInitial,
        )) {
          playNotificationSound();
        }
      },
      onError: (e) => debugPrint('⚠️ Notification sound stream error: $e'),
    );

    try {
      // Check permissions first to avoid the permission-blocked exception
      NotificationSettings settings = await _fcm.getNotificationSettings();
      if (settings.authorizationStatus == AuthorizationStatus.authorized ||
          settings.authorizationStatus == AuthorizationStatus.provisional) {
        // Only fetch token if permission is granted
        String? token = await _fcm.getToken();

        if (token != null) {
          debugPrint('FCM Token: $token');
          await _saveTokenToFirestore(uid, token);
        }
      } else {
        debugPrint('Push notifications are not authorized by the user. Skipping token sync.');
      }
    } catch (e) {
      debugPrint('❌ Error getting FCM token: $e');
    }
  }

  /// Clean up token and in-app sound listener when user logs out
  Future<void> clearUser() async {
    await _inAppNotifSub?.cancel();
    _inAppNotifSub = null;
    _hasInitialNotifSnapshot = false;
    _knownNotificationIds = {};
    if (_currentUserUid != null) {
       try {
         String? token = await _fcm.getToken();
         if (token != null) {
            await FirebaseDataService.instance.removeFCMToken(_currentUserUid!, token);
         }
       } catch (e) {
         debugPrint('Error removing token on logout: $e');
       }
    }
    _currentUserUid = null;
  }

  Future<void> _saveTokenToFirestore(String uid, String token) async {
    await FirebaseDataService.instance.saveFCMToken(uid, token);
  }

  void _handleNotificationTap(BuildContext context, RemoteMessage message) {
    final type = message.data['type']?.toString() ?? '';
    handleNotificationData(context, type, message.data);
  }

  /// Navigates from either a push notification or an in-app notification item.
  Future<void> handleNotificationData(
    BuildContext context,
    String type,
    Map<String, dynamic> data,
  ) async {
    final target = resolveNotificationRouteTarget(type, data);
    if (target == null || !context.mounted) return;

    if (target.kind == NotificationRouteKind.matchDetail) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => MatchDetailScreen(matchId: target.id),
        ),
      );
      return;
    }

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(
        child: CircularProgressIndicator(color: AppTheme.primaryOrange),
      ),
    );

    try {
      Widget? destination;
      String notFoundMsg = 'Item no longer available';

      switch (target.kind) {
        case NotificationRouteKind.playerProfile:
          final userModel = await FirebaseDataService.instance.getUserById(target.id);
          notFoundMsg = 'Player profile no longer available';
          if (userModel != null) {
            destination = PlayerProfileScreen(player: userModel);
          }
          break;
        case NotificationRouteKind.tournamentJoinRequests:
          final tournament = await FirebaseDataService.instance.getTournamentById(target.id);
          notFoundMsg = 'Tournament no longer available';
          if (tournament != null) {
            destination = TournamentJoinRequestsScreen(tournament: tournament);
          }
          break;
        case NotificationRouteKind.teamJoinRequests:
          final team = await FirebaseDataService.instance.getTeamById(target.id);
          notFoundMsg = 'Team no longer available';
          if (team != null) {
            destination = JoinRequestsScreen(teamId: team.id, teamName: team.name);
          }
          break;
        case NotificationRouteKind.tournamentDetails:
          final tournament = await FirebaseDataService.instance.getTournamentById(target.id);
          notFoundMsg = 'Tournament no longer available';
          if (tournament != null) {
            destination = TournamentDetailsScreen(tournament: tournament);
          }
          break;
        case NotificationRouteKind.teamDetails:
          final team = await FirebaseDataService.instance.getTeamById(target.id);
          notFoundMsg = 'Team no longer available';
          if (team != null) {
            destination = TeamDetailsScreen(team: team);
          }
          break;
        case NotificationRouteKind.matchDetail:
          break;
      }

      if (context.mounted) {
        Navigator.pop(context); // Hide loading indicator
      }

      if (destination != null && context.mounted) {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => destination!),
        );
      } else if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(notFoundMsg)),
        );
      }
    } catch (e) {
      if (context.mounted) Navigator.pop(context);
    }
  }
}