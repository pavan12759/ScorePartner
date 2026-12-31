import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/models/team_model.dart';
import '../../../data/services/playoff_calculator_engine.dart';
import '../team_logo_widget.dart';
import 'playoff_calculator_panel.dart';
import 'tournament_points_table_export.dart';

/// Uniform, scannable tournament points table with interactive Playoff Calculator.
class TournamentPointsTable extends StatefulWidget {
  final List<TeamPoints> pointsData;
  final Map<String, TeamModel> teamsMap;
  final List<String> availableGroups;
  final String selectedGroupFilter;
  final int qualificationCutoff;
  final String? expandedTeamId;
  final ValueChanged<String> onGroupSelected;
  final ValueChanged<String> onToggleTeamExpand;
  final ValueChanged<TeamModel> onOpenTeamProfile;
  final List<String> Function(String teamId) recentFormForTeam;
  final List<TournamentFixture> fixtures;
  final int oversPerMatch;
  final String tournamentName;
  final String tournamentLocation;
  final String tournamentId;

  const TournamentPointsTable({
    super.key,
    required this.pointsData,
    required this.teamsMap,
    required this.availableGroups,
    required this.selectedGroupFilter,
    required this.qualificationCutoff,
    required this.expandedTeamId,
    required this.onGroupSelected,
    required this.onToggleTeamExpand,
    required this.onOpenTeamProfile,
    required this.recentFormForTeam,
    this.fixtures = const [],
    this.oversPerMatch = 20,
    this.tournamentName = '',
    this.tournamentLocation = '',
    this.tournamentId = '',
  });

  @override
  State<TournamentPointsTable> createState() => _TournamentPointsTableState();
}

class _TournamentPointsTableState extends State<TournamentPointsTable> {
  bool _showCalculator = false;
  String? _selectedCalcTeamId;
  final Map<String, String> _simulatedOutcomes = {};
  bool _chaseMode = false;
  double _marginSlider = 20;

  @override
  void initState() {
    super.initState();
    _ensureSelectedTeam();
  }

  @override
  void didUpdateWidget(covariant TournamentPointsTable oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedGroupFilter != widget.selectedGroupFilter) {
      _simulatedOutcomes.clear();
    }
    _ensureSelectedTeam();
  }

  void _ensureSelectedTeam() {
    if (widget.pointsData.isEmpty) {
      _selectedCalcTeamId = null;
      return;
    }
    final validIds = widget.pointsData.map((p) => p.teamId).toSet();
    if (_selectedCalcTeamId != null && validIds.contains(_selectedCalcTeamId)) {
      return;
    }
    final defaultIdx = widget.qualificationCutoff < widget.pointsData.length
        ? widget.qualificationCutoff
        : 0;
    _selectedCalcTeamId = widget.pointsData[defaultIdx].teamId;
  }

  void _toggleChaseMode(bool chase) {
    final safeOvers = widget.oversPerMatch > 0 ? widget.oversPerMatch : 20;
    setState(() {
      _chaseMode = chase;
      _marginSlider = chase ? (safeOvers * 6 * 0.75) : 20;
    });
  }

  @override
  Widget build(BuildContext context) {
    final th = ThemeHelper.of(context);
    final isDark = th.isDark;
    final visibleTeamIds = widget.pointsData.map((p) => p.teamId).toSet();
    final remainingFixtures = PlayoffCalculatorEngine.remainingLeagueFixtures(
      widget.fixtures,
      allowedTeamIds: visibleTeamIds,
    );
    final validRemainingIds = remainingFixtures.map((f) => f.id).toSet();
    _simulatedOutcomes.removeWhere((fid, _) => !validRemainingIds.contains(fid));

    final hasSimulation = _simulatedOutcomes.isNotEmpty;
    final displayedStandings = hasSimulation
        ? PlayoffCalculatorEngine.simulateStandings(
            baseStandings: widget.pointsData,
            remainingFixtures: remainingFixtures,
            simulatedOutcomes: _simulatedOutcomes,
          )
        : widget.pointsData;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(14.w, 12.h, 14.w, 30.h),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Qualification Zone Banner
          Container(
            padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 9.h),
            decoration: BoxDecoration(
              color: const Color(0xFF10B981).withValues(alpha: isDark ? 0.14 : 0.08),
              borderRadius: BorderRadius.circular(12.r),
              border: Border.all(
                color: const Color(0xFF10B981).withValues(alpha: 0.28),
              ),
            ),
            child: Row(
              children: [
                Container(
                  padding: EdgeInsets.all(5.w),
                  decoration: BoxDecoration(
                    color: const Color(0xFF10B981).withValues(alpha: 0.18),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.emoji_events_rounded,
                    size: 14.sp,
                    color: const Color(0xFF10B981),
                  ),
                ),
                SizedBox(width: 8.w),
                Expanded(
                  child: Text(
                    'Qualification Zone: Top ${widget.qualificationCutoff} teams advance to playoffs',
                    style: TextStyle(
                      fontSize: 11.5.sp,
                      color: isDark ? const Color(0xFF6EE7B7) : const Color(0xFF047857),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // 2. Group Switcher Pills
          if (widget.availableGroups.length > 1) ...[
            SizedBox(height: 10.h),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: widget.availableGroups.map((group) {
                  final isSelected = widget.selectedGroupFilter == group;
                  return Padding(
                    padding: EdgeInsets.only(right: 8.w),
                    child: ChoiceChip(
                      label: Text(group),
                      selected: isSelected,
                      onSelected: (selected) {
                        if (selected) widget.onGroupSelected(group);
                      },
                      labelStyle: TextStyle(
                        fontSize: 12.sp,
                        fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                        color: isSelected ? Colors.white : th.textPrimary,
                      ),
                      selectedColor: AppTheme.primaryOrange,
                      backgroundColor: th.cardBg,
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
          ],

          // Download & Share Official Standings (always uses latest non-simulated data)
          if (widget.pointsData.isNotEmpty) ...[
            SizedBox(height: 10.h),
            Align(
              alignment: Alignment.centerRight,
              child: Wrap(
                spacing: 8.w,
                runSpacing: 6.h,
                children: [
                  OutlinedButton.icon(
                    onPressed: () => showTournamentPointsTableExportSheet(
                      context,
                      pointsData: widget.pointsData,
                      teamsMap: widget.teamsMap,
                      tournamentName: widget.tournamentName,
                      tournamentLocation: widget.tournamentLocation,
                      tournamentId: widget.tournamentId,
                      groupLabel: widget.selectedGroupFilter,
                      qualificationCutoff: widget.qualificationCutoff,
                    ),
                    icon: Icon(Icons.download_rounded, size: 15.sp),
                    label: Text(
                      'Download',
                      style: TextStyle(
                        fontSize: 11.5.sp,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppTheme.primaryOrange,
                      side: BorderSide(
                        color: AppTheme.primaryOrange.withValues(alpha: 0.55),
                      ),
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.symmetric(
                        horizontal: 10.w,
                        vertical: 6.h,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(100.r),
                      ),
                    ),
                  ),
                  ElevatedButton.icon(
                    onPressed: () => showTournamentPointsTableExportSheet(
                      context,
                      pointsData: widget.pointsData,
                      teamsMap: widget.teamsMap,
                      tournamentName: widget.tournamentName,
                      tournamentLocation: widget.tournamentLocation,
                      tournamentId: widget.tournamentId,
                      groupLabel: widget.selectedGroupFilter,
                      qualificationCutoff: widget.qualificationCutoff,
                    ),
                    icon: Icon(Icons.share_rounded, size: 15.sp),
                    label: Text(
                      'Share',
                      style: TextStyle(
                        fontSize: 11.5.sp,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primaryOrange,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.symmetric(
                        horizontal: 10.w,
                        vertical: 6.h,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(100.r),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          SizedBox(height: 12.h),

          // 3. Points Table Card
          LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 345;
              final posW = compact ? 22.w : 26.w;
              final statW = compact ? 18.w : 21.w;
              final nrrW = compact ? 38.w : 44.w;
              final ptsW = compact ? 28.w : 32.w;

              return Container(
                decoration: BoxDecoration(
                  color: th.cardBg,
                  borderRadius: BorderRadius.circular(18.r),
                  border: Border.all(color: th.borderColor),
                  boxShadow: [
                    BoxShadow(
                      color: isDark
                          ? Colors.black.withValues(alpha: 0.28)
                          : Colors.black.withValues(alpha: 0.04),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(18.r),
                  child: Column(
                    children: [
                      // Gradient Header Strip
                      Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: 10.w,
                          vertical: 10.h,
                        ),
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            colors: [Color(0xFFFF7A1A), Color(0xFFFF4D00)],
                            begin: Alignment.centerLeft,
                            end: Alignment.centerRight,
                          ),
                        ),
                        child: Row(
                          children: [
                            SizedBox(
                              width: posW,
                              child: Text(
                                '#',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w900,
                                  fontSize: 10.5.sp,
                                ),
                              ),
                            ),
                            SizedBox(width: 6.w),
                            Expanded(
                              child: Text(
                                hasSimulation ? 'TEAM (SIM)' : 'TEAM',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w900,
                                  fontSize: 10.5.sp,
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ),
                            _buildHeaderCell('P', statW),
                            _buildHeaderCell('W', statW),
                            _buildHeaderCell('L', statW),
                            _buildHeaderCell('NR', statW),
                            _buildHeaderCell('NRR', nrrW),
                            _buildHeaderCell('PTS', ptsW),
                          ],
                        ),
                      ),

                      // Rows
                      if (displayedStandings.isEmpty)
                        Padding(
                          padding: EdgeInsets.all(28.w),
                          child: Text(
                            'No standings data available yet',
                            style: TextStyle(color: th.textSecondary),
                          ),
                        )
                      else
                        ...displayedStandings.asMap().entries.map((entry) {
                          final idx = entry.key;
                          final p = entry.value;
                          final isQualified = idx < widget.qualificationCutoff;
                          final team = widget.teamsMap[p.teamId];
                          final isExpanded = widget.expandedTeamId == p.teamId;

                          return _buildRow(
                            context,
                            idx: idx,
                            p: p,
                            team: team,
                            isQualified: isQualified,
                            isExpanded: isExpanded,
                            th: th,
                            posW: posW,
                            statW: statW,
                            nrrW: nrrW,
                            ptsW: ptsW,
                          );
                        }),
                    ],
                  ),
                ),
              );
            },
          ),

          // 4. Playoff Calculator at the bottom right after Points Table
          if (widget.pointsData.isNotEmpty) ...[
            SizedBox(height: 14.h),
            SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8.w,
                runSpacing: 6.h,
                children: [
                  Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: () => setState(() => _showCalculator = !_showCalculator),
                      borderRadius: BorderRadius.circular(100.r),
                      child: Ink(
                        padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 7.h),
                        decoration: BoxDecoration(
                          gradient: _showCalculator
                              ? const LinearGradient(
                                  colors: [Color(0xFFFF7A1A), Color(0xFFFF4D00)],
                                )
                              : null,
                          color: _showCalculator ? null : th.cardBg,
                          borderRadius: BorderRadius.circular(100.r),
                          border: Border.all(
                            color: _showCalculator
                                ? AppTheme.primaryOrange
                                : AppTheme.primaryOrange.withValues(alpha: 0.45),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.calculate_rounded,
                              size: 15.sp,
                              color: _showCalculator ? Colors.white : AppTheme.primaryOrange,
                            ),
                            SizedBox(width: 6.w),
                            Flexible(
                              child: Text(
                                'Playoff Calculator',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11.5.sp,
                                  fontWeight: FontWeight.w800,
                                  color: _showCalculator ? Colors.white : th.textPrimary,
                                ),
                              ),
                            ),
                            if (remainingFixtures.isNotEmpty) ...[
                              SizedBox(width: 6.w),
                              Container(
                                padding: EdgeInsets.symmetric(horizontal: 6.w, vertical: 1.5.h),
                                decoration: BoxDecoration(
                                  color: _showCalculator
                                      ? Colors.white.withValues(alpha: 0.22)
                                      : AppTheme.primaryOrange.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(100.r),
                                ),
                                child: Text(
                                  '${remainingFixtures.length} left',
                                  style: TextStyle(
                                    fontSize: 9.5.sp,
                                    fontWeight: FontWeight.w800,
                                    color: _showCalculator
                                        ? Colors.white
                                        : AppTheme.primaryOrange,
                                  ),
                                ),
                              ),
                            ],
                            SizedBox(width: 4.w),
                            Icon(
                              _showCalculator
                                  ? Icons.keyboard_arrow_up_rounded
                                  : Icons.keyboard_arrow_down_rounded,
                              size: 16.sp,
                              color: _showCalculator ? Colors.white : AppTheme.primaryOrange,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (hasSimulation)
                    Container(
                      padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 4.h),
                      decoration: BoxDecoration(
                        color: AppTheme.primaryOrange.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(100.r),
                      ),
                      child: Text(
                        'SIMULATED',
                        style: TextStyle(
                          fontSize: 9.sp,
                          fontWeight: FontWeight.w900,
                          color: AppTheme.primaryOrange,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (_showCalculator)
              PlayoffCalculatorPanel(
                simulatedStandings: displayedStandings,
                remainingFixtures: remainingFixtures,
                simulatedOutcomes: _simulatedOutcomes,
                selectedTeamId:
                    _selectedCalcTeamId ?? widget.pointsData.first.teamId,
                qualificationCutoff: widget.qualificationCutoff,
                oversPerMatch: widget.oversPerMatch,
                chaseMode: _chaseMode,
                marginSliderValue: _marginSlider,
                onSelectTeam: (id) => setState(() => _selectedCalcTeamId = id),
                onSelectOutcome: (fid, choice) {
                  setState(() {
                    if (choice == null) {
                      _simulatedOutcomes.remove(fid);
                    } else {
                      _simulatedOutcomes[fid] = choice;
                    }
                  });
                },
                onChaseModeChanged: _toggleChaseMode,
                onMarginSliderChanged: (v) => setState(() => _marginSlider = v),
                onResetSimulations: () =>
                    setState(() => _simulatedOutcomes.clear()),
              ),
          ],

          SizedBox(height: 14.h),

          // 5. Table Legend Card
          Container(
            padding: EdgeInsets.all(12.w),
            decoration: BoxDecoration(
              color: th.cardBg,
              borderRadius: BorderRadius.circular(14.r),
              border: Border.all(color: th.borderColor),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.info_outline_rounded, size: 14.sp, color: AppTheme.primaryOrange),
                    SizedBox(width: 6.w),
                    Expanded(
                      child: Text(
                        'Table Legend & Tie Breakers',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5.sp,
                          fontWeight: FontWeight.w800,
                          color: th.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: 8.h),
                Wrap(
                  spacing: 6.w,
                  runSpacing: 6.h,
                  children: [
                    _buildLegendChip('P', 'Played', th),
                    _buildLegendChip('W', 'Won', th),
                    _buildLegendChip('L', 'Lost', th),
                    _buildLegendChip('NR', 'No Result / Tie', th),
                    _buildLegendChip('NRR', 'Net Run Rate', th),
                    _buildLegendChip('PTS', 'Win: 2 · NR: 1 · Loss: 0', th),
                  ],
                ),
                SizedBox(height: 8.h),
                Text(
                  'Tap any team row to inspect recent match form and runs scored/conceded.',
                  style: TextStyle(
                    fontSize: 10.sp,
                    color: th.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRow(
    BuildContext context, {
    required int idx,
    required TeamPoints p,
    required TeamModel? team,
    required bool isQualified,
    required bool isExpanded,
    required ThemeHelper th,
    required double posW,
    required double statW,
    required double nrrW,
    required double ptsW,
  }) {
    final rank = idx + 1;
    final teamName = p.teamName.isNotEmpty ? p.teamName : (team?.name ?? 'Team');
    final nrr = p.nrr;
    final nrrString = nrr > 0 ? '+${nrr.toStringAsFixed(3)}' : nrr.toStringAsFixed(3);
    final nrrColor = nrr > 0
        ? const Color(0xFF10B981)
        : (nrr < 0 ? const Color(0xFFEF4444) : th.textSecondary);
    final formList = widget.recentFormForTeam(p.teamId);

    void openProfile() {
      if (team != null) widget.onOpenTeamProfile(team);
    }

    return Column(
      children: [
        InkWell(
          onTap: () => widget.onToggleTeamExpand(p.teamId),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: 52.h),
            child: Container(
              padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 8.h),
              decoration: BoxDecoration(
                color: isExpanded
                    ? AppTheme.primaryOrange.withValues(alpha: 0.06)
                    : (isQualified
                        ? const Color(0xFF10B981).withValues(alpha: th.isDark ? 0.06 : 0.03)
                        : (idx.isOdd ? th.containerColor.withValues(alpha: 0.45) : null)),
                border: Border(
                  left: BorderSide(
                    color: isQualified ? const Color(0xFF10B981) : Colors.transparent,
                    width: 3.5,
                  ),
                  bottom: BorderSide(
                    color: th.dividerColor.withValues(alpha: 0.45),
                    width: 0.7,
                  ),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  SizedBox(width: posW, child: Center(child: _buildRankBadge(rank, th))),
                  SizedBox(width: 6.w),

                  // Team Logo + Uniform Font Team Name + Fixed Q Pill
                  Expanded(
                    child: Row(
                      children: [
                        GestureDetector(
                          onTap: team != null ? openProfile : null,
                          child: TeamLogoWidget(
                            teamName: teamName,
                            logoUrl: team?.logoUrl,
                            size: 24.sp,
                          ),
                        ),
                        SizedBox(width: 7.w),
                        Expanded(
                          child: Text(
                            teamName,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5.sp,
                              height: 1.2,
                              fontWeight: isQualified ? FontWeight.w800 : FontWeight.w600,
                              color: th.textPrimary,
                            ),
                          ),
                        ),
                        if (isQualified) ...[
                          SizedBox(width: 4.w),
                          Container(
                            padding: EdgeInsets.symmetric(horizontal: 5.w, vertical: 1.5.h),
                            decoration: BoxDecoration(
                              color: const Color(0xFF10B981).withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(5.r),
                              border: Border.all(
                                color: const Color(0xFF10B981).withValues(alpha: 0.35),
                                width: 0.7,
                              ),
                            ),
                            child: Text(
                              'Q',
                              style: TextStyle(
                                fontSize: 8.5.sp,
                                fontWeight: FontWeight.w900,
                                color: th.isDark
                                    ? const Color(0xFF6EE7B7)
                                    : const Color(0xFF047857),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),

                  SizedBox(width: 4.w),
                  _buildDataCell('${p.played}', statW, th),
                  _buildDataCell('${p.won}', statW, th, isBold: p.won > 0),
                  _buildDataCell('${p.lost}', statW, th),
                  _buildDataCell('${p.noResult + p.tied}', statW, th),
                  _buildDataCell(
                    nrrString,
                    nrrW,
                    th,
                    color: nrrColor,
                    fontSize: 10.sp,
                    isBold: nrr != 0,
                  ),

                  // Points Pill
                  Container(
                    width: ptsW,
                    height: 26.h,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      gradient: isQualified
                          ? LinearGradient(
                              colors: [
                                AppTheme.primaryOrange.withValues(alpha: 0.18),
                                const Color(0xFFFF4D00).withValues(alpha: 0.10),
                              ],
                            )
                          : null,
                      color: isQualified ? null : th.containerColor,
                      borderRadius: BorderRadius.circular(8.r),
                      border: Border.all(
                        color: isQualified
                            ? AppTheme.primaryOrange.withValues(alpha: 0.35)
                            : th.borderColor,
                        width: 0.8,
                      ),
                    ),
                    child: Text(
                      '${p.points}',
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 11.5.sp,
                        fontFeatures: const [FontFeature.tabularFigures()],
                        color: isQualified ? AppTheme.primaryOrange : th.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),

        // Expanded Form & Runs Breakdown
        if (isExpanded)
          Container(
            padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 10.h),
            decoration: BoxDecoration(
              color: th.containerColor,
              border: Border(
                bottom: BorderSide(
                  color: th.dividerColor.withValues(alpha: 0.5),
                  width: 0.8,
                ),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      'Recent Form:',
                      style: TextStyle(
                        fontSize: 11.sp,
                        fontWeight: FontWeight.w700,
                        color: th.textSecondary,
                      ),
                    ),
                    SizedBox(width: 8.w),
                    if (formList.isEmpty)
                      Flexible(
                        child: Text(
                          'No matches played yet',
                          style: TextStyle(
                            fontSize: 11.sp,
                            fontStyle: FontStyle.italic,
                            color: th.textSecondary,
                          ),
                        ),
                      )
                    else
                      Wrap(
                        spacing: 4.w,
                        children: formList.map((f) {
                          final badgeColor = f == 'W'
                              ? const Color(0xFF10B981)
                              : (f == 'L' ? const Color(0xFFEF4444) : const Color(0xFF0EA5E9));
                          return Container(
                            width: 19.w,
                            height: 19.w,
                            decoration: BoxDecoration(
                              color: badgeColor,
                              shape: BoxShape.circle,
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              f,
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 9.5.sp,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                  ],
                ),
                if (p.ballsFor > 0 || p.ballsAgainst > 0) ...[
                  SizedBox(height: 6.h),
                  Row(
                    children: [
                      Icon(Icons.sports_cricket_rounded, size: 12.sp, color: th.textSecondary),
                      SizedBox(width: 5.w),
                      Expanded(
                        child: Text(
                          'Scored: ${p.runsFor} (${(p.ballsFor / 6.0).toStringAsFixed(1)} ov) • Conceded: ${p.runsAgainst} (${(p.ballsAgainst / 6.0).toStringAsFixed(1)} ov)',
                          style: TextStyle(
                            fontSize: 10.5.sp,
                            color: th.textSecondary,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                if (team != null) ...[
                  SizedBox(height: 4.h),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: openProfile,
                      icon: Icon(Icons.groups_rounded, size: 15.sp),
                      label: const Text('View Team Profile'),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        foregroundColor: AppTheme.primaryOrange,
                        padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 2.h),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildRankBadge(int rank, ThemeHelper th) {
    if (rank <= 3) {
      final colors = rank == 1
          ? const [Color(0xFFFBBF24), Color(0xFFD97706)]
          : (rank == 2
              ? const [Color(0xFF94A3B8), Color(0xFF64748B)]
              : const [Color(0xFFD97706), Color(0xFF92400E)]);
      return Container(
        width: 20.w,
        height: 20.w,
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: colors),
          shape: BoxShape.circle,
        ),
        alignment: Alignment.center,
        child: Text(
          '$rank',
          style: TextStyle(
            color: Colors.white,
            fontSize: 10.sp,
            fontWeight: FontWeight.w900,
          ),
        ),
      );
    }

    return Text(
      '$rank',
      style: TextStyle(
        fontSize: 11.sp,
        color: th.textSecondary,
        fontWeight: FontWeight.w700,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
  }

  Widget _buildHeaderCell(String title, double width) {
    return SizedBox(
      width: width,
      child: Text(
        title,
        textAlign: TextAlign.center,
        style: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w900,
          fontSize: 10.sp,
        ),
      ),
    );
  }

  Widget _buildDataCell(
    String value,
    double width,
    ThemeHelper th, {
    bool isBold = false,
    Color? color,
    double? fontSize,
  }) {
    return SizedBox(
      width: width,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          value,
          maxLines: 1,
          softWrap: false,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: fontSize ?? 11.sp,
            fontWeight: isBold ? FontWeight.w800 : FontWeight.w500,
            fontFeatures: const [FontFeature.tabularFigures()],
            color: color ?? th.textPrimary,
          ),
        ),
      ),
    );
  }

  Widget _buildLegendChip(String abbr, String meaning, ThemeHelper th) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 4.h),
      decoration: BoxDecoration(
        color: th.containerColor,
        borderRadius: BorderRadius.circular(8.r),
        border: Border.all(color: th.borderColor),
      ),
      child: RichText(
        text: TextSpan(
          children: [
            TextSpan(
              text: '$abbr ',
              style: TextStyle(
                fontSize: 10.sp,
                fontWeight: FontWeight.w900,
                color: AppTheme.primaryOrange,
              ),
            ),
            TextSpan(
              text: meaning,
              style: TextStyle(
                fontSize: 10.sp,
                fontWeight: FontWeight.w600,
                color: th.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
