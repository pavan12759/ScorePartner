/// OpenWeatherMap API Service — Weather data service
library;

import 'dart:convert';
import 'package:http/http.dart' as http;

/// OpenWeatherMap API Service class
class OpenWeatherMapService {
  final String baseUrl;
  final String apiKey;

  OpenWeatherMapService({
    required this.apiKey,
    String baseUrl = 'https://api.openweathermap.org/data/2.5',
  }) : this.baseUrl = baseUrl;

  /// Get current weather by city name
  Future<http.Response> getCurrentWeather(String city) async {
    final uri = Uri.parse('$baseUrl/weather')
        .replace(queryParameters: {'q': city, 'appid': apiKey});

    return await http.get(uri).timeout(const Duration(seconds: 30));
  }

  /// Get weather forecast
  Future<http.Response> getForecast(String city) async {
    final uri = Uri.parse('$baseUrl/forecast')
        .replace(queryParameters: {'q': city, 'appid': apiKey, 'cnt': '5'});

    return await http.get(uri).timeout(const Duration(seconds: 30));
  }

  /// Get weather alerts
  Future<http.Response> getAlerts(String city) async {
    final uri = Uri.parse('$baseUrl/call/alerts')
        .replace(queryParameters: {'q': city, 'appid': apiKey});

    return await http.get(uri).timeout(const Duration(seconds: 30));
  }
}