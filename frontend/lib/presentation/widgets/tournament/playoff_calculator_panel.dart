import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/models/team_model.dart';
import '../../../data/services/playoff_calculator_engine.dart';

/// Cricbuzz / ICC / CricHeroes style interactive playoff & NRR calculator.
class PlayoffCalculatorPanel extends StatelessWidget {
  final List<TeamPoints> simulatedStandings;
  final List<TournamentFixture> remainingFixtures;
  final Map<String, String> simulatedOutcomes;
  final String selectedTeamId;
  final int qualificationCutoff;
  final int oversPerMatch;
  final bool chaseMode;
  final double marginSliderValue;
  final ValueChanged<String> onSelectTeam;
  final void Function(String fixtureId, String? choice) onSelectOutcome;
  final ValueChanged<bool> onChaseModeChanged;
  final ValueChanged<double> onMarginSliderChanged;
  final VoidCallback onResetSimulations;

  const PlayoffCalculatorPanel({
    super.key,
    required this.simulatedStandings,
    required this.remainingFixtures,
    required this.simulatedOutcomes,
    required this.selectedTeamId,
    required this.qualificationCutoff,
    required this.oversPerMatch,
    required this.chaseMode,
    required this.marginSliderValue,
    required this.onSelectTeam,
    required this.onSelectOutcome,
    required this.onChaseModeChanged,
    required this.onMarginSliderChanged,
    required this.onResetSimulations,
  });

  Color _verdictColor(QualificationVerdict verdict) {
    switch (verdict) {
      case QualificationVerdict.clinched:
        return const Color(0xFF10B981);
      case QualificationVerdict.inControl:
        return const Color(0xFF0EA5E9);
      case QualificationVerdict.needsHelp:
        return const Color(0xFFF59E0B);
      case QualificationVerdict.eliminated:
        return const Color(0xFFEF4444);
    }
  }

  IconData _verdictIcon(QualificationVerdict verdict) {
    switch (verdict) {
      case QualificationVerdict.clinched:
        return Icons.verified_rounded;
      case QualificationVerdict.inControl:
        return Icons.trending_up_rounded;
      case QualificationVerdict.needsHelp:
        return Icons.bolt_rounded;
      case QualificationVerdict.eliminated:
        return Icons.cancel_outlined;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (simulatedStandings.isEmpty) return const SizedBox.shrink();

    final th = ThemeHelper.of(context);
    final safeOvers = oversPerMatch > 0 ? oversPerMatch : 20;
    final referenceScore = (safeOvers * 8).clamp(16, 400);

    final analysis = PlayoffCalculatorEngine.analyzeTeam(
      currentStandings: simulatedStandings,
      remainingFixtures: remainingFixtures,
      simulatedOutcomes: simulatedOutcomes,
      targetTeamId: selectedTeamId,
      qualificationCutoff: qualificationCutoff,
      oversPerMatch: safeOvers,
      referenceFirstInningsScore: referenceScore,
    );

    final selectedTeam = simulatedStandings.firstWhere(
      (t) => t.teamId == analysis.teamId,
      orElse: () => simulatedStandings.first,
    );

    final fullBalls = safeOvers * 6;
    final winMarginRuns = marginSliderValue.round().clamp(1, referenceScore);
    final minChaseBalls = math.max(1, (fullBalls * 0.25).round());
    final chaseBalls = chaseMode
        ? marginSliderValue.round().clamp(minChaseBalls, fullBalls)
        : (fullBalls * 0.75).round().clamp(minChaseBalls, fullBalls);

    final projectedNrr = PlayoffCalculatorEngine.projectMatchNRR(
      team: selectedTeam,
      oversPerMatch: safeOvers,
      firstInningsScore: referenceScore,
      winByRuns: chaseMode ? null : winMarginRuns,
      chaseBalls: chaseMode ? chaseBalls : null,
    );

    final vColor = _verdictColor(analysis.verdict);
    final curNrrStr =
        '${selectedTeam.nrr >= 0 ? '+' : ''}${selectedTeam.nrr.toStringAsFixed(3)}';
    final projNrrStr =
        '${projectedNrr >= 0 ? '+' : ''}${projectedNrr.toStringAsFixed(3)}';

    final runsReqText = analysis.minRunsMarginToPassBenchmark != null
        ? '+${analysis.minRunsMarginToPassBenchmark} runs'
        : 'Not in 1 game';
    final chaseReqText = analysis.maxChaseBallsToPassBenchmark != null
        ? '${PlayoffAnalysis.formatBallsAsOvers(analysis.maxChaseBallsToPassBenchmark!)} ov'
        : 'Not in 1 game';

    return Container(
      margin: EdgeInsets.only(top: 10.h),
      padding: EdgeInsets.all(14.w),
      decoration: BoxDecoration(
        color: th.cardBg,
        borderRadius: BorderRadius.circular(18.r),
        border: Border.all(
          color: AppTheme.primaryOrange.withValues(alpha: 0.28),
        ),
        boxShadow: [
          BoxShadow(
            color: th.isDark
                ? Colors.black.withValues(alpha: 0.25)
                : AppTheme.primaryOrange.withValues(alpha: 0.06),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            children: [
              Container(
                padding: EdgeInsets.all(6.w),
                decoration: BoxDecoration(
                  color: AppTheme.primaryOrange.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(9.r),
                ),
                child: Icon(
                  Icons.calculate_rounded,
                  size: 16.sp,
                  color: AppTheme.primaryOrange,
                ),
              ),
              SizedBox(width: 8.w),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Playoff Qualification Calculator',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5.sp,
                        fontWeight: FontWeight.w800,
                        color: th.textPrimary,
                      ),
                    ),
                    Text(
                      'ICC / CricHeroes Rule • Points → NRR (All-Out = full $safeOvers Ov) → Wins',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 9.sp,
                        fontWeight: FontWeight.w600,
                        color: th.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              if (simulatedOutcomes.isNotEmpty)
                TextButton(
                  onPressed: onResetSimulations,
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    foregroundColor: AppTheme.primaryOrange,
                    padding: EdgeInsets.symmetric(horizontal: 8.w),
                  ),
                  child: Text(
                    'Reset',
                    style: TextStyle(fontSize: 11.sp, fontWeight: FontWeight.w800),
                  ),
                ),
            ],
          ),

          SizedBox(height: 10.h),

          // Team Selector Chips
          Text(
            'Check Qualification Path For',
            style: TextStyle(
              fontSize: 10.5.sp,
              fontWeight: FontWeight.w700,
              color: th.textSecondary,
            ),
          ),
          SizedBox(height: 6.h),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: simulatedStandings.map((team) {
                final isSelected = team.teamId == analysis.teamId;
                return Padding(
                  padding: EdgeInsets.only(right: 6.w),
                  child: ChoiceChip(
                    label: Text(
                      team.teamName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    selected: isSelected,
                    onSelected: (_) => onSelectTeam(team.teamId),
                    labelStyle: TextStyle(
                      fontSize: 11.sp,
                      fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                      color: isSelected ? Colors.white : th.textPrimary,
                    ),
                    selectedColor: AppTheme.primaryOrange,
                    backgroundColor: th.containerColor,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    visualDensity: VisualDensity.compact,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(100.r),
                      side: BorderSide(
                        color: isSelected ? AppTheme.primaryOrange : th.borderColor,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),

          SizedBox(height: 10.h),

          // Exact Qualification Outlook Card
          Container(
            width: double.infinity,
            padding: EdgeInsets.all(11.w),
            decoration: BoxDecoration(
              color: vColor.withValues(alpha: th.isDark ? 0.14 : 0.08),
              borderRadius: BorderRadius.circular(14.r),
              border: Border.all(color: vColor.withValues(alpha: 0.30)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(_verdictIcon(analysis.verdict), size: 16.sp, color: vColor),
                    SizedBox(width: 6.w),
                    Expanded(
                      child: Text(
                        analysis.headline,
                        style: TextStyle(
                          fontSize: 12.sp,
                          fontWeight: FontWeight.w800,
                          color: vColor,
                        ),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: 4.h),
                Text(
                  analysis.detail,
                  style: TextStyle(
                    fontSize: 10.5.sp,
                    color: th.textPrimary,
                    height: 1.3,
                  ),
                ),
                SizedBox(height: 8.h),
                Wrap(
                  spacing: 6.w,
                  runSpacing: 5.h,
                  children: [
                    _buildMiniStat(th, 'Pos #${analysis.currentPosition}'),
                    _buildMiniStat(th, '${analysis.remainingMatches} Left'),
                    _buildMiniStat(th, 'Max ${analysis.maxPoints} Pts'),
                    _buildMiniStat(
                      th,
                      'NRR Paths: ${analysis.cleanQualifyScenarios + analysis.nrrTieScenarios}/${analysis.totalScenarios}',
                    ),
                  ],
                ),
              ],
            ),
          ),

          // NRR Target to Overtake Cutoff Benchmark + Slider
          SizedBox(height: 10.h),
          Container(
            padding: EdgeInsets.all(11.w),
            decoration: BoxDecoration(
              color: th.containerColor,
              borderRadius: BorderRadius.circular(14.r),
              border: Border.all(color: th.borderColor),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'ICC NRR Calculator ($safeOvers Ov • $referenceScore Par)',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5.sp,
                          fontWeight: FontWeight.w800,
                          color: th.textPrimary,
                        ),
                      ),
                    ),
                    SizedBox(width: 6.w),
                    Flexible(
                      child: Text(
                        '$curNrrStr → $projNrrStr',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.sp,
                          fontWeight: FontWeight.w900,
                          color: projectedNrr >= selectedTeam.nrr
                              ? const Color(0xFF10B981)
                              : const Color(0xFFEF4444),
                        ),
                      ),
                    ),
                  ],
                ),
                if (analysis.benchmarkTeamName != null) ...[
                  SizedBox(height: 6.h),
                  Container(
                    width: double.infinity,
                    padding: EdgeInsets.symmetric(horizontal: 9.w, vertical: 7.h),
                    decoration: BoxDecoration(
                      color: th.cardBg,
                      borderRadius: BorderRadius.circular(10.r),
                      border: Border.all(color: th.borderColor),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'To surpass #${analysis.benchmarkRank} ${analysis.benchmarkTeamName} (${analysis.benchmarkNrr! >= 0 ? '+' : ''}${analysis.benchmarkNrr!.toStringAsFixed(3)}):',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10.sp,
                            fontWeight: FontWeight.w700,
                            color: th.textSecondary,
                          ),
                        ),
                        SizedBox(height: 5.h),
                        Wrap(
                          spacing: 6.w,
                          runSpacing: 5.h,
                          children: [
                            _buildTargetBadge(
                              'Bat 1st ($referenceScore)',
                              runsReqText,
                              const Color(0xFFF59E0B),
                            ),
                            _buildTargetBadge(
                              'Chase ($referenceScore)',
                              chaseReqText,
                              const Color(0xFF06B6D4),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
                SizedBox(height: 8.h),
                Wrap(
                  spacing: 6.w,
                  runSpacing: 6.h,
                  children: [
                    _buildModeChip(
                      th,
                      label: 'Defend $referenceScore (Win by Runs)',
                      selected: !chaseMode,
                      onTap: () => onChaseModeChanged(false),
                    ),
                    _buildModeChip(
                      th,
                      label: 'Chase $referenceScore (In Overs)',
                      selected: chaseMode,
                      onTap: () => onChaseModeChanged(true),
                    ),
                  ],
                ),
                SizedBox(height: 4.h),
                Row(
                  children: [
                    Expanded(
                      child: SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          trackHeight: 3.5,
                          thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                          overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
                          activeTrackColor: AppTheme.primaryOrange,
                          thumbColor: AppTheme.primaryOrange,
                        ),
                        child: Slider(
                          value: chaseMode
                              ? chaseBalls.toDouble()
                              : winMarginRuns.toDouble(),
                          min: chaseMode ? minChaseBalls.toDouble() : 1,
                          max: chaseMode
                              ? fullBalls.toDouble()
                              : math.min(100, referenceScore).toDouble(),
                          divisions: chaseMode
                              ? math.max(1, fullBalls - minChaseBalls)
                              : math.max(1, math.min(100, referenceScore) - 1),
                          onChanged: onMarginSliderChanged,
                        ),
                      ),
                    ),
                    SizedBox(width: 6.w),
                    Container(
                      padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 4.h),
                      decoration: BoxDecoration(
                        color: AppTheme.primaryOrange.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(8.r),
                      ),
                      child: Text(
                        chaseMode
                            ? '${PlayoffAnalysis.formatBallsAsOvers(chaseBalls)} ov'
                            : '+$winMarginRuns runs',
                        style: TextStyle(
                          fontSize: 10.5.sp,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.primaryOrange,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // What-If Fixture Outcomes Predictor
          if (remainingFixtures.isNotEmpty) ...[
            SizedBox(height: 12.h),
            Text(
              'What-If Match Predictor (${remainingFixtures.length} remaining • +2 Win / +1 Tie or NR)',
              style: TextStyle(
                fontSize: 11.sp,
                fontWeight: FontWeight.w800,
                color: th.textPrimary,
              ),
            ),
            SizedBox(height: 6.h),
            ...remainingFixtures.take(10).map((f) {
              final chosen = simulatedOutcomes[f.id];
              return Container(
                margin: EdgeInsets.only(bottom: 7.h),
                padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 8.h),
                decoration: BoxDecoration(
                  color: th.containerColor,
                  borderRadius: BorderRadius.circular(12.r),
                  border: Border.all(
                    color: chosen != null
                        ? AppTheme.primaryOrange.withValues(alpha: 0.35)
                        : th.borderColor,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      f.round.isNotEmpty ? f.round : 'League Match',
                      style: TextStyle(
                        fontSize: 9.5.sp,
                        fontWeight: FontWeight.w700,
                        color: th.textSecondary,
                      ),
                    ),
                    SizedBox(height: 6.h),
                    Row(
                      children: [
                        Expanded(
                          child: _buildOutcomeButton(
                            th,
                            label: f.team1Name,
                            selected: chosen == f.team1Id,
                            onTap: () => onSelectOutcome(
                              f.id,
                              chosen == f.team1Id ? null : f.team1Id,
                            ),
                          ),
                        ),
                        SizedBox(width: 5.w),
                        _buildOutcomeButton(
                          th,
                          label: 'Tie/NR',
                          selected: chosen == PlayoffCalculatorEngine.noResultChoice,
                          onTap: () => onSelectOutcome(
                            f.id,
                            chosen == PlayoffCalculatorEngine.noResultChoice
                                ? null
                                : PlayoffCalculatorEngine.noResultChoice,
                          ),
                        ),
                        SizedBox(width: 5.w),
                        Expanded(
                          child: _buildOutcomeButton(
                            th,
                            label: f.team2Name,
                            selected: chosen == f.team2Id,
                            onTap: () => onSelectOutcome(
                              f.id,
                              chosen == f.team2Id ? null : f.team2Id,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            }),
          ] else ...[
            SizedBox(height: 8.h),
            Text(
              'No pending league matches remaining — use the ICC NRR calculator above to evaluate margins.',
              style: TextStyle(
                fontSize: 10.5.sp,
                color: th.textSecondary,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTargetBadge(String label, String value, Color accent) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 4.h),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8.r),
        border: Border.all(color: accent.withValues(alpha: 0.3)),
      ),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: '$label: ',
              style: TextStyle(
                fontSize: 9.5.sp,
                fontWeight: FontWeight.w600,
                color: accent,
              ),
            ),
            TextSpan(
              text: value,
              style: TextStyle(
                fontSize: 10.sp,
                fontWeight: FontWeight.w900,
                color: accent,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMiniStat(ThemeHelper th, String label) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 3.h),
      decoration: BoxDecoration(
        color: th.cardBg,
        borderRadius: BorderRadius.circular(100.r),
        border: Border.all(color: th.borderColor),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 9.5.sp,
          fontWeight: FontWeight.w700,
          color: th.textPrimary,
        ),
      ),
    );
  }

  Widget _buildModeChip(
    ThemeHelper th, {
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(100.r),
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 4.5.h),
        decoration: BoxDecoration(
          color: selected ? AppTheme.primaryOrange : th.cardBg,
          borderRadius: BorderRadius.circular(100.r),
          border: Border.all(
            color: selected ? AppTheme.primaryOrange : th.borderColor,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 10.sp,
            fontWeight: FontWeight.w700,
            color: selected ? Colors.white : th.textPrimary,
          ),
        ),
      ),
    );
  }

  Widget _buildOutcomeButton(
    ThemeHelper th, {
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8.r),
        child: Ink(
          padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 6.h),
          decoration: BoxDecoration(
            color: selected ? AppTheme.primaryOrange : th.cardBg,
            borderRadius: BorderRadius.circular(8.r),
            border: Border.all(
              color: selected ? AppTheme.primaryOrange : th.borderColor,
            ),
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 10.5.sp,
              fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
              color: selected ? Colors.white : th.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}
