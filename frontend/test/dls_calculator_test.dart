import 'package:flutter_test/flutter_test.dart';
import 'package:scorepatner/presentation/widgets/dls_calculator_widget.dart';

void main() {
  group('DlsCalculator resource table', () {
    test('matches ICC Standard Edition values', () {
      expect(DlsCalculator.getResourcePercentage(50, 0), closeTo(100.0, 0.001));
      expect(DlsCalculator.getResourcePercentage(20, 0), closeTo(56.6, 0.001));
      expect(DlsCalculator.getResourcePercentage(31, 2), closeTo(68.6, 0.001));
      expect(DlsCalculator.getResourcePercentage(17, 2), closeTo(46.7, 0.001));
      expect(DlsCalculator.getResourcePercentage(5, 4), closeTo(16.1, 0.001));
      expect(DlsCalculator.getResourcePercentage(5, 6), closeTo(14.3, 0.001));
      expect(DlsCalculator.getResourcePercentage(28, 1), closeTo(68.8, 0.001));
      expect(DlsCalculator.getResourcePercentage(38, 1), closeTo(82.0, 0.001));
      expect(DlsCalculator.getResourcePercentage(10, 10), 0.0);
      expect(DlsCalculator.getResourcePercentage(0, 0), 0.0);
    });

    test('interpolates between whole overs', () {
      final half = DlsCalculator.getResourcePercentage(19.5, 0);
      expect(half, closeTo((54.4 + 56.6) / 2, 0.001));
    });
  });

  group('DlsCalculator revised target', () {
    test('ODI reduced match (ICC example: 231 in 30 overs vs 28 overs)', () {
      final res = DlsCalculator.calculate(
        team1Score: 231,
        matchOvers: 30,
        team1OversPlayed: 30,
        team1WicketsLost: 0,
        team2OversAvailable: 28,
      );
      expect(res.team1Resources, closeTo(75.1, 0.01));
      expect(res.team2Resources, closeTo(71.8, 0.01));
      expect(res.parScore, 220);
      expect(res.revisedTarget, 221);
    });

    test('T20 chase cut to 15 overs (180 in 20 overs)', () {
      final res = DlsCalculator.calculate(
        team1Score: 180,
        matchOvers: 20,
        team1OversPlayed: 20,
        team1WicketsLost: 0,
        team2OversAvailable: 15,
      );
      expect(res.parScore, 143);
      expect(res.revisedTarget, 144);
    });

    test('same overs for both teams gives target of score + 1', () {
      final res = DlsCalculator.calculate(
        team1Score: 165,
        matchOvers: 20,
        team1OversPlayed: 20,
        team1WicketsLost: 6,
        team2OversAvailable: 20,
      );
      expect(res.parScore, 165);
      expect(res.revisedTarget, 166);
    });

    test('Team 2 interruption mid-chase (ICC example 3)', () {
      final res = DlsCalculator.calculate(
        team1Score: 250,
        matchOvers: 50,
        team1OversPlayed: 50,
        team1WicketsLost: 0,
        team2OversAvailable: 40,
        team2OversUsed: 12,
        team2WicketsLost: 1,
      );
      expect(res.team2Resources, closeTo(86.8, 0.01));
      expect(res.parScore, 217);
      expect(res.revisedTarget, 218);
      expect(res.currentParScore, 45);
    });

    test('Team 1 innings cut short gives more resources to Team 2 (G50 path)', () {
      final res = DlsCalculator.calculate(
        team1Score: 180,
        matchOvers: 50,
        team1OversPlayed: 40,
        team1WicketsLost: 4,
        team2OversAvailable: 40,
      );
      expect(res.team1Resources, closeTo(71.7, 0.01));
      expect(res.team2Resources, closeTo(89.3, 0.01));
      expect(res.parScore, 223);
      expect(res.revisedTarget, 224);
    });

    test('Team 1 all out early still used full resources', () {
      final res = DlsCalculator.calculate(
        team1Score: 100,
        matchOvers: 20,
        team1OversPlayed: 15,
        team1WicketsLost: 10,
        team2OversAvailable: 20,
      );
      expect(res.parScore, 100);
      expect(res.revisedTarget, 101);
    });

    test('all out Team 2 at current point reaches full par', () {
      final res = DlsCalculator.calculate(
        team1Score: 180,
        matchOvers: 20,
        team1OversPlayed: 20,
        team1WicketsLost: 0,
        team2OversAvailable: 15,
        team2OversUsed: 10,
        team2WicketsLost: 10,
      );
      expect(res.currentParScore, res.parScore);
    });
  });
}
