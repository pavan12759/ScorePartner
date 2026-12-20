import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scorepatner/core/theme/app_theme.dart';
import 'package:scorepatner/data/models/user_model.dart';
import 'package:scorepatner/presentation/widgets/profile/player_characteristics_strip.dart';

UserModel _makeHeaderUser({
  String gender = 'Female',
  String role = 'all-rounder',
  String battingStyle = 'left-hand',
  String bowlingStyle = 'fast',
  int age = 20,
  DateTime? dob,
  String location = 'Srirangapur',
  String email = 'player@scorepartner.in',
  String phoneNumber = '+919876543210',
}) {
  return UserModel(
    uid: 'strip-uid-1',
    spPId: 'SPP55667788',
    email: email,
    phoneNumber: phoneNumber,
    name: 'Krishna manhor',
    role: role,
    gender: gender,
    dob: dob,
    battingStyle: battingStyle,
    bowlingStyle: bowlingStyle,
    age: age,
    location: location,
    profileImageUrl: '',
    instagramUrl: '@player_18',
    bio: 'Left-hand bowler',
    isVerified: true,
    isProfileComplete: true,
    createdAt: DateTime(2026, 1, 15),
    lastActiveAt: DateTime(2026, 1, 15),
    tennisBallStats: PlayerStats(
      matches: 10,
      runs: 420,
      wickets: 5,
      strikeRate: 145.0,
      economy: 6.5,
      bestScore: 88,
      bestBowling: '2/14',
      manOfMatches: 3,
      tournamentWins: 1,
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

Future<void> _pumpHeaderStrip(
  WidgetTester tester, {
  required UserModel player,
  Size viewport = const Size(412, 915),
  double dpr = 1.0,
  ThemeMode themeMode = ThemeMode.light,
}) async {
  tester.view.physicalSize = Size(viewport.width * dpr, viewport.height * dpr);
  tester.view.devicePixelRatio = dpr;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    LayoutBuilder(
      builder: (context, constraints) {
        final maxW = constraints.maxWidth > 0 ? constraints.maxWidth : viewport.width;
        final maxH = constraints.maxHeight > 0 ? constraints.maxHeight : viewport.height;
        final designSize = maxW > 600 ? Size(maxW, maxH) : const Size(390, 844);
        return ScreenUtilInit(
          designSize: designSize,
          minTextAdapt: true,
          splitScreenMode: true,
          builder: (_, child) => MaterialApp(
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: themeMode,
            home: Scaffold(
              body: SafeArea(
                child: Padding(
                  padding: EdgeInsets.all(16.w),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      CircleAvatar(radius: 45.w),
                      SizedBox(width: 16.w),
                      Expanded(child: child!),
                    ],
                  ),
                ),
              ),
            ),
          ),
          child: PlayerCharacteristicsStrip(player: player),
        );
      },
    ),
  );
  await tester.pump();
}

void main() {
  group('PlayerCharacteristicsStrip helpers', () {
    test('formatLabel capitalizes hyphenated and spaced strings cleanly', () {
      expect(PlayerCharacteristicsStrip.formatLabel('all-rounder'), 'All-Rounder');
      expect(PlayerCharacteristicsStrip.formatLabel('wicket keeper'), 'Wicket Keeper');
      expect(PlayerCharacteristicsStrip.formatLabel('  '), 'Not set');
    });

    test('matchOption matches stored lowercase values to dropdown options', () {
      expect(
        PlayerCharacteristicsStrip.matchOption(
          'all-rounder',
          ['Batsman', 'Bowler', 'All-rounder', 'Wicket Keeper'],
        ),
        'All-rounder',
      );
      expect(
        PlayerCharacteristicsStrip.matchOption(
          'left-hand',
          ['Right-hand', 'Left-hand'],
        ),
        'Left-hand',
      );
    });

    test('formatAgeOnly returns only age from age field or valid DOB without full date', () {
      final refNow = DateTime(2026, 6, 15);
      final withAge = _makeHeaderUser(
        age: 20,
        dob: DateTime(2006, 12, 20),
      );
      expect(
        PlayerCharacteristicsStrip.formatAgeOnly(withAge, now: refNow),
        '20 yrs',
      );

      final derivedFromDob = _makeHeaderUser(
        age: 0,
        dob: DateTime(2001, 6, 15),
      );
      expect(
        PlayerCharacteristicsStrip.formatAgeOnly(derivedFromDob, now: refNow),
        '25 yrs',
      );

      final sentinelDob = _makeHeaderUser(age: 0, dob: refNow);
      expect(
        PlayerCharacteristicsStrip.formatAgeOnly(sentinelDob, now: refNow),
        '',
      );
    });
  });

  group('PlayerCharacteristicsStrip Gen-Z cricket vitals UI', () {
    testWidgets('shows role, batting, bowling, gender, and age only (hides email, place, DOB, joined)', (
      tester,
    ) async {
      final player = _makeHeaderUser(
        age: 20,
        dob: DateTime(2006, 12, 20),
        location: 'Srirangapur',
        email: 'krishnamanohar655@gmail.com',
        phoneNumber: '+919876543210',
      );
      await _pumpHeaderStrip(tester, player: player);

      expect(find.text('ALL-ROUNDER'), findsOneWidget);
      expect(find.text('Bat · Left-Hand'), findsOneWidget);
      expect(find.text('Bowl · Fast'), findsOneWidget);
      expect(find.text('Female'), findsOneWidget);
      expect(find.text('20 yrs'), findsOneWidget);

      // Clutter removed per request
      expect(find.textContaining('20 Dec 2006'), findsNothing);
      expect(find.textContaining('Srirangapur'), findsNothing);
      expect(find.textContaining('Joined'), findsNothing);
      expect(find.textContaining('krishnamanohar655@gmail.com'), findsNothing);
      expect(find.textContaining('+919876543210'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('renders cleanly beside avatar across narrow mobile and Web desktop themes', (
      tester,
    ) async {
      final player = _makeHeaderUser(
        gender: 'Male',
        role: 'bowler',
        battingStyle: 'left-hand',
        bowlingStyle: 'medium',
        age: 20,
        dob: DateTime(2006, 12, 20),
      );
      for (final vp in [
        (size: const Size(320, 568), dpr: 2.0, mode: ThemeMode.light),
        (size: const Size(412, 915), dpr: 1.0, mode: ThemeMode.light),
        (size: const Size(412, 915), dpr: 1.0, mode: ThemeMode.dark),
        (size: const Size(1280, 800), dpr: 1.0, mode: ThemeMode.dark),
      ]) {
        await _pumpHeaderStrip(
          tester,
          player: player,
          viewport: vp.size,
          dpr: vp.dpr,
          themeMode: vp.mode,
        );
        expect(tester.takeException(), isNull);
        expect(find.text('BOWLER'), findsOneWidget);
        expect(find.text('20 yrs'), findsOneWidget);
      }
    });
  });
}
