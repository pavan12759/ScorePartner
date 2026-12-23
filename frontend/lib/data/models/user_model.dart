import 'package:cloud_firestore/cloud_firestore.dart';
import '../../core/utils/location_hierarchy.dart';
import 'achievement_model.dart';

/// Helper to convert Firestore Timestamp to DateTime
DateTime _toDateTime(dynamic value) {
  if (value == null) return DateTime.now();
  if (value is DateTime) return value;
  if (value is Timestamp) return value.toDate();
  if (value is String) return DateTime.tryParse(value) ?? DateTime.now();
  return DateTime.now();
}

class UserModel {
  final String uid;
  final String email;
  final String phoneNumber;
  final String name;
  final String spPId; // Player's unique ID (SPP12345678)
  final String gender;
  final DateTime? dob;
  
  final String role;
  final String battingStyle;
  final String bowlingStyle;
  final int age;
  final String location;
  final String district;
  final String state;
  final String country;
  final String profileImageUrl;
  final String instagramUrl;
  final String bio;
  final bool isVerified;
  final bool isProfileComplete;
  final DateTime createdAt;
  final DateTime lastActiveAt;
  final PlayerStats tennisBallStats;
  final PlayerStats leatherBallStats;

  // Achievement tracking
  final List<PlayerAchievement> achievements;
  final List<String> tournamentIds; // Tournaments participated in

  // Warrior Progression System
  final int stars;
  final String rankTitle;
  final List<String> unlockedTitles;

  String get id => uid;

  /// Combined career stats across Tennis and Leather formats.
  PlayerStats get combinedStats => tennisBallStats.combineWith(leatherBallStats);

  /// Hierarchical location (`district`, `state`, `country`) resolved from
  /// explicit fields and/or free-form [location].
  LocationHierarchy get resolvedLocation => LocationHierarchy.resolve(
        location: location,
        district: district,
        state: state,
        country: country,
      );

  const UserModel({
    required this.uid,
    this.email = '',
    required this.phoneNumber,
    required this.name,
    this.spPId = '',
    required this.role,
    this.gender = 'Male',
    this.dob,

    required this.battingStyle,
    required this.bowlingStyle,
    required this.age,
    required this.location,
    this.district = '',
    this.state = '',
    this.country = '',
    required this.profileImageUrl,
    required this.instagramUrl,
    this.bio = '',
    required this.isVerified,
    this.isProfileComplete = false,
    required this.createdAt,
    required this.lastActiveAt,
    required this.tennisBallStats,
    required this.leatherBallStats,
    this.achievements = const [],
    this.tournamentIds = const [],
    this.stars = 0,
    this.rankTitle = 'Gully Player',
    this.unlockedTitles = const ['Gully Player'],
  });

  factory UserModel.fromMap(Map<String, dynamic> data) {
    return UserModel(
      uid: data['uid'] ?? '',
      email: data['email'] ?? '',
      phoneNumber: data['phoneNumber'] ?? '',
      name: data['name'] ?? '',
      spPId: data['spPId'] ?? '',
      role: data['role'] ?? '',
      gender: data['gender'] ?? 'Male',
      dob: _toDateTime(data['dob']),

      battingStyle: data['battingStyle'] ?? '',
      bowlingStyle: data['bowlingStyle'] ?? '',
      age: (data['age'] as num?)?.toInt() ?? 18,
      location: data['location'] ?? '',
      district: (data['district'] ?? '').toString().trim(),
      state: (data['state'] ?? '').toString().trim(),
      country: (data['country'] ?? '').toString().trim(),
      profileImageUrl: data['profileImageUrl'] ?? '',
      instagramUrl: data['instagramUrl'] ?? '',
      bio: data['bio'] ?? '',
      isVerified: data['isVerified'] ?? false,
      isProfileComplete: data['isProfileComplete'] ?? false,
      createdAt: _toDateTime(data['createdAt']),
      lastActiveAt: _toDateTime(data['lastActiveAt']),
      tennisBallStats: PlayerStats.fromMap(data['tennisBallStats'] ?? {}),
      leatherBallStats: PlayerStats.fromMap(data['leatherBallStats'] ?? {}),
      achievements: (data['achievements'] as List<dynamic>?)
          ?.map((e) => PlayerAchievement.fromMap(e as Map<String, dynamic>))
          .toList() ?? [],
      tournamentIds: List<String>.from(data['tournamentIds'] ?? []),
      stars: (data['stars'] as num?)?.toInt() ?? 0,
      rankTitle: data['rankTitle'] ?? 'Gully Player',
      unlockedTitles: List<String>.from(data['unlockedTitles'] ?? ['Gully Player']),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'uid': uid,
      'email': email,
      'phoneNumber': phoneNumber,
      'name': name,
      'nameLowercase': name.toLowerCase(),
      'spPId': spPId,
      'role': role,
      'gender': gender,
      'dob': dob,

      'battingStyle': battingStyle,
      'bowlingStyle': bowlingStyle,
      'age': age,
      'location': location,
      if (district.isNotEmpty) 'district': district,
      if (state.isNotEmpty) 'state': state,
      if (country.isNotEmpty) 'country': country,
      'profileImageUrl': profileImageUrl,
      'instagramUrl': instagramUrl,
      'bio': bio,
      'isVerified': isVerified,
      'isProfileComplete': isProfileComplete,
      'createdAt': createdAt,
      'lastActiveAt': lastActiveAt,
      'tennisBallStats': tennisBallStats.toMap(),
      'leatherBallStats': leatherBallStats.toMap(),
      'achievements': achievements.map((a) => a.toMap()).toList(),
      'tournamentIds': tournamentIds,
      'stars': stars,
      'rankTitle': rankTitle,
      'unlockedTitles': unlockedTitles,
    };
  }

  /// Editable profile fields only; omits server-managed stats and rank fields
  /// so client updates comply with Firestore security rules.
  Map<String, dynamic> toProfileUpdateMap({bool jsonCompatible = false}) {
    final map = <String, dynamic>{
      'name': name,
      'nameLowercase': name.toLowerCase(),
      'email': email,
      'phoneNumber': phoneNumber,
      'spPId': spPId,
      'role': role,
      'gender': gender,
      'dob': jsonCompatible ? dob?.toIso8601String() : dob,
      'battingStyle': battingStyle,
      'bowlingStyle': bowlingStyle,
      'age': age,
      'location': location,
      'district': district,
      'state': state,
      'country': country,
      'profileImageUrl': profileImageUrl,
      'instagramUrl': instagramUrl,
      'bio': bio,
      'isVerified': isVerified,
      'isProfileComplete': isProfileComplete,
    };
    if (!jsonCompatible) {
      map['lastActiveAt'] = lastActiveAt;
    }
    return map;
  }

  UserModel copyWith({
    String? uid,
    String? email,
    String? phoneNumber,
    String? name,
    String? spPId,
    String? role,
    String? gender,
    DateTime? dob,
    String? battingStyle,
    String? bowlingStyle,
    int? age,
    String? location,
    String? district,
    String? state,
    String? country,
    String? profileImageUrl,
    String? instagramUrl,
    String? bio,
    bool? isVerified,
    bool? isProfileComplete,
    DateTime? createdAt,
    DateTime? lastActiveAt,
    PlayerStats? tennisBallStats,
    PlayerStats? leatherBallStats,
    List<PlayerAchievement>? achievements,
    List<String>? tournamentIds,
    int? stars,
    String? rankTitle,
    List<String>? unlockedTitles,
  }) {
    return UserModel(
      uid: uid ?? this.uid,
      email: email ?? this.email,
      phoneNumber: phoneNumber ?? this.phoneNumber,
      name: name ?? this.name,
      spPId: spPId ?? this.spPId,
      role: role ?? this.role,
      gender: gender ?? this.gender,
      dob: dob ?? this.dob,
      battingStyle: battingStyle ?? this.battingStyle,
      bowlingStyle: bowlingStyle ?? this.bowlingStyle,
      age: age ?? this.age,
      location: location ?? this.location,
      district: district ?? this.district,
      state: state ?? this.state,
      country: country ?? this.country,
      profileImageUrl: profileImageUrl ?? this.profileImageUrl,
      instagramUrl: instagramUrl ?? this.instagramUrl,
      bio: bio ?? this.bio,
      isVerified: isVerified ?? this.isVerified,
      isProfileComplete: isProfileComplete ?? this.isProfileComplete,
      createdAt: createdAt ?? this.createdAt,
      lastActiveAt: lastActiveAt ?? this.lastActiveAt,
      tennisBallStats: tennisBallStats ?? this.tennisBallStats,
      leatherBallStats: leatherBallStats ?? this.leatherBallStats,
      achievements: achievements ?? this.achievements,
      tournamentIds: tournamentIds ?? this.tournamentIds,
      stars: stars ?? this.stars,
      rankTitle: rankTitle ?? this.rankTitle,
      unlockedTitles: unlockedTitles ?? this.unlockedTitles,
    );
  }
}

class PlayerStats {
  final int matches;
  final int runs;
  final int wickets;
  final double strikeRate;
  final double economy;
  final int bestScore;
  final String bestBowling;
  final int manOfMatches;
  final int tournamentWins;
  // Additional detailed stats
  final int balls; // balls faced
  final int ballsBowled;
  final int runsConceded;
  final int fours;
  final int sixes;
  final int fifties;
  final int hundreds;
  final int ducks;
  final int fiveWickets;
  final int catches;
  final int runOuts;
  final int stumpings;
  final int directHits;

  PlayerStats({
    required this.matches,
    required this.runs,
    required this.wickets,
    required this.strikeRate,
    required this.economy,
    required this.bestScore,
    required this.bestBowling,
    required this.manOfMatches,
    required this.tournamentWins,
    this.balls = 0,
    this.ballsBowled = 0,
    this.runsConceded = 0,
    this.fours = 0,
    this.sixes = 0,
    this.fifties = 0,
    this.hundreds = 0,
    this.ducks = 0,
    this.fiveWickets = 0,
    this.catches = 0,
    this.runOuts = 0,
    this.stumpings = 0,
    this.directHits = 0,
  });

  static int _asInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value) ?? 0;
    return 0;
  }

  static int _pickCount(dynamic primary, dynamic legacy) {
    final p = _asInt(primary);
    if (p > 0) return p;
    final l = _asInt(legacy);
    return l > 0 ? l : p;
  }

  static double _asDouble(dynamic value) {
    if (value is double) return value;
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value) ?? 0.0;
    return 0.0;
  }

  static String _betterBowling(String a, String b) {
    if (b.isEmpty || b == '0/0') return a.isEmpty ? '0/0' : a;
    if (a.isEmpty || a == '0/0') return b;
    final partsA = a.split('/');
    final partsB = b.split('/');
    final wA = partsA.isNotEmpty ? (int.tryParse(partsA[0]) ?? 0) : 0;
    final rA = partsA.length > 1 ? (int.tryParse(partsA[1]) ?? 0) : 0;
    final wB = partsB.isNotEmpty ? (int.tryParse(partsB[0]) ?? 0) : 0;
    final rB = partsB.length > 1 ? (int.tryParse(partsB[1]) ?? 0) : 0;
    if (wA != wB) return wA > wB ? a : b;
    return rA <= rB ? a : b;
  }

  PlayerStats combineWith(PlayerStats other) {
    final totalMatches = matches + other.matches;
    final totalRuns = runs + other.runs;
    final totalWickets = wickets + other.wickets;
    final totalBalls = balls + other.balls;
    final totalBallsBowled = ballsBowled + other.ballsBowled;
    final totalRunsConceded = runsConceded + other.runsConceded;

    final combinedStrikeRate = totalBalls > 0
        ? (totalRuns * 100.0) / totalBalls
        : (other.matches == 0
            ? strikeRate
            : (matches == 0
                ? other.strikeRate
                : (strikeRate + other.strikeRate) / 2.0));

    final combinedEconomy = totalBallsBowled > 0
        ? (totalRunsConceded * 6.0) / totalBallsBowled
        : (other.matches == 0
            ? economy
            : (matches == 0 ? other.economy : (economy + other.economy) / 2.0));

    return PlayerStats(
      matches: totalMatches,
      runs: totalRuns,
      wickets: totalWickets,
      strikeRate: combinedStrikeRate,
      economy: combinedEconomy,
      bestScore: bestScore >= other.bestScore ? bestScore : other.bestScore,
      bestBowling: _betterBowling(bestBowling, other.bestBowling),
      manOfMatches: manOfMatches + other.manOfMatches,
      tournamentWins: tournamentWins + other.tournamentWins,
      balls: totalBalls,
      ballsBowled: totalBallsBowled,
      runsConceded: totalRunsConceded,
      fours: fours + other.fours,
      sixes: sixes + other.sixes,
      fifties: fifties + other.fifties,
      hundreds: hundreds + other.hundreds,
      ducks: ducks + other.ducks,
      fiveWickets: fiveWickets + other.fiveWickets,
      catches: catches + other.catches,
      runOuts: runOuts + other.runOuts,
      stumpings: stumpings + other.stumpings,
      directHits: directHits + other.directHits,
    );
  }

  factory PlayerStats.fromMap(Map<String, dynamic> data) {
    return PlayerStats(
      matches: _asInt(data['matches']),
      runs: _asInt(data['runs']),
      wickets: _asInt(data['wickets']),
      strikeRate: _asDouble(data['strikeRate']),
      economy: _asDouble(data['economy']),
      bestScore: _asInt(data['bestScore']),
      bestBowling: (data['bestBowling'] ?? '0/0').toString(),
      manOfMatches: _asInt(data['manOfMatches']),
      tournamentWins: _asInt(data['tournamentWins']),
      balls: _pickCount(data['balls'], data['totalBallsBatted']),
      ballsBowled: _pickCount(data['ballsBowled'], data['totalBallsBowled']),
      runsConceded: _pickCount(data['runsConceded'], data['totalRunsConceded']),
      fours: _asInt(data['fours']),
      sixes: _asInt(data['sixes']),
      fifties: _asInt(data['fifties']),
      hundreds: _asInt(data['hundreds']),
      ducks: _asInt(data['ducks']),
      fiveWickets: _asInt(data['fiveWickets']),
      catches: _asInt(data['catches']),
      runOuts: _asInt(data['runOuts']),
      stumpings: _asInt(data['stumpings']),
      directHits: _asInt(data['directHits']),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'matches': matches,
      'runs': runs,
      'wickets': wickets,
      'strikeRate': strikeRate,
      'economy': economy,
      'bestScore': bestScore,
      'bestBowling': bestBowling,
      'manOfMatches': manOfMatches,
      'tournamentWins': tournamentWins,
      'balls': balls,
      'ballsBowled': ballsBowled,
      'runsConceded': runsConceded,
      'fours': fours,
      'sixes': sixes,
      'fifties': fifties,
      'hundreds': hundreds,
      'ducks': ducks,
      'fiveWickets': fiveWickets,
      'catches': catches,
      'runOuts': runOuts,
      'stumpings': stumpings,
      'directHits': directHits,
    };
  }

  PlayerStats copyWith({
    int? matches,
    int? runs,
    int? wickets,
    double? strikeRate,
    double? economy,
    int? bestScore,
    String? bestBowling,
    int? manOfMatches,
    int? tournamentWins,
    int? balls,
    int? ballsBowled,
    int? runsConceded,
    int? fours,
    int? sixes,
    int? fifties,
    int? hundreds,
    int? ducks,
    int? fiveWickets,
    int? catches,
    int? runOuts,
    int? stumpings,
    int? directHits,
  }) {
    return PlayerStats(
      matches: matches ?? this.matches,
      runs: runs ?? this.runs,
      wickets: wickets ?? this.wickets,
      strikeRate: strikeRate ?? this.strikeRate,
      economy: economy ?? this.economy,
      bestScore: bestScore ?? this.bestScore,
      bestBowling: bestBowling ?? this.bestBowling,
      manOfMatches: manOfMatches ?? this.manOfMatches,
      tournamentWins: tournamentWins ?? this.tournamentWins,
      balls: balls ?? this.balls,
      ballsBowled: ballsBowled ?? this.ballsBowled,
      runsConceded: runsConceded ?? this.runsConceded,
      fours: fours ?? this.fours,
      sixes: sixes ?? this.sixes,
      fifties: fifties ?? this.fifties,
      hundreds: hundreds ?? this.hundreds,
      ducks: ducks ?? this.ducks,
      fiveWickets: fiveWickets ?? this.fiveWickets,
      catches: catches ?? this.catches,
      runOuts: runOuts ?? this.runOuts,
      stumpings: stumpings ?? this.stumpings,
      directHits: directHits ?? this.directHits,
    );
  }
}
