import 'package:flutter_test/flutter_test.dart';
import 'package:scorepatner/data/services/dls_calculator.dart';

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

  group('DlsCalculator decideChase (rain interruption result)', () {
    test('Team 2 ahead of par wins by wickets', () {
      final outcome = DlsCalculator.decideChase(
        team1Score: 250,
        matchOvers: 50,
        team1OversPlayed: 50,
        team1WicketsLost: 0,
        team2Score: 177,
        team2OversUsed: 25,
        team2WicketsLost: 2,
      );
      expect(outcome, isNotNull);
      expect(outcome!.parScore, 98);
      expect(outcome.team2Won, isTrue);
      expect(outcome.wicketsMargin, 8);
    });

    test('Team 2 behind par loses by runs', () {
      final outcome = DlsCalculator.decideChase(
        team1Score: 250,
        matchOvers: 50,
        team1OversPlayed: 50,
        team1WicketsLost: 0,
        team2Score: 80,
        team2OversUsed: 20,
        team2WicketsLost: 3,
      );
      expect(outcome, isNotNull);
      expect(outcome!.parScore, 96);
      expect(outcome.team1Won, isTrue);
      expect(outcome.runsMargin, 16);
    });

    test('Team 2 level with par is a tie', () {
      final outcome = DlsCalculator.decideChase(
        team1Score: 100,
        matchOvers: 20,
        team1OversPlayed: 20,
        team1WicketsLost: 0,
        team2Score: 43,
        team2OversUsed: 10,
        team2WicketsLost: 0,
      );
      expect(outcome, isNotNull);
      expect(outcome!.isTie, isTrue);
    });

    test('returns null when Team 2 has not faced minimum overs', () {
      final outcome = DlsCalculator.decideChase(
        team1Score: 180,
        matchOvers: 20,
        team1OversPlayed: 20,
        team1WicketsLost: 0,
        team2Score: 20,
        team2OversUsed: 3,
        team2WicketsLost: 0,
      );
      expect(outcome, isNull);
    });

    test('all out Team 2 gives a result even before minimum overs', () {
      final outcome = DlsCalculator.decideChase(
        team1Score: 180,
        matchOvers: 20,
        team1OversPlayed: 20,
        team1WicketsLost: 0,
        team2Score: 20,
        team2OversUsed: 3,
        team2WicketsLost: 10,
      );
      expect(outcome, isNotNull);
      expect(outcome!.team1Won, isTrue);
      expect(outcome.runsMargin, 160);
    });
  });

  group('DlsCalculator chaseEquations (ball by ball)', () {
    test('T20 par equation after 1 over (180 chase, no wicket)', () {
      const balls = 6;
      final eqs = DlsCalculator.chaseEquations(
        team1Score: 180,
        matchOvers: 20,
        team1OversPlayed: 20,
        team1WicketsLost: 0,
        balls: List.generate(
          balls,
          (i) => DlsBallInput(label: '0.${i + 1}', runs: 1),
        ),
      );
      expect(eqs.length, 6);
      final last = eqs.last;
      expect(last.team2Score, 6);
      expect(last.wicketsLost, 0);
      // A T20 match starts with 56.6% resources (R(20,0)).
      expect(last.team1Resources, closeTo(56.6, 0.01));
      expect(last.resourcesUsed, closeTo(2.2, 0.01));
      expect(last.parScore, 6);
      expect(last.target, 7);
      expect(last.aheadBy, 0);
      expect(last.equation, 'Par = 180 × 2.2 ÷ 56.6 = 6');
    });

    test('par reaches Team 1 score after full 20 overs', () {
      final eqs = DlsCalculator.chaseEquations(
        team1Score: 180,
        matchOvers: 20,
        team1OversPlayed: 20,
        team1WicketsLost: 0,
        balls: List.generate(
          120,
          (i) => DlsBallInput(label: 'x', runs: 0),
        ),
      );
      expect(eqs.last.parScore, 180);
      expect(eqs.last.resourcesUsed, closeTo(56.6, 0.01));
      expect(eqs.last.team2Score, 0);
      expect(eqs.last.aheadBy, -180);
    });

    test('wicket on first ball uses more resources and raises par', () {
      final wicket = DlsCalculator.chaseEquations(
        team1Score: 180,
        matchOvers: 20,
        team1OversPlayed: 20,
        team1WicketsLost: 0,
        balls: const [DlsBallInput(label: '0.1', result: 'W', runs: 0, isWicket: true)],
      ).single;
      final dot = DlsCalculator.chaseEquations(
        team1Score: 180,
        matchOvers: 20,
        team1OversPlayed: 20,
        team1WicketsLost: 0,
        balls: const [DlsBallInput(label: '0.1', result: '0', runs: 0)],
      ).single;
      expect(wicket.resourcesUsed, greaterThan(dot.resourcesUsed));
      expect(wicket.parScore, greaterThan(dot.parScore));
    });

    test('G50 equation when Team 2 has more resources than Team 1', () {
      final eqs = DlsCalculator.chaseEquations(
        team1Score: 180,
        matchOvers: 50,
        team1OversPlayed: 40,
        team1WicketsLost: 4,
        balls: List.generate(
          252,
          (i) => DlsBallInput(label: 'x', runs: 0),
        ),
      );
      final last = eqs.last;
      expect(last.resourcesUsed, closeTo(73.6, 0.01));
      expect(last.team1Resources, closeTo(71.7, 0.01));
      expect(last.parScore, 184);
      expect(last.equation, 'Par = 180 + 245 × (73.6 - 71.7) ÷ 100 = 184');
    });

    test('returns empty for empty balls', () {
      final eqs = DlsCalculator.chaseEquations(
        team1Score: 180,
        matchOvers: 20,
        team1OversPlayed: 20,
        team1WicketsLost: 0,
        balls: const [],
      );
      expect(eqs, isEmpty);
    });
  });
}
