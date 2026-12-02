/// CricAPI Service — Alternative cricket data source
library;

import 'dart:convert';
import 'package:http/http.dart' as http;

/// CricAPI Service class
class CricApiService {
  final String apiKey;
  final String baseUrl;

  CricApiService({
    required this.apiKey,
    String baseUrl = 'https://cricapi.p.rapidapi.com',
  }) : this.baseUrl = baseUrl;

  /// Get live cricket matches
  Future<http.Response> getLiveMatches() async {
    final uri = Uri.parse('$baseUrl/matches')
        .replace(queryParameters: {
      'apikey': apiKey,
    });

    return await http.get(uri).timeout(const Duration(seconds: 30));
  }

  /// Get match details by ID
  Future<http.Response> getMatchDetails(String matchId) async {
    final uri = Uri.parse('$baseUrl/match/$matchId')
        .replace(queryParameters: {'apikey': apiKey});

    return await http.get(uri).timeout(const Duration(seconds: 30));
  }

  /// Get player statistics
  Future<http.Response> getPlayerStats(String playerId) async {
    final uri = Uri.parse('$baseUrl/players/$playerId')
        .replace(queryParameters: {'apikey': apiKey});

    return await http.get(uri).timeout(const Duration(seconds: 30));
  }

  /// Get tournament information
  Future<http.Response> getTournaments() async {
    final uri = Uri.parse('$baseUrl/tournaments')
        .replace(queryParameters: {'apikey': apiKey});

    return await http.get(uri).timeout(const Duration(seconds: 30));
  }
}