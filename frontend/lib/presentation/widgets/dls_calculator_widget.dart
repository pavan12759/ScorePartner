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

/// Shows the DLS par-score equation for every ball of the chase.
class DlsBallByBallCard extends StatefulWidget {
  final MatchModel match;

  const DlsBallByBallCard({super.key, required this.match});

  @override
  State<DlsBallByBallCard> createState() => _DlsBallByBallCardState();
}

class _DlsBallByBallCardState extends State<DlsBallByBallCard> {
  bool _expanded = false;
  bool _showHelp = false;

  List<BallEvent> _regularBalls(List<BallEvent> balls) {
    if (!widget.match.isSuperOver) return balls;
    final regular = <BallEvent>[];
    int maxOver = -1;
    bool superOverPhase = false;
    for (final b in balls) {
      if (!superOverPhase && b.overNumber < maxOver) superOverPhase = true;
      if (!superOverPhase && b.overNumber > maxOver) maxOver = b.overNumber;
      if (!superOverPhase) regular.add(b);
    }
    return regular;
  }

  @override
  Widget build(BuildContext context) {
    final match = widget.match;
    if (match.matchFormat == 'Test' || match.oversPerSide <= 0) {
      return const SizedBox.shrink();
    }

    final nonSystem = match.ballByBall
        .where((b) => !b.isSystemEvent && b.battingTeam != 'SYSTEM')
        .toList();
    final regular = _regularBalls(nonSystem);
    if (regular.isEmpty) return const SizedBox.shrink();

    final firstTeamId = regular.first.battingTeam;
    final chaseTeamBalls = regular.where((b) => b.battingTeam != firstTeamId).toList();
    if (chaseTeamBalls.isEmpty) return const SizedBox.shrink();

    final chaseTeamId = chaseTeamBalls.first.battingTeam;
    final chaseName = chaseTeamId == match.team1Id ? match.team1Name : match.team2Name;
    final firstScore = firstTeamId == match.team1Id ? match.team1Score : match.team2Score;
    final matchOvers = match.oversPerSide.toDouble();

    final equations = DlsCalculator.chaseEquations(
      team1Score: firstScore.runs,
      matchOvers: matchOvers,
      team1OversPlayed: firstScore.legalBalls / 6.0,
      team1WicketsLost: firstScore.wickets,
      balls: chaseTeamBalls
          .map((b) => DlsBallInput(
                label: '${b.overNumber}.${b.ballNumber}',
                result: b.displayString,
                runs: b.totalRuns,
                isLegal: b.isLegalBall,
                isWicket: b.wicket != null,
              ))
          .toList(),
    );
    if (equations.isEmpty) return const SizedBox.shrink();

    final th = ThemeHelper.of(context);
    final latest = equations.last;
    final teal = th.isDark ? Colors.teal.shade300 : Colors.teal.shade700;
    final statusText = latest.isAhead
        ? 'Ahead of par by ${latest.aheadBy}'
        : latest.aheadBy == 0
            ? 'Level with par'
            : 'Behind par by ${-latest.aheadBy}';
    final statusColor = latest.aheadBy >= 0
        ? (th.isDark ? Colors.green.shade300 : Colors.green.shade700)
        : (th.isDark ? Colors.red.shade300 : Colors.red.shade700);

    return Padding(
      padding: EdgeInsets.only(top: 24.h),
      child: Container(
        decoration: BoxDecoration(
          color: th.cardBg,
          borderRadius: BorderRadius.circular(12.r),
          border: Border.all(color: th.dividerColor),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            InkWell(
              borderRadius: BorderRadius.circular(12.r),
              onTap: () => setState(() => _expanded = !_expanded),
              child: Padding(
                padding: EdgeInsets.fromLTRB(14.w, 14.h, 14.w, 8.h),
                child: Row(
                  children: [
                    Icon(Icons.cloud, size: 18.sp, color: teal),
                    SizedBox(width: 8.w),
                    Expanded(
                      child: Text(
                        'DLS PAR SCORE (BALL BY BALL)',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.sp,
                          fontWeight: FontWeight.w900,
                          color: th.textPrimary,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                    if (match.status == 'live') ...[
                      Container(
                        padding: EdgeInsets.symmetric(horizontal: 6.w, vertical: 2.h),
                        decoration: BoxDecoration(
                          color: Colors.red.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10.r),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.circle, size: 6.sp, color: Colors.red),
                            SizedBox(width: 4.w),
                            Text(
                              'LIVE',
                              style: TextStyle(fontSize: 8.sp, fontWeight: FontWeight.w900, color: Colors.red),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(width: 6.w),
                    ],
                    Icon(
                      _expanded ? Icons.expand_less : Icons.expand_more,
                      size: 20.sp,
                      color: th.textSecondary,
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(14.w, 0, 14.w, 10.h),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: double.infinity,
                    padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 10.h),
                    decoration: BoxDecoration(
                      color: Colors.teal.withValues(alpha: th.isDark ? 0.15 : 0.07),
                      borderRadius: BorderRadius.circular(8.r),
                      border: Border.all(color: Colors.teal.withValues(alpha: 0.3)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              latest.label,
                              style: TextStyle(fontSize: 12.sp, fontWeight: FontWeight.w800, color: th.textSecondary),
                            ),
                            if (latest.result.isNotEmpty) ...[
                              SizedBox(width: 6.w),
                              _buildResultChip(latest.result),
                            ],
                            const Spacer(),
                            Text(
                              'PAR ${latest.parScore}',
                              style: TextStyle(fontSize: 14.sp, fontWeight: FontWeight.w900, color: teal),
                            ),
                          ],
                        ),
                        SizedBox(height: 4.h),
                        Text(
                          '$chaseName ${latest.team2Score}/${latest.wicketsLost} • Resources used ${latest.resourcesUsed.toStringAsFixed(1)}%',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 10.sp, color: th.textSecondary, fontWeight: FontWeight.w600),
                        ),
                        SizedBox(height: 6.h),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            statusText,
                            style: TextStyle(fontSize: 14.sp, fontWeight: FontWeight.w900, color: statusColor),
                          ),
                        ),
                        SizedBox(height: 2.h),
                        Text(
                          'Target: ${latest.target} runs to win',
                          style: TextStyle(fontSize: 10.sp, color: th.textSecondary, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                  if (!_expanded) ...[
                    SizedBox(height: 8.h),
                    Text(
                      'Tap to see all ${equations.length} balls',
                      style: TextStyle(fontSize: 10.sp, fontWeight: FontWeight.w700, color: teal),
                    ),
                  ],
                  SizedBox(height: 6.h),
                  GestureDetector(
                    onTap: () => setState(() => _showHelp = !_showHelp),
                    behavior: HitTestBehavior.opaque,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.help_outline, size: 14.sp, color: teal),
                        SizedBox(width: 4.w),
                        Text(
                          'How it works',
                          style: TextStyle(fontSize: 10.sp, fontWeight: FontWeight.w700, color: teal),
                        ),
                        Icon(
                          _showHelp ? Icons.expand_less : Icons.expand_more,
                          size: 16.sp,
                          color: teal,
                        ),
                      ],
                    ),
                  ),
                  if (_showHelp) ...[
                    SizedBox(height: 6.h),
                    Container(
                      width: double.infinity,
                      padding: EdgeInsets.all(10.w),
                      decoration: BoxDecoration(
                        color: th.isDark ? Colors.white.withValues(alpha: 0.04) : Colors.grey.shade50,
                        borderRadius: BorderRadius.circular(8.r),
                        border: Border.all(color: th.dividerColor),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'DLS gives each team resources (overs left + wickets left). The par score is the score needed to tie right now.',
                            style: TextStyle(fontSize: 10.sp, color: th.textPrimary, height: 1.3),
                          ),
                          SizedBox(height: 4.h),
                          Text(
                            'Math: Par = Team 1 score × Team 2 resources used ÷ Team 1 resources',
                            style: TextStyle(fontSize: 10.sp, color: th.textSecondary, fontStyle: FontStyle.italic, height: 1.3),
                          ),
                          SizedBox(height: 4.h),
                          Text(
                            'This ball: ${latest.equation}',
                            style: TextStyle(fontSize: 10.sp, color: th.textPrimary, fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (_expanded)
              ...equations.reversed.map((eq) => _buildEquationRow(eq, chaseName, th)),
            Padding(
              padding: EdgeInsets.fromLTRB(14.w, 6.h, 14.w, 10.h),
              child: Text(
                'Target = Par + 1 • ICC DLS Standard Edition',
                style: TextStyle(fontSize: 9.sp, color: th.textSecondary, fontStyle: FontStyle.italic),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildResultChip(String result) {
    final isWicket = result == 'W';
    final color = isWicket
        ? Colors.red
        : (result == '6' ? Colors.deepOrange : (result == '4' ? Colors.blue : Colors.grey));
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 5.w, vertical: 1.h),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(4.r),
      ),
      child: Text(
        result,
        style: TextStyle(fontSize: 10.sp, fontWeight: FontWeight.w800, color: color),
      ),
    );
  }

  Widget _buildEquationRow(DlsBallEquation eq, String chaseName, ThemeHelper th) {
    final isWicket = eq.result == 'W';
    final resultColor = isWicket
        ? Colors.red
        : (eq.result == '6' ? Colors.deepOrange : (eq.result == '4' ? Colors.blue : th.textSecondary));
    final marginColor = eq.aheadBy >= 0
        ? (th.isDark ? Colors.green.shade300 : Colors.green.shade700)
        : (th.isDark ? Colors.red.shade300 : Colors.red.shade700);

    return Container(
      padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 8.h),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: th.dividerColor)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SizedBox(
                width: 34.w,
                child: Text(
                  eq.label,
                  style: TextStyle(fontSize: 11.sp, fontWeight: FontWeight.w800, color: th.textSecondary),
                ),
              ),
              if (eq.result.isNotEmpty) ...[
                Container(
                  constraints: BoxConstraints(minWidth: 22.w),
                  alignment: Alignment.center,
                  padding: EdgeInsets.symmetric(horizontal: 4.w, vertical: 1.h),
                  decoration: BoxDecoration(
                    color: resultColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(4.r),
                  ),
                  child: Text(
                    eq.result,
                    style: TextStyle(fontSize: 10.sp, fontWeight: FontWeight.w800, color: resultColor),
                  ),
                ),
                SizedBox(width: 8.w),
              ],
              Expanded(
                child: Text(
                  '${eq.team2Score}/${eq.wicketsLost} • '
                  '${eq.isAhead ? 'Ahead by ${eq.aheadBy}' : (eq.aheadBy == 0 ? 'Level' : 'Behind by ${-eq.aheadBy}')}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11.sp, fontWeight: FontWeight.w700, color: marginColor),
                ),
              ),
              SizedBox(width: 6.w),
              Text(
                'PAR ${eq.parScore}',
                style: TextStyle(fontSize: 11.sp, fontWeight: FontWeight.w900, color: Colors.teal.shade600),
              ),
            ],
          ),
          SizedBox(height: 2.h),
          Padding(
            padding: EdgeInsets.only(left: 34.w),
            child: Text(
              '$chaseName • Resources used ${eq.resourcesUsed.toStringAsFixed(1)}%',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 9.sp, fontWeight: FontWeight.w600, color: th.textSecondary),
            ),
          ),
        ],
      ),
    );
  }
}
