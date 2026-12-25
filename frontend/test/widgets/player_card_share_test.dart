import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:scorepatner/core/constants/app_constants.dart';
import 'package:scorepatner/core/theme/app_theme.dart';
import 'package:scorepatner/data/models/user_model.dart';
import 'package:scorepatner/presentation/widgets/profile/genz_profile_hero.dart';
import 'package:scorepatner/presentation/widgets/profile/player_card_share_sheet.dart';

UserModel _makeShareTestPlayer({
  String uid = 'uid-player-99',
  String spPId = 'SPP12345678',
  String name = 'Rohit Sharma',
}) {
  return UserModel(
    uid: uid,
    spPId: spPId,
    phoneNumber: '',
    name: name,
    role: 'batsman',
    battingStyle: 'right-hand',
    bowlingStyle: 'off-spin',
    age: 26,
    location: 'Mumbai',
    profileImageUrl: '',
    instagramUrl: '@rohit_45',
    isVerified: true,
    isProfileComplete: true,
    stars: 42,
    createdAt: DateTime(2026, 1, 1),
    lastActiveAt: DateTime(2026, 1, 1),
    tennisBallStats: PlayerStats(
      matches: 18,
      runs: 640,
      wickets: 5,
      strikeRate: 148.5,
      economy: 6.4,
      bestScore: 102,
      bestBowling: '2/18',
      manOfMatches: 4,
      tournamentWins: 2,
    ),
    leatherBallStats: PlayerStats(
      matches: 7,
      runs: 210,
      wickets: 2,
      strikeRate: 120.0,
      economy: 5.5,
      bestScore: 76,
      bestBowling: '1/22',
      manOfMatches: 1,
      tournamentWins: 1,
    ),
  );
}

Widget _wrapApp({
  required Widget child,
  ThemeMode themeMode = ThemeMode.light,
}) {
  return ScreenUtilInit(
    designSize: const Size(390, 844),
    minTextAdapt: true,
    splitScreenMode: true,
    builder: (_, _) => MaterialApp(
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: themeMode,
      home: child,
    ),
  );
}

void main() {
  group('Player Card Sharing & Profile Link', () {
    test('builds canonical player profile URL and share caption', () {
      final withSpp = _makeShareTestPlayer(spPId: 'spp98765432');
      expect(resolvePlayerShareKey(withSpp), 'SPP98765432');
      final sppUrl = buildPlayerProfileUrl(withSpp);
      expect(sppUrl, AppConstants.playerUrl('SPP98765432'));

      final caption = buildPlayerCardShareCaption(withSpp, sppUrl);
      expect(caption, contains('Rohit Sharma (SPP98765432)'));
      expect(caption, contains('25 Matches'));
      expect(caption, contains('850 Runs'));
      expect(caption, contains('7 Wickets'));
      expect(caption, contains(sppUrl));

      final withoutSpp = _makeShareTestPlayer(uid: 'uid-only-1', spPId: '');
      expect(resolvePlayerShareKey(withoutSpp), 'uid-only-1');
      expect(
        buildPlayerProfileUrl(withoutSpp),
        AppConstants.playerUrl('uid-only-1'),
      );
    });

    testWidgets(
      'PlayerCardShareSheet displays PlayerShareCard + profile link and shares both card image & link',
      (tester) async {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final player = _makeShareTestPlayer();
        final expectedUrl = buildPlayerProfileUrl(player);
        final fakePng = Uint8List.fromList([137, 80, 78, 71, 13, 10, 26, 10]);

        String? copiedToClipboard;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            copiedToClipboard =
                (call.arguments as Map<dynamic, dynamic>?)?['text'] as String?;
          }
          return null;
        });
        addTearDown(
          () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(SystemChannels.platform, null),
        );

        Uint8List? sharedBytes;
        String? sharedCaption;
        String? sharedUrl;

        await tester.pumpWidget(
          _wrapApp(
            child: Scaffold(
              body: PlayerCardShareSheet(
                player: player,
                followerCount: 140,
                followingCount: 38,
                captureCardOverride: () async => fakePng,
                shareOverride: (bytes, caption, url) async {
                  sharedBytes = bytes;
                  sharedCaption = caption;
                  sharedUrl = url;
                },
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 250));

        expect(tester.takeException(), isNull);
        expect(find.byType(PlayerShareCard), findsOneWidget);
        expect(find.byType(QrImageView), findsOneWidget);
        expect(find.text('PLAYER CARD'), findsOneWidget);
        expect(find.text('Rohit Sharma'), findsOneWidget);
        expect(find.text('ID: SPP12345678'), findsOneWidget);
        expect(find.text('140 Followers'), findsOneWidget);
        expect(find.text('38 Following'), findsOneWidget);

        // Link preview bar shows the canonical URL and copies it cleanly.
        expect(
          find.byKey(const ValueKey<String>('share_sheet_profile_link_text')),
          findsOneWidget,
        );
        expect(find.text(expectedUrl), findsAtLeastNWidgets(1));

        final copyBtn = find.byKey(const ValueKey<String>('share_sheet_copy_link_btn'));
        await tester.ensureVisible(copyBtn);
        await tester.tap(copyBtn);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(copiedToClipboard, expectedUrl);
        expect(find.text('Copied'), findsOneWidget);

        // Trigger Share Card & Link and verify both image bytes and link are passed.
        final shareBtn = find.byKey(const ValueKey<String>('share_card_and_link_btn'));
        await tester.ensureVisible(shareBtn);
        await tester.tap(shareBtn);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        expect(sharedBytes, fakePng);
        expect(sharedUrl, expectedUrl);
        expect(sharedCaption, contains(expectedUrl));
        expect(sharedCaption, contains('SPP12345678'));

        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      'GenZProfileHero shows PLAYER PROFILE LINK bar and Copy/Share Card actions when profileUrl is supplied',
      (tester) async {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final player = _makeShareTestPlayer();
        final url = buildPlayerProfileUrl(player);
        var copyCount = 0;
        var shareCardCount = 0;

        await tester.pumpWidget(
          _wrapApp(
            themeMode: ThemeMode.dark,
            child: Scaffold(
              body: SingleChildScrollView(
                child: GenZProfileHero(
                  player: player,
                  followerCount: '12',
                  followingCount: '5',
                  thirdStatCount: '2',
                  thirdStatLabel: 'MATCHES',
                  primaryActionLabel: 'FOLLOW',
                  primaryActionIcon: Icons.person_add_alt_1_rounded,
                  secondaryActionIcon: Icons.message_outlined,
                  displaySpPId: player.spPId,
                  profileUrl: url,
                  onCopyProfileUrl: () => copyCount++,
                  onShareProfileCard: () => shareCardCount++,
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        expect(tester.takeException(), isNull);
        expect(find.text('PLAYER PROFILE LINK'), findsOneWidget);
        expect(find.text(url), findsOneWidget);

        await tester.tap(
          find.byKey(const ValueKey<String>('profile_hero_copy_link_btn')),
        );
        await tester.tap(
          find.byKey(const ValueKey<String>('profile_hero_share_card_btn')),
        );
        await tester.pump();

        expect(copyCount, 1);
        expect(shareCardCount, 1);
      },
    );
  });
}
