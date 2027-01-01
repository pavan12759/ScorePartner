import 'package:flutter/material.dart';
import 'package:scorepatner/core/theme/app_theme.dart';
import 'package:scorepatner/data/models/match_model.dart';
import 'package:scorepatner/data/services/test_match_engine.dart';
import 'package:scorepatner/presentation/widgets/mvp_calculator_widget.dart';

/// Shared normalized match metrics and display lines used by both
/// [MatchLiveShareCard] and [formatMatchShareText] so image and caption match.
class MatchShareSnapshot {
  final bool isTest;
  final String statusLower;
  final bool isLive;
  final bool isCompleted;
  final bool isTeam1Batting;
  final String battingKey;
  final String bowlingKey;
  final String battingTeamName;
  final String bowlingTeamName;
  final TeamScore battingScore;
  final TeamScore bowlingScore;
  final bool isSecondInnings;
  final bool bowlingYetToBat;
  final String? tournamentTitle;
  final double crr;
  final double projectedScore;
  final TestMatchSituation? testSituation;
  final String statusOrTossLine;
  final String liveEquation;

  const MatchShareSnapshot._({
    required this.isTest,
    required this.statusLower,
    required this.isLive,
    required this.isCompleted,
    required this.isTeam1Batting,
    required this.battingKey,
    required this.bowlingKey,
    required this.battingTeamName,
    required this.bowlingTeamName,
    required this.battingScore,
    required this.bowlingScore,
    required this.isSecondInnings,
    required this.bowlingYetToBat,
    required this.tournamentTitle,
    required this.crr,
    required this.projectedScore,
    required this.testSituation,
    required this.statusOrTossLine,
    required this.liveEquation,
  });

  factory MatchShareSnapshot.fromMatch(
    MatchModel match, {
    String? tournamentNameOverride,
  }) {
    final isTest = match.matchFormat == 'Test';
    final statusLower = match.status.trim().toLowerCase();
    final isLive = statusLower == 'live';
    final isCompleted = statusLower == 'completed' || statusLower == 'past';
    final isTeam1Batting = match.currentBattingTeam == 'team1';
    final battingKey = isTeam1Batting ? 'team1' : 'team2';
    final bowlingKey = isTeam1Batting ? 'team2' : 'team1';
    final battingTeamName = isTeam1Batting ? match.team1Name : match.team2Name;
    final bowlingTeamName = isTeam1Batting ? match.team2Name : match.team1Name;
    final battingScore = isTeam1Batting ? match.team1Score : match.team2Score;
    final bowlingScore = isTeam1Batting ? match.team2Score : match.team1Score;

    final testInns = isTest ? TestMatchEngine.resolveInnings(match) : const <TestInningsData>[];
    final testSit = isTest ? TestMatchEngine.computeSituation(match) : null;
    final bowlingHasTestInnings =
        isTest && testInns.any((i) => i.teamKey == bowlingKey);

    final isSecondInnings = !isTest && match.currentInnings == 2;
    final bowlingYetToBat = isTest
        ? (isLive &&
            !bowlingHasTestInnings &&
            bowlingScore.runs == 0 &&
            bowlingScore.wickets == 0 &&
            bowlingScore.overs == 0.0)
        : (isLive &&
            !isSecondInnings &&
            bowlingScore.runs == 0 &&
            bowlingScore.wickets == 0 &&
            bowlingScore.overs == 0.0);

    final rawOverride = tournamentNameOverride?.trim() ?? '';
    final rawResolved = match.resolvedTournamentName?.trim() ?? '';
    final tournamentTitle = rawOverride.isNotEmpty
        ? rawOverride
        : (rawResolved.isNotEmpty ? rawResolved : null);

    final crr = match.currentRunRate;
    final projectedScore = (!isTest && isLive && battingScore.overs > 0)
        ? crr * match.oversPerSide
        : 0.0;

    final statusOrTossLine = _resolveStatusOrTossLine(
      match,
      isTest: isTest,
      isCompleted: isCompleted,
      testSit: testSit,
    );

    final liveEquation = _resolveLiveEquation(
      match,
      isTest: isTest,
      isLive: isLive,
      isSecondInnings: isSecondInnings,
      battingTeamName: battingTeamName,
      testSit: testSit,
    );

    return MatchShareSnapshot._(
      isTest: isTest,
      statusLower: statusLower,
      isLive: isLive,
      isCompleted: isCompleted,
      isTeam1Batting: isTeam1Batting,
      battingKey: battingKey,
      bowlingKey: bowlingKey,
      battingTeamName: battingTeamName,
      bowlingTeamName: bowlingTeamName,
      battingScore: battingScore,
      bowlingScore: bowlingScore,
      isSecondInnings: isSecondInnings,
      bowlingYetToBat: bowlingYetToBat,
      tournamentTitle: tournamentTitle,
      crr: crr,
      projectedScore: projectedScore,
      testSituation: testSit,
      statusOrTossLine: statusOrTossLine,
      liveEquation: liveEquation,
    );
  }

  static String _resolveStatusOrTossLine(
    MatchModel match, {
    required bool isTest,
    required bool isCompleted,
    required TestMatchSituation? testSit,
  }) {
    if (isCompleted) {
      if (isTest) {
        return TestMatchEngine.formatMatchResult(match);
      }
      if (match.winnerTeam != null && match.winnerTeam!.isNotEmpty) {
        if (match.winnerTeam == 'Match Tied') return 'Match Tied';
        final margin = match.winningMargin;
        return margin.isNotEmpty
            ? '${match.winnerTeam} won by $margin'
            : '${match.winnerTeam} won';
      }
    } else if (isTest && testSit != null && match.currentInnings >= 1) {
      return '${TestMatchEngine.currentInningsLabel(match)} • ${testSit.headline}';
    } else if (match.tossWinnerId != null && match.tossDecision != null) {
      final tossWinnerName = match.tossWinnerId == match.team1Id
          ? match.team1Name
          : match.team2Name;
      return '$tossWinnerName won the toss & chose to ${match.tossDecision}';
    }
    return '';
  }

  static String _resolveLiveEquation(
    MatchModel match, {
    required bool isTest,
    required bool isLive,
    required bool isSecondInnings,
    required String battingTeamName,
    required TestMatchSituation? testSit,
  }) {
    if (!isLive) return '';
    if (isTest && testSit != null && match.currentInnings >= 1) {
      return testSit.headline;
    }
    if (isSecondInnings && match.runsRequired > 0 && match.ballsRemaining > 0) {
      return '$battingTeamName need ${match.runsRequired} runs in ${match.ballsRemaining} balls';
    }
    return '';
  }
}

/// Formats integer counts with thousands commas (e.g. `1250` -> `1,250`).
String formatCompactViewCount(int count) {
  final str = count.toString();
  if (str.length <= 3) return str;
  return str.replaceAllMapped(
    RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
    (m) => '${m[1]},',
  );
}

/// Light, crisp real-time match card snapshot styled after MatchDetailScreen's
/// top score header for sharing alongside match links.
class MatchLiveShareCard extends StatelessWidget {
  final MatchModel match;
  final String? tournamentName;
  final int? liveViewers;
  final int? totalViews;

  static const Color _canvasBg = Color(0xFFF8F9FA);
  static const Color _cardBg = AppTheme.pureWhite;
  static const Color _divider = Color(0xFFE5E7EB);
  static const Color _textPrimary = Color(0xFF1A1A1A);
  static const Color _textSecondary = AppTheme.darkGrey;

  const MatchLiveShareCard({
    super.key,
    required this.match,
    this.tournamentName,
    this.liveViewers,
    this.totalViews,
  });

  @override
  Widget build(BuildContext context) {
    final s = MatchShareSnapshot.fromMatch(
      match,
      tournamentNameOverride: tournamentName,
    );
    final mvp = s.isCompleted ? resolvePlayerOfTheMatch(match) : null;
    final battingScoreText = s.isTest
        ? TestMatchEngine.groupedTeamScoreDisplay(match, s.battingKey)
        : s.battingScore.scoreDisplay;
    final bowlingScoreText = s.bowlingYetToBat
        ? 'Yet to bat'
        : (s.isTest
            ? TestMatchEngine.groupedTeamScoreDisplay(match, s.bowlingKey)
            : '${s.bowlingScore.scoreDisplay} (${s.bowlingScore.oversDisplay})');
    final formatLabel = s.isTest
        ? TestMatchEngine.daySessionLabel(match)
        : (match.matchType.trim().isNotEmpty
            ? match.matchType.trim()
            : match.matchFormat.trim());
    final groundLabel = match.ground.trim();

    return MediaQuery(
      data: const MediaQueryData(
        size: Size(540, 480),
        textScaler: TextScaler.noScaling,
      ),
      child: Theme(
        data: AppTheme.lightTheme,
        child: Material(
          color: _canvasBg,
          child: SizedBox(
            width: 540,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (s.tournamentTitle != null) ...[
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.emoji_events_rounded,
                          size: 15,
                          color: AppTheme.primaryOrange,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            s.tournamentTitle!,
                            style: const TextStyle(
                              color: _textPrimary,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                  ],
                  Container(
                    decoration: BoxDecoration(
                      color: _cardBg,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: _divider),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.04),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _buildTopHeader(s, formatLabel, groundLabel),
                        const Divider(height: 1, thickness: 1, color: _divider),
                        _buildScoreSection(s, battingScoreText, bowlingScoreText),
                        if (mvp != null) ...[
                          const Divider(height: 1, thickness: 1, color: _divider),
                          _buildPomRow(mvp),
                        ] else if (s.isLive) ...[
                          const Divider(height: 1, thickness: 1, color: _divider),
                          _buildLiveMetricsRow(s),
                          if (s.liveEquation.isNotEmpty) ...[
                            const Divider(height: 1, thickness: 1, color: _divider),
                            _buildEquationStrip(s.liveEquation),
                          ],
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTopHeader(
    MatchShareSnapshot s,
    String formatLabel,
    String groundLabel,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${match.team1Name.toUpperCase()}  vs  ${match.team2Name.toUpperCase()}',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w900,
                    color: _textPrimary,
                    letterSpacing: 0.4,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                if (formatLabel.isNotEmpty || groundLabel.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      if (formatLabel.isNotEmpty) ...[
                        const Icon(
                          Icons.sports_cricket_rounded,
                          size: 11,
                          color: _textSecondary,
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            formatLabel,
                            style: TextStyle(
                              fontSize: 10.5,
                              color: s.isTest ? AppTheme.primaryOrange : _textSecondary,
                              fontWeight: FontWeight.w700,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                      if (formatLabel.isNotEmpty && groundLabel.isNotEmpty)
                        const SizedBox(width: 10),
                      if (groundLabel.isNotEmpty) ...[
                        const Icon(
                          Icons.location_on_rounded,
                          size: 11,
                          color: _textSecondary,
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            groundLabel,
                            style: const TextStyle(
                              fontSize: 10.5,
                              color: _textSecondary,
                              fontWeight: FontWeight.w600,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 10),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (s.isLive && liveViewers != null) ...[
                const Icon(
                  Icons.remove_red_eye_rounded,
                  size: 12,
                  color: _textSecondary,
                ),
                const SizedBox(width: 3),
                Text(
                  formatCompactViewCount(liveViewers!),
                  style: const TextStyle(
                    fontSize: 10.5,
                    color: _textSecondary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 8),
              ],
              if ((s.isLive || s.isCompleted) && totalViews != null) ...[
                const Icon(
                  Icons.play_circle_outline_rounded,
                  size: 12,
                  color: _textSecondary,
                ),
                const SizedBox(width: 3),
                Text(
                  formatCompactViewCount(totalViews!),
                  style: const TextStyle(
                    fontSize: 10.5,
                    color: _textSecondary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 8),
              ],
              _buildStatusPill(s),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStatusPill(MatchShareSnapshot s) {
    if (s.isLive) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: const Color(0xFFCC1C1C),
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 6,
              height: 6,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _cardBg,
                ),
              ),
            ),
            SizedBox(width: 4),
            Text(
              'LIVE',
              style: TextStyle(
                color: _cardBg,
                fontSize: 10,
                fontWeight: FontWeight.w900,
              ),
            ),
          ],
        ),
      );
    }

    if (s.isCompleted) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: _textSecondary,
          borderRadius: BorderRadius.circular(10),
        ),
        child: const Text(
          'COMPLETED',
          style: TextStyle(
            color: _cardBg,
            fontSize: 9.5,
            fontWeight: FontWeight.w800,
          ),
        ),
      );
    }

    final isAbandoned = s.statusLower == 'abandoned';
    final label = match.status.trim().isEmpty
        ? 'SCHEDULED'
        : match.status.trim().toUpperCase();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: isAbandoned
            ? Colors.red.withValues(alpha: 0.14)
            : AppTheme.primaryOrange.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: isAbandoned ? Colors.red : AppTheme.primaryOrange,
          fontSize: 9.5,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }

  Widget _buildScoreSection(
    MatchShareSnapshot s,
    String battingScoreText,
    String bowlingScoreText,
  ) {
    final isGroupedTest = s.isTest && battingScoreText.contains('&');
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        s.battingTeamName,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: _textPrimary,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(
                      Icons.sports_cricket,
                      size: 14,
                      color: AppTheme.primaryOrange,
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        battingScoreText,
                        style: TextStyle(
                          fontSize: isGroupedTest ? 24 : 32,
                          fontWeight: FontWeight.w900,
                          color: _textPrimary,
                          height: 1.1,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '(${s.battingScore.oversDisplay})',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: _textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                if (s.statusOrTossLine.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    s.statusOrTossLine,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                      color: AppTheme.primaryOrange,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    const Icon(
                      Icons.sports_baseball,
                      size: 14,
                      color: AppTheme.primaryOrange,
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        s.bowlingTeamName,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: _textPrimary,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.right,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(
                    bowlingScoreText,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: _textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPomRow(MvpEntry mvp) {
    final parts = <String>[];
    if (mvp.hasBatted || mvp.runs > 0 || mvp.balls > 0) {
      parts.add(
        mvp.battingCompactSummary.isNotEmpty
            ? mvp.battingCompactSummary
            : '${mvp.runs}(${mvp.balls})',
      );
    }
    if (mvp.wickets > 0) {
      parts.add('${mvp.wickets}/${mvp.runsConceded}');
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: Colors.amber.shade50,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.workspace_premium_rounded,
              size: 16,
              color: Colors.amber.shade700,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'PLAYER OF THE MATCH',
                  style: TextStyle(
                    fontSize: 9.5,
                    color: _textSecondary,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  mvp.playerName,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w900,
                    color: _textPrimary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          if (parts.isNotEmpty) ...[
            const SizedBox(width: 8),
            Text(
              parts.join(' • '),
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: _textSecondary,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildLiveMetricsRow(MatchShareSnapshot s) {
    final testSit = s.testSituation;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Wrap(
              spacing: 18,
              runSpacing: 6,
              children: [
                _metricCell('CRR', s.crr.toStringAsFixed(2)),
                if (s.isTest && testSit != null) ...[
                  _metricCell(
                    'DAY / SESSION',
                    'Day ${match.currentDay} • S${match.currentSession}',
                  ),
                  if (match.currentInnings == 4 &&
                      testSit.targetForFourthInnings != null)
                    _metricCell('TARGET', '${testSit.targetForFourthInnings}'),
                ] else if (s.isSecondInnings && match.target != null) ...[
                  _metricCell('RRR', match.requiredRunRate.toStringAsFixed(2)),
                  _metricCell('TARGET', '${match.target}'),
                ] else
                  _metricCell('PROJ. SCORE', '${s.projectedScore.round()}'),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: const Color(0xFF10B981).withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: const Color(0xFF10B981).withValues(alpha: 0.35),
              ),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 6,
                  height: 6,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Color(0xFF10B981),
                    ),
                  ),
                ),
                SizedBox(width: 5),
                Text(
                  'Auto-updating',
                  style: TextStyle(
                    fontSize: 10.5,
                    color: Color(0xFF059669),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _metricCell(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 10,
            color: _textSecondary,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w900,
            color: _textPrimary,
          ),
        ),
      ],
    );
  }

  Widget _buildEquationStrip(String equation) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: const BoxDecoration(
        color: Color(0xFFFFF8F0),
        borderRadius: BorderRadius.only(
          bottomLeft: Radius.circular(14),
          bottomRight: Radius.circular(14),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(
            Icons.bolt_rounded,
            color: AppTheme.primaryOrange,
            size: 16,
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              equation.toUpperCase(),
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: AppTheme.primaryOrange,
                letterSpacing: 0.5,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}
