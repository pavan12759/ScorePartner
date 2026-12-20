import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scorepatner/core/theme/app_theme.dart';
import 'package:scorepatner/data/models/user_model.dart';
import 'package:scorepatner/presentation/widgets/profile/gender_badge.dart';

UserModel _makeGenderUser(String gender) {
  return UserModel(
    uid: 'gender-uid-1',
    spPId: 'SPP11223344',
    email: 'player@scorepartner.in',
    phoneNumber: '+919876543210',
    name: 'Smriti Player',
    role: 'batsman',
    gender: gender,
    battingStyle: 'left-hand',
    bowlingStyle: 'none',
    age: 25,
    location: 'Mumbai',
    profileImageUrl: '',
    instagramUrl: '',
    bio: '',
    isVerified: true,
    isProfileComplete: true,
    createdAt: DateTime(2026, 1, 1),
    lastActiveAt: DateTime(2026, 1, 1),
    tennisBallStats: PlayerStats(
      matches: 0,
      runs: 0,
      wickets: 0,
      strikeRate: 0,
      economy: 0,
      bestScore: 0,
      bestBowling: '0/0',
      manOfMatches: 0,
      tournamentWins: 0,
    ),
    leatherBallStats: PlayerStats(
      matches: 0,
      runs: 0,
      wickets: 0,
      strikeRate: 0,
      economy: 0,
      bestScore: 0,
      bestBowling: '0/0',
      manOfMatches: 0,
      tournamentWins: 0,
    ),
  );
}

Future<void> _pumpBadge(
  WidgetTester tester,
  String gender, {
  ThemeMode themeMode = ThemeMode.light,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ScreenUtilInit(
      designSize: const Size(390, 844),
      builder: (_, child) => MaterialApp(
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        themeMode: themeMode,
        home: Scaffold(body: Center(child: child)),
      ),
      child: GenderBadge(gender: gender),
    ),
  );
  await tester.pump();
}

void main() {
  group('GenderBadge normalization & styling', () {
    test('normalizes Male, Female, Other, shorthands, and empty values', () {
      expect(GenderBadge.normalizeLabel('Male'), 'Male');
      expect(GenderBadge.normalizeLabel(' male '), 'Male');
      expect(GenderBadge.normalizeLabel('m'), 'Male');
      expect(GenderBadge.normalizeLabel('Female'), 'Female');
      expect(GenderBadge.normalizeLabel('FEMALE'), 'Female');
      expect(GenderBadge.normalizeLabel('f'), 'Female');
      expect(GenderBadge.normalizeLabel('Other'), 'Other');
      expect(GenderBadge.normalizeLabel(''), '');
      expect(GenderBadge.normalizeLabel('unknown'), '');
    });

    test('preserves Male and Female gender in UserModel map conversions', () {
      final female = _makeGenderUser('Female');
      final male = _makeGenderUser('Male');

      expect(female.toProfileUpdateMap()['gender'], 'Female');
      expect(female.toMap()['gender'], 'Female');
      expect(UserModel.fromMap(female.toMap()).gender, 'Female');
      expect(male.toProfileUpdateMap()['gender'], 'Male');
      expect(UserModel.fromMap(male.toMap()).gender, 'Male');
    });
  });

  group('GenderBadge widget rendering', () {
    testWidgets('displays Male icon and label cleanly', (tester) async {
      await _pumpBadge(tester, 'Male');
      expect(find.text('Male'), findsOneWidget);
      expect(find.byIcon(Icons.male_rounded), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('displays Female icon and label cleanly in dark mode', (tester) async {
      await _pumpBadge(tester, 'female', themeMode: ThemeMode.dark);
      expect(find.text('Female'), findsOneWidget);
      expect(find.byIcon(Icons.female_rounded), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('displays Other icon and label and hides when empty', (tester) async {
      await _pumpBadge(tester, 'Other');
      expect(find.text('Other'), findsOneWidget);
      expect(find.byIcon(Icons.transgender_rounded), findsOneWidget);

      await _pumpBadge(tester, '');
      expect(find.text('Male'), findsNothing);
      expect(find.text('Female'), findsNothing);
      expect(find.text('Other'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}
