import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:scorepatner/presentation/widgets/common/scorepartner_app_bar.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/models/match_model.dart';
import '../../../data/services/firebase_data_service.dart';
import '../../../data/services/test_match_engine.dart';
import '../../widgets/mvp_calculator_widget.dart';
import '../../widgets/key_moments_widget.dart';
import '../../widgets/dls_calculator_widget.dart';

/// Match Summary Screen - Post-match summary with analytics
class MatchSummaryScreen extends StatelessWidget {
  final String matchId;

  MatchSummaryScreen({super.key, required this.matchId});

  @override
  Widget build(BuildContext context) {
    final dataService = FirebaseDataService.instance;

    return Scaffold(
      backgroundColor: ThemeHelper.of(context).scaffoldBg,
      appBar: ScorePartnerAppBar(
        titleText: 'Match Summary',
        actions: [
          IconButton(
            icon: const Icon(Icons.share, color: Colors.white),
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Share feature coming soon!')),
              );
            },
          ),
        ],
      ),
      body: Container(
        decoration: BoxDecoration(
          image: DecorationImage(
            image: const NetworkImage('https://images.unsplash.com/photo-1540747913346-19e32dc3e97e?q=80&w=2000&auto=format&fit=crop'),
            fit: BoxFit.cover,
            colorFilter: ColorFilter.mode(Colors.black.withOpacity(0.75), BlendMode.srcOver),
          ),
        ),
        child: FutureBuilder<MatchModel?>(
        future: dataService.getMatchById(matchId),
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final match = snapshot.data!;
          final result = match.result;

          return SingleChildScrollView(
            padding: EdgeInsets.all(16.w),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Result Card
                _buildResultCard(context, match, result),
                SizedBox(height: 20.h),

                // Score Comparison
                _buildScoreComparison(context, match),
                SizedBox(height: 20.h),

                // Manhattan Chart
                _buildSectionTitle('Manhattan Chart'),
                SizedBox(height: 8.h),
                ManhattanChart(
                  ballByBall: match.ballByBall,
                  oversPerSide: match.oversPerSide,
                  match: match,
                ),
                SizedBox(height: 20.h),

                // Run Rate Chart
                _buildSectionTitle('Run Rate'),
                SizedBox(height: 8.h),
                _buildRunRateCard(context, match),
                SizedBox(height: 20.h),

                // Top Performers
                _buildSectionTitle(match.matchFormat == 'Test' ? 'Top Performers (Both Innings)' : 'Top Performers'),
                SizedBox(height: 8.h),
                _buildTopPerformers(context, match),
                SizedBox(height: 20.h),

                // MVP Ratings
                MvpRatingCard(match: match, maxPlayers: 10),
                SizedBox(height: 20.h),

                // Key Moments
                KeyMomentsCard(match: match, showAll: true),
                if (match.matchFormat != 'Test') ...[
                  SizedBox(height: 20.h),
                  // DLS Calculator
                  DlsCalculatorCard(match: match),
                ],
                SizedBox(height: 20.h),

                // Man of the Match
                Builder(builder: (_) {
                  final declaredMom = (result?.manOfMatch ?? '').trim();
                  final fallbackMom = match.matchFormat == 'Test'
                      ? (TestMatchEngine.calculateManOfMatch(
                              match,
                              winnerTeamId: match.winnerTeamId,
                            )?.playerName ??
                            '')
                      : '';
                  final momName = declaredMom.isNotEmpty ? declaredMom : fallbackMom;
                  if (momName.isEmpty) return const SizedBox.shrink();
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildSectionTitle('Man of the Match'),
                      SizedBox(height: 8.h),
                      _buildManOfMatch(context, momName, match: match),
                    ],
                  );
                }),
              ],
            ),
          );
        },
        ),
      ),
    );
  }

  Widget _buildResultCard(BuildContext context, MatchModel match, MatchResult? result) {
    final th = ThemeHelper.of(context);
    final isTest = match.matchFormat == 'Test';
    final winner = match.winnerTeam ?? (result?.winner ?? 'Match In Progress');
    final margin = match.winningMargin.isNotEmpty ? match.winningMargin : (result?.margin ?? '');
    final testHeadline = isTest ? TestMatchEngine.formatMatchResult(match) : '';
    final isDrawOrTie = winner.toLowerCase().contains('draw') || winner.toLowerCase().contains('tied');

    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(24.w),
      decoration: BoxDecoration(
        color: th.cardBg,
        borderRadius: BorderRadius.circular(20.r),
        boxShadow: [
          BoxShadow(
            color: th.shadowColor,
            blurRadius: 15,
            offset: const Offset(0, 5),
          ),
        ],
        border: Border.all(color: AppTheme.primaryOrange.withValues(alpha: 0.15)),
      ),
      child: Column(
        children: [
          if (isTest) ...[
            Wrap(
              spacing: 8.w,
              runSpacing: 6.h,
              alignment: WrapAlignment.center,
              children: [
                Container(
                  padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 4.h),
                  decoration: BoxDecoration(
                    color: AppTheme.primaryOrange.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12.r),
                  ),
                  child: Text(
                    TestMatchEngine.daySessionLabel(match),
                    style: TextStyle(fontSize: 11.sp, fontWeight: FontWeight.w800, color: AppTheme.primaryOrange),
                  ),
                ),
                if (match.followOnEnforced)
                  Container(
                    padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 4.h),
                    decoration: BoxDecoration(
                      color: Colors.purple.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(12.r),
                    ),
                    child: Text(
                      'FOLLOW-ON',
                      style: TextStyle(fontSize: 11.sp, fontWeight: FontWeight.w800, color: Colors.purple),
                    ),
                  ),
              ],
            ),
            SizedBox(height: 12.h),
          ],
          Container(
            padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 8.h),
            decoration: BoxDecoration(
              color: AppTheme.primaryOrange.withOpacity(0.1),
              borderRadius: BorderRadius.circular(30.r),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.emoji_events, color: Colors.amber, size: 20.sp),
                SizedBox(width: 8.w),
                Flexible(
                  child: Text(
                    winner.toUpperCase(),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 14.sp,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.primaryOrange,
                      letterSpacing: 1.1,
                    ),
                  ),
                ),
              ],
            ),
          ),
          SizedBox(height: 16.h),
          if (isTest && testHeadline.isNotEmpty)
            Text(
              testHeadline,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 20.sp,
                fontWeight: FontWeight.bold,
                color: th.textPrimary,
              ),
            )
          else if (!isDrawOrTie && margin.isNotEmpty)
            Text(
              margin.toLowerCase().contains('won') ? margin : 'won by $margin',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 24.sp,
                fontWeight: FontWeight.bold,
                color: th.textPrimary,
              ),
            ),
          SizedBox(height: 12.h),
          Text(
            match.matchName,
            style: TextStyle(fontSize: 14.sp, color: th.textSecondary, fontStyle: FontStyle.italic),
          ),
          SizedBox(height: 16.h),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.location_on, size: 14.sp, color: th.textSecondary),
              SizedBox(width: 4.w),
              Text(
                match.ground,
                style: TextStyle(fontSize: 12.sp, color: th.textSecondary),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildScoreComparison(BuildContext context, MatchModel match) {
    if (match.matchFormat == 'Test') {
      final innings = TestMatchEngine.resolveInnings(match);
      final winnerName = match.winnerTeam ?? match.result?.winner;
      return Column(
        children: [
          for (int i = 0; i < innings.length; i++) ...[
            if (i > 0) SizedBox(height: 12.h),
            _buildInningsCard(
              context,
              inningsLabel: TestMatchEngine.inningsLabel(innings[i]).toUpperCase(),
              teamName: innings[i].teamName,
              score: innings[i].score,
              isWinner: winnerName != null && innings[i].teamName == winnerName,
            ),
          ],
        ],
      );
    }

    // Determine which team batted first
    bool team1BattedFirst = true;
    
    if (match.currentInnings == 1) {
      team1BattedFirst = match.currentBattingTeam == 'team1';
    } else if (match.currentInnings == 2) {
      team1BattedFirst = match.currentBattingTeam != 'team1';
    } else if (match.tossWinnerId != null && match.tossDecision != null) {
      if (match.tossWinnerId == match.team1Id) {
        team1BattedFirst = match.tossDecision == 'bat';
      } else {
        team1BattedFirst = match.tossDecision == 'field';
      }
    }

    final firstInningsTeam = team1BattedFirst ? match.team1Name : match.team2Name;
    final secondInningsTeam = team1BattedFirst ? match.team2Name : match.team1Name;
    final firstInningsScore = team1BattedFirst ? match.team1Score : match.team2Score;
    final secondInningsScore = team1BattedFirst ? match.team2Score : match.team1Score;

    return Column(
      children: [
        // 1st Innings
        _buildInningsCard(
          context,
          inningsLabel: '1ST INNINGS',
          teamName: firstInningsTeam,
          score: firstInningsScore,
          isWinner: firstInningsTeam == (match.winnerTeam ?? match.result?.winner),
        ),
        SizedBox(height: 12.h),
        // 2nd Innings
        _buildInningsCard(
          context,
          inningsLabel: '2ND INNINGS',
          teamName: secondInningsTeam,
          score: secondInningsScore,
          isWinner: secondInningsTeam == (match.winnerTeam ?? match.result?.winner),
        ),
      ],
    );
  }

  Widget _buildInningsCard(
    BuildContext context, {
    required String inningsLabel,
    required String teamName,
    required TeamScore score,
    bool isWinner = false,
  }) {
    final th = ThemeHelper.of(context);
    final runRate = score.runRate;
    
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: th.cardBg,
        borderRadius: BorderRadius.circular(16.r),
        boxShadow: [
          BoxShadow(
            color: th.shadowColor,
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
        border: isWinner
            ? Border.all(color: AppTheme.primaryOrange.withValues(alpha: 0.3), width: 1.5.w)
            : null,
      ),
      child: Column(
        children: [
          // Innings Header
          Container(
            width: double.infinity,
            padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 10.h),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: isWinner
                    ? [AppTheme.primaryOrange, const Color(0xFFE65100)]
                    : [Colors.grey[600]!, Colors.grey[600]!],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(16.r),
                topRight: Radius.circular(16.r),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    inningsLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.8),
                      fontSize: 11.sp,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.2,
                    ),
                  ),
                ),
                if (score.isDeclared) ...[
                  SizedBox(width: 6.w),
                  Container(
                    padding: EdgeInsets.symmetric(horizontal: 7.w, vertical: 2.h),
                    decoration: BoxDecoration(
                      color: Colors.deepOrange.withOpacity(0.85),
                      borderRadius: BorderRadius.circular(10.r),
                    ),
                    child: Text(
                      'DECLARED',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 9.sp,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ),
                ],
                if (isWinner) ...[
                  SizedBox(width: 8.w),
                  Container(
                    padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 2.h),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.2),
                      borderRadius: BorderRadius.circular(10.r),
                    ),
                    child: Text(
                      'WINNER',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 9.sp,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          
          // Team Name & Score
          Padding(
            padding: EdgeInsets.all(16.w),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    teamName.toUpperCase(),
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 15.sp,
                      color: th.textPrimary,
                      letterSpacing: 0.3,
                    ),
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      score.scoreDisplay,
                      style: TextStyle(
                        fontSize: 26.sp,
                        fontWeight: FontWeight.w900,
                        color: AppTheme.primaryOrange,
                      ),
                    ),
                    SizedBox(height: 2.h),
                    Text(
                      '(${score.oversDisplay} ov, RR: ${runRate.toStringAsFixed(2)})',
                      style: TextStyle(
                        color: th.textSecondary,
                        fontSize: 12.sp,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionTitle(String title) {
    return Text(
      title,
      style: TextStyle(
        fontSize: 16.sp,
        fontWeight: FontWeight.bold,
        color: AppTheme.primaryOrange,
      ),
    );
  }

  Widget _buildRunRateCard(BuildContext context, MatchModel match) {
    final th = ThemeHelper.of(context);
    double team1RR = match.team1Score.runRate;
    double team2RR = match.team2Score.runRate;
    if (match.matchFormat == 'Test') {
      final innings = TestMatchEngine.resolveInnings(match);
      int t1Runs = 0, t1Balls = 0, t2Runs = 0, t2Balls = 0;
      for (final inn in innings) {
        if (inn.teamKey == 'team1') {
          t1Runs += inn.score.runs;
          t1Balls += inn.score.legalBalls;
        } else {
          t2Runs += inn.score.runs;
          t2Balls += inn.score.legalBalls;
        }
      }
      if (t1Balls > 0) team1RR = t1Runs / (t1Balls / 6.0);
      if (t2Balls > 0) team2RR = t2Runs / (t2Balls / 6.0);
    }

    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12.r)),
      child: Padding(
        padding: EdgeInsets.all(16.w),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _buildRunRateStat(context, match.team1Name, team1RR),
            Container(height: 40.h, width: 1.w, color: th.dividerColor),
            _buildRunRateStat(context, match.team2Name, team2RR),
          ],
        ),
      ),
    );
  }

  Widget _buildRunRateStat(BuildContext context, String team, double runRate) {
    return Column(
      children: [
        Text(team, style: const TextStyle(fontWeight: FontWeight.w500)),
        SizedBox(height: 4.h),
        Text(
          runRate.toStringAsFixed(2),
          style: TextStyle(
            fontSize: 24.sp,
            fontWeight: FontWeight.bold,
            color: AppTheme.primaryOrange,
          ),
        ),
        Text('Run Rate', style: TextStyle(fontSize: 12.sp, color: ThemeHelper.of(context).textSecondary)),
      ],
    );
  }

  Widget _buildTopPerformers(BuildContext context, MatchModel match) {
    if (match.matchFormat == 'Test') {
      final batters = TestMatchEngine.topBatters(match);
      final bowlers = TestMatchEngine.topBowlers(match);
      final topBat = batters.isNotEmpty ? batters.first : null;
      final topBowl = bowlers.isNotEmpty ? bowlers.first : null;

      return Card(
        elevation: 2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12.r)),
        child: Padding(
          padding: EdgeInsets.all(16.w),
          child: Column(
            children: [
              if (topBat != null)
                _buildPerformerRow(
                  context,
                  '🏏',
                  'Top Scorer (${topBat.teamName})',
                  topBat.playerName,
                  '${topBat.totalRuns} (${topBat.totalBalls})${topBat.battingInnings.length > 1 ? '\n${topBat.battingBreakdown}' : ''}',
                ),
              if (topBat != null && topBowl != null) Divider(height: 20.h),
              if (topBowl != null)
                _buildPerformerRow(
                  context,
                  '🎯',
                  'Top Bowler (${topBowl.teamName})',
                  topBowl.playerName,
                  '${topBowl.totalWickets}/${topBowl.totalRunsConceded}${topBowl.bowlingInnings.length > 1 ? '\n${topBowl.bowlingBreakdown}' : ''}',
                ),
            ],
          ),
        ),
      );
    }

    final team1ScoreToUse = match.isSuperOver && match.mainMatchScores != null
        ? match.mainMatchScores!['team1']!
        : match.team1Score;
    final team2ScoreToUse = match.isSuperOver && match.mainMatchScores != null
        ? match.mainMatchScores!['team2']!
        : match.team2Score;
    final allBatters = [
      for (final b in team1ScoreToUse.batters) (stats: b, teamName: match.team1Name),
      for (final b in team2ScoreToUse.batters) (stats: b, teamName: match.team2Name),
    ];
    final allBowlers = [
      for (final bw in team1ScoreToUse.bowlers) (stats: bw, teamName: match.team1Name),
      for (final bw in team2ScoreToUse.bowlers) (stats: bw, teamName: match.team2Name),
    ];

    allBatters.sort((a, b) => b.stats.runs.compareTo(a.stats.runs));
    allBowlers.sort((a, b) {
      final wCmp = b.stats.wickets.compareTo(a.stats.wickets);
      return wCmp != 0 ? wCmp : a.stats.runs.compareTo(b.stats.runs);
    });

    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12.r)),
      child: Padding(
        padding: EdgeInsets.all(16.w),
        child: Column(
          children: [
            if (allBatters.isNotEmpty)
              _buildPerformerRow(
                context,
                '🏏',
                'Top Scorer (${allBatters.first.teamName})',
                allBatters.first.stats.playerName,
                '${allBatters.first.stats.runs}${allBatters.first.stats.isOut ? '' : '*'} (${allBatters.first.stats.balls})',
              ),
            if (allBatters.isNotEmpty && allBowlers.isNotEmpty)
              Divider(height: 20.h),
            if (allBowlers.isNotEmpty)
              _buildPerformerRow(
                context,
                '🎯',
                'Top Bowler (${allBowlers.first.teamName})',
                allBowlers.first.stats.playerName,
                '${allBowlers.first.stats.wickets}/${allBowlers.first.stats.runs} (${allBowlers.first.stats.oversDisplay} ov)',
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildPerformerRow(BuildContext context, String emoji, String label, String name, String stat) {
    return Row(
      children: [
        Text(emoji, style: TextStyle(fontSize: 24.sp)),
        SizedBox(width: 12.w),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: TextStyle(fontSize: 12.sp, color: ThemeHelper.of(context).textSecondary)),
              Text(name, style: const TextStyle(fontWeight: FontWeight.bold)),
            ],
          ),
        ),
        SizedBox(width: 8.w),
        Text(
          stat,
          textAlign: TextAlign.right,
          style: TextStyle(
            fontSize: 16.sp,
            fontWeight: FontWeight.bold,
            color: AppTheme.primaryOrange,
          ),
        ),
      ],
    );
  }

  Widget _buildManOfMatch(BuildContext context, String name, {MatchModel? match}) {
    final List<String> parts = [];
    if (match != null && match.matchFormat == 'Test') {
      final agg = TestMatchEngine.findPlayerAggregate(match, name);
      if (agg != null && agg.momBattingSummary.isNotEmpty) {
        parts.add(agg.momBattingSummary);
      }
      if (agg != null && agg.momBowlingSummary.isNotEmpty) {
        parts.add(agg.momBowlingSummary);
      }
    } else if (match != null) {
      final q = name.trim().toLowerCase();
      bool isMatch(String s) {
        final n = s.trim().toLowerCase();
        return n.isNotEmpty && (n == q || n.contains(q) || q.contains(n));
      }

      final t1 = match.isSuperOver && match.mainMatchScores != null
          ? match.mainMatchScores!['team1']!
          : match.team1Score;
      final t2 = match.isSuperOver && match.mainMatchScores != null
          ? match.mainMatchScores!['team2']!
          : match.team2Score;
      for (final b in [...t1.batters, ...t2.batters]) {
        if (isMatch(b.playerName) && (b.runs > 0 || b.balls > 0)) {
          parts.add('${b.runs}${b.isOut ? '' : '*'} (${b.balls})');
          break;
        }
      }
      for (final bw in [...t1.bowlers, ...t2.bowlers]) {
        if (isMatch(bw.playerName) && (bw.wickets > 0 || bw.balls > 0 || bw.overs > 0)) {
          parts.add('${bw.wickets}/${bw.runs} (${bw.oversDisplay} ov)');
          break;
        }
      }
    }
    return Card(
      elevation: 3,
      color: Colors.amber.withOpacity(0.1),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12.r)),
      child: Padding(
        padding: EdgeInsets.all(16.w),
        child: Row(
          children: [
            Container(
              padding: EdgeInsets.all(12.w),
              decoration: const BoxDecoration(
                color: Colors.amber,
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.star, color: Colors.white, size: 24.sp),
            ),
            SizedBox(width: 16.w),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Man of the Match', style: TextStyle(fontSize: 12.sp, color: ThemeHelper.of(context).textSecondary)),
                  Text(
                    name,
                    style: TextStyle(fontSize: 18.sp, fontWeight: FontWeight.bold),
                  ),
                  if (parts.isNotEmpty) ...[
                    SizedBox(height: 4.h),
                    Text(
                      parts.join(' • '),
                      style: TextStyle(
                        fontSize: 13.sp,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.primaryOrange,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Manhattan Chart Widget - Shows runs per over as bars
class ManhattanChart extends StatefulWidget {
  final List<BallEvent> ballByBall;
  final int oversPerSide;
  final MatchModel? match;

  const ManhattanChart({
    super.key,
    required this.ballByBall,
    required this.oversPerSide,
    this.match,
  });

  @override
  State<ManhattanChart> createState() => _ManhattanChartState();
}

class _ManhattanChartState extends State<ManhattanChart> {
  int? _selectedTestInnings;

  @override
  Widget build(BuildContext context) {
    final isTest = widget.match?.matchFormat == 'Test';
    final testInns = isTest
        ? TestMatchEngine.resolveInnings(widget.match!)
        : const <TestInningsData>[];
    final activeInnNum = isTest && testInns.isNotEmpty
        ? (_selectedTestInnings ?? testInns.last.inningsNumber)
        : null;
    final scopedBalls = isTest && activeInnNum != null
        ? TestMatchEngine.ballsForInnings(widget.match!, activeInnNum)
        : widget.ballByBall.where((b) => !b.isSystemEvent && b.battingTeam != 'SYSTEM').toList();

    // Calculate runs per over
    final Map<int, int> runsPerOver = {};
    for (var ball in scopedBalls) {
      if (ball.isSystemEvent) continue;
      final over = ball.overNumber;
      runsPerOver[over] = (runsPerOver[over] ?? 0) + ball.totalRuns;
    }

    if (runsPerOver.isEmpty && !isTest) {
      return Card(
        child: Padding(
          padding: EdgeInsets.all(20.w),
          child: Center(
            child: Text(
              'No ball data available',
              style: TextStyle(color: ThemeHelper.of(context).textSecondary),
            ),
          ),
        ),
      );
    }

    final sortedOvers = runsPerOver.keys.toList()..sort();
    final int overCount = widget.oversPerSide > 0 && !isTest
        ? widget.oversPerSide
        : (sortedOvers.isEmpty ? 0 : sortedOvers.last + 1);
    final maxRuns = runsPerOver.values.fold(0, (maxV, v) => v > maxV ? v : maxV);

    final bars = List.generate(overCount, (index) {
      final runs = runsPerOver[index] ?? 0;
      final heightPercent = maxRuns > 0 ? runs / maxRuns : 0.0;
      return SizedBox(
        width: isTest ? 22.w : null,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 2.w),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Text(
                '$runs',
                style: TextStyle(fontSize: 10.sp, fontWeight: FontWeight.bold),
              ),
              SizedBox(height: 4.h),
              Expanded(
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: FractionallySizedBox(
                    heightFactor: heightPercent.clamp(0.04, 1.0),
                    widthFactor: 1.0,
                    child: Container(
                      decoration: BoxDecoration(
                        color: AppTheme.primaryOrange.withOpacity(0.8),
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                      ),
                    ),
                  ),
                ),
              ),
              SizedBox(height: 4.h),
              Text(
                '${index + 1}',
                style: TextStyle(fontSize: 10.sp, color: ThemeHelper.of(context).textSecondary),
              ),
            ],
          ),
        ),
      );
    });

    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12.r)),
      child: Padding(
        padding: EdgeInsets.all(16.w),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (isTest && testInns.isNotEmpty) ...[
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: testInns.map((inn) {
                    final sel = activeInnNum == inn.inningsNumber;
                    return Padding(
                      padding: EdgeInsets.only(right: 6.w),
                      child: ChoiceChip(
                        label: Text(
                          TestMatchEngine.inningsLabel(inn, abbreviated: true),
                          style: TextStyle(
                            fontSize: 11.sp,
                            fontWeight: FontWeight.w600,
                            color: sel ? AppTheme.primaryOrange : ThemeHelper.of(context).textPrimary,
                          ),
                        ),
                        selected: sel,
                        selectedColor: AppTheme.primaryOrange.withOpacity(0.18),
                        onSelected: (_) => setState(() => _selectedTestInnings = inn.inningsNumber),
                      ),
                    );
                  }).toList(),
                ),
              ),
              SizedBox(height: 10.h),
            ],
            if (runsPerOver.isEmpty)
              Padding(
                padding: EdgeInsets.symmetric(vertical: 20.h),
                child: Center(
                  child: Text(
                    'No ball data recorded for this innings',
                    style: TextStyle(color: ThemeHelper.of(context).textSecondary),
                  ),
                ),
              )
            else
              SizedBox(
                height: 150.h,
                child: isTest || overCount > 25
                    ? ListView(
                        scrollDirection: Axis.horizontal,
                        children: bars.map((b) => SizedBox(width: math.max(22.w, 22), child: b)).toList(),
                      )
                    : Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: bars.map((b) => Expanded(child: b)).toList(),
                      ),
              ),
          ],
        ),
      ),
    );
  }
}
