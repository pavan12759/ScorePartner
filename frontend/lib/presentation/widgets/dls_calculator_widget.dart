import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:scorepatner/core/theme/app_theme.dart';
import 'package:scorepatner/data/models/match_model.dart';

/// DLS (Duckworth-Lewis-Stern) Calculator for rain-affected matches.
/// Uses the ICC Standard Edition (2002) resource table for overs 0-50 and
/// wickets lost 0-9, and the Standard Edition target/par formulas.

class DlsResult {
  final double team1Resources;
  final double team2Resources;
  final double team2ResourcesUsed;
  final int parScore; // tie score at the end of Team 2's revised innings
  final int revisedTarget; // runs Team 2 need to win
  final int currentParScore; // par score at the current point of the chase

  const DlsResult({
    required this.team1Resources,
    required this.team2Resources,
    required this.team2ResourcesUsed,
    required this.parScore,
    required this.revisedTarget,
    required this.currentParScore,
  });
}

class DlsCalculator {
  /// ICC Standard Edition (2002) resource percentages remaining.
  /// Row index = overs remaining (0..50), column = wickets lost (0..9).
  static const List<List<double>> _resourceTable = [
    [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0], // 0
    [3.6, 3.6, 3.6, 3.6, 3.6, 3.5, 3.5, 3.4, 3.2, 2.5], // 1
    [7.2, 7.1, 7.1, 7.0, 7.0, 6.8, 6.6, 6.2, 5.5, 3.7], // 2
    [10.6, 10.5, 10.4, 10.3, 10.2, 9.9, 9.5, 8.7, 7.2, 4.2], // 3
    [13.9, 13.8, 13.7, 13.5, 13.2, 12.7, 12.0, 10.7, 8.4, 4.5], // 4
    [17.2, 17.0, 16.8, 16.5, 16.1, 15.4, 14.3, 12.5, 9.4, 4.6], // 5
    [20.3, 20.1, 19.8, 19.4, 18.8, 17.8, 16.4, 13.9, 10.1, 4.6], // 6
    [23.4, 23.1, 22.7, 22.2, 21.4, 20.1, 18.2, 15.2, 10.5, 4.7], // 7
    [26.4, 26.0, 25.5, 24.8, 23.8, 22.3, 19.9, 16.2, 10.9, 4.7], // 8
    [29.3, 28.9, 28.2, 27.4, 26.1, 24.2, 21.4, 17.1, 11.2, 4.7], // 9
    [32.1, 31.6, 30.8, 29.8, 28.3, 26.1, 22.8, 17.9, 11.4, 4.7], // 10
    [34.9, 34.2, 33.4, 32.1, 30.4, 27.8, 24.0, 18.5, 11.5, 4.7], // 11
    [37.6, 36.8, 35.8, 34.3, 32.3, 29.4, 25.1, 19.0, 11.6, 4.7], // 12
    [40.2, 39.3, 38.1, 36.5, 34.2, 30.8, 26.1, 19.5, 11.7, 4.7], // 13
    [42.7, 41.7, 40.4, 38.5, 35.9, 32.2, 27.0, 19.9, 11.8, 4.7], // 14
    [45.2, 44.1, 42.6, 40.5, 37.6, 33.5, 27.8, 20.2, 11.8, 4.7], // 15
    [47.6, 46.3, 44.7, 42.3, 39.1, 34.7, 28.5, 20.5, 11.8, 4.7], // 16
    [49.9, 48.5, 46.7, 44.1, 40.6, 35.8, 29.2, 20.7, 11.9, 4.7], // 17
    [52.2, 50.7, 48.6, 45.9, 42.0, 36.8, 29.8, 20.9, 11.9, 4.7], // 18
    [54.4, 52.8, 50.5, 47.5, 43.4, 37.7, 30.3, 21.1, 11.9, 4.7], // 19
    [56.6, 54.8, 52.4, 49.1, 44.6, 38.6, 30.8, 21.2, 11.9, 4.7], // 20
    [58.7, 56.7, 54.1, 50.6, 45.8, 39.4, 31.2, 21.3, 11.9, 4.7], // 21
    [60.7, 58.6, 55.8, 52.0, 47.0, 40.2, 31.6, 21.4, 11.9, 4.7], // 22
    [62.7, 60.4, 57.4, 53.4, 48.0, 40.9, 32.0, 21.5, 11.9, 4.7], // 23
    [64.6, 62.2, 59.0, 54.7, 49.0, 41.6, 32.3, 21.6, 11.9, 4.7], // 24
    [66.5, 63.9, 60.5, 56.0, 50.0, 42.2, 32.6, 21.6, 11.9, 4.7], // 25
    [68.3, 65.6, 62.0, 57.2, 50.9, 42.8, 32.8, 21.7, 11.9, 4.7], // 26
    [70.1, 67.2, 63.4, 58.4, 51.8, 43.3, 33.0, 21.7, 11.9, 4.7], // 27
    [71.8, 68.8, 64.8, 59.5, 52.6, 43.8, 33.2, 21.8, 11.9, 4.7], // 28
    [73.5, 70.3, 66.1, 60.5, 53.4, 44.2, 33.4, 21.8, 11.9, 4.7], // 29
    [75.1, 71.8, 67.3, 61.6, 54.1, 44.7, 33.6, 21.8, 11.9, 4.7], // 30
    [76.7, 73.2, 68.6, 62.5, 54.8, 45.1, 33.7, 21.9, 11.9, 4.7], // 31
    [78.3, 74.6, 69.7, 63.5, 55.4, 45.4, 33.9, 21.9, 11.9, 4.7], // 32
    [79.8, 75.9, 70.9, 64.4, 56.0, 45.8, 34.0, 21.9, 11.9, 4.7], // 33
    [81.3, 77.2, 72.0, 65.2, 56.6, 46.1, 34.1, 21.9, 11.9, 4.7], // 34
    [82.7, 78.5, 73.0, 66.0, 57.2, 46.4, 34.2, 21.9, 11.9, 4.7], // 35
    [84.1, 79.7, 74.1, 66.8, 57.7, 46.6, 34.3, 21.9, 11.9, 4.7], // 36
    [85.4, 80.9, 75.0, 67.6, 58.2, 46.9, 34.4, 21.9, 11.9, 4.7], // 37
    [86.7, 82.0, 76.0, 68.3, 58.7, 47.1, 34.5, 21.9, 11.9, 4.7], // 38
    [88.0, 83.1, 76.9, 69.0, 59.1, 47.4, 34.5, 22.0, 11.9, 4.7], // 39
    [89.3, 84.2, 77.8, 69.6, 59.5, 47.6, 34.6, 22.0, 11.9, 4.7], // 40
    [90.5, 85.3, 78.7, 70.3, 59.9, 47.8, 34.6, 22.0, 11.9, 4.7], // 41
    [91.7, 86.3, 79.5, 70.9, 60.3, 47.9, 34.7, 22.0, 11.9, 4.7], // 42
    [92.8, 87.3, 80.3, 71.4, 60.7, 48.1, 34.7, 22.0, 11.9, 4.7], // 43
    [93.9, 88.2, 81.0, 72.0, 61.0, 48.3, 34.8, 22.0, 11.9, 4.7], // 44
    [95.0, 89.1, 81.8, 72.5, 61.3, 48.4, 34.8, 22.0, 11.9, 4.7], // 45
    [96.1, 90.0, 82.5, 73.0, 61.6, 48.5, 34.8, 22.0, 11.9, 4.7], // 46
    [97.1, 90.9, 83.2, 73.5, 61.9, 48.6, 34.9, 22.0, 11.9, 4.7], // 47
    [98.1, 91.7, 83.8, 74.0, 62.2, 48.8, 34.9, 22.0, 11.9, 4.7], // 48
    [99.1, 92.6, 84.5, 74.4, 62.5, 48.9, 34.9, 22.0, 11.9, 4.7], // 49
    [100.0, 93.4, 85.1, 74.9, 62.7, 49.0, 34.9, 22.0, 11.9, 4.7], // 50
  ];

  /// Default average first-innings score in a full 50-over innings.
  /// Used only when Team 2 has more resources than Team 1.
  static const double defaultG50 = 245.0;

  /// Resource percentage remaining for the given overs left and wickets lost.
  /// Values between whole overs are linearly interpolated.
  static double getResourcePercentage(double oversRemaining, int wicketsLost) {
    if (wicketsLost < 0) wicketsLost = 0;
    if (wicketsLost > 9) return 0.0;
    if (oversRemaining <= 0) return 0.0;
    if (oversRemaining > 50) oversRemaining = 50;

    final lower = oversRemaining.floor();
    if (lower >= 50) return _resourceTable[50][wicketsLost];
    final fraction = oversRemaining - lower;
    final lowerVal = _resourceTable[lower][wicketsLost];
    final upperVal = _resourceTable[lower + 1][wicketsLost];
    return lowerVal + (upperVal - lowerVal) * fraction;
  }

  /// Convert balls bowled to decimal overs (e.g. 14 overs 3 balls = 14.5).
  static double ballsToOvers(int balls) => balls / 6.0;

  /// Standard Edition DLS calculation.
  ///
  /// [matchOvers] is the overs per side at the start of the match.
  /// [team1OversPlayed] and [team1WicketsLost] describe how Team 1's innings
  /// ended (all out or overs cut short lose resources).
  /// [team2OversAvailable] is Team 2's revised total overs for the chase.
  /// [team2OversUsed] and [team2WicketsLost] describe the current state of
  /// Team 2's chase (use 0 if the chase has not started).
  static DlsResult calculate({
    required int team1Score,
    required double matchOvers,
    required double team1OversPlayed,
    required int team1WicketsLost,
    required double team2OversAvailable,
    double team2OversUsed = 0,
    int team2WicketsLost = 0,
    double g50 = defaultG50,
  }) {
    // Team 1 resources.
    final startResource = getResourcePercentage(matchOvers, 0);
    double r1;
    if (team1WicketsLost >= 10 || team1OversPlayed >= matchOvers - 1e-9) {
      r1 = startResource;
    } else {
      final oversLeftAtEnd = (matchOvers - team1OversPlayed).clamp(0.0, matchOvers);
      final resourcesLeft = getResourcePercentage(oversLeftAtEnd, team1WicketsLost);
      r1 = (startResource - resourcesLeft).clamp(0.0, 100.0);
    }
    if (r1 <= 0) r1 = startResource;

    // Team 2 resources, including an interruption during the chase.
    double r2;
    double r2Used;
    if (team2OversUsed <= 1e-9) {
      r2 = getResourcePercentage(team2OversAvailable, 0);
      r2Used = 0;
    } else {
      final oversLeftAtStop = (matchOvers - team2OversUsed).clamp(0.0, matchOvers);
      final remainingAtStop =
          getResourcePercentage(oversLeftAtStop, team2WicketsLost);
      final revisedLeft =
          (team2OversAvailable - team2OversUsed).clamp(0.0, team2OversAvailable);
      final remainingAfterRestart =
          getResourcePercentage(revisedLeft, team2WicketsLost);
      r2 = (startResource - remainingAtStop + remainingAfterRestart)
          .clamp(0.0, startResource);
      r2Used = (startResource - remainingAtStop).clamp(0.0, r2);
    }

    double parFor(double resources) => resources <= r1
        ? team1Score * (resources / r1)
        : team1Score + g50 * (resources - r1) / 100.0;

    final fullPar = parFor(r2);
    final parScore = fullPar.floor();
    final currentPar = parFor(r2Used).floor();

    return DlsResult(
      team1Resources: r1,
      team2Resources: r2,
      team2ResourcesUsed: r2Used,
      parScore: parScore,
      revisedTarget: parScore + 1,
      currentParScore: currentPar,
    );
  }
}

/// DLS Calculator Card widget for the match UI
class DlsCalculatorCard extends StatefulWidget {
  final MatchModel match;

  const DlsCalculatorCard({super.key, required this.match});

  @override
  State<DlsCalculatorCard> createState() => _DlsCalculatorCardState();
}

class _DlsCalculatorCardState extends State<DlsCalculatorCard> {
  final _reducedOversController = TextEditingController();
  int? _revisedTarget;
  int? _parScore;
  bool _isExpanded = false;
  int _team2Wickets = 0;

  @override
  void initState() {
    super.initState();
    final m = widget.match;
    if (m.currentInnings >= 2) {
      _team2Wickets = m.team2Score.wickets.clamp(0, 10);
    }
  }

  @override
  void dispose() {
    _reducedOversController.dispose();
    super.dispose();
  }

  /// Parse cricket overs input like "15" or "12.4" (12 overs 4 balls).
  double? _parseCricketOvers(String text) {
    final t = text.trim();
    if (t.isEmpty) return null;
    if (t.contains('.')) {
      final parts = t.split('.');
      if (parts.length != 2) return null;
      final whole = int.tryParse(parts[0]);
      final balls = int.tryParse(parts[1]);
      if (whole == null || balls == null || balls < 0 || balls > 5) return null;
      if (whole < 0) return null;
      return whole + balls / 6.0;
    }
    final whole = int.tryParse(t);
    if (whole == null || whole < 0) return null;
    return whole.toDouble();
  }

  void _calculate() {
    final match = widget.match;
    final matchOvers = match.oversPerSide > 0 ? match.oversPerSide.toDouble() : 50.0;
    final input = _parseCricketOvers(_reducedOversController.text);

    if (input == null || input <= 0 || input > matchOvers + 1e-9) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Enter valid overs between 1 and ${match.oversPerSide > 0 ? match.oversPerSide : 50}',
          ),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    final team1 = match.team1Score;
    final team2 = match.team2Score;
    final team1OversDecimal = DlsCalculator.ballsToOvers(team1.legalBalls);
    final chaseStarted = match.currentInnings >= 2;
    final team2OversUsed =
        chaseStarted ? DlsCalculator.ballsToOvers(team2.legalBalls) : 0.0;

    if (team2OversUsed > input + 1e-9) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Revised overs cannot be less than overs already played (${team2.oversDisplay})',
          ),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    final result = DlsCalculator.calculate(
      team1Score: team1.runs,
      matchOvers: matchOvers,
      team1OversPlayed: team1OversDecimal,
      team1WicketsLost: team1.wickets,
      team2OversAvailable: input,
      team2OversUsed: team2OversUsed,
      team2WicketsLost: _team2Wickets,
    );

    setState(() {
      _revisedTarget = result.revisedTarget;
      _parScore = chaseStarted ? result.currentParScore : result.parScore;
    });
  }

  @override
  Widget build(BuildContext context) {
    final th = ThemeHelper.of(context);
    return Container(
      margin: EdgeInsets.symmetric(horizontal: 16.w, vertical: 8.h),
      decoration: BoxDecoration(
        color: th.cardBg,
        borderRadius: BorderRadius.circular(16.r),
        border: th.isDark ? Border.all(color: th.borderColor) : null,
        boxShadow: [
          BoxShadow(
            color: th.shadowColor,
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          // Header
          GestureDetector(
            onTap: () => setState(() => _isExpanded = !_isExpanded),
            child: Container(
              width: double.infinity,
              padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 14.h),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [Colors.teal.shade600, Colors.teal.shade900],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: _isExpanded
                    ? BorderRadius.only(topLeft: Radius.circular(16), topRight: Radius.circular(16))
                    : BorderRadius.circular(16.r),
              ),
              child: Row(
                children: [
                  Icon(Icons.cloud, color: Colors.white, size: 20.sp),
                  SizedBox(width: 8.w),
                  Expanded(
                    flex: 2,
                    child: Text(
                      'DLS CALCULATOR',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 14.sp,
                        letterSpacing: 1,
                      ),
                    ),
                  ),
                  SizedBox(width: 8.w),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Container(
                        padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 2.h),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(10.r),
                        ),
                        child: Text(
                          'RAIN DELAY',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: Colors.white, fontSize: 9.sp, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                  ),
                  SizedBox(width: 8.w),
                  Icon(
                    _isExpanded ? Icons.expand_less : Icons.expand_more,
                    color: Colors.white,
                    size: 20.sp,
                  ),
                ],
              ),
            ),
          ),
          // Body
          if (_isExpanded) ...[
            Padding(
              padding: EdgeInsets.all(16.w),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Enter the revised overs for Team 2\'s chase. Uses the ICC Standard DLS table.',
                    style: TextStyle(fontSize: 12.sp, color: th.textSecondary),
                  ),
                  SizedBox(height: 16.h),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _reducedOversController,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: InputDecoration(
                            labelText: 'Revised Overs for Team 2',
                            labelStyle: TextStyle(fontSize: 12.sp, color: th.textSecondary),
                            hintText: 'e.g. 15 or 12.4',
                            hintStyle: TextStyle(fontSize: 13.sp, color: th.hintColor),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12.r)),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12.r),
                              borderSide: BorderSide(color: Colors.teal.shade600, width: 2),
                            ),
                            contentPadding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 10.h),
                          ),
                        ),
                      ),
                      SizedBox(width: 12.w),
                      Flexible(
                        child: ElevatedButton(
                          onPressed: _calculate,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.teal.shade600,
                            foregroundColor: Colors.white,
                            padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 12.h),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12.r)),
                          ),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text('CALCULATE', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.sp)),
                          ),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 12.h),
                  Container(
                    padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 4.h),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12.r),
                      border: Border.all(color: th.dividerColor),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Team 2 Wickets Lost',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12.sp, color: th.textSecondary),
                          ),
                        ),
                        SizedBox(width: 8.w),
                        DropdownButton<int>(
                          value: _team2Wickets,
                          underline: const SizedBox.shrink(),
                          isDense: true,
                          items: List.generate(
                            11,
                            (w) => DropdownMenuItem<int>(
                              value: w,
                              child: Text(
                                w == 10 ? '10 (All out)' : '$w',
                                style: TextStyle(
                                  fontSize: 13.sp,
                                  fontWeight: FontWeight.w600,
                                  color: th.textPrimary,
                                ),
                              ),
                            ),
                          ),
                          onChanged: (value) {
                            if (value != null) {
                              setState(() => _team2Wickets = value);
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                  // Results
                  if (_revisedTarget != null) ...[
                    SizedBox(height: 16.h),
                    Container(
                      width: double.infinity,
                      padding: EdgeInsets.all(16.w),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: th.isDark
                              ? [
                                  Colors.teal.withValues(alpha: 0.16),
                                  Colors.green.withValues(alpha: 0.12),
                                ]
                              : [Colors.teal.shade50, Colors.green.shade50],
                        ),
                        borderRadius: BorderRadius.circular(12.r),
                        border: Border.all(
                          color: th.isDark
                              ? Colors.teal.withValues(alpha: 0.35)
                              : Colors.teal.shade200,
                        ),
                      ),
                      child: Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceAround,
                            children: [
                              Expanded(
                                child: _buildResultStat(
                                  'REVISED TARGET',
                                  '$_revisedTarget',
                                  th.isDark ? Colors.teal.shade300 : Colors.teal.shade700,
                                ),
                              ),
                              Container(
                                width: 1.w,
                                height: 40.h,
                                color: th.isDark ? Colors.teal.withValues(alpha: 0.35) : Colors.teal.shade200,
                              ),
                              Expanded(
                                child: _buildResultStat(
                                  'PAR SCORE',
                                  '${_parScore ?? "-"}',
                                  th.isDark ? Colors.green.shade300 : Colors.green.shade700,
                                ),
                              ),
                            ],
                          ),
                          SizedBox(height: 12.h),
                          Text(
                            'Team 2 needs $_revisedTarget to win in ${_reducedOversController.text.trim()} overs',
                            style: TextStyle(
                              fontSize: 11.sp,
                              fontWeight: FontWeight.w600,
                              color: th.isDark ? Colors.teal.shade200 : Colors.teal.shade800,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  ],
                  SizedBox(height: 8.h),
                  Text(
                    'ICC Standard Edition DLS (2002 resource table)',
                    style: TextStyle(fontSize: 9.sp, color: th.textSecondary, fontStyle: FontStyle.italic),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildResultStat(String label, String value, Color color) {
    return Column(
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            style: TextStyle(fontSize: 28.sp, fontWeight: FontWeight.w900, color: color),
          ),
        ),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 9.sp, fontWeight: FontWeight.bold, color: color.withValues(alpha: 0.7), letterSpacing: 0.5),
        ),
      ],
    );
  }
}
