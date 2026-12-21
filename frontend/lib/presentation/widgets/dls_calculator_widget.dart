import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:scorepatner/core/theme/app_theme.dart';
import 'package:scorepatner/data/models/match_model.dart';
import 'package:scorepatner/data/services/dls_calculator.dart';

/// Cricbuzz / CREX inspired DLS Target & Par Score Calculator Card.
class DlsCalculatorCard extends StatefulWidget {
  final MatchModel match;

  const DlsCalculatorCard({super.key, required this.match});

  @override
  State<DlsCalculatorCard> createState() => _DlsCalculatorCardState();
}

class _DlsCalculatorCardState extends State<DlsCalculatorCard> {
  final _reducedOversController = TextEditingController();
  DlsResult? _result;
  double? _lastCalculatedOvers;
  bool _isExpanded = false;
  int _team2Wickets = 0;

  @override
  void initState() {
    super.initState();
    final m = widget.match;
    if (m.currentInnings >= 2) {
      _team2Wickets = m.team2Score.wickets.clamp(0, 10);
    }
    final defaultOvers = m.oversPerSide > 0 ? m.oversPerSide : 20;
    _reducedOversController.text = '$defaultOvers';
    _calculate(silent: true);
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

  void _calculate({bool silent = false}) {
    final match = widget.match;
    final matchOvers =
        match.oversPerSide > 0 ? match.oversPerSide.toDouble() : 50.0;
    final input = _parseCricketOvers(_reducedOversController.text);

    if (input == null || input <= 0 || input > matchOvers + 1e-9) {
      if (!silent && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Enter valid overs between 1 and ${match.oversPerSide > 0 ? match.oversPerSide : 50}',
            ),
            backgroundColor: Colors.red,
          ),
        );
      }
      return;
    }

    final team1 = match.team1Score;
    final team2 = match.team2Score;
    final team1OversDecimal = DlsCalculator.ballsToOvers(team1.legalBalls);
    final chaseStarted = match.currentInnings >= 2;
    final team2OversUsed =
        chaseStarted ? DlsCalculator.ballsToOvers(team2.legalBalls) : 0.0;

    if (team2OversUsed > input + 1e-9) {
      if (!silent && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Revised overs cannot be less than overs already played (${team2.oversDisplay})',
            ),
            backgroundColor: Colors.red,
          ),
        );
      }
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
      _result = result;
      _lastCalculatedOvers = input;
    });
  }

  List<int> _presetOversOptions(double matchOvers, double minOvers) {
    final maxOv = matchOvers.floor();
    final candidates = <int>{
      maxOv,
      (matchOvers * 0.8).round(),
      (matchOvers * 0.6).round(),
      (matchOvers * 0.5).round(),
      (matchOvers * 0.25).round().clamp(1, maxOv),
    }
        .where((ov) => ov >= 1 && ov <= maxOv && ov + 1e-9 >= minOvers)
        .toList()
      ..sort((a, b) => b.compareTo(a));
    return candidates;
  }

  @override
  Widget build(BuildContext context) {
    final th = ThemeHelper.of(context);
    final match = widget.match;
    final matchOvers =
        match.oversPerSide > 0 ? match.oversPerSide.toDouble() : 50.0;
    final chaseStarted = match.currentInnings >= 2;
    final team2OversUsed = chaseStarted
        ? DlsCalculator.ballsToOvers(match.team2Score.legalBalls)
        : 0.0;
    final presets = _presetOversOptions(matchOvers, team2OversUsed);

    final accentTeal = th.isDark ? Colors.teal.shade300 : Colors.teal.shade700;
    final accentGreen =
        th.isDark ? Colors.green.shade300 : Colors.green.shade700;
    final accentRed = th.isDark ? Colors.red.shade300 : Colors.red.shade700;

    final res = _result;
    final calcOvers = _lastCalculatedOvers ?? matchOvers;
    final displayPar = res == null
        ? null
        : (chaseStarted ? res.currentParScore : res.parScore);

    // Remaining balls & required run rate for revised target
    final revisedTotalBalls = (calcOvers * 6).round();
    final usedBalls = chaseStarted ? match.team2Score.legalBalls : 0;
    final remBalls = (revisedTotalBalls - usedBalls).clamp(0, revisedTotalBalls);
    final neededRuns = res == null
        ? 0
        : (res.revisedTarget - (chaseStarted ? match.team2Score.runs : 0))
            .clamp(0, 9999);
    final rrr = remBalls > 0 ? (neededRuns * 6.0 / remBalls) : 0.0;

    return Container(
      margin: EdgeInsets.symmetric(horizontal: 16.w, vertical: 8.h),
      decoration: BoxDecoration(
        color: th.cardBg,
        borderRadius: BorderRadius.circular(14.r),
        border: Border.all(color: th.dividerColor),
        boxShadow: [
          BoxShadow(
            color: th.shadowColor,
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Cricbuzz / CREX style clean header
          InkWell(
            borderRadius: BorderRadius.circular(14.r),
            onTap: () => setState(() => _isExpanded = !_isExpanded),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 12.h),
              child: Row(
                children: [
                  Container(
                    padding: EdgeInsets.all(7.w),
                    decoration: BoxDecoration(
                      color: Colors.teal.withValues(alpha: th.isDark ? 0.2 : 0.1),
                      borderRadius: BorderRadius.circular(8.r),
                    ),
                    child: Icon(Icons.cloud_outlined,
                        color: accentTeal, size: 18.sp),
                  ),
                  SizedBox(width: 10.w),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                'DLS TARGET & PAR SCORE',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: th.textPrimary,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13.sp,
                                  letterSpacing: 0.4,
                                ),
                              ),
                            ),
                            SizedBox(width: 6.w),
                            Container(
                              padding: EdgeInsets.symmetric(
                                  horizontal: 6.w, vertical: 2.h),
                              decoration: BoxDecoration(
                                color: Colors.teal.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(4.r),
                              ),
                              child: Text(
                                'DLS',
                                style: TextStyle(
                                  color: accentTeal,
                                  fontSize: 9.sp,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ),
                        SizedBox(height: 2.h),
                        Text(
                          '1st Inn: ${match.team1Name} ${match.team1Score.runs}/${match.team1Score.wickets} (${match.team1Score.oversDisplay} ov)',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.sp,
                            color: th.textSecondary,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(width: 8.w),
                  Icon(
                    _isExpanded ? Icons.expand_less : Icons.expand_more,
                    color: th.textSecondary,
                    size: 22.sp,
                  ),
                ],
              ),
            ),
          ),

          // Always-visible summary strip when result is ready
          if (res != null) ...[
            Divider(height: 1, color: th.dividerColor),
            Padding(
              padding: EdgeInsets.fromLTRB(14.w, 12.h, 14.w, 12.h),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 3-column Cricbuzz/CREX Target Strip
                  Container(
                    padding:
                        EdgeInsets.symmetric(horizontal: 10.w, vertical: 10.h),
                    decoration: BoxDecoration(
                      color: th.isDark
                          ? Colors.white.withValues(alpha: 0.04)
                          : Colors.grey.shade50,
                      borderRadius: BorderRadius.circular(10.r),
                      border: Border.all(color: th.dividerColor),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: _buildMetricCol(
                            'DLS TARGET',
                            '${res.revisedTarget}',
                            'in ${_reducedOversController.text.trim()} ov',
                            AppTheme.primaryOrange,
                            th,
                          ),
                        ),
                        Container(
                            width: 1, height: 36.h, color: th.dividerColor),
                        Expanded(
                          child: _buildMetricCol(
                            chaseStarted ? 'CURRENT PAR' : 'PAR SCORE',
                            '${displayPar ?? "-"}',
                            chaseStarted
                                ? 'at ${match.team2Score.oversDisplay} ov'
                                : 'to tie',
                            accentTeal,
                            th,
                          ),
                        ),
                        Container(
                            width: 1, height: 36.h, color: th.dividerColor),
                        Expanded(
                          child: _buildMetricCol(
                            'REQ. RR',
                            neededRuns == 0 ? '0.00' : rrr.toStringAsFixed(2),
                            neededRuns == 0
                                ? 'Target hit'
                                : '$neededRuns in $remBalls b',
                            th.textPrimary,
                            th,
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: 8.h),
                  // Status equation bar
                  _buildStatusStrip(
                    match: match,
                    chaseStarted: chaseStarted,
                    neededRuns: neededRuns,
                    remBalls: remBalls,
                    revisedTarget: res.revisedTarget,
                    oversText: _reducedOversController.text.trim(),
                    currentPar: res.currentParScore,
                    accentGreen: accentGreen,
                    accentRed: accentRed,
                    accentTeal: accentTeal,
                    th: th,
                  ),
                ],
              ),
            ),
          ],

          // Expanded Calculator Controls & Resource Breakdown
          if (_isExpanded) ...[
            Divider(height: 1, color: th.dividerColor),
            Padding(
              padding: EdgeInsets.all(14.w),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'ADJUST REVISED OVERS',
                    style: TextStyle(
                      fontSize: 10.sp,
                      fontWeight: FontWeight.w800,
                      color: th.textSecondary,
                      letterSpacing: 0.6,
                    ),
                  ),
                  SizedBox(height: 8.h),
                  if (presets.isNotEmpty) ...[
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: presets.map((ov) {
                          final selected =
                              _reducedOversController.text.trim() == '$ov';
                          return Padding(
                            padding: EdgeInsets.only(right: 8.w),
                            child: ChoiceChip(
                              label: Text(
                                '$ov ov',
                                style: TextStyle(
                                  fontSize: 11.sp,
                                  fontWeight: FontWeight.w700,
                                  color:
                                      selected ? Colors.white : th.textPrimary,
                                ),
                              ),
                              selected: selected,
                              selectedColor: Colors.teal.shade600,
                              backgroundColor: th.isDark
                                  ? Colors.white.withValues(alpha: 0.06)
                                  : Colors.grey.shade100,
                              side: BorderSide(
                                color: selected
                                    ? Colors.teal.shade600
                                    : th.dividerColor,
                              ),
                              visualDensity: VisualDensity.compact,
                              onSelected: (_) {
                                _reducedOversController.text = '$ov';
                                _calculate();
                              },
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                    SizedBox(height: 10.h),
                  ],
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _reducedOversController,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          style: TextStyle(
                            fontSize: 14.sp,
                            fontWeight: FontWeight.w700,
                            color: th.textPrimary,
                          ),
                          decoration: InputDecoration(
                            labelText: 'Revised Overs (Team 2)',
                            labelStyle: TextStyle(
                                fontSize: 11.sp, color: th.textSecondary),
                            hintText: 'e.g. 15 or 12.4',
                            hintStyle:
                                TextStyle(fontSize: 12.sp, color: th.hintColor),
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10.r)),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10.r),
                              borderSide: BorderSide(
                                  color: Colors.teal.shade600, width: 1.8),
                            ),
                            contentPadding: EdgeInsets.symmetric(
                                horizontal: 12.w, vertical: 10.h),
                          ),
                          onSubmitted: (_) => _calculate(),
                        ),
                      ),
                      SizedBox(width: 10.w),
                      ElevatedButton(
                        onPressed: () => _calculate(),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.teal.shade600,
                          foregroundColor: Colors.white,
                          padding: EdgeInsets.symmetric(
                              horizontal: 16.w, vertical: 13.h),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10.r)),
                        ),
                        child: Text(
                          'APPLY',
                          style: TextStyle(
                              fontWeight: FontWeight.w800, fontSize: 12.sp),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 10.h),
                  Container(
                    padding:
                        EdgeInsets.symmetric(horizontal: 12.w, vertical: 4.h),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10.r),
                      border: Border.all(color: th.dividerColor),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${match.team2Name} Wickets Lost',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 12.sp, color: th.textSecondary),
                          ),
                        ),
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
                                  fontWeight: FontWeight.w700,
                                  color: th.textPrimary,
                                ),
                              ),
                            ),
                          ),
                          onChanged: (value) {
                            if (value != null) {
                              setState(() => _team2Wickets = value);
                              _calculate(silent: true);
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                  if (res != null) ...[
                    SizedBox(height: 12.h),
                    // Resource comparison bar
                    Container(
                      padding: EdgeInsets.symmetric(
                          horizontal: 12.w, vertical: 8.h),
                      decoration: BoxDecoration(
                        color: Colors.teal
                            .withValues(alpha: th.isDark ? 0.12 : 0.06),
                        borderRadius: BorderRadius.circular(8.r),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '${match.team1Name} Res: ${res.team1Resources.toStringAsFixed(1)}%',
                            style: TextStyle(
                              fontSize: 11.sp,
                              fontWeight: FontWeight.w700,
                              color: th.textPrimary,
                            ),
                          ),
                          Text(
                            '${match.team2Name} Res: ${res.team2Resources.toStringAsFixed(1)}%',
                            style: TextStyle(
                              fontSize: 11.sp,
                              fontWeight: FontWeight.w700,
                              color: accentTeal,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  SizedBox(height: 8.h),
                  Text(
                    'ICC Standard Edition DLS (2002 resource table)',
                    style: TextStyle(
                      fontSize: 9.sp,
                      color: th.textSecondary,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMetricCol(
    String label,
    String value,
    String sub,
    Color valueColor,
    ThemeHelper th,
  ) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 9.sp,
            fontWeight: FontWeight.w800,
            color: th.textSecondary,
            letterSpacing: 0.5,
          ),
        ),
        SizedBox(height: 2.h),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            style: TextStyle(
              fontSize: 22.sp,
              fontWeight: FontWeight.w900,
              color: valueColor,
            ),
          ),
        ),
        SizedBox(height: 1.h),
        Text(
          sub,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 9.sp,
            fontWeight: FontWeight.w600,
            color: th.textSecondary,
          ),
        ),
      ],
    );
  }

  Widget _buildStatusStrip({
    required MatchModel match,
    required bool chaseStarted,
    required int neededRuns,
    required int remBalls,
    required int revisedTarget,
    required String oversText,
    required int currentPar,
    required Color accentGreen,
    required Color accentRed,
    required Color accentTeal,
    required ThemeHelper th,
  }) {
    final diff = match.team2Score.runs - currentPar;
    final Color barColor;
    final String message;
    final IconData icon;

    if (!chaseStarted) {
      barColor = accentTeal;
      icon = Icons.flag_outlined;
      message =
          '${match.team2Name} need $revisedTarget runs to win in $oversText overs';
    } else if (neededRuns == 0) {
      barColor = accentGreen;
      icon = Icons.check_circle_outline;
      message = '${match.team2Name} achieved the DLS target of $revisedTarget';
    } else {
      barColor = diff >= 0 ? accentGreen : accentRed;
      icon = diff >= 0 ? Icons.trending_up : Icons.trending_down;
      final parLabel = diff > 0
          ? 'Ahead of par by $diff'
          : (diff == 0 ? 'Level with par' : 'Behind par by ${-diff}');
      message = '$parLabel • Need $neededRuns in $remBalls balls';
    }

    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 7.h),
      decoration: BoxDecoration(
        color: barColor.withValues(alpha: th.isDark ? 0.14 : 0.08),
        borderRadius: BorderRadius.circular(8.r),
      ),
      child: Row(
        children: [
          Icon(icon, size: 15.sp, color: barColor),
          SizedBox(width: 6.w),
          Expanded(
            child: Text(
              message,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.sp,
                fontWeight: FontWeight.w700,
                color: barColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Cricbuzz / CREX inspired Live DLS Target & Par Score Card (Ball-by-Ball).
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

  /// Compute DLS par score at the current point of the chase for any wicket count (0..9).
  int _parForWickets({
    required int team1Score,
    required double matchOvers,
    required double team1OversPlayed,
    required int team1WicketsLost,
    required double oversUsed,
    required int wicketsLost,
  }) {
    final startRes = DlsCalculator.getResourcePercentage(matchOvers, 0);
    double r1;
    if (team1WicketsLost >= 10 || team1OversPlayed >= matchOvers - 1e-9) {
      r1 = startRes;
    } else {
      final left = (matchOvers - team1OversPlayed).clamp(0.0, matchOvers);
      r1 = (startRes -
              DlsCalculator.getResourcePercentage(left, team1WicketsLost))
          .clamp(0.0, 100.0);
    }
    if (r1 <= 0) r1 = startRes;

    final oversLeft = (matchOvers - oversUsed).clamp(0.0, matchOvers);
    final rem = DlsCalculator.getResourcePercentage(oversLeft, wicketsLost);
    final rUsed = (startRes - rem).clamp(0.0, startRes);
    final raw = rUsed <= r1
        ? team1Score * (rUsed / r1)
        : team1Score + DlsCalculator.defaultG50 * (rUsed - r1) / 100.0;
    return raw.floor();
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
    final chaseTeamBalls =
        regular.where((b) => b.battingTeam != firstTeamId).toList();
    if (chaseTeamBalls.isEmpty) return const SizedBox.shrink();

    final chaseTeamId = chaseTeamBalls.first.battingTeam;
    final chaseName =
        chaseTeamId == match.team1Id ? match.team1Name : match.team2Name;
    final firstScore =
        firstTeamId == match.team1Id ? match.team1Score : match.team2Score;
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
    final green = th.isDark ? Colors.green.shade300 : Colors.green.shade700;
    final red = th.isDark ? Colors.red.shade300 : Colors.red.shade700;
    final statusColor =
        latest.aheadBy > 0 ? green : (latest.aheadBy < 0 ? red : teal);
    final statusText = latest.isAhead
        ? '$chaseName ahead of DLS par by ${latest.aheadBy} runs'
        : latest.aheadBy == 0
            ? '$chaseName level with DLS par'
            : '$chaseName behind DLS par by ${-latest.aheadBy} runs';

    final legalBalls = chaseTeamBalls.where((b) => b.isLegalBall).length;
    final currentOversUsed = legalBalls / 6.0;
    final fullTarget = match.target ?? (firstScore.runs + 1);

    return Padding(
      padding: EdgeInsets.only(top: 20.h),
      child: Container(
        decoration: BoxDecoration(
          color: th.cardBg,
          borderRadius: BorderRadius.circular(14.r),
          border: Border.all(color: th.dividerColor),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            InkWell(
              borderRadius: BorderRadius.circular(14.r),
              onTap: () => setState(() => _expanded = !_expanded),
              child: Padding(
                padding: EdgeInsets.fromLTRB(14.w, 12.h, 14.w, 10.h),
                child: Row(
                  children: [
                    Container(
                      padding: EdgeInsets.all(6.w),
                      decoration: BoxDecoration(
                        color:
                            Colors.teal.withValues(alpha: th.isDark ? 0.2 : 0.1),
                        borderRadius: BorderRadius.circular(8.r),
                      ),
                      child: Icon(Icons.cloud_outlined, size: 16.sp, color: teal),
                    ),
                    SizedBox(width: 8.w),
                    Expanded(
                      child: Text(
                        'DLS TARGET & PAR SCORE',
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
                        padding: EdgeInsets.symmetric(
                            horizontal: 6.w, vertical: 2.h),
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
                              style: TextStyle(
                                fontSize: 8.sp,
                                fontWeight: FontWeight.w900,
                                color: Colors.red,
                              ),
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

            // Cricbuzz / CREX 3-Column Target & Par Strip
            Padding(
              padding: EdgeInsets.fromLTRB(14.w, 0, 14.w, 12.h),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding:
                        EdgeInsets.symmetric(horizontal: 10.w, vertical: 10.h),
                    decoration: BoxDecoration(
                      color: th.isDark
                          ? Colors.white.withValues(alpha: 0.04)
                          : Colors.grey.shade50,
                      borderRadius: BorderRadius.circular(10.r),
                      border: Border.all(color: th.dividerColor),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: _buildScoreCell(
                            chaseName.toUpperCase(),
                            '${latest.team2Score}/${latest.wicketsLost}',
                            '${latest.label} ov',
                            th.textPrimary,
                            th,
                          ),
                        ),
                        Container(
                            width: 1, height: 34.h, color: th.dividerColor),
                        Expanded(
                          child: _buildScoreCell(
                            'DLS PAR',
                            '${latest.parScore}',
                            'Res ${latest.resourcesUsed.toStringAsFixed(1)}%',
                            teal,
                            th,
                          ),
                        ),
                        Container(
                            width: 1, height: 34.h, color: th.dividerColor),
                        Expanded(
                          child: _buildScoreCell(
                            'DLS WIN (PAR+1)',
                            '${latest.target}',
                            'Target $fullTarget',
                            AppTheme.primaryOrange,
                            th,
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: 8.h),

                  // Ahead / Behind Banner
                  Container(
                    width: double.infinity,
                    padding:
                        EdgeInsets.symmetric(horizontal: 10.w, vertical: 7.h),
                    decoration: BoxDecoration(
                      color:
                          statusColor.withValues(alpha: th.isDark ? 0.14 : 0.08),
                      borderRadius: BorderRadius.circular(8.r),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          latest.aheadBy > 0
                              ? Icons.arrow_drop_up
                              : (latest.aheadBy < 0
                                  ? Icons.arrow_drop_down
                                  : Icons.remove),
                          size: 18.sp,
                          color: statusColor,
                        ),
                        SizedBox(width: 4.w),
                        Expanded(
                          child: Text(
                            statusText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.sp,
                              fontWeight: FontWeight.w800,
                              color: statusColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: 10.h),

                  // Cricbuzz/CREX Par Score by Wickets strip
                  Text(
                    'PAR SCORE AT ${latest.label} OV BY WICKETS',
                    style: TextStyle(
                      fontSize: 9.sp,
                      fontWeight: FontWeight.w800,
                      color: th.textSecondary,
                      letterSpacing: 0.5,
                    ),
                  ),
                  SizedBox(height: 6.h),
                  SizedBox(
                    height: 42.h,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: 10,
                      separatorBuilder: (_, _) => SizedBox(width: 6.w),
                      itemBuilder: (context, w) {
                        final parW = _parForWickets(
                          team1Score: firstScore.runs,
                          matchOvers: matchOvers,
                          team1OversPlayed: firstScore.legalBalls / 6.0,
                          team1WicketsLost: firstScore.wickets,
                          oversUsed: currentOversUsed,
                          wicketsLost: w,
                        );
                        final isCurrent = w == latest.wicketsLost;
                        return Container(
                          width: 46.w,
                          decoration: BoxDecoration(
                            color: isCurrent
                                ? Colors.teal.withValues(
                                    alpha: th.isDark ? 0.25 : 0.14)
                                : (th.isDark
                                    ? Colors.white.withValues(alpha: 0.04)
                                    : Colors.grey.shade100),
                            borderRadius: BorderRadius.circular(8.r),
                            border: Border.all(
                              color: isCurrent ? teal : th.dividerColor,
                              width: isCurrent ? 1.4 : 1,
                            ),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                '${w}W',
                                style: TextStyle(
                                  fontSize: 9.sp,
                                  fontWeight: FontWeight.w700,
                                  color: isCurrent ? teal : th.textSecondary,
                                ),
                              ),
                              Text(
                                '$parW',
                                style: TextStyle(
                                  fontSize: 12.sp,
                                  fontWeight: FontWeight.w900,
                                  color: isCurrent ? teal : th.textPrimary,
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                  SizedBox(height: 8.h),

                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      GestureDetector(
                        onTap: () => setState(() => _expanded = !_expanded),
                        child: Text(
                          _expanded
                              ? 'Hide ball-by-ball table'
                              : 'Ball-by-ball par table (${equations.length} balls)',
                          style: TextStyle(
                            fontSize: 11.sp,
                            fontWeight: FontWeight.w700,
                            color: teal,
                          ),
                        ),
                      ),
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
                              style: TextStyle(
                                fontSize: 10.sp,
                                fontWeight: FontWeight.w700,
                                color: teal,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (_showHelp) ...[
                    SizedBox(height: 8.h),
                    Container(
                      width: double.infinity,
                      padding: EdgeInsets.all(10.w),
                      decoration: BoxDecoration(
                        color: th.isDark
                            ? Colors.white.withValues(alpha: 0.04)
                            : Colors.grey.shade50,
                        borderRadius: BorderRadius.circular(8.r),
                        border: Border.all(color: th.dividerColor),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'DLS gives each team resources (overs left + wickets left). The par score is the score needed to tie right now.',
                            style: TextStyle(
                                fontSize: 10.sp,
                                color: th.textPrimary,
                                height: 1.3),
                          ),
                          SizedBox(height: 4.h),
                          Text(
                            'Math: Par = Team 1 score × Team 2 resources used ÷ Team 1 resources',
                            style: TextStyle(
                                fontSize: 10.sp,
                                color: th.textSecondary,
                                fontStyle: FontStyle.italic,
                                height: 1.3),
                          ),
                          SizedBox(height: 4.h),
                          Text(
                            'This ball: ${latest.equation}',
                            style: TextStyle(
                                fontSize: 10.sp,
                                color: th.textPrimary,
                                fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),

            // Expanded Cricbuzz/CREX style Ball-by-Ball Par Table
            if (_expanded) ...[
              Container(
                padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 6.h),
                decoration: BoxDecoration(
                  color: th.isDark
                      ? Colors.white.withValues(alpha: 0.05)
                      : Colors.grey.shade100,
                  border: Border(
                    top: BorderSide(color: th.dividerColor),
                    bottom: BorderSide(color: th.dividerColor),
                  ),
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: 38.w,
                      child: Text('OV', style: _tableHeaderStyle(th)),
                    ),
                    SizedBox(
                      width: 36.w,
                      child: Center(
                          child: Text('BALL', style: _tableHeaderStyle(th))),
                    ),
                    Expanded(
                      child: Text('SCORE', style: _tableHeaderStyle(th)),
                    ),
                    SizedBox(
                      width: 48.w,
                      child:
                          Text('PAR', textAlign: TextAlign.right, style: _tableHeaderStyle(th)),
                    ),
                    SizedBox(
                      width: 54.w,
                      child:
                          Text('DIFF', textAlign: TextAlign.right, style: _tableHeaderStyle(th)),
                    ),
                  ],
                ),
              ),
              ...equations.reversed
                  .map((eq) => _buildTableRow(eq, th, teal, green, red)),
            ],
            Padding(
              padding: EdgeInsets.fromLTRB(14.w, 6.h, 14.w, 10.h),
              child: Text(
                'DLS Win = Par + 1 • ICC DLS Standard Edition',
                style: TextStyle(
                  fontSize: 9.sp,
                  color: th.textSecondary,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  TextStyle _tableHeaderStyle(ThemeHelper th) => TextStyle(
        fontSize: 9.sp,
        fontWeight: FontWeight.w800,
        color: th.textSecondary,
        letterSpacing: 0.5,
      );

  Widget _buildScoreCell(
    String label,
    String value,
    String sub,
    Color valueColor,
    ThemeHelper th,
  ) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 9.sp,
            fontWeight: FontWeight.w800,
            color: th.textSecondary,
            letterSpacing: 0.4,
          ),
        ),
        SizedBox(height: 2.h),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            style: TextStyle(
              fontSize: 18.sp,
              fontWeight: FontWeight.w900,
              color: valueColor,
            ),
          ),
        ),
        Text(
          sub,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 9.sp,
            fontWeight: FontWeight.w600,
            color: th.textSecondary,
          ),
        ),
      ],
    );
  }

  Widget _buildTableRow(
    DlsBallEquation eq,
    ThemeHelper th,
    Color teal,
    Color green,
    Color red,
  ) {
    final isWicket = eq.result == 'W';
    final resultColor = isWicket
        ? Colors.red
        : (eq.result == '6'
            ? Colors.deepOrange
            : (eq.result == '4' ? Colors.blue : th.textSecondary));
    final diffColor = eq.aheadBy > 0 ? green : (eq.aheadBy < 0 ? red : teal);
    final diffText =
        eq.aheadBy > 0 ? '+${eq.aheadBy}' : '${eq.aheadBy}';

    return Container(
      padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 7.h),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: th.dividerColor)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 38.w,
            child: Text(
              eq.label,
              style: TextStyle(
                fontSize: 11.sp,
                fontWeight: FontWeight.w700,
                color: th.textSecondary,
              ),
            ),
          ),
          SizedBox(
            width: 36.w,
            child: Center(
              child: eq.result.isNotEmpty
                  ? Container(
                      constraints: BoxConstraints(minWidth: 22.w),
                      padding:
                          EdgeInsets.symmetric(horizontal: 5.w, vertical: 2.h),
                      decoration: BoxDecoration(
                        color: resultColor.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(4.r),
                      ),
                      child: Text(
                        eq.result,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 10.sp,
                          fontWeight: FontWeight.w800,
                          color: resultColor,
                        ),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ),
          Expanded(
            child: Text(
              '${eq.team2Score}/${eq.wicketsLost}',
              style: TextStyle(
                fontSize: 12.sp,
                fontWeight: FontWeight.w700,
                color: th.textPrimary,
              ),
            ),
          ),
          SizedBox(
            width: 48.w,
            child: Text(
              '${eq.parScore}',
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 12.sp,
                fontWeight: FontWeight.w900,
                color: teal,
              ),
            ),
          ),
          SizedBox(
            width: 54.w,
            child: Align(
              alignment: Alignment.centerRight,
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: 6.w, vertical: 2.h),
                decoration: BoxDecoration(
                  color: diffColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(4.r),
                ),
                child: Text(
                  diffText,
                  style: TextStyle(
                    fontSize: 10.sp,
                    fontWeight: FontWeight.w800,
                    color: diffColor,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
