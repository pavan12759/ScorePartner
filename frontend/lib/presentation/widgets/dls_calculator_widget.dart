import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:scorepatner/core/theme/app_theme.dart';
import 'package:scorepatner/data/models/match_model.dart';
import 'package:scorepatner/data/services/dls_calculator.dart';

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
