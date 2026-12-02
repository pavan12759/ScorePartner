/// API Response Models for ScorePartner
library;

import 'dart:convert';

import 'match_model.dart';
import 'team_model.dart';
import 'user_model.dart';

// Cricket API Response Models
class CricketLiveMatchResponse {
  final List<CricketMatch> matches;
  final bool success;
  final String? error;

  CricketLiveMatchResponse({
    required this.matches,
    required this.success,
    this.error,
  });

  factory CricketLiveMatchResponse.fromJson(Map<String, dynamic> json) {
    var matchesList = (json['matches'] as List<dynamic>?)
        ?.map((e) => CricketMatch.fromJson(e as Map<String, dynamic>))
        .toList() ??
        [];

    return CricketLiveMatchResponse(
      matches: matchesList,
      success: json['success'] as bool? ?? false,
      error: json['error'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
    'matches': matches.map((m) => m.toJson()).toList(),
    'success': success,
    'error': error,
  };
}

class CricketMatch {
  final String id;
  final String matchName;
  final String status;
  final String? tournamentName;
  final String? team1Name;
  final String? team2Name;
  final String? score1;
  final String? score2;
  final String? timestamp;

  CricketMatch({
    required this.id,
    required this.matchName,
    required this.status,
    this.tournamentName,
    this.team1Name,
    this.team2Name,
    this.score1,
    this.score2,
    this.timestamp,
  });

  factory CricketMatch.fromJson(Map<String, dynamic> json) {
    return CricketMatch(
      id: json['id'] ?? '',
      matchName: json['matchName'] ?? '',
      status: json['status'] ?? '',
      tournamentName: json['tournamentName'],
      team1Name: json['team1Name'],
      team2Name: json['team2Name'],
      score1: json['score1'],
      score2: json['score2'],
      timestamp: json['timestamp'],
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'matchName': matchName,
    'status': status,
    'tournamentName': tournamentName,
    'team1Name': team1Name,
    'team2Name': team2Name,
    'score1': score1,
    'score2': score2,
    'timestamp': timestamp,
  };
}

// Weather API Response Models
class WeatherCurrent {
  final double temperature;
  final double feelsLike;
  final int humidity;
  final double windSpeed;
  final int clouds;
  final String description;
  final String icon;
  final double rainVolume;
  final double snowVolume;

  WeatherCurrent({
    required this.temperature,
    required this.feelsLike,
    required this.humidity,
    required this.windSpeed,
    required this.clouds,
    required this.description,
    required this.icon,
    this.rainVolume = 0.0,
    this.snowVolume = 0.0,
  });

  factory WeatherCurrent.fromJson(Map<String, dynamic> json) {
    return WeatherCurrent(
      temperature: (json['temp'] ?? 20.0).toDouble(),
      feelsLike: (json['feels_like'] ?? 20.0).toDouble(),
      humidity: json['humidity'] ?? 50,
      windSpeed: (json['wind_speed'] ?? 0.0).toDouble(),
      clouds: json['clouds'] ?? 0,
      description: json['weather']?[0]['description'] ?? 'Clear',
      icon: json['weather']?[0]['icon'] ?? '01d',
      rainVolume: (json['rain']?['1h'] ?? 0.0).toDouble(),
      snowVolume: (json['snow']?['1h'] ?? 0.0).toDouble(),
    );
  }

  Map<String, dynamic> toJson() => {
    'temperature': temperature,
    'feels_like': feelsLike,
    'humidity': humidity,
    'wind_speed': windSpeed,
    'clouds': clouds,
    'description': description,
    'icon': icon,
    'rain_volume': rainVolume,
    'snow_volume': snowVolume,
  };
}

class WeatherForecast {
  final List<WeatherDaily> daily;
  final String cityName;

  WeatherForecast({
    required this.daily,
    required this.cityName,
  });

  factory WeatherForecast.fromJson(Map<String, dynamic> json) {
    var dailyList = (json['list'] as List<dynamic>?)
        ?.map((e) => WeatherDaily.fromJson(e as Map<String, dynamic>))
        .toList() ??
        [];

    return WeatherForecast(
      daily: dailyList,
      cityName: json['city']['name'] ?? 'Unknown',
    );
  }

  Map<String, dynamic> toJson() => {
    'daily': daily.map((d) => d.toJson()).toList(),
    'cityName': cityName,
  };
}

class WeatherDaily {
  final DateTime dt;
  final double tempMax;
  final double tempMin;
  final double rain;
  final double snow;
  final double pop; // Probability of precipitation
  final String weather;
  final String icon;

  WeatherDaily({
    required this.dt,
    required this.tempMax,
    required this.tempMin,
    required this.rain,
    required this.snow,
    required this.pop,
    required this.weather,
    required this.icon,
  });

  factory WeatherDaily.fromJson(Map<String, dynamic> json) {
    final dtTimestamp = json['dt'];
    final DateTime parsedDate;
    if (dtTimestamp is int) {
      parsedDate = DateTime.fromMillisecondsSinceEpoch(dtTimestamp * 1000);
    } else if (dtTimestamp is double) {
      parsedDate = DateTime.fromMillisecondsSinceEpoch(dtTimestamp.toInt() * 1000);
    } else if (dtTimestamp is String) {
      parsedDate = DateTime.parse(dtTimestamp);
    } else {
      parsedDate = DateTime.now();
    }

    return WeatherDaily(
      dt: parsedDate,
      tempMax: (json['temp']['max'] ?? 20.0).toDouble(),
      tempMin: (json['temp']['min'] ?? 15.0).toDouble(),
      rain: (json['rain'] ?? 0.0).toDouble(),
      snow: (json['snow'] ?? 0.0).toDouble(),
      pop: (json['pop'] ?? 0.0).toDouble(),
      weather: json['weather']?[0]['main'] ?? 'Clear',
      icon: json['weather']?[0]['icon'] ?? '01d',
    );
  }

  Map<String, dynamic> toJson() => {
    'dt': dt.millisecondsSinceEpoch ~/ 1000,
    'temp_max': tempMax,
    'temp_min': tempMin,
    'rain': rain,
    'snow': snow,
    'pop': pop,
    'weather': weather,
    'icon': icon,
  };
}