import 'dart:convert';
import 'dart:async';
import 'package:flutter/foundation.dart' show debugPrint, kIsWeb, visibleForTesting;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:firebase_auth/firebase_auth.dart';
import '../../core/constants/app_constants.dart';

/// API Service for communicating with Node.js backend
class ApiService {
  // Singleton
  static ApiService? _instance;
  static ApiService get instance => _instance ??= ApiService._();
  ApiService._();

  // Base URL - configurable for different environments
  // Override via --dart-define=API_BASE_URL=http://your.server.ip:5000/api
  static String get _baseUrl => AppConstants.apiBaseUrl;
  // For Android emulator use: 'http://10.0.2.2:5000/api'
  // For iOS simulator use: 'http://localhost:5000/api'
  // For real device use your computer's IP: 'http://192.168.x.x:5000/api'

  static String? _workingBaseUrl;

  @visibleForTesting
  static void resetWorkingBaseUrl() => _workingBaseUrl = null;

  bool get isUsingProdBackend => _workingBaseUrl == AppConstants.prodApiBaseUrl;

  List<String> get _candidateBaseUrls {
    // If we already found a working URL, use it
    if (_workingBaseUrl != null) {
      return [_workingBaseUrl!];
    }

    // On web, try the local host first when running locally, then prod fallback
    if (kIsWeb) {
      return _baseUrl == AppConstants.prodApiBaseUrl
          ? [_baseUrl]
          : [_baseUrl, AppConstants.prodApiBaseUrl];
    }

    // On mobile devices, try localhost (adb reverse / iOS sim), LAN IP, and emulator
    final urls = <String>[_baseUrl];
    if (_baseUrl.contains('localhost')) {
      urls.add(_baseUrl.replaceAll('localhost', '192.168.1.19')); // Physical device over Wi-Fi
      urls.add(_baseUrl.replaceAll('localhost', '10.0.2.2'));     // Android emulator
    }
    return urls;
  }

  String? _authToken;
  
  /// Initialize the service
  Future<void> initialize() async {
    final prefs = await SharedPreferences.getInstance();
    _authToken = prefs.getString('auth_token');
    debugPrint('🔗 API Service initialized');
  }

  /// Set auth token
  Future<void> setAuthToken(String? token) async {
    _authToken = token;
    final prefs = await SharedPreferences.getInstance();
    if (token != null) {
      await prefs.setString('auth_token', token);
    } else {
      await prefs.remove('auth_token');
    }
  }

  /// Get auth token
  String? get authToken => _authToken;

  /// Check if authenticated
  bool get isAuthenticated => _authToken != null;

  Future<Map<String, String>> _getHeadersAsync({bool forceRefresh = false}) async {
    final headers = <String, String>{
      'Content-Type': 'application/json',
    };

    try {
      final firebaseUser = FirebaseAuth.instance.currentUser;
      if (firebaseUser != null) {
        final idToken = await firebaseUser.getIdToken(forceRefresh);
        if (idToken != null && idToken.isNotEmpty) {
          _authToken = idToken;
          headers['Authorization'] = 'Bearer $idToken';
          return headers;
        }
      }
    } catch (e) {
      debugPrint('⚠️ Failed to get Firebase ID token: $e');
    }

    if (_authToken != null) {
      headers['Authorization'] = 'Bearer $_authToken';
    }
    return headers;
  }

  // ==================== HTTP METHODS ====================

  /// Discover the first reachable candidate backend URL in parallel.
  Future<String?> _discoverWorkingBaseUrl(List<String> candidates) {
    final completer = Completer<String?>();
    var remaining = candidates.length;
    for (final baseUrl in candidates) {
      http
          .get(Uri.parse('$baseUrl/health'))
          .timeout(const Duration(seconds: 3))
          .then((res) {
        if (!completer.isCompleted && res.statusCode < 500) {
          completer.complete(baseUrl);
        }
      }).catchError((_) {
        // Ignore individual probe errors while other candidates are pending.
      }).whenComplete(() {
        remaining--;
        if (remaining == 0 && !completer.isCompleted) {
          completer.complete(null);
        }
      });
    }
    return completer.future;
  }

  Future<Map<String, dynamic>> _send(
    String method,
    String endpoint,
    Future<http.Response> Function(Uri uri, Map<String, String> headers) call, {
    bool allowRediscover = true,
    bool allowAuthRetry = true,
    bool forceRefreshToken = false,
    Duration timeout = const Duration(seconds: 45),
    int remainingRetries = 1,
  }) async {
    final headers = await _getHeadersAsync(forceRefresh: forceRefreshToken);
    final hadCachedUrl = _workingBaseUrl != null;
    var candidates = _candidateBaseUrls;

    if (!hadCachedUrl && candidates.length > 1) {
      final discovered = await _discoverWorkingBaseUrl(candidates);
      if (discovered == null) {
        if (!candidates.contains(AppConstants.prodApiBaseUrl)) {
          candidates = [AppConstants.prodApiBaseUrl];
        } else {
          throw ApiException(
            'Unable to reach server. Make sure the backend is running on the same network (or run adb reverse tcp:5000 tcp:5000).',
          );
        }
      } else {
        _workingBaseUrl = discovered;
        candidates = [discovered];
      }
    }

    Object? lastError;
    for (final baseUrl in candidates) {
      try {
        final response = await call(
          Uri.parse('$baseUrl$endpoint'),
          headers,
        ).timeout(timeout);
        _workingBaseUrl = baseUrl;
        return _handleResponse(response);
      } on ApiException catch (e) {
        if (e.statusCode == 401 &&
            allowAuthRetry &&
            FirebaseAuth.instance.currentUser != null) {
          return _send(
            method,
            endpoint,
            call,
            allowRediscover: allowRediscover,
            allowAuthRetry: false,
            forceRefreshToken: true,
            timeout: timeout,
            remainingRetries: remainingRetries,
          );
        }
        final isTransientHttp =
            e.statusCode == 502 || e.statusCode == 503 || e.statusCode == 504;
        if (isTransientHttp && remainingRetries > 0) {
          await Future<void>.delayed(const Duration(seconds: 2));
          return _send(
            method,
            endpoint,
            call,
            allowRediscover: allowRediscover,
            allowAuthRetry: allowAuthRetry,
            forceRefreshToken: forceRefreshToken,
            timeout: timeout,
            remainingRetries: remainingRetries - 1,
          );
        }
        rethrow;
      } catch (e) {
        if (_workingBaseUrl == baseUrl) {
          _workingBaseUrl = null;
        }
        lastError = e;
        debugPrint('⚠️ $method $baseUrl$endpoint error: $e');
      }
    }

    if (remainingRetries > 0) {
      await Future<void>.delayed(const Duration(seconds: 2));
      return _send(
        method,
        endpoint,
        call,
        allowRediscover: false,
        allowAuthRetry: allowAuthRetry,
        forceRefreshToken: forceRefreshToken,
        timeout: timeout,
        remainingRetries: remainingRetries - 1,
      );
    }

    // Retry once with fresh candidate discovery if a cached URL went stale (e.g. network switch).
    if (hadCachedUrl && allowRediscover) {
      return _send(
        method,
        endpoint,
        call,
        allowRediscover: false,
        allowAuthRetry: allowAuthRetry,
        forceRefreshToken: forceRefreshToken,
        timeout: timeout,
        remainingRetries: 0,
      );
    }

    debugPrint('❌ $method $endpoint error: $lastError');
    throw ApiException('Network error: $lastError');
  }

  static bool _warmUpInFlight = false;

  /// Wake the backend (helpful for sleeping Render instances) in the background.
  Future<void> warmUp() async {
    if (_warmUpInFlight) return;
    _warmUpInFlight = true;
    try {
      await _send(
        'GET',
        '/health',
        (uri, headers) => http.get(uri, headers: headers),
        timeout: const Duration(seconds: 65),
        remainingRetries: 0,
      );
    } catch (_) {
      // Best-effort wakeup only.
    } finally {
      _warmUpInFlight = false;
    }
  }

  /// GET request
  Future<Map<String, dynamic>> get(
    String endpoint, {
    Duration timeout = const Duration(seconds: 45),
    int retries = 1,
  }) =>
      _send(
        'GET',
        endpoint,
        (uri, headers) => http.get(uri, headers: headers),
        timeout: timeout,
        remainingRetries: retries,
      );

  /// POST request
  Future<Map<String, dynamic>> post(
    String endpoint,
    Map<String, dynamic> data, {
    Duration timeout = const Duration(seconds: 45),
    int retries = 1,
  }) =>
      _send(
        'POST',
        endpoint,
        (uri, headers) => http.post(uri, headers: headers, body: jsonEncode(data)),
        timeout: timeout,
        remainingRetries: retries,
      );

  /// PUT request
  Future<Map<String, dynamic>> put(
    String endpoint,
    Map<String, dynamic> data, {
    Duration timeout = const Duration(seconds: 45),
    int retries = 1,
  }) =>
      _send(
        'PUT',
        endpoint,
        (uri, headers) => http.put(uri, headers: headers, body: jsonEncode(data)),
        timeout: timeout,
        remainingRetries: retries,
      );

  /// DELETE request
  Future<Map<String, dynamic>> delete(
    String endpoint, {
    Duration timeout = const Duration(seconds: 45),
    int retries = 1,
  }) =>
      _send(
        'DELETE',
        endpoint,
        (uri, headers) => http.delete(uri, headers: headers),
        timeout: timeout,
        remainingRetries: retries,
      );

  /// Handle HTTP response
  Map<String, dynamic> _handleResponse(http.Response response) {
    Map<String, dynamic> body;
    try {
      final decoded =
          response.body.isEmpty ? <String, dynamic>{} : jsonDecode(response.body);
      body = decoded is Map<String, dynamic> ? decoded : <String, dynamic>{};
    } on FormatException {
      throw ApiException(
        'Unexpected server response (${response.statusCode})',
        statusCode: response.statusCode,
      );
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return body;
    } else if (response.statusCode == 401) {
      // Clear token on unauthorized
      setAuthToken(null);
      throw ApiException(body['error'] ?? 'Unauthorized', statusCode: 401);
    } else {
      throw ApiException(
        body['error'] ?? 'Request failed',
        statusCode: response.statusCode,
      );
    }
  }

  // ==================== AUTH ENDPOINTS ====================

  /// Register new user
  Future<Map<String, dynamic>> register({
    required String email,
    required String password,
    required String name,
    String? phoneNumber,
  }) async {
    final response = await post('/auth/register', {
      'email': email,
      'password': password,
      'name': name,
      if (phoneNumber != null) 'phoneNumber': phoneNumber,
    });
    
    // Save token
    if (response['token'] != null) {
      await setAuthToken(response['token']);
    }
    
    return response;
  }

  /// Login user
  Future<Map<String, dynamic>> login({
    required String email,
    required String password,
  }) async {
    final response = await post('/auth/login', {
      'email': email,
      'password': password,
    });
    
    // Save token
    if (response['token'] != null) {
      await setAuthToken(response['token']);
    }
    
    return response;
  }

  /// Get current user profile
  Future<Map<String, dynamic>> getProfile() async {
    return get('/auth/profile');
  }

  /// Update user profile
  Future<Map<String, dynamic>> updateProfile(Map<String, dynamic> data) async {
    return put('/auth/profile', data);
  }

  /// Permanently delete current user account (Play Store requirement)
  Future<Map<String, dynamic>> deleteAccount() async {
    return delete('/auth/profile');
  }

  /// Logout
  Future<void> logout() async {
    await setAuthToken(null);
  }

  // ==================== MATCH ENDPOINTS ====================

  /// Get all matches
  Future<Map<String, dynamic>> getMatches({
    String? status,
    String? ballType,
    int page = 1,
    int limit = 20,
  }) async {
    String endpoint = '/matches?page=$page&limit=$limit';
    if (status != null) endpoint += '&status=$status';
    if (ballType != null) endpoint += '&ballType=$ballType';
    return get(endpoint);
  }

  /// Get live matches
  Future<Map<String, dynamic>> getLiveMatches() async {
    return get('/matches/live');
  }

  /// Get recent completed matches (cached on backend)
  Future<Map<String, dynamic>> getPastMatches() async {
    return get('/matches/past');
  }

  /// Get live viewer counts for a match from backend Socket.IO room state
  Future<Map<String, dynamic>> getMatchViewers(String matchId) async {
    return get('/matches/$matchId/viewers');
  }

  /// Get upcoming matches
  Future<Map<String, dynamic>> getUpcomingMatches() async {
    return get('/matches/upcoming');
  }

  /// Get user matches
  Future<Map<String, dynamic>> getUserMatches(String userId) async {
    return get('/matches/user/$userId');
  }

  /// Get match by ID
  Future<Map<String, dynamic>> getMatch(String matchId) async {
    return get('/matches/$matchId');
  }

  /// Create match
  Future<Map<String, dynamic>> createMatch(Map<String, dynamic> matchData) async {
    return post('/matches', matchData);
  }

  /// Update match
  Future<Map<String, dynamic>> updateMatch(String matchId, Map<String, dynamic> data) async {
    return put('/matches/$matchId', data);
  }

  /// Add ball event
  Future<Map<String, dynamic>> addBallEvent(String matchId, Map<String, dynamic> ballEvent) async {
    return post('/matches/$matchId/ball', ballEvent);
  }

  /// Complete match and update player stats via backend
  Future<Map<String, dynamic>> completeMatch(String matchId, Map<String, dynamic> result) async {
    return put(
      '/matches/$matchId/complete',
      result,
      timeout: const Duration(seconds: 75),
      retries: 1,
    );
  }

  /// Roll back processed player stats for a match (undo/delete)
  Future<Map<String, dynamic>> rollbackMatchStats(String matchId) async {
    return post(
      '/matches/$matchId/rollback-stats',
      {},
      timeout: const Duration(seconds: 75),
      retries: 1,
    );
  }

  /// Recalculate current authenticated user's career stats from completed matches
  Future<Map<String, dynamic>> recalculateMyStats() async {
    return post(
      '/matches/recalculate-my-stats',
      {},
      timeout: const Duration(seconds: 75),
      retries: 1,
    );
  }

  /// Append achievement badges via backend Admin SDK
  Future<Map<String, dynamic>> addPlayerAchievements(
    String targetUserId,
    List<Map<String, dynamic>> achievements, {
    String? matchId,
  }) async {
    return post('/users/achievements', {
      'targetUserId': targetUserId,
      'achievements': achievements,
      if (matchId != null && matchId.isNotEmpty) 'matchId': matchId,
    });
  }

  /// Delete match
  Future<Map<String, dynamic>> deleteMatch(String matchId) async {
    return delete(
      '/matches/$matchId',
      timeout: const Duration(seconds: 75),
      retries: 1,
    );
  }

  // ==================== TEAM ENDPOINTS ====================

  /// Get all teams
  Future<Map<String, dynamic>> getTeams({int page = 1, int limit = 20}) async {
    return get('/teams?page=$page&limit=$limit');
  }

  /// Get user teams
  Future<Map<String, dynamic>> getUserTeams(String userId) async {
    return get('/teams/user/$userId');
  }

  /// Get team by ID
  Future<Map<String, dynamic>> getTeam(String teamId) async {
    return get('/teams/$teamId');
  }

  /// Create team
  Future<Map<String, dynamic>> createTeam(Map<String, dynamic> teamData) async {
    return post('/teams', teamData);
  }

  /// Lookup team by SPT ID
  Future<Map<String, dynamic>> lookupTeamBySptId(String sptId) async {
    return get('/teams/sptid/$sptId');
  }

  /// Update team
  Future<Map<String, dynamic>> updateTeam(String teamId, Map<String, dynamic> data) async {
    return put('/teams/$teamId', data);
  }

  /// Add player to team
  Future<Map<String, dynamic>> addPlayerToTeam(String teamId, Map<String, dynamic> player) async {
    return post('/teams/$teamId/players', player);
  }

  /// Remove player from team
  Future<Map<String, dynamic>> removePlayerFromTeam(String teamId, String playerId) async {
    return delete('/teams/$teamId/players/$playerId');
  }

  /// Delete team
  Future<Map<String, dynamic>> deleteTeam(String teamId) async {
    return delete('/teams/$teamId');
  }

  // ==================== TOURNAMENT ENDPOINTS ====================

  /// Get all tournaments
  Future<Map<String, dynamic>> getTournaments({String? status, int page = 1, int limit = 20}) async {
    String endpoint = '/tournaments?page=$page&limit=$limit';
    if (status != null) endpoint += '&status=$status';
    return get(endpoint);
  }

  /// Get upcoming tournaments
  Future<Map<String, dynamic>> getUpcomingTournaments() async {
    return get('/tournaments/upcoming');
  }

  /// Get tournament by ID
  Future<Map<String, dynamic>> getTournament(String tournamentId) async {
    return get('/tournaments/$tournamentId');
  }

  /// Create tournament
  Future<Map<String, dynamic>> createTournament(Map<String, dynamic> data) async {
    return post('/tournaments', data);
  }

  /// Update tournament
  Future<Map<String, dynamic>> updateTournament(String tournamentId, Map<String, dynamic> data) async {
    return put('/tournaments/$tournamentId', data);
  }

  /// Register team for tournament
  Future<Map<String, dynamic>> registerTeamForTournament(String tournamentId, String teamId) async {
    return post('/tournaments/$tournamentId/register', {'teamId': teamId});
  }

  /// Unregister team from tournament
  Future<Map<String, dynamic>> unregisterTeamFromTournament(String tournamentId, String teamId) async {
    return delete('/tournaments/$tournamentId/register/$teamId');
  }

  /// Delete tournament
  Future<Map<String, dynamic>> deleteTournament(String tournamentId) async {
    return delete('/tournaments/$tournamentId');
  }

  // ==================== USER ENDPOINTS ====================

  /// Get user by ID
  Future<Map<String, dynamic>> getUser(String userId) async {
    return get('/users/$userId');
  }

  /// Get user stats
  Future<Map<String, dynamic>> getUserStats(String userId) async {
    return get('/users/$userId/stats');
  }

  /// Search users
  Future<Map<String, dynamic>> searchUsers(String query) async {
    return get('/users/search/$query');
  }

  /// Lookup user by SPP ID
  Future<Map<String, dynamic>> lookupUserBySppId(String sppId) async {
    return get('/users/sppid/$sppId');
  }

  /// Lookup user by verified mobile number
  Future<Map<String, dynamic>> lookupUserByPhone(String phoneNumber) async {
    final encoded = Uri.encodeComponent(phoneNumber);
    return get('/users/phone/$encoded');
  }

  /// Unified player lookup by SPP ID or mobile number
  Future<Map<String, dynamic>> lookupPlayer(String query) async {
    final encoded = Uri.encodeComponent(query);
    return get('/users/lookup?q=$encoded');
  }

  /// Submit or update a player's 1-5 star review for a match umpire
  Future<Map<String, dynamic>> submitUmpireReview(
    String matchId, {
    required String umpireId,
    required int rating,
    String comment = '',
  }) async {
    return post(
      '/matches/$matchId/umpire-review',
      {
        'umpireId': umpireId,
        'rating': rating,
        if (comment.trim().isNotEmpty) 'comment': comment.trim(),
      },
      retries: 0,
    );
  }
}

/// API Exception class
class ApiException implements Exception {
  final String message;
  final int? statusCode;

  ApiException(this.message, {this.statusCode});

  @override
  String toString() => 'ApiException: $message (status: $statusCode)';
}
