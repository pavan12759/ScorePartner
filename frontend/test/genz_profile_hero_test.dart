import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scorepatner/core/theme/app_theme.dart';
import 'package:scorepatner/data/models/user_model.dart';
import 'package:scorepatner/presentation/widgets/profile/genz_profile_hero.dart';

UserModel _makeHeroPlayer({
  String name = 'Krishna manhor',
  String role = 'bowler',
  String gender = 'Male',
  String battingStyle = 'left-hand',
  String bowlingStyle = 'medium',
  int age = 20,
  String location = 'Srirangapur',
  String instagramUrl = '@krishna_manhor',
  String bio = '',
  int stars = 0,
}) {
  return UserModel(
    uid: 'hero-uid-1',
    spPId: 'SPP82110104',
    email: 'krishnamanohar655@gmail.com',
    phoneNumber: '+919876543210',
    name: name,
    role: role,
    gender: gender,
    dob: DateTime(2006, 12, 20),
    battingStyle: battingStyle,
    bowlingStyle: bowlingStyle,
    age: age,
    location: location,
    profileImageUrl: '',
    instagramUrl: instagramUrl,
    bio: bio,
    isVerified: true,
    isProfileComplete: true,
    createdAt: DateTime(2026, 12, 1),
    lastActiveAt: DateTime(2026, 12, 1),
    stars: stars,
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

Future<void> _pumpHero(
  WidgetTester tester, {
  required Widget hero,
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
              body: SingleChildScrollView(child: child),
            ),
          ),
          child: hero,
        );
      },
    ),
  );
  await tester.pump();
}

void main() {
  group('GenZProfileHero widget', () {
    testWidgets('renders own profile Gen-Z hero card and triggers all interactive callbacks', (
      tester,
    ) async {
      var avatarTapped = 0;
      var editTapped = 0;
      var shareTapped = 0;
      var followersTapped = 0;
      var followingTapped = 0;
      var instaTapped = 0;
      var copyTapped = 0;

      final player = _makeHeroPlayer(
        bio: 'Death-over yorker specialist 🔥',
        stars: 15,
      );

      await _pumpHero(
        tester,
        hero: GenZProfileHero(
          player: player,
          followerCount: '12',
          followingCount: '8',
          thirdStatCount: '3',
          thirdStatLabel: 'TEAMS',
          primaryActionLabel: 'EDIT PROFILE',
          primaryActionIcon: Icons.edit_rounded,
          secondaryActionIcon: Icons.share_rounded,
          displaySpPId: player.spPId,
          formLabel: 'HOT',
          formIcon: Icons.local_fire_department,
          formColor: const Color(0xFF2ECC71),
          onAvatarTap: () => avatarTapped++,
          onPrimaryAction: () => editTapped++,
          onSecondaryAction: () => shareTapped++,
          onFollowersTap: () => followersTapped++,
          onFollowingTap: () => followingTapped++,
          onInstagramTap: () => instaTapped++,
          onCopySpPId: () => copyTapped++,
        ),
      );

      expect(find.text('PLAYER CARD'), findsOneWidget);
      expect(find.text('VERIFIED'), findsOneWidget);
      expect(find.text('Krishna manhor'), findsOneWidget);
      expect(find.text('BOWLER'), findsOneWidget);
      expect(find.text('Bat · Left-Hand'), findsOneWidget);
      expect(find.text('Bowl · Medium'), findsOneWidget);
      expect(find.text('Male'), findsOneWidget);
      expect(find.text('20 yrs'), findsOneWidget);
      expect(find.text('15 STARS'), findsOneWidget);
      expect(find.text('HOT'), findsOneWidget);
      expect(find.text('PASSIONATE BOWLER'), findsOneWidget);
      expect(find.text('SRIRANGAPUR'), findsOneWidget);
      expect(find.text('Death-over yorker specialist 🔥'), findsOneWidget);
      expect(find.text('SPP82110104'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.camera_alt_rounded).first);
      await tester.tap(find.text('EDIT PROFILE'));
      await tester.tap(find.byIcon(Icons.share_rounded));
      await tester.tap(find.text('FOLLOWERS'));
      await tester.tap(find.text('FOLLOWING'));
      await tester.tap(find.text('INSTAGRAM'));
      await tester.tap(find.text('SPP82110104'));
      await tester.pump();

      expect(avatarTapped, 1);
      expect(editTapped, 1);
      expect(shareTapped, 1);
      expect(followersTapped, 1);
      expect(followingTapped, 1);
      expect(instaTapped, 1);
      expect(copyTapped, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('renders public player card with follow/message state and no overflow across viewports', (
      tester,
    ) async {
      final player = _makeHeroPlayer(
        name: 'Smriti Mandhana Very Long Name Test',
        role: 'all-rounder',
        gender: 'Female',
        stars: 22,
      );

      for (final vp in [
        (size: const Size(320, 568), dpr: 2.0, mode: ThemeMode.light),
        (size: const Size(412, 915), dpr: 1.0, mode: ThemeMode.light),
        (size: const Size(412, 915), dpr: 1.0, mode: ThemeMode.dark),
        (size: const Size(1280, 800), dpr: 1.0, mode: ThemeMode.dark),
      ]) {
        await _pumpHero(
          tester,
          viewport: vp.size,
          dpr: vp.dpr,
          themeMode: vp.mode,
          hero: GenZProfileHero(
            player: player,
            followerCount: '45',
            followingCount: '19',
            thirdStatCount: '14',
            thirdStatLabel: 'MATCHES',
            primaryActionLabel: 'FOLLOWING',
            primaryActionIcon: Icons.check_rounded,
            isPrimaryMuted: true,
            secondaryActionIcon: Icons.message_outlined,
            displaySpPId: player.spPId,
          ),
        );
        expect(tester.takeException(), isNull);
        expect(find.text('FOLLOWING'), findsNWidgets(2));
        expect(find.text('MATCHES'), findsOneWidget);
      }
    });

    testWidgets(
      'header SafeArea(bottom: false) avoids injecting floating nav height above Quick Stats',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final player = _makeHeroPlayer(stars: 12);

        await tester.pumpWidget(
          ScreenUtilInit(
            designSize: const Size(390, 844),
            minTextAdapt: true,
            splitScreenMode: true,
            builder: (_, _) => MaterialApp(
              theme: AppTheme.lightTheme,
              home: Builder(
                builder: (ctx) => MediaQuery(
                  data: MediaQuery.of(ctx).copyWith(
                    padding: const EdgeInsets.only(top: 24, bottom: 90),
                  ),
                  child: Scaffold(
                    body: CustomScrollView(
                      slivers: [
                        SliverToBoxAdapter(
                          child: SafeArea(
                            bottom: false,
                            child: GenZProfileHero(
                              player: player,
                              followerCount: '4',
                              followingCount: '4',
                              thirdStatCount: '1',
                              thirdStatLabel: 'TEAMS',
                              primaryActionLabel: 'EDIT PROFILE',
                              primaryActionIcon: Icons.edit_rounded,
                              secondaryActionIcon: Icons.share_rounded,
                              displaySpPId: player.spPId,
                            ),
                          ),
                        ),
                        SliverToBoxAdapter(
                          child: Container(
                            key: const ValueKey<String>('quick_stats_probe'),
                            margin: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                            height: 80,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        final heroBottom = tester.getBottomLeft(find.byType(GenZProfileHero)).dy;
        final statsTop = tester
            .getTopLeft(find.byKey(const ValueKey<String>('quick_stats_probe')))
            .dy;
        expect(statsTop - heroBottom, lessThanOrEqualTo(16.0));
      },
    );
  });
}
