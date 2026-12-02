/// Base API Service — Provides common functionality for all API services
library;

import 'dart:convert';
import 'package:http/http.dart' as http;

/// Base API Service class
abstract class BaseApiService {
  final String baseUrl;

  BaseApiService({required this.baseUrl});

  /// Make a GET request
  Future<http.Response> get(String endpoint) async {
    final uri = Uri.parse('$baseUrl$endpoint');
    return await http.get(uri).timeout(const Duration(seconds: 30));
  }

  /// Make a POST request
  Future<http.Response> postRequest({
    required String endpoint,
    Map<String, dynamic>? body,
  }) async {
    final uri = Uri.parse('$baseUrl$endpoint');
    return await http.post(uri, body: jsonEncode(body)).timeout(const Duration(seconds: 30));
  }

  /// Make a PUT request
  Future<http.Response> putRequest({
    required String endpoint,
    Map<String, dynamic>? body,
  }) async {
    final uri = Uri.parse('$baseUrl$endpoint');
    return await http.put(uri, body: jsonEncode(body)).timeout(const Duration(seconds: 30));
  }
}