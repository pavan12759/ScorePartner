import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scorepatner/core/utils/image_utils.dart';
import 'package:scorepatner/data/models/team_model.dart';
import 'package:scorepatner/presentation/widgets/navigation/floating_bottom_nav_bar.dart';
import 'package:scorepatner/presentation/widgets/team_logo_widget.dart';

void main() {
  test('ImageUtils.decodeBase64DataUrl caches bytes and handles invalid data', () {
    // Valid 1x1 transparent PNG
    const dataUrl =
        'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=';

    final first = ImageUtils.decodeBase64DataUrl(dataUrl);
    final second = ImageUtils.decodeBase64DataUrl(dataUrl);

    expect(first, isNotNull);
    expect(identical(first, second), isTrue);
    expect(ImageUtils.decodeBase64DataUrl('data:image/png;base64,!!!invalid!!!'), isNull);
  });

  testWidgets('FloatingBottomNavBar renders without BackdropFilter', (tester) async {
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(390, 844),
        builder: (_, _) => MaterialApp(
          home: Scaffold(
            bottomNavigationBar: FloatingBottomNavBar(
              currentIndex: 0,
              onTap: (_) {},
              items: const [
                FloatingNavItem(icon: Icons.home_outlined, activeIcon: Icons.home, label: 'Home'),
                FloatingNavItem(icon: Icons.search, activeIcon: Icons.search, label: 'Search'),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(FloatingBottomNavBar), findsOneWidget);
    expect(find.byType(BackdropFilter), findsNothing);
  });

  testWidgets('TeamLogoWidget renders base64 logo and falls back cleanly', (tester) async {
    const dataUrl =
        'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=';

    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(390, 844),
        builder: (_, _) => const MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                TeamLogoWidget(teamName: 'Royal Strikers', logoUrl: dataUrl),
                TeamLogoWidget(teamName: 'Bad Base64', logoUrl: 'data:image/png;base64,###'),
              ],
            ),
          ),
        ),
      ),
    );

    expect(find.byType(TeamLogoWidget), findsNWidgets(2));
    expect(find.text('BB'), findsOneWidget);
  });

  test('TeamModel.isManagedBy authorizes only creators, captains, vice-captains, and admins', () {
    final team = TeamModel(
      id: 't1',
      name: 'Warriors',
      captainId: 'cap1',
      captainName: 'Cap',
      viceCaptainId: 'vc1',
      createdBy: 'creator1',
      adminIds: const ['admin1'],
      players: const [],
      createdAt: DateTime(2026),
    );

    expect(team.isManagedBy('creator1'), isTrue);
    expect(team.isManagedBy('cap1'), isTrue);
    expect(team.isManagedBy('vc1'), isTrue);
    expect(team.isManagedBy('admin1'), isTrue);
    expect(team.isManagedBy('player99'), isFalse);
    expect(team.isManagedBy(null), isFalse);
    expect(team.isManagedBy(''), isFalse);
  });

  test('TeamModel.computeMatchStats counts only completed matches for target team', () {
    final stats = TeamModel.computeMatchStats('t1', [
      {'status': 'completed', 'team1Id': 't1', 'team2Id': 't2', 'winnerTeamId': 't1'},
      {'status': 'completed', 'team1Id': 't3', 'team2Id': 't1', 'winnerTeamId': 't3'},
      {'status': 'completed', 'team1Id': 't1', 'team2Id': 't4', 'winnerTeam': 'Match Tied', 'winnerTeamId': ''},
      {'status': 'live', 'team1Id': 't1', 'team2Id': 't5', 'winnerTeamId': 't1'},
      {'status': 'completed', 'team1Id': 't2', 'team2Id': 't3', 'winnerTeamId': 't2'},
    ]);

    expect(stats.played, 3);
    expect(stats.won, 1);
    expect(stats.lost, 1);
  });
}
