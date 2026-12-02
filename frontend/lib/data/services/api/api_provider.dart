import 'cric_api_service.dart';
import 'cricket_api_service.dart';
import 'open_weather_map_service.dart';

/// API Provider — Singleton pattern for managing all API services
class ApiProvider {
  static final ApiProvider _instance = ApiProvider._internal();
  factory ApiProvider() => _instance;

  late final CricketApiService _cricketService;
  late final OpenWeatherMapService _weatherService;
  late final CricApiService _cricService;

  ApiProvider._internal() {
    _cricketService = CricketApiService();
    _weatherService = OpenWeatherMapService(apiKey: 'YOUR_API_KEY');
    _cricService = CricApiService(apiKey: 'YOUR_API_KEY');
  }

  /// Cricket API Service instance
  CricketApiService get cricketService => _cricketService;

  /// OpenWeatherMap Service instance
  OpenWeatherMapService get weatherService => _weatherService;

  /// CricAPI Service instance
  CricApiService get cricService => _cricService;
}