import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scorepatner/data/models/match_model.dart';
import 'package:scorepatner/data/models/user_model.dart';
import 'package:scorepatner/data/services/player_search_service.dart';
import 'package:scorepatner/presentation/widgets/match_initialization_dialog.dart';
import 'package:scorepatner/presentation/widgets/player_selection_dialogs.dart';
import 'package:scorepatner/presentation/widgets/quick_add_player_dialog.dart';

UserModel _registeredUser({
  required String uid,
  required String name,
  required String spPId,
  String phone = '+91 ****** 4321',
}) {
  final now = DateTime(2026, 1, 1);
  return UserModel(
    uid: uid,
    phoneNumber: phone,
    name: name,
    spPId: spPId,
    role: 'All-rounder',
    battingStyle: 'Right-hand',
    bowlingStyle: 'Medium',
    age: 24,
    location: 'Hyderabad',
    profileImageUrl: '',
    instagramUrl: '',
    isVerified: true,
    isProfileComplete: true,
    createdAt: now,
    lastActiveAt: now,
    tennisBallStats: PlayerStats.fromMap(const {}),
    leatherBallStats: PlayerStats.fromMap(const {}),
  );
}

Widget _wrapWithScreenUtil(Widget child) {
  return ScreenUtilInit(
    designSize: const Size(390, 844),
    minTextAdapt: true,
    builder: (context, _) => MaterialApp(
      home: Scaffold(body: child),
    ),
  );
}

void main() {
  testWidgets('QuickAddPlayerDialog links registered player by SPP ID', (tester) async {
    QuickAddPlayerResult? result;
    final user = _registeredUser(
      uid: 'uid_virat_123456789012',
      name: 'Virat Kohli',
      spPId: 'SPP11223344',
    );

    await tester.pumpWidget(_wrapWithScreenUtil(
      Builder(
        builder: (context) => ElevatedButton(
          onPressed: () async {
            result = await QuickAddPlayerDialog.show(
              context,
              title: 'Add Batsman',
              playerLookup: (q) async {
                if (q.toUpperCase() == 'SPP11223344') {
                  return PlayerSearchResult.success(
                    player: user,
                    searchMethod: PlayerSearchMethod.sppId,
                    normalizedQuery: 'SPP11223344',
                  );
                }
                return PlayerSearchResult.failure(errorMessage: 'No registered player found');
              },
            );
          },
          child: const Text('Open'),
        ),
      ),
    ));

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'SPP ID or Mobile (Optional)'),
      'SPP11223344',
    );
    await tester.tap(find.byIcon(Icons.search));
    await tester.pumpAndSettle();

    expect(find.text('Virat Kohli'), findsWidgets);
    expect(find.textContaining('SPP11223344'), findsWidgets);

    await tester.tap(find.widgetWithText(ElevatedButton, 'Add'));
    await tester.pumpAndSettle();

    expect(result, isNotNull);
    expect(result!.isRegistered, isTrue);
    expect(result!.playerId, 'uid_virat_123456789012');
    expect(result!.name, 'Virat Kohli');
    expect(result!.spPId, 'SPP11223344');
  });

  testWidgets('QuickAddPlayerDialog auto-lookups mobile number and falls back to manual if missing', (tester) async {
    QuickAddPlayerResult? registeredResult;
    QuickAddPlayerResult? manualResult;
    final mobileUser = _registeredUser(
      uid: 'uid_rohit_987654321012',
      name: 'Rohit Sharma',
      spPId: 'SPP55667788',
      phone: '+91 ****** 3210',
    );

    Future<PlayerSearchResult> fakeLookup(String q) async {
      if (q.contains('9876543210')) {
        return PlayerSearchResult.success(
          player: mobileUser,
          searchMethod: PlayerSearchMethod.mobileNumber,
          normalizedQuery: '9876543210',
        );
      }
      return PlayerSearchResult.failure(errorMessage: 'No registered player found');
    }

    await tester.pumpWidget(_wrapWithScreenUtil(
      Builder(
        builder: (context) => Column(
          children: [
            ElevatedButton(
              onPressed: () async {
                registeredResult = await QuickAddPlayerDialog.show(
                  context,
                  title: 'Add Bowler',
                  manualIdPrefix: 'manual_bowler',
                  playerLookup: fakeLookup,
                );
              },
              child: const Text('Open1'),
            ),
            ElevatedButton(
              onPressed: () async {
                manualResult = await QuickAddPlayerDialog.show(
                  context,
                  title: 'Add Bowler',
                  manualIdPrefix: 'manual_bowler',
                  playerLookup: fakeLookup,
                );
              },
              child: const Text('Open2'),
            ),
          ],
        ),
      ),
    ));

    // Case 1: Enter registered mobile and hit Add directly without clicking Search first
    await tester.tap(find.text('Open1'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'SPP ID or Mobile (Optional)'),
      '9876543210',
    );
    await tester.tap(find.widgetWithText(ElevatedButton, 'Add'));
    await tester.pumpAndSettle();

    expect(registeredResult, isNotNull);
    expect(registeredResult!.isRegistered, isTrue);
    expect(registeredResult!.playerId, 'uid_rohit_987654321012');
    expect(registeredResult!.name, 'Rohit Sharma');

    // Case 2: Enter unregistered mobile + manual name -> falls back to manual player
    await tester.tap(find.text('Open2'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'SPP ID or Mobile (Optional)'),
      '9123456789',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Player Name'),
      'Gully Karthik',
    );
    await tester.tap(find.widgetWithText(ElevatedButton, 'Add'));
    await tester.pumpAndSettle();

    expect(manualResult, isNotNull);
    expect(manualResult!.isRegistered, isFalse);
    expect(manualResult!.name, 'Gully Karthik');
    expect(manualResult!.mobileNumber, '9123456789');
    expect(manualResult!.playerId, startsWith('manual_bowler_Gully_Karthik_'));
  });

  testWidgets('NextBatsmanDialog after out supports Add Batsman Manually via mobile/SPP fallback even when squad empty', (tester) async {
    BatterStats? pickedBatter;
    final subUser = _registeredUser(
      uid: 'uid_sub_batter_111111111',
      name: 'Suryakumar Yadav',
      spPId: 'SPP99887766',
    );

    await tester.pumpWidget(_wrapWithScreenUtil(
      Builder(
        builder: (context) => ElevatedButton(
          onPressed: () async {
            pickedBatter = await showDialog<BatterStats>(
              context: context,
              builder: (_) => NextBatsmanDialog(
                availableBatters: const [],
                teamName: 'Mumbai',
                playerLookup: (q) async {
                  if (q == '9000011111') {
                    return PlayerSearchResult.success(
                      player: subUser,
                      searchMethod: PlayerSearchMethod.mobileNumber,
                      normalizedQuery: '9000011111',
                    );
                  }
                  return PlayerSearchResult.failure(errorMessage: 'No registered player found');
                },
              ),
            );
          },
          child: const Text('Open NextBatsman'),
        ),
      ),
    ));

    await tester.tap(find.text('Open NextBatsman'));
    await tester.pumpAndSettle();

    expect(find.text('Add Batsman Manually'), findsOneWidget);
    await tester.tap(find.text('Add Batsman Manually'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'SPP ID or Mobile (Optional)'),
      '9000011111',
    );
    await tester.tap(find.byIcon(Icons.search));
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(ElevatedButton, 'Add'));
    await tester.pumpAndSettle();

    expect(pickedBatter, isNotNull);
    expect(pickedBatter!.playerId, 'uid_sub_batter_111111111');
    expect(pickedBatter!.playerName, 'Suryakumar Yadav');
  });

  testWidgets('EndOfOverBowlerDialog supports Add Bowler Manually with manual fallback', (tester) async {
    BowlerStats? pickedBowler;

    await tester.pumpWidget(_wrapWithScreenUtil(
      Builder(
        builder: (context) => ElevatedButton(
          onPressed: () async {
            pickedBowler = await showDialog<BowlerStats>(
              context: context,
              builder: (_) => EndOfOverBowlerDialog(
                bowlers: [
                  BowlerStats(playerId: 'b1', playerName: 'Bumrah', overs: 1),
                ],
                lastBowlerId: 'b1',
                playerLookup: (_) async => PlayerSearchResult.failure(
                  errorMessage: 'No registered player found',
                ),
              ),
            );
          },
          child: const Text('Open EndOver'),
        ),
      ),
    ));

    await tester.tap(find.text('Open EndOver'));
    await tester.pumpAndSettle();

    expect(find.text('Add Bowler Manually'), findsOneWidget);
    await tester.tap(find.text('Add Bowler Manually'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'Player Name'),
      'Mohan Express',
    );
    await tester.tap(find.widgetWithText(ElevatedButton, 'Add'));
    await tester.pumpAndSettle();

    expect(pickedBowler, isNotNull);
    expect(pickedBowler!.playerName, 'Mohan Express');
    expect(pickedBowler!.playerId, startsWith('manual_bowler_Mohan_Express_'));
  });

  testWidgets('PlayerSelectionDialog Add New Player supports SPP lookup and excludes active partner', (tester) async {
    Map<String, dynamic>? picked;
    final user = _registeredUser(
      uid: 'uid_gill_12345678901234',
      name: 'Shubman Gill',
      spPId: 'SPP44556677',
    );

    await tester.pumpWidget(_wrapWithScreenUtil(
      Builder(
        builder: (context) => ElevatedButton(
          onPressed: () async {
            picked = await showDialog<Map<String, dynamic>>(
              context: context,
              builder: (_) => PlayerSelectionDialog(
                title: 'Select Striker',
                batters: [
                  BatterStats(playerId: 'uid_other', playerName: 'Other Batter'),
                ],
                excludePlayerId: 'uid_other',
                showBatters: true,
                showBowlers: false,
                playerLookup: (q) async {
                  if (q.toUpperCase() == 'SPP44556677') {
                    return PlayerSearchResult.success(
                      player: user,
                      searchMethod: PlayerSearchMethod.sppId,
                      normalizedQuery: 'SPP44556677',
                    );
                  }
                  return PlayerSearchResult.failure(errorMessage: 'Not found');
                },
              ),
            );
          },
          child: const Text('Open Selection'),
        ),
      ),
    ));

    await tester.tap(find.text('Open Selection'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Add New Player'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'SPP ID or Mobile (Optional)'),
      'SPP44556677',
    );
    await tester.tap(find.widgetWithText(ElevatedButton, 'Add'));
    await tester.pumpAndSettle();

    expect(picked, isNotNull);
    expect(picked!['type'], 'batter');
    expect(picked!['isNew'], isTrue);
    final batter = picked!['player'] as BatterStats;
    expect(batter.playerId, 'uid_gill_12345678901234');
    expect(batter.playerName, 'Shubman Gill');
  });

  testWidgets('ChangeBowlerDialog and FielderSelectionDialog allow SPP/mobile/manual add', (tester) async {
    BowlerStats? changedBowler;
    BowlerStats? manualFielder;
    final spinner = _registeredUser(
      uid: 'uid_kuldeep_00000000001',
      name: 'Kuldeep Yadav',
      spPId: 'SPP77889900',
    );

    await tester.pumpWidget(_wrapWithScreenUtil(
      Builder(
        builder: (context) => Column(
          children: [
            ElevatedButton(
              onPressed: () async {
                changedBowler = await showDialog<BowlerStats>(
                  context: context,
                  builder: (_) => ChangeBowlerDialog(
                    bowlers: [BowlerStats(playerId: 'b1', playerName: 'Shami')],
                    lastOverBowlerId: 'b1',
                    playerLookup: (q) async {
                      if (q.toUpperCase() == 'SPP77889900') {
                        return PlayerSearchResult.success(
                          player: spinner,
                          searchMethod: PlayerSearchMethod.sppId,
                          normalizedQuery: 'SPP77889900',
                        );
                      }
                      return PlayerSearchResult.failure(errorMessage: 'Not found');
                    },
                  ),
                );
              },
              child: const Text('ChangeBowler'),
            ),
            ElevatedButton(
              onPressed: () async {
                manualFielder = await showDialog<BowlerStats>(
                  context: context,
                  builder: (_) => FielderSelectionDialog(
                    fieldingTeamPlayers: const [],
                    fielderLabel: 'Fielder',
                    playerLookup: (_) async =>
                        PlayerSearchResult.failure(errorMessage: 'Not found'),
                  ),
                );
              },
              child: const Text('SelectFielder'),
            ),
          ],
        ),
      ),
    ));

    // ChangeBowler via SPP ID
    await tester.tap(find.text('ChangeBowler'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add Bowler Manually'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'SPP ID or Mobile (Optional)'),
      'SPP77889900',
    );
    await tester.tap(find.widgetWithText(ElevatedButton, 'Add'));
    await tester.pumpAndSettle();

    expect(changedBowler, isNotNull);
    expect(changedBowler!.playerId, 'uid_kuldeep_00000000001');
    expect(changedBowler!.playerName, 'Kuldeep Yadav');

    // FielderSelectionDialog manual fallback
    await tester.tap(find.text('SelectFielder'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add Fielder Manually'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Player Name'),
      'Sub Fielder',
    );
    await tester.tap(find.widgetWithText(ElevatedButton, 'Add'));
    await tester.pumpAndSettle();

    expect(manualFielder, isNotNull);
    expect(manualFielder!.playerName, 'Sub Fielder');
    expect(manualFielder!.playerId, startsWith('p_Sub_Fielder_'));
  });
}
