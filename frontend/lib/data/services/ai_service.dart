import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart' show Uint8List, debugPrint, kIsWeb, visibleForTesting;
import 'package:http/http.dart' as http;
import 'package:firebase_auth/firebase_auth.dart';
import '../models/ai_models.dart';
import '../models/api_response.dart';
import '../services/api/cricket_api_service.dart';
import '../services/api/open_weather_map_service.dart';
import '../services/api/cric_api_service.dart';
import '../../core/constants/app_constants.dart';

/// ScorePartner AI Service — Communicates with the backend AI API.
/// All AI requests go through the Node.js backend, never directly to AI providers.
class ScorePartnerAIService {
  // Singleton
  static ScorePartnerAIService? _instance;
  static ScorePartnerAIService get instance =>
      _instance ??= ScorePartnerAIService._();
  ScorePartnerAIService._();

  // Base URL — same as ApiService
  static String get _baseUrl => AppConstants.apiBaseUrl;

  static String? _workingBaseUrl;

  @visibleForTesting
  static void resetWorkingBaseUrl() => _workingBaseUrl = null;

  // Service instances - declared as fields
  final CricketApiService _cricketService = CricketApiService();
  final OpenWeatherMapService _weatherService = OpenWeatherMapService(apiKey: '');
  final CricApiService _cricService = CricApiService(apiKey: '');

  List<String> get _localCandidateBaseUrls {
    if (kIsWeb) {
      return [_baseUrl];
    }

    // Try localhost (adb reverse / iOS sim) and Android emulator before prod fallback
    final urls = <String>[_baseUrl];
    if (_baseUrl.contains('localhost')) {
      urls.add(_baseUrl.replaceAll('localhost', '10.0.2.2'));
    }
    return urls;
  }

  Future<List<String>> _discoverBaseUrls() async {
    final localCandidates = _localCandidateBaseUrls;
    if (!kIsWeb && localCandidates.length > 1) {
      final completer = Completer<String?>();
      var remaining = localCandidates.length;
      for (final baseUrl in localCandidates) {
        http
            .get(Uri.parse('$baseUrl/health'))
            .timeout(const Duration(seconds: 2))
            .then((res) {
          if (!completer.isCompleted && res.statusCode < 500) {
            completer.complete(baseUrl);
          }
        }).catchError((_) {}).whenComplete(() {
          remaining--;
          if (remaining == 0 && !completer.isCompleted) {
            completer.complete(null);
          }
        });
      }
      final discovered = await completer.future;
      if (discovered != null && discovered != AppConstants.prodApiBaseUrl) {
        return [discovered, AppConstants.prodApiBaseUrl];
      }
      if (discovered != null) {
        return [discovered];
      }
      // None of the local candidates answered /health; skip 25s chat timeouts on
      // unroutable local hosts (e.g. 10.0.2.2 on physical devices) and use prod.
      if (!localCandidates.contains(AppConstants.prodApiBaseUrl)) {
        return [AppConstants.prodApiBaseUrl];
      }
    }

    if (!kIsWeb && !localCandidates.contains(AppConstants.prodApiBaseUrl)) {
      return [...localCandidates, AppConstants.prodApiBaseUrl];
    }
    return localCandidates;
  }

  Future<T> _requestWithDiscovery<T>(
    Future<T> Function(String baseUrl) action, {
    required String label,
  }) async {
    final candidates = _workingBaseUrl != null
        ? [_workingBaseUrl!]
        : await _discoverBaseUrls();

    for (final baseUrl in candidates) {
      try {
        final result = await action(baseUrl);
        _workingBaseUrl = baseUrl;
        return result;
      } catch (e) {
        if (e is AIServiceException) rethrow;
        final wasCached = _workingBaseUrl == baseUrl;
        _workingBaseUrl = null;
        debugPrint('⚠️ $label request to $baseUrl failed: $e');
        if (wasCached) {
          for (final fallbackUrl in await _discoverBaseUrls()) {
            if (fallbackUrl == baseUrl) continue;
            try {
              final result = await action(fallbackUrl);
              _workingBaseUrl = fallbackUrl;
              return result;
            } catch (fallbackErr) {
              if (fallbackErr is AIServiceException) rethrow;
              _workingBaseUrl = null;
              debugPrint('⚠️ $label request to $fallbackUrl failed: $fallbackErr');
            }
          }
        }
      }
    }

    throw AIServiceException(
        'Unable to connect to ScorePartner. Check your internet connection.');
  }

  /// Get Firebase auth token for API calls
  Future<String?> _getAuthToken() async {
    try {
      return await FirebaseAuth.instance.currentUser?.getIdToken();
    } catch (e) {
      debugPrint('⚠️ Failed to get auth token: $e');
      return null;
    }
  }

  /// Send a chat message to ScorePartner AI
  Future<AIResponse> sendMessage(
    String message, {
    List<AIMessage>? conversationHistory,
  }) async {
    final token = await _getAuthToken();
    if (token == null) {
      throw AIServiceException('Please sign in to use ScorePartner AI');
    }

    // Build conversation history for context
    final history = conversationHistory
            ?.where((m) => !m.isLoading && m.error == null)
            .map((m) => {'role': m.role, 'content': m.content})
            .toList() ??
        [];

    final body = jsonEncode({
      'message': message,
      'conversationHistory': history,
    });

    final headers = {
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $token',
    };

    return _requestWithDiscovery((baseUrl) async {
      final response = await http
          .post(
            Uri.parse('$baseUrl/ai/chat'),
            headers: headers,
            body: body,
          )
          .timeout(const Duration(seconds: 25));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        return AIResponse.fromJson(data);
      } else if (response.statusCode == 401) {
        throw AIServiceException('Please sign in to use ScorePartner AI');
      } else if (response.statusCode == 429) {
        throw AIServiceException(
            'You\'ve sent too many messages. Please wait a moment.');
      } else if (response.statusCode == 503) {
        throw AIServiceException(
            'ScorePartner AI is not available right now. Please try again later.');
      } else {
        String message = 'Something went wrong';
        try {
          final errorData = jsonDecode(response.body);
          if (errorData is Map && errorData['error'] is String) {
            message = errorData['error'] as String;
          }
        } catch (_) {}
        throw AIServiceException(message);
      }
    }, label: 'AI');
  }

  /// Fetch current cricket news via backend
  Future<List<NewsArticle>> getCricketNews({
    String? query,
    int limit = 5,
    bool throwOnError = false,
  }) async {
    final token = await _getAuthToken();
    final headers = <String, String>{
      'Content-Type': 'application/json',
    };
    if (token != null) {
      headers['Authorization'] = 'Bearer $token';
    }

    final queryParams = <String, String>{};
    if (query != null && query.trim().isNotEmpty) {
      queryParams['q'] = query.trim();
    }
    queryParams['limit'] = limit.toString();

    try {
      return await _requestWithDiscovery((baseUrl) async {
        final uri = Uri.parse('$baseUrl/ai/news')
            .replace(queryParameters: queryParams);
        final response = await http
            .get(uri, headers: headers)
            .timeout(const Duration(seconds: 15));

        if (response.statusCode == 200) {
          final data = jsonDecode(response.body) as Map<String, dynamic>;
          final parsed = (data['articles'] as List<dynamic>?)
                  ?.map(
                      (a) => NewsArticle.fromJson(a as Map<String, dynamic>))
                  .toList() ??
              [];
          final valid =
              parsed.where((a) => !a.isUnavailablePlaceholder).toList();
          if (valid.isEmpty && parsed.isNotEmpty) {
            final msg = parsed.first.summary.isNotEmpty
                ? parsed.first.summary
                : parsed.first.title;
            throw AIServiceException(msg);
          }
          return valid;
        }
        throw Exception('HTTP ${response.statusCode}');
      }, label: 'News');
    } catch (e) {
      if (throwOnError) {
        if (e is AIServiceException) rethrow;
        throw AIServiceException(e.toString());
      }
      return [];
    }
  }

  /// Generate a ChatGPT-style performer award poster via backend Gemini AI.
  Future<GeneratedPerformerPoster> generatePerformerPoster({
    required String playerName,
    String teamName = '',
    String tournamentName = '',
    String location = '',
    String awardTitle = 'TOURNAMENT MVP',
    String statText = '',
    String style = 'magazine',
    Uint8List? photoBytes,
    String mimeType = 'image/jpeg',
  }) async {
    final token = await _getAuthToken();
    if (token == null) {
      throw AIServiceException('Please sign in to use AI Poster Studio');
    }

    String? imageBase64;
    String outgoingMime = mimeType;
    if (photoBytes != null && photoBytes.isNotEmpty) {
      Uint8List uploadBytes = photoBytes;
      if (uploadBytes.length > 350000) {
        try {
          final codec = await ui.instantiateImageCodec(
            photoBytes,
            targetWidth: 512,
          );
          final frame = await codec.getNextFrame();
          final data =
              await frame.image.toByteData(format: ui.ImageByteFormat.png);
          if (data != null) {
            uploadBytes = data.buffer.asUint8List();
            outgoingMime = 'image/png';
          }
        } catch (_) {}
      }
      imageBase64 = base64Encode(uploadBytes);
    }

    final body = jsonEncode({
      'playerName': playerName.trim(),
      'teamName': teamName.trim(),
      'tournamentName': tournamentName.trim(),
      'location': location.trim(),
      'awardTitle': awardTitle.trim(),
      'statText': statText.trim(),
      'style': style,
      'imageBase64': ?imageBase64,
      if (imageBase64 != null) 'mimeType': outgoingMime,
    });

    final headers = {
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $token',
    };

    return _requestWithDiscovery((baseUrl) async {
      final response = await http
          .post(
            Uri.parse('$baseUrl/ai/generate-poster'),
            headers: headers,
            body: body,
          )
          .timeout(const Duration(seconds: 45));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final rawB64 = data['imageBase64'] as String? ?? '';
        if (rawB64.isEmpty) {
          throw AIServiceException('Empty AI poster response');
        }
        return GeneratedPerformerPoster(
          imageBytes: base64Decode(rawB64),
          mimeType: data['mimeType'] as String? ?? 'image/png',
          model: data['model'] as String? ?? '',
          caption: data['caption'] as String? ?? '',
        );
      }

      String errorMessage = 'AI poster unavailable';
      try {
        final err = jsonDecode(response.body) as Map<String, dynamic>;
        errorMessage = err['error'] as String? ?? errorMessage;
      } catch (_) {}
      throw AIServiceException(errorMessage);
    }, label: 'AI Poster');
  }

  /// Fetch live cricket matches via Cricket API
  Future<List<CricketMatch>> getLiveCricketMatches() async {
    final token = await _getAuthToken();
    if (token == null) {
      return [];
    }

    try {
      final response = await _cricketService.getLiveMatches();
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final cricketResponse = CricketLiveMatchResponse.fromJson(data);
        return cricketResponse.matches;
      }
      return [];
    } catch (e) {
      debugPrint('⚠️ Cricket API request failed: $e');
      return [];
    }
  }

  /// Fetch match details via Cricket API
  Future<CricketMatch?> getMatchDetails(String matchId) async {
    final token = await _getAuthToken();
    if (token == null) {
      return null;
    }

    try {
      final response = await _cricketService.getMatchDetails(matchId);
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final match = CricketMatch.fromJson(data);
        return match;
      }
      return null;
    } catch (e) {
      debugPrint('⚠️ Cricket match details request failed: $e');
      return null;
    }
  }

  /// Fetch player statistics via Cricket API
  Future<Map<String, dynamic>?> getPlayerStats(String playerId) async {
    final token = await _getAuthToken();
    if (token == null) {
      return null;
    }

    try {
      final response = await _cricketService.getPlayerStats(playerId);
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        return data;
      }
      return null;
    } catch (e) {
      debugPrint('⚠️ Cricket player stats request failed: $e');
      return null;
    }
  }

  /// Get current weather via OpenWeatherMap
  Future<Map<String, dynamic>?> getCurrentWeather(String city) async {
    final token = await _getAuthToken();
    if (token == null) {
      return null;
    }

    try {
      final response = await _weatherService.getCurrentWeather(city);
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        return data;
      }
      return null;
    } catch (e) {
      debugPrint('⚠️ Weather request failed: $e');
      return null;
    }
  }

  /// Get weather forecast via OpenWeatherMap
  Future<List<WeatherDaily>?> getWeatherForecast(String city) async {
    final token = await _getAuthToken();
    if (token == null) {
      return null;
    }

    try {
      final response = await _weatherService.getForecast(city);
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final forecast = WeatherForecast.fromJson(data);
        return forecast.daily;
      }
      return null;
    } catch (e) {
      debugPrint('⚠️ Weather forecast request failed: $e');
      return null;
    }
  }

  /// Get weather alerts via OpenWeatherMap
  Future<List<Map<String, dynamic>?>?> getWeatherAlerts(String city) async {
    final token = await _getAuthToken();
    if (token == null) {
      return null;
    }

    try {
      final response = await _weatherService.getAlerts(city);
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        // Parse alerts from the response structure
        return _parseWeatherAlerts(data);
      }
      return null;
    } catch (e) {
      debugPrint('⚠️ Weather alerts request failed: $e');
      return null;
    }
  }

  /// Parse weather alerts from API response
  List<Map<String, dynamic>?> _parseWeatherAlerts(Map<String, dynamic> data) {
    // Implementation depends on API response structure
    // This is a placeholder that returns the raw data
    return [data];
  }

  /// Fetch cricket news via CricAPI
  Future<List<Map<String, dynamic>?>?> getCricNews(String query) async {
    final token = await _getAuthToken();
    if (token == null) {
      return null;
    }

    try {
      final response = await _cricService.getLiveMatches();
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        // Parse news from the response structure
        return _parseCricNews(data);
      }
      return null;
    } catch (e) {
      debugPrint('⚠️ CricAPI news request failed: $e');
      return null;
    }
  }

  /// Parse cricket news from CricAPI response
  List<Map<String, dynamic>?> _parseCricNews(Map<String, dynamic> data) {
    // Implementation depends on API response structure
    // This is a placeholder
    return [data];
  }
}

/// Generated performer poster payload from backend Gemini image API.
class GeneratedPerformerPoster {
  final Uint8List imageBytes;
  final String mimeType;
  final String model;
  final String caption;

  const GeneratedPerformerPoster({
    required this.imageBytes,
    required this.mimeType,
    this.model = '',
    this.caption = '',
  });
}

/// Exception class for AI service errors
class AIServiceException implements Exception {
  final String message;
  AIServiceException(this.message);

  @override
  String toString() => message;
}