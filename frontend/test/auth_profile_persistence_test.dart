import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scorepatner/data/models/user_model.dart';
import 'package:scorepatner/data/services/auth_service.dart';
import 'package:scorepatner/firebase_options.dart';

UserModel _makeTestUser({bool isProfileComplete = false}) {
  return UserModel(
    uid: 'uid-123',
    email: '',
    phoneNumber: '+919876543210',
    name: 'Virat Tester',
    spPId: 'SPP12345678',
    role: 'batsman',
    gender: 'Male',
    dob: DateTime(2000, 5, 1),
    battingStyle: 'right-hand',
    bowlingStyle: 'medium',
    age: 26,
    location: 'Hyderabad',
    profileImageUrl: '',
    instagramUrl: '@virat_test',
    bio: 'Opening batter',
    isVerified: true,
    isProfileComplete: isProfileComplete,
    createdAt: DateTime(2026, 1, 1),
    lastActiveAt: DateTime(2026, 1, 1),
    tennisBallStats: PlayerStats(
      matches: 1,
      runs: 50,
      wickets: 0,
      strikeRate: 150.0,
      economy: 0.0,
      bestScore: 50,
      bestBowling: '0/0',
      manOfMatches: 1,
      tournamentWins: 0,
    ),
    leatherBallStats: PlayerStats(
      matches: 0,
      runs: 0,
      wickets: 0,
      strikeRate: 0.0,
      economy: 0.0,
      bestScore: 0,
      bestBowling: '0/0',
      manOfMatches: 0,
      tournamentWins: 0,
    ),
  );
}

void main() {
  test('toProfileUpdateMap omits Firestore-protected stats and rank fields', () {
    final user = _makeTestUser(isProfileComplete: true);
    final firestoreMap = user.toProfileUpdateMap();

    const protectedKeys = [
      'tennisBallStats',
      'leatherBallStats',
      'achievements',
      'stars',
      'rankTitle',
      'unlockedTitles',
      'tournamentIds',
      'createdAt',
    ];
    for (final key in protectedKeys) {
      expect(firestoreMap.containsKey(key), isFalse, reason: '$key must be omitted');
    }
    expect(firestoreMap['isProfileComplete'], isTrue);
    expect(firestoreMap['nameLowercase'], 'virat tester');
    expect(firestoreMap['dob'], DateTime(2000, 5, 1));

    final apiMap = user.toProfileUpdateMap(jsonCompatible: true);
    expect(apiMap['dob'], DateTime(2000, 5, 1).toIso8601String());
    expect(apiMap.containsKey('lastActiveAt'), isFalse);
  });

  test('persistProfileUpdate updates Firestore directly without protected keys', () async {
    Map<String, dynamic>? sentUpdates;
    var created = false;
    var apiCalled = false;

    final saved = await AuthService.persistProfileUpdate(
      _makeTestUser(),
      hasMatchingFirebaseUser: true,
      updateFirestore: (updates) async {
        sentUpdates = updates;
      },
      createFirestore: (_) async {
        created = true;
      },
      updateViaApi: (_) async {
        apiCalled = true;
        return {};
      },
    );

    expect(saved.isProfileComplete, isTrue);
    expect(sentUpdates, isNotNull);
    expect(sentUpdates!['isProfileComplete'], isTrue);
    expect(sentUpdates!.containsKey('tennisBallStats'), isFalse);
    expect(created, isFalse);
    expect(apiCalled, isFalse);
  });

  test('persistProfileUpdate creates missing Firestore document on not-found', () async {
    Map<String, dynamic>? createdMap;
    var apiCalled = false;

    final saved = await AuthService.persistProfileUpdate(
      _makeTestUser(),
      hasMatchingFirebaseUser: true,
      updateFirestore: (_) async {
        throw FirebaseException(plugin: 'cloud_firestore', code: 'not-found');
      },
      createFirestore: (fullMap) async {
        createdMap = fullMap;
      },
      updateViaApi: (_) async {
        apiCalled = true;
        return {};
      },
    );

    expect(saved.isProfileComplete, isTrue);
    expect(createdMap, isNotNull);
    expect(createdMap!['isProfileComplete'], isTrue);
    expect(createdMap!.containsKey('tennisBallStats'), isTrue);
    expect(apiCalled, isFalse);
  });

  test('persistProfileUpdate falls back to backend API when Firebase user is absent or permission-denied', () async {
    Map<String, dynamic>? apiPayload;

    final savedNoFirebase = await AuthService.persistProfileUpdate(
      _makeTestUser(),
      hasMatchingFirebaseUser: false,
      updateFirestore: (_) async => throw StateError('Should not call Firestore'),
      createFirestore: (_) async => throw StateError('Should not create Firestore'),
      updateViaApi: (payload) async {
        apiPayload = payload;
        return {'message': 'ok'};
      },
    );

    expect(savedNoFirebase.isProfileComplete, isTrue);
    expect(apiPayload?['isProfileComplete'], isTrue);
    expect(apiPayload?['gender'], 'Male');

    apiPayload = null;
    final savedDenied = await AuthService.persistProfileUpdate(
      _makeTestUser(),
      hasMatchingFirebaseUser: true,
      updateFirestore: (_) async {
        throw FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied');
      },
      createFirestore: (_) async {},
      updateViaApi: (payload) async {
        apiPayload = payload;
        return {'message': 'ok'};
      },
    );

    expect(savedDenied.isProfileComplete, isTrue);
    expect(apiPayload?['isProfileComplete'], isTrue);
  });

  test('persistProfileUpdate rethrows unexpected Firestore errors', () async {
    await expectLater(
      AuthService.persistProfileUpdate(
        _makeTestUser(),
        hasMatchingFirebaseUser: true,
        updateFirestore: (_) async {
          throw FirebaseException(plugin: 'cloud_firestore', code: 'unavailable');
        },
        createFirestore: (_) async {},
        updateViaApi: (_) async => {},
      ),
      throwsA(isA<FirebaseException>().having((e) => e.code, 'code', 'unavailable')),
    );
  });

  test('mapGoogleSignInError maps platform and Firebase auth errors cleanly', () {
    expect(
      AuthService.mapGoogleSignInError(
        PlatformException(
          code: 'sign_in_failed',
          message: 'com.google.android.gms.common.api.ApiException: 10: ',
        ),
      ),
      contains('SHA-1/OAuth error 10'),
    );
    expect(
      AuthService.mapGoogleSignInError(
        PlatformException(code: 'sign_in_canceled'),
      ),
      'Google Sign-In was cancelled.',
    );
    expect(
      AuthService.mapGoogleSignInError(
        PlatformException(code: 'network_error'),
      ),
      contains('Network error'),
    );
    expect(
      AuthService.mapGoogleSignInError(MissingPluginException()),
      contains('Android, iOS, and Web'),
    );
    expect(
      AuthService.mapGoogleSignInError(
        FirebaseAuthException(code: 'operation-not-allowed'),
      ),
      contains('not enabled'),
    );
    expect(
      AuthService.mapGoogleSignInError(
        FirebaseAuthException(code: 'popup-blocked'),
      ),
      contains('popup was blocked'),
    );
  });

  test('DefaultFirebaseOptions uses custom web authDomain without changing Android', () {
    expect(DefaultFirebaseOptions.web.projectId, 'scorepatner');
    expect(DefaultFirebaseOptions.web.authDomain, 'auth.scorepartner.in');
    expect(DefaultFirebaseOptions.android.projectId, 'scorepatner');
    expect(DefaultFirebaseOptions.android.authDomain, isNull);
  });
}
