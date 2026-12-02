/// Cricket API Service — Interface for cricket data APIs
library;

import 'dart:convert';
import 'package:http/http.dart' as http;

import 'base_api_service.dart';

// Cricket API Service class
class CricketApiService extends BaseApiService {
  /// Constructor
  CricketApiService({
    String baseUrl = 'https://cricketapi.org/api',
  }) : super(baseUrl: baseUrl);

  Future<http.Response> getLiveMatches() => get('/matches/live');

  Future<http.Response> getMatchDetails(String matchId) =>
      get('/matches/$matchId');

  Future<http.Response> getPlayerStats(String playerId) =>
      get('/players/$playerId');
}