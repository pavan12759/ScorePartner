import 'package:flutter/foundation.dart' show kIsWeb, kReleaseMode;

class AppConstants {
  // App Info
  static const String appName = 'ScorePartner';
  static const String appVersion = '1.0.0';

  static const String _defaultProdApiBaseUrl =
      'https://scorepartner.onrender.com/api';
  static const String prodApiBaseUrl = _defaultProdApiBaseUrl;
  static const String _defaultProdSocketUrl =
      'https://scorepartner.onrender.com';
  static const String prodSocketUrl = _defaultProdSocketUrl;

  static bool get _isLocalHostWeb {
    if (!kIsWeb) return false;
    final host = Uri.base.host.toLowerCase();
    return host == 'localhost' || host == '127.0.0.1';
  }

  static String get apiBaseUrl {
    const configured = String.fromEnvironment('API_BASE_URL', defaultValue: '');
    if (configured.isNotEmpty) {
      return configured.replaceFirst(RegExp(r'/+$'), '');
    }
    if (kIsWeb) {
      return _isLocalHostWeb
          ? 'http://localhost:5000/api'
          : _defaultProdApiBaseUrl;
    }
    return kReleaseMode ? _defaultProdApiBaseUrl : 'http://localhost:5000/api';
  }

  static String get socketServerUrl {
    const configured =
        String.fromEnvironment('SOCKET_SERVER_URL', defaultValue: '');
    if (configured.isNotEmpty) {
      return configured.replaceFirst(RegExp(r'/+$'), '');
    }
    if (kIsWeb) {
      return _isLocalHostWeb
          ? 'http://127.0.0.1:5000'
          : _defaultProdSocketUrl;
    }
    return kReleaseMode ? _defaultProdSocketUrl : 'http://127.0.0.1:5000';
  }

  // Web & Deep-Link Base URL
  // Uses current browser origin on Web (so vercel.app & custom domains both work)
  // and falls back to scorepartner.in (or --dart-define=WEB_BASE_URL=...) on native apps.
  static String get webBaseUrl {
    const configured = String.fromEnvironment('WEB_BASE_URL', defaultValue: '');
    if (configured.isNotEmpty) {
      return configured.replaceFirst(RegExp(r'/+$'), '');
    }
    if (kIsWeb) return Uri.base.origin;
    return 'https://scorepartner.in';
  }

  static String get overlayBaseUrl =>
      apiBaseUrl.replaceFirst(RegExp(r'/api/?$'), '');

  static String matchUrl(String matchId) => '$webBaseUrl/match/$matchId';
  static String teamUrl(String spTIdOrId) => '$webBaseUrl/team/$spTIdOrId';
  static String tournamentUrl(String tournamentId) =>
      '$webBaseUrl/tournament/$tournamentId';
  static String teamInviteUrl(String teamId, String token) =>
      '$webBaseUrl/join/team/$teamId?invite=$token';
  static String tournamentInviteUrl(String tournamentId, String token) =>
      '$webBaseUrl/join/tournament/$tournamentId?invite=$token';
  static String overlayUrl(String matchId, String theme) =>
      '$overlayBaseUrl/live/$matchId/overlay?theme=$theme';

  // App Download Links (Web "Get App" prompt)
  // shortcut: APK and iOS App Store URLs are empty until hosted/published; update these constants when live.
  static const String androidPlayStoreUrl =
      'https://play.google.com/store/apps/details?id=com.scorepatner';
  static const String androidApkUrl = '';
  static const String iosAppStoreUrl = '';

  // Firebase Collections
  static const String usersCollection = 'users';
  static const String matchesCollection = 'matches';
  static const String tournamentsCollection = 'tournaments';
  static const String teamsCollection = 'teams';
  static const String reelsCollection = 'reels';
  static const String newsCollection = 'news';
  static const String notificationsCollection = 'notifications';

  // Match Types
  static const String tennisBall = 'tennis-ball';
  static const String leatherBall = 'leather-ball';

  // Match Status
  static const String scheduledStatus = 'scheduled';
  static const String liveStatus = 'live';
  static const String completedStatus = 'completed';
  static const String abandonedStatus = 'abandoned';

  // Player Roles
  static const String batsmanRole = 'batsman';
  static const String bowlerRole = 'bowler';
  static const String allRounderRole = 'all-rounder';
  static const String wicketKeeperRole = 'wicket-keeper';

  // Batting Styles
  static const String rightHandBatting = 'right-hand';
  static const String leftHandBatting = 'left-hand';

  // Bowling Styles
  static const String fastBowling = 'fast';
  static const String mediumBowling = 'medium';
  static const String spinBowling = 'spin';

  // Tournament Types
  static const String leagueTournament = 'league';
  static const String knockoutTournament = 'knockout';

  // Reel Tags
  static const List<String> reelTags = [
    'six',
    'four',
    'wicket',
    'catch',
    'run-out',
    'celebration',
    'fielding',
  ];

  // Default Overs
  static const List<int> defaultOvers = [5, 6, 8, 10, 15, 20, 25, 30, 40, 50];

  // UI Constants
  static const double defaultPadding = 16.0;
  static const double smallPadding = 8.0;
  static const double largePadding = 24.0;

  // Asset Paths
  static const String logoPath = 'assets/images/logo.png';
  static const String defaultProfilePath = 'assets/images/default_profile.png';
}
