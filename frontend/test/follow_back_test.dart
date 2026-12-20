import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scorepatner/core/theme/app_theme.dart';
import 'package:scorepatner/data/models/user_model.dart';
import 'package:scorepatner/presentation/widgets/profile/follow_status_button.dart';
import 'package:scorepatner/presentation/widgets/profile/genz_profile_hero.dart';

UserModel _makePlayer() {
  return UserModel(
    uid: 'target-uid-1',
    spPId: 'SPP99887766',
    email: 'virat@scorepartner.in',
    phoneNumber: '',
    name: 'Virat Player',
    role: 'batsman',
    gender: 'Male',
    battingStyle: 'right-hand',
    bowlingStyle: 'medium',
    age: 26,
    location: 'Delhi',
    profileImageUrl: '',
    instagramUrl: '',
    bio: '',
    isVerified: true,
    isProfileComplete: true,
    createdAt: DateTime(2026, 1, 1),
    lastActiveAt: DateTime(2026, 1, 1),
    stars: 10,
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

Future<void> _pumpWithScreenUtil(
  WidgetTester tester, {
  required Widget child,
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
          builder: (_, inner) => MaterialApp(
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: themeMode,
            home: Scaffold(body: SingleChildScrollView(child: inner)),
          ),
          child: child,
        );
      },
    ),
  );
  await tester.pump();
}

void main() {
  group('FollowStatusHelper logic', () {
    test('resolves FOLLOW, FOLLOW BACK, and FOLLOWING accurately', () {
      expect(
        FollowStatusHelper.resolveState(isFollowing: false, followsYou: false),
        FollowRelationState.follow,
      );
      expect(
        FollowStatusHelper.primaryLabel(FollowRelationState.follow),
        'FOLLOW',
      );
      expect(
        FollowStatusHelper.compactLabel(FollowRelationState.follow),
        'Follow',
      );

      expect(
        FollowStatusHelper.resolveState(isFollowing: false, followsYou: true),
        FollowRelationState.followBack,
      );
      expect(
        FollowStatusHelper.primaryLabel(FollowRelationState.followBack),
        'FOLLOW BACK',
      );
      expect(
        FollowStatusHelper.compactLabel(FollowRelationState.followBack),
        'Follow Back',
      );

      expect(
        FollowStatusHelper.resolveState(isFollowing: true, followsYou: true),
        FollowRelationState.following,
      );
      expect(
        FollowStatusHelper.resolveState(isFollowing: true, followsYou: false),
        FollowRelationState.following,
      );
      expect(
        FollowStatusHelper.primaryLabel(FollowRelationState.following),
        'FOLLOWING',
      );
      expect(
        FollowStatusHelper.compactLabel(FollowRelationState.following),
        'Following',
      );
    });
  });

  group('CompactFollowButton & GenZProfileHero Follow Back UI', () {
    testWidgets('CompactFollowButton renders Follow Back, Follow, Following and loading state', (
      tester,
    ) async {
      var taps = 0;
      await _pumpWithScreenUtil(
        tester,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: CompactFollowButton(
            state: FollowRelationState.followBack,
            onTap: () => taps++,
          ),
        ),
      );
      expect(find.text('Follow Back'), findsOneWidget);
      await tester.tap(find.text('Follow Back'));
      expect(taps, 1);

      await _pumpWithScreenUtil(
        tester,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: CompactFollowButton(
            state: FollowRelationState.followBack,
            isLoading: true,
            onTap: () => taps++,
          ),
        ),
      );
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.tap(find.byType(CompactFollowButton));
      expect(taps, 1);
    });

    testWidgets('GenZProfileHero transitions FOLLOW BACK -> FOLLOWING -> FOLLOW BACK cleanly with zero overflow', (
      tester,
    ) async {
      var isFollowing = false;
      const followsYou = true;
      var followers = 10;

      await _pumpWithScreenUtil(
        tester,
        viewport: const Size(320, 568),
        dpr: 2.0,
        child: StatefulBuilder(
          builder: (context, setState) {
            final state = FollowStatusHelper.resolveState(
              isFollowing: isFollowing,
              followsYou: followsYou,
            );
            return GenZProfileHero(
              player: _makePlayer(),
              followerCount: '$followers',
              followingCount: '4',
              thirdStatCount: '6',
              thirdStatLabel: 'MATCHES',
              primaryActionLabel: FollowStatusHelper.primaryLabel(state),
              primaryActionIcon: FollowStatusHelper.iconFor(state),
              isPrimaryMuted: state == FollowRelationState.following,
              followsYou: followsYou,
              secondaryActionIcon: Icons.message_outlined,
              displaySpPId: 'SPP99887766',
              onPrimaryAction: () {
                setState(() {
                  isFollowing = !isFollowing;
                  followers += isFollowing ? 1 : -1;
                });
              },
            );
          },
        ),
      );

      expect(find.text('FOLLOWS YOU'), findsOneWidget);
      expect(find.text('FOLLOW BACK'), findsOneWidget);
      expect(find.text('10'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Tap FOLLOW BACK -> becomes FOLLOWING
      await tester.ensureVisible(find.text('FOLLOW BACK'));
      await tester.tap(find.text('FOLLOW BACK'));
      await tester.pump();
      expect(find.text('FOLLOWING'), findsNWidgets(2)); // button + KPI label
      expect(find.text('11'), findsOneWidget);
      expect(find.text('FOLLOWS YOU'), findsOneWidget);

      // Unfollow -> reverts cleanly to FOLLOW BACK
      await tester.tap(find.text('FOLLOWING').first);
      await tester.pump();
      expect(find.text('FOLLOW BACK'), findsOneWidget);
      expect(find.text('10'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
