import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scorepatner/core/theme/app_theme.dart';
import 'package:scorepatner/data/models/team_model.dart';
import 'package:scorepatner/presentation/screens/tournament/tournament_invitation_screen.dart';

TournamentModel _makeTournament({
  List<String> registeredTeamIds = const ['t1', 't2', 't3'],
  int maxTeams = 8,
  double entryFee = 500,
  double prizePool = 10000,
}) {
  return TournamentModel(
    id: 'tour1',
    name: 'GOVERNMENT POLYTECHNIC MAHABUBNAGAR',
    organizerId: 'org1',
    organizerName: 'Pavan',
    location: 'MAHABUBNAGAR',
    startDate: DateTime(2026, 12, 10),
    endDate: DateTime(2026, 12, 14),
    maxTeams: maxTeams,
    registeredTeamIds: registeredTeamIds,
    format: 'knockout',
    overs: 10,
    ballType: 'tennis',
    entryFee: entryFee,
    prizePool: prizePool,
  );
}

void main() {
  testWidgets('TournamentInvitationBody displays hero badges, 2x2 grid, and active CTA', (tester) async {
    var tappedRegister = false;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: Scaffold(
          body: TournamentInvitationBody(
            tournament: _makeTournament(),
            isLoggedIn: true,
            onRegisterPressed: () => tappedRegister = true,
            onLoginPressed: () {},
          ),
        ),
      ),
    );

    expect(find.text('OFFICIAL INVITE'), findsOneWidget);
    expect(find.text('5 SPOTS LEFT'), findsOneWidget);
    expect(find.text('GOVERNMENT POLYTECHNIC MAHABUBNAGAR'), findsOneWidget);
    expect(find.text('MAHABUBNAGAR'), findsOneWidget);
    expect(find.text('KNOCKOUT · 10 Overs'), findsOneWidget);
    expect(find.text('3 / 8 Joined'), findsOneWidget);
    expect(find.text('₹500'), findsOneWidget);
    expect(find.text('₹10000'), findsOneWidget);

    await tester.ensureVisible(find.text('Select Team to Register'));
    await tester.tap(find.text('Select Team to Register'));
    expect(tappedRegister, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('TournamentInvitationBody handles full, guest, and free states cleanly across Android and Web sizes', (tester) async {
    var tappedLogin = false;

    for (final entry in <(Size, double, bool, int)>[
      (const Size(320, 568), 2.0, false, 3), // Narrow Android guest view
      (const Size(1440, 900), 1.0, true, 8), // Wide Web full tournament view
    ]) {
      tester.view.physicalSize = entry.$1;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final teams = List.generate(entry.$4, (i) => 't$i');
      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(
            size: entry.$1,
            textScaler: TextScaler.linear(entry.$2),
          ),
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(
              body: TournamentInvitationBody(
                tournament: _makeTournament(
                  registeredTeamIds: teams,
                  maxTeams: 8,
                  entryFee: 0,
                  prizePool: 0,
                ),
                isLoggedIn: entry.$3,
                onRegisterPressed: () {},
                onLoginPressed: () => tappedLogin = true,
              ),
            ),
          ),
        ),
      );

      expect(find.text('Free'), findsOneWidget);
      expect(find.text('Trophy'), findsOneWidget);
      if (!entry.$3) {
        await tester.ensureVisible(find.text('Login to Register'));
        await tester.tap(find.text('Login to Register'));
        expect(tappedLogin, isTrue);
      } else {
        expect(find.text('FULL'), findsOneWidget);
        expect(find.text('Tournament Full'), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    }
  });
}
