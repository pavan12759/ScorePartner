import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scorepatner/presentation/widgets/tournament_banner_generator.dart';

void main() {
  group('TournamentBannerGenerator', () {
    test('pickSmartStyle adapts deterministically to tournament name and location', () {
      final nightStyle = TournamentBannerGenerator.pickSmartStyle(
        'Box Night Cup',
        'Pune Turf',
      );
      expect(nightStyle.id, 'neon_turf');

      final goldStyle = TournamentBannerGenerator.pickSmartStyle(
        'Royal Gold Trophy',
        'Mumbai',
      );
      expect(goldStyle.id, 'royal_gold');

      final rotated = TournamentBannerGenerator.pickSmartStyle(
        'Royal Gold Trophy',
        'Mumbai',
        variation: 1,
      );
      expect(rotated.id, isNot(goldStyle.id));
    });

    testWidgets('renderBannerToBytes outputs valid PNG across all cricket scenes',
        (tester) async {
      final style = TournamentBannerGenerator.pickSmartStyle(
        'Super League',
        'Hyderabad',
      );
      for (final scene in TournamentBannerScene.values) {
        final bytes = await tester.runAsync(
          () => TournamentBannerGenerator.renderBannerToBytes(
            tournamentName: 'Super League',
            location: 'Hyderabad',
            style: style,
            scene: scene,
          ),
        );

        // PNG magic bytes: 89 50 4E 47
        expect(bytes, isNotNull);
        expect(bytes!.length, greaterThan(1000));
        expect(bytes.sublist(0, 4), [0x89, 0x50, 0x4E, 0x47]);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 360,
                  child: TournamentBannerPreview(
                    tournamentName: 'Super League',
                    location: 'Hyderabad',
                    style: style,
                    scene: scene,
                  ),
                ),
              ),
            ),
          ),
        );

        expect(find.byType(TournamentBannerPreview), findsOneWidget);
      }
    });
  });
}
