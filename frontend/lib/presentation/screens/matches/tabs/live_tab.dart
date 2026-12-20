import 'dart:ui';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:scorepatner/data/models/match_model.dart';
import 'package:scorepatner/data/models/user_model.dart';
import 'package:scorepatner/core/theme/app_theme.dart';
import 'package:scorepatner/data/services/firebase_data_service.dart';
import 'package:scorepatner/data/services/test_match_engine.dart';
import 'package:scorepatner/presentation/screens/profile/player_profile_screen.dart';
import 'package:scorepatner/presentation/widgets/player_avatar_widget.dart';
import 'package:scorepatner/presentation/widgets/match_initialization_dialog.dart';
import 'package:scorepatner/presentation/widgets/dls_calculator_widget.dart';
import 'package:scorepatner/presentation/screens/matches/poster/match_summary_poster_screen.dart';
import 'package:scorepatner/core/utils/image_utils.dart';

class LiveTab extends StatefulWidget {
  final MatchModel match;
  final Function(int)? onNavigate;

  const LiveTab({super.key, required this.match, this.onNavigate});

  @override
  State<LiveTab> createState() => _LiveTabState();
}

class _LiveTabState extends State<LiveTab> with SingleTickerProviderStateMixin {
  MatchModel get match => widget.match;

  @override
  void initState() {
    super.initState();
    _scrollController = ScrollController();
  }

  ImageProvider _getProfileImageProvider(String url) {
    return ImageUtils.getProfileImageProvider(url);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  late final ScrollController _scrollController;

  @override
  Widget build(BuildContext context) {
    if (widget.match.status == 'completed') {
      return _buildMatchRecap(context);
    }
    
    final match = widget.match;
    final isTeam1Batting = match.currentBattingTeam == 'team1';
    final battingTeam = isTeam1Batting ? match.team1Score : match.team2Score;
    final bowlingTeam = isTeam1Batting ? match.team2Score : match.team1Score;
    
    // Get current batters (not out and playing)
    final currentBatters = battingTeam.batters.where((b) => b.isPlaying && !b.isOut).toList();
    // Get current bowler
    final currentBowler = bowlingTeam.bowlers.firstWhere(
      (b) => b.isBowling, 
      orElse: () => BowlerStats(playerId: '', playerName: 'TBA'),
    );

    return SingleChildScrollView(
      controller: _scrollController,
      padding: EdgeInsets.fromLTRB(16.w, 16.h, 16.w, 80.h),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (match.matchFormat == 'Test') ...[
            _buildTestSummaryBanner(context, match),
            SizedBox(height: 16.h),
          ],
          // Batters Section
          Container(
            decoration: BoxDecoration(
              color: ThemeHelper.of(context).cardBg,
              borderRadius: BorderRadius.circular(8.r),
              border: Border.all(color: ThemeHelper.of(context).dividerColor),
            ),
            child: Column(
              children: [
                _buildBatterHeader(),
                 if (currentBatters.isEmpty)
                   Padding(padding: EdgeInsets.all(24.w), child: Text("No batters on crease", style: TextStyle(color: ThemeHelper.of(context).textSecondary, fontStyle: FontStyle.italic)))
                else
                   ...currentBatters.map((b) => _buildBatterRow(b)).toList(),
                   
                if (battingTeam.extras.total > 0)
                  Container(
                    padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 12.h),
                    decoration: BoxDecoration(
                      border: Border(top: BorderSide(color: ThemeHelper.of(context).dividerColor, width: 1.w)),
                    ),
                    child: Row(
                      children: [
                        Flexible(
                          child: Text(
                            'EXTRAS',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontWeight: FontWeight.w900, fontSize: 11.sp, color: ThemeHelper.of(context).textSecondary, letterSpacing: 1),
                          ),
                        ),
                        SizedBox(width: 8.w),
                        Expanded(
                          flex: 2,
                          child: Text(
                            '${battingTeam.extras.total} (b ${battingTeam.extras.byes}, lb ${battingTeam.extras.legByes}, w ${battingTeam.extras.wides}, nb ${battingTeam.extras.noBalls}, p 0)',
                            textAlign: TextAlign.end,
                            style: TextStyle(fontSize: 12.sp, color: ThemeHelper.of(context).textPrimary, fontWeight: FontWeight.w600),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                if (match.currentPartnership != null || currentBatters.length == 2)
                  Builder(
                    builder: (context) {
                      int pRuns = 0;
                      int pBalls = 0;
                      String pNames = '';
                      if (match.currentPartnership != null) {
                        pRuns = match.currentPartnership!.runs;
                        pBalls = match.currentPartnership!.balls;
                        pNames = '${match.currentPartnership!.batter1Name.split(' ').last} ${match.currentPartnership!.batter1Runs}(${match.currentPartnership!.batter1Balls}) & ${match.currentPartnership!.batter2Name.split(' ').last} ${match.currentPartnership!.batter2Runs}(${match.currentPartnership!.batter2Balls})';
                      } else {
                        int b1Runs = 0, b1Balls = 0, b2Runs = 0, b2Balls = 0;
                        final currentBattingTeamId = match.currentBattingTeam == 'team1' ? match.team1Id : match.team2Id;
                        final currentInningsBalls = match.matchFormat == 'Test'
                            ? TestMatchEngine.ballsForInnings(match, match.currentInnings)
                            : match.ballByBall
                                .where((b) => !b.isSystemEvent && b.battingTeam == currentBattingTeamId)
                                .toList();
                        for (int i = currentInningsBalls.length - 1; i >= 0; i--) {
                          final ball = currentInningsBalls[i];
                          if (ball.wicket != null) break;
                          
                          pRuns += ball.totalRuns;
                          final isLegalOrBye = ball.extraType == null || ball.extraType == 'lb' || ball.extraType == 'b';
                          if (isLegalOrBye) {
                            pBalls++;
                          }
                          
                          if (currentBatters.length == 2) {
                            if (ball.batsmanId == currentBatters[0].playerId) {
                              b1Runs += ball.runs;
                              if (isLegalOrBye) b1Balls++;
                            } else if (ball.batsmanId == currentBatters[1].playerId) {
                              b2Runs += ball.runs;
                              if (isLegalOrBye) b2Balls++;
                            }
                          }
                        }
                        if (currentBatters.length == 2) {
                          pNames = '${currentBatters[0].playerName.split(' ').last} $b1Runs($b1Balls) & ${currentBatters[1].playerName.split(' ').last} $b2Runs($b2Balls)';
                        }
                      }
                      
                      return Container(
                        padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 12.h),
                        decoration: BoxDecoration(
                          border: Border(top: BorderSide(color: ThemeHelper.of(context).dividerColor, width: 1.w)),
                        ),
                        child: Row(
                          children: [
                            Flexible(
                              child: Text(
                                'PARTNERSHIP',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 11.sp, color: ThemeHelper.of(context).textSecondary, letterSpacing: 1),
                              ),
                            ),
                            SizedBox(width: 6.w),
                            Flexible(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  '$pRuns ($pBalls)',
                                  style: TextStyle(fontSize: 13.sp, color: ThemeHelper.of(context).textPrimary, fontWeight: FontWeight.w800),
                                ),
                              ),
                            ),
                            SizedBox(width: 8.w),
                            Expanded(
                              flex: 2,
                              child: Text(
                                pNames.toUpperCase(),
                                textAlign: TextAlign.end,
                                style: TextStyle(fontSize: 11.sp, color: ThemeHelper.of(context).textSecondary, fontWeight: FontWeight.w600),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      );
                    }
                  ),
              ],
            ),
          ),
          
          SizedBox(height: 16.h),
          
          // Last Wicket Card
          if (match.lastWicket != null)
            _buildLastWicketCard(match.lastWicket!),

          SizedBox(height: 24.h),

          // Bowler Section
          Container(
            decoration: BoxDecoration(
              color: ThemeHelper.of(context).cardBg,
              borderRadius: BorderRadius.circular(8.r),
              border: Border.all(color: ThemeHelper.of(context).dividerColor),
            ),
            child: Column(
              children: [
                _buildBowlerHeader(),
                _buildBowlerRow(currentBowler),
              ],
            ),
          ),
          
          SizedBox(height: 24.h),
          // Recent Balls Section
          _buildRecentBallsSection(),

          // DLS ball-by-ball equation (chase only)
          DlsBallByBallCard(match: match),

          SizedBox(height: 24.h),
           
          // Live Commentary Feed
          _buildLiveCommentaryFeed(),
          
          SizedBox(height: 30.h),
        ],
      ),
    );
  }

  // --- Match Recap UI ---

  Widget _buildMatchRecap(BuildContext context) {
    return SingleChildScrollView(
      controller: _scrollController,
      padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 20.h),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Match Summary Poster Button at top
          ElevatedButton.icon(
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => MatchSummaryPosterScreen(matchId: match.id),
                ),
              );
            },
            icon: Icon(Icons.auto_awesome, color: ThemeHelper.of(context).textPrimary),
            label: Text('Match Summary Poster', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16.sp)),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.primaryOrange,
              foregroundColor: Colors.white,
              padding: EdgeInsets.symmetric(vertical: 16.h),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12.r)),
              elevation: 2,
            ),
          ),
          SizedBox(height: 20.h),

          _buildResultBanner(),
          SizedBox(height: 20.h),
          
          _buildBestPerformerSection(),
          SizedBox(height: 20.h),
            
          _buildTopPerformances(),
          SizedBox(height: 20.h),
          
          _buildMatchHighlightsStats(),
          SizedBox(height: 20.h),
          
          _buildTurningPoint(),
          SizedBox(height: 20.h),
          
          _buildMiniScoreSummary(),

          // DLS ball-by-ball equation (chase only)
          DlsBallByBallCard(match: match),

          SizedBox(height: 24.h),
          
          _buildLiveCommentaryFeed(),
          SizedBox(height: 40.h),
        ],
      ),
    );
  }

  
  Widget _buildResultBanner() {
    final th = ThemeHelper.of(context);
    String resultText = 'Match Completed';

    if (match.matchFormat == 'Test' && match.result != null) {
      resultText = TestMatchEngine.formatMatchResult(match);
    } else if (match.result != null && match.result!.winner.isNotEmpty) {
      final lw = match.result!.winner.toLowerCase();
      if (lw == 'draw' || lw == 'match drawn') {
        resultText = 'Match Drawn';
      } else if (lw == 'tie' || lw == 'match tied') {
        resultText = 'Match Tied';
      } else {
        final margin = match.result!.margin.isNotEmpty ? ' by ${match.result!.margin}' : '';
        resultText = '${match.result!.winner} won$margin';
      }
    } else if (match.winnerTeamId != null && match.winnerTeamId!.isNotEmpty) {
      String winnerName = match.winnerTeamId == match.team1Id ? match.team1Name : match.team2Name;
      final margin = match.winningMarginField != null && match.winningMarginField!.isNotEmpty
          ? ' by ${match.winningMarginField}'
          : '';
      resultText = '$winnerName won$margin';
    }

    final isDrawOrTie = resultText.toLowerCase().contains('drawn') ||
        resultText.toLowerCase().contains('tied');
    final accent = isDrawOrTie ? Colors.blueGrey.shade600 : AppTheme.primaryOrange;

    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(vertical: 18.h, horizontal: 16.w),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            accent.withValues(alpha: th.isDark ? 0.2 : 0.1),
            th.cardBg,
          ],
        ),
        borderRadius: BorderRadius.circular(16.r),
        border: Border.all(color: accent.withValues(alpha: 0.35), width: 1.2),
        boxShadow: [
          BoxShadow(
            color: th.isDark ? Colors.transparent : accent.withValues(alpha: 0.08),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          Container(
            padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 4.h),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: th.isDark ? 0.24 : 0.14),
              borderRadius: BorderRadius.circular(20.r),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  isDrawOrTie ? Icons.handshake_rounded : Icons.emoji_events_rounded,
                  size: 14.sp,
                  color: accent,
                ),
                SizedBox(width: 6.w),
                Text(
                  '${match.matchFormat.toUpperCase()} • FINAL RESULT',
                  style: TextStyle(
                    fontSize: 10.5.sp,
                    fontWeight: FontWeight.w800,
                    color: accent,
                    letterSpacing: 0.8,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(height: 10.h),
          Text(
            resultText.toUpperCase(),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 18.sp,
              fontWeight: FontWeight.w900,
              color: accent,
              letterSpacing: 0.4,
            ),
          ),
          if ((match.target != null && match.target! > 0) ||
              match.matchFormat == 'Test') ...[
            SizedBox(height: 10.h),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8.w,
              runSpacing: 6.h,
              children: [
                if (match.target != null && match.target! > 0)
                  _buildBannerMetaChip(
                    th,
                    Icons.flag_outlined,
                    'Target: ${match.target}',
                  ),
                if (match.matchFormat == 'Test')
                  _buildBannerMetaChip(
                    th,
                    Icons.schedule_rounded,
                    TestMatchEngine.daySessionLabel(match),
                  ),
                if (match.matchFormat == 'Test' && match.followOnEnforced)
                  _buildBannerMetaChip(
                    th,
                    Icons.replay_rounded,
                    'Follow-on Enforced',
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildBannerMetaChip(ThemeHelper th, IconData icon, String label) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 4.h),
      decoration: BoxDecoration(
        color: th.isDark ? Colors.white.withValues(alpha: 0.06) : Colors.black.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(20.r),
        border: Border.all(color: th.dividerColor),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13.sp, color: th.textSecondary),
          SizedBox(width: 5.w),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: th.textSecondary,
                fontWeight: FontWeight.w700,
                fontSize: 12.sp,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopPerformances() {
    Widget buildSectionHeader(String badgeText) {
      return Padding(
        padding: EdgeInsets.only(left: 4.w, bottom: 12.h),
        child: Wrap(
          spacing: 8.w,
          runSpacing: 4.h,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text('Top Performances', style: TextStyle(fontSize: 18.sp, fontWeight: FontWeight.bold)),
            Container(
              padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 3.h),
              decoration: BoxDecoration(
                color: AppTheme.primaryOrange.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10.r),
              ),
              child: Text(
                badgeText,
                style: TextStyle(
                  fontSize: 10.sp,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.primaryOrange,
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (match.matchFormat == 'Test') {
      final batters = TestMatchEngine.topBatters(match);
      final bowlers = TestMatchEngine.topBowlers(match);
      final topBatter = batters.isNotEmpty ? batters.first : null;
      final topBowler = bowlers.isNotEmpty ? bowlers.first : null;

      final allBatAggs = TestMatchEngine.aggregatePlayerPerformances(match)
          .where((p) => p.battingInnings.isNotEmpty && p.totalBalls > 0)
          .toList();
      final eligibleSr = allBatAggs.where((p) => p.totalBalls >= 10).toList();
      final srPool = eligibleSr.isNotEmpty ? eligibleSr : allBatAggs;
      srPool.sort((a, b) => b.strikeRate.compareTo(a.strikeRate));
      final bestSr = srPool.isNotEmpty ? srPool.first : null;

      if (topBatter == null && topBowler == null && bestSr == null) {
        return const SizedBox.shrink();
      }

      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          buildSectionHeader('All Innings'),
          if (topBatter != null)
            _buildPerformanceCard(
              title: topBatter.battingInnings.length > 1
                  ? 'TOP BATTER (BOTH INNINGS)'
                  : 'TOP BATTER',
              playerName: topBatter.playerName,
              playerId: topBatter.playerId,
              teamName: topBatter.teamName,
              primaryStat: '${topBatter.totalRuns} (${topBatter.totalBalls})',
              secondaryStat: 'SR ${topBatter.strikeRate.toStringAsFixed(1)}',
              breakdown: topBatter.battingInnings.length > 1
                  ? topBatter.battingBreakdown
                  : '${topBatter.totalFours}x4 • ${topBatter.totalSixes}x6',
              accentColor: AppTheme.primaryOrange,
              categoryIcon: Icons.sports_cricket_rounded,
            ),
          if (topBowler != null)
            _buildPerformanceCard(
              title: topBowler.bowlingInnings.length > 1
                  ? 'TOP BOWLER (BOTH INNINGS)'
                  : 'TOP BOWLER',
              playerName: topBowler.playerName,
              playerId: topBowler.playerId,
              teamName: topBowler.teamName,
              primaryStat: '${topBowler.totalWickets}/${topBowler.totalRunsConceded}',
              secondaryStat: '${topBowler.oversDisplay} ov • ${topBowler.totalMaidens}M',
              breakdown: topBowler.bowlingInnings.length > 1
                  ? '${topBowler.bowlingBreakdown} • Econ ${topBowler.economy.toStringAsFixed(2)}'
                  : 'Econ ${topBowler.economy.toStringAsFixed(2)}',
              accentColor: Colors.blue.shade600,
              categoryIcon: Icons.sports_baseball_rounded,
            ),
          if (bestSr != null)
            _buildPerformanceCard(
              title: 'BEST STRIKE RATE',
              playerName: bestSr.playerName,
              playerId: bestSr.playerId,
              teamName: bestSr.teamName,
              primaryStat: 'SR ${bestSr.strikeRate.toStringAsFixed(1)}',
              secondaryStat: '${bestSr.totalRuns} off ${bestSr.totalBalls}',
              breakdown: bestSr.battingInnings.length > 1
                  ? bestSr.battingBreakdown
                  : '${bestSr.totalFours}x4 • ${bestSr.totalSixes}x6',
              accentColor: Colors.purple.shade600,
              categoryIcon: Icons.bolt_rounded,
            ),
        ],
      );
    }

    final team1ScoreToUse = match.isSuperOver && match.mainMatchScores != null
        ? match.mainMatchScores!['team1']!
        : match.team1Score;
    final team2ScoreToUse = match.isSuperOver && match.mainMatchScores != null
        ? match.mainMatchScores!['team2']!
        : match.team2Score;

    final allBatters = <({BatterStats stats, String teamName})>[
      for (final b in team1ScoreToUse.batters) (stats: b, teamName: match.team1Name),
      for (final b in team2ScoreToUse.batters) (stats: b, teamName: match.team2Name),
    ];
    final allBowlers = <({BowlerStats stats, String teamName})>[
      for (final bw in team1ScoreToUse.bowlers) (stats: bw, teamName: match.team2Name),
      for (final bw in team2ScoreToUse.bowlers) (stats: bw, teamName: match.team1Name),
    ];

    ({BatterStats stats, String teamName})? topBatter;
    if (allBatters.isNotEmpty) {
      allBatters.sort((a, b) {
        if (a.stats.runs != b.stats.runs) return b.stats.runs.compareTo(a.stats.runs);
        return a.stats.balls.compareTo(b.stats.balls);
      });
      if (allBatters.first.stats.runs > 0 || allBatters.first.stats.balls > 0) {
        topBatter = allBatters.first;
      }
    }

    ({BowlerStats stats, String teamName})? topBowler;
    if (allBowlers.isNotEmpty) {
      allBowlers.sort((a, b) {
        if (a.stats.wickets != b.stats.wickets) {
          return b.stats.wickets.compareTo(a.stats.wickets);
        }
        if (a.stats.runs != b.stats.runs) return a.stats.runs.compareTo(b.stats.runs);
        return a.stats.balls.compareTo(b.stats.balls);
      });
      if (allBowlers.first.stats.wickets > 0 || allBowlers.first.stats.balls > 0) {
        topBowler = allBowlers.first;
      }
    }

    ({BatterStats stats, String teamName})? bestSrBatter;
    final eligibleBatters = allBatters.where((b) => b.stats.balls >= 10).toList();
    final srPool = eligibleBatters.isNotEmpty
        ? eligibleBatters
        : allBatters.where((b) => b.stats.balls > 0).toList();
    if (srPool.isNotEmpty) {
      srPool.sort((a, b) => b.stats.strikeRate.compareTo(a.stats.strikeRate));
      bestSrBatter = srPool.first;
    }

    if (topBatter == null && topBowler == null && bestSrBatter == null) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        buildSectionHeader('Match Leaders'),
        if (topBatter != null)
          _buildPerformanceCard(
            title: 'TOP BATTER',
            playerName: topBatter.stats.playerName,
            playerId: topBatter.stats.playerId,
            teamName: topBatter.teamName,
            primaryStat:
                '${topBatter.stats.runs}${topBatter.stats.isOut ? '' : '*'} (${topBatter.stats.balls})',
            secondaryStat: 'SR ${topBatter.stats.strikeRate.toStringAsFixed(1)}',
            breakdown: '${topBatter.stats.fours}x4 • ${topBatter.stats.sixes}x6',
            accentColor: AppTheme.primaryOrange,
            categoryIcon: Icons.sports_cricket_rounded,
          ),
        if (topBowler != null)
          _buildPerformanceCard(
            title: 'TOP BOWLER',
            playerName: topBowler.stats.playerName,
            playerId: topBowler.stats.playerId,
            teamName: topBowler.teamName,
            primaryStat: '${topBowler.stats.wickets}/${topBowler.stats.runs}',
            secondaryStat: '${topBowler.stats.oversDisplay} ov • ${topBowler.stats.maidens}M',
            breakdown: 'Econ ${topBowler.stats.economy.toStringAsFixed(2)}',
            accentColor: Colors.blue.shade600,
            categoryIcon: Icons.sports_baseball_rounded,
          ),
        if (bestSrBatter != null)
          _buildPerformanceCard(
            title: 'BEST STRIKE RATE',
            playerName: bestSrBatter.stats.playerName,
            playerId: bestSrBatter.stats.playerId,
            teamName: bestSrBatter.teamName,
            primaryStat: 'SR ${bestSrBatter.stats.strikeRate.toStringAsFixed(1)}',
            secondaryStat:
                '${bestSrBatter.stats.runs}${bestSrBatter.stats.isOut ? '' : '*'} off ${bestSrBatter.stats.balls}',
            breakdown: '${bestSrBatter.stats.fours}x4 • ${bestSrBatter.stats.sixes}x6',
            accentColor: Colors.purple.shade600,
            categoryIcon: Icons.bolt_rounded,
          ),
      ],
    );
  }

  Widget _buildPerformanceCard({
    required String title,
    required String playerName,
    required String playerId,
    required String primaryStat,
    required String secondaryStat,
    String? teamName,
    String? breakdown,
    Color accentColor = AppTheme.primaryOrange,
    IconData categoryIcon = Icons.star_rounded,
  }) {
    final th = ThemeHelper.of(context);
    final effectiveId = playerId.isNotEmpty ? playerId : playerName;
    final cleanTeam = (teamName ?? '').trim();
    final cleanBreakdown = (breakdown ?? '').trim();

    return GestureDetector(
      onTap: () {
        if (effectiveId.isNotEmpty) {
          _navigateToPlayerProfile(effectiveId, context);
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Player profile is not available or not linked.')),
          );
        }
      },
      child: Container(
        margin: EdgeInsets.only(bottom: 12.h),
        padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 14.h),
        decoration: BoxDecoration(
          color: th.cardBg,
          borderRadius: BorderRadius.circular(14.r),
          border: Border.all(
            color: accentColor.withValues(alpha: th.isDark ? 0.35 : 0.22),
          ),
          boxShadow: [
            BoxShadow(
              color: th.isDark ? Colors.transparent : Colors.black.withValues(alpha: 0.04),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: accentColor.withValues(alpha: 0.45), width: 1.5),
                  ),
                  child: PlayerAvatarWidget(
                    playerId: effectiveId,
                    playerName: playerName,
                    size: 46.sp,
                    enableProfileView: true,
                  ),
                ),
                Positioned(
                  right: -2,
                  bottom: -2,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: accentColor,
                      shape: BoxShape.circle,
                      border: Border.all(color: th.cardBg, width: 1.5),
                    ),
                    child: Icon(categoryIcon, size: 10.sp, color: Colors.white),
                  ),
                ),
              ],
            ),
            SizedBox(width: 12.w),
            Expanded(
              flex: 3,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Wrap(
                    spacing: 6.w,
                    runSpacing: 4.h,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Container(
                        padding: EdgeInsets.symmetric(horizontal: 7.w, vertical: 2.h),
                        decoration: BoxDecoration(
                          color: accentColor.withValues(alpha: th.isDark ? 0.22 : 0.1),
                          borderRadius: BorderRadius.circular(6.r),
                        ),
                        child: Text(
                          title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: accentColor,
                            fontSize: 10.sp,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.6,
                          ),
                        ),
                      ),
                      if (cleanTeam.isNotEmpty)
                        Container(
                          padding: EdgeInsets.symmetric(horizontal: 6.w, vertical: 2.h),
                          decoration: BoxDecoration(
                            color: th.isDark
                                ? Colors.white.withValues(alpha: 0.08)
                                : Colors.black.withValues(alpha: 0.05),
                            borderRadius: BorderRadius.circular(6.r),
                          ),
                          child: Text(
                            cleanTeam,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: th.textSecondary,
                              fontSize: 10.sp,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                    ],
                  ),
                  SizedBox(height: 5.h),
                  Text(
                    playerName,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: th.textPrimary,
                      fontSize: 15.5.sp,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (cleanBreakdown.isNotEmpty) ...[
                    SizedBox(height: 3.h),
                    Text(
                      cleanBreakdown,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: th.textSecondary,
                        fontSize: 11.5.sp,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            SizedBox(width: 8.w),
            Flexible(
              flex: 2,
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 8.h),
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: th.isDark ? 0.16 : 0.07),
                  borderRadius: BorderRadius.circular(10.r),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      primaryStat,
                      textAlign: TextAlign.right,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 15.sp,
                        color: accentColor,
                      ),
                    ),
                    SizedBox(height: 2.h),
                    Text(
                      secondaryStat,
                      textAlign: TextAlign.right,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 11.sp,
                        color: th.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMatchHighlightsStats() {
    int totalSixes = 0;
    int totalFours = 0;
    int totalExtras = 0;
    int totalWickets = 0;

    if (match.matchFormat == 'Test') {
      for (final inn in TestMatchEngine.resolveInnings(match)) {
        for (final b in inn.score.batters) {
          totalSixes += b.sixes;
          totalFours += b.fours;
        }
        totalExtras += inn.score.extras.total;
        totalWickets += inn.score.wickets;
      }
    } else {
      final team1ScoreToUse = match.isSuperOver && match.mainMatchScores != null
          ? match.mainMatchScores!['team1']!
          : match.team1Score;
      final team2ScoreToUse = match.isSuperOver && match.mainMatchScores != null
          ? match.mainMatchScores!['team2']!
          : match.team2Score;

      for (var b in team1ScoreToUse.batters) {
        totalSixes += b.sixes;
        totalFours += b.fours;
      }
      for (var b in team2ScoreToUse.batters) {
        totalSixes += b.sixes;
        totalFours += b.fours;
      }
      totalExtras = team1ScoreToUse.extras.total + team2ScoreToUse.extras.total;
      totalWickets = team1ScoreToUse.wickets + team2ScoreToUse.wickets;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.only(left: 4.w, bottom: 12.h),
          child: Text('Match Highlights', style: TextStyle(fontSize: 18.sp, fontWeight: FontWeight.bold)),
        ),
        Row(
          children: [
            Expanded(child: _buildHighlightGridCard('🔥 Total Fours', '$totalFours', AppTheme.primaryOrange)),
            SizedBox(width: 12.w),
            Expanded(child: _buildHighlightGridCard('💥 Total Sixes', '$totalSixes', Colors.purple)),
          ],
        ),
        SizedBox(height: 12.h),
        Row(
          children: [
             Expanded(child: _buildHighlightGridCard('🎁 Extras Given', '$totalExtras', Colors.teal)),
             SizedBox(width: 12.w),
             Expanded(child: _buildHighlightGridCard('🎯 Total Wickets', '$totalWickets', Colors.red)),
          ],
        )
      ],
    );
  }

  Widget _buildHighlightGridCard(String label, String value, Color themeColor) {
    return Container(
      padding: EdgeInsets.symmetric(vertical: 20.h, horizontal: 16.w),
      decoration: BoxDecoration(
        color: ThemeHelper.of(context).cardBg,
        borderRadius: BorderRadius.circular(16.r),
        border: Border.all(color: themeColor.withOpacity(0.1), width: 2.w),
        boxShadow: [
          BoxShadow(color: ThemeHelper.of(context).isDark ? Colors.transparent : themeColor.withOpacity(0.05), blurRadius: 8, offset: Offset(0, 4)),
        ],
      ),
      child: Column(
        children: [
          Text(value, style: TextStyle(fontSize: 28.sp, fontWeight: FontWeight.w900, color: themeColor)),
          SizedBox(height: 6.h),
          Text(label, textAlign: TextAlign.center, style: TextStyle(fontSize: 13.sp, fontWeight: FontWeight.w600, color: ThemeHelper.of(context).textSecondary)),
        ],
      ),
    );
  }

  Widget _buildTurningPoint() {
    // A simple heuristic: find the over with the most wickets.
    // If no wickets, find over with most runs.
    if (match.ballByBall.isEmpty) return SizedBox.shrink();

    Map<int, int> wicketsPerOver = {};
    Map<int, int> runsPerOver = {};
    
    for (var ball in match.ballByBall) {
      wicketsPerOver[ball.overNumber] = (wicketsPerOver[ball.overNumber] ?? 0) + (ball.wicket != null ? 1 : 0);
      runsPerOver[ball.overNumber] = (runsPerOver[ball.overNumber] ?? 0) + ball.runs + ball.extraRuns;
    }

    int maxWickets = 0;
    int maxWicketsOver = -1;
    
    wicketsPerOver.forEach((over, wickets) {
      if (wickets > maxWickets) {
        maxWickets = wickets;
        maxWicketsOver = over;
      }
    });

    String turningPointText = '';
    if (maxWickets >= 2) {
       turningPointText = 'Over ${maxWicketsOver + 1} – $maxWickets wickets fell, changing the momentum!';
    } else {
       // Fallback to highest run over if no multi-wicket overs
       int maxRuns = 0;
       int maxRunsOver = -1;
       runsPerOver.forEach((over, runs) {
         if (runs > maxRuns) {
           maxRuns = runs;
           maxRunsOver = over;
         }
       });
       if (maxRuns > 15) {
          turningPointText = 'Over ${maxRunsOver + 1} – A massive $maxRuns runs were scored, accelerating the innings!';
       } else {
          return SizedBox.shrink(); // No clear turning point found
       }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.only(left: 4.w, bottom: 12.h),
          child: Text('Turning Point', style: TextStyle(fontSize: 18.sp, fontWeight: FontWeight.bold)),
        ),
        Container(
          padding: EdgeInsets.all(20.w),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: ThemeHelper.of(context).isDark
                  ? const [Color(0xFF2D1E10), Color(0xFF1F160E)]
                  : const [Color(0xFFFFF3E0), Color(0xFFFFE0B2)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(16.r),
            border: Border.all(color: AppTheme.primaryOrange.withValues(alpha: 0.5)),
            boxShadow: [
              BoxShadow(
                color: AppTheme.primaryOrange.withValues(alpha: 0.15),
                blurRadius: 10,
                offset: Offset(0, 4),
              ),
            ]
          ),
          child: Row(
            children: [
              Container(
                padding: EdgeInsets.all(10.w),
                decoration: BoxDecoration(
                  color: AppTheme.primaryOrange,
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.show_chart, color: Colors.white, size: 28.sp),
              ),
              SizedBox(width: 16.w),
              Expanded(
                child: Text(
                  turningPointText,
                  style: TextStyle(
                    fontSize: 15.sp,
                    height: 1.4,
                    fontWeight: FontWeight.w700,
                    color: ThemeHelper.of(context).isDark
                        ? const Color(0xFFFFB74D)
                        : const Color(0xFFE65100),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMiniScoreSummary() {
    if (match.matchFormat == 'Test') {
      final innings = TestMatchEngine.resolveInnings(match);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.only(left: 4.w, bottom: 12.h),
            child: Text('Innings Summary', style: TextStyle(fontSize: 18.sp, fontWeight: FontWeight.bold)),
          ),
          Container(
            padding: EdgeInsets.all(16.w),
            decoration: BoxDecoration(
              color: ThemeHelper.of(context).cardBg,
              borderRadius: BorderRadius.circular(12.r),
              border: Border.all(color: ThemeHelper.of(context).dividerColor),
            ),
            child: Column(
              children: innings.asMap().entries.map((entry) {
                final idx = entry.key;
                final inn = entry.value;
                return Column(
                  children: [
                    if (idx > 0) Divider(height: 20.h),
                    _buildMiniTeamRow(
                      TestMatchEngine.inningsLabel(inn),
                      inn.score,
                    ),
                  ],
                );
              }).toList(),
            ),
          ),
        ],
      );
    }

    final team1ScoreToUse = match.isSuperOver && match.mainMatchScores != null
        ? match.mainMatchScores!['team1']!
        : match.team1Score;
    final team2ScoreToUse = match.isSuperOver && match.mainMatchScores != null
        ? match.mainMatchScores!['team2']!
        : match.team2Score;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.only(left: 4.w, bottom: 12.h),
          child: Text('Innings Summary', style: TextStyle(fontSize: 18.sp, fontWeight: FontWeight.bold)),
        ),
        Container(
          padding: EdgeInsets.all(16.w),
          decoration: BoxDecoration(
            color: ThemeHelper.of(context).cardBg,
            borderRadius: BorderRadius.circular(12.r),
            border: Border.all(color: ThemeHelper.of(context).dividerColor),
          ),
          child: Column(
            children: [
              _buildMiniTeamRow(match.team1Name, team1ScoreToUse),
              Divider(height: 24.h),
              _buildMiniTeamRow(match.team2Name, team2ScoreToUse),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMiniTeamRow(String teamName, TeamScore score) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            teamName,
            style: TextStyle(fontSize: 16.sp, fontWeight: FontWeight.w500),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        SizedBox(width: 12.w),
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: Text(
              '${score.scoreDisplay} (${score.oversDisplay})',
              style: TextStyle(fontSize: 16.sp, fontWeight: FontWeight.bold),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTestSummaryBanner(BuildContext context, MatchModel m) {
    final th = ThemeHelper.of(context);
    final sit = TestMatchEngine.computeSituation(m);
    final innings = TestMatchEngine.resolveInnings(m);

    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(14.w),
      decoration: BoxDecoration(
        color: th.cardBg,
        borderRadius: BorderRadius.circular(12.r),
        border: Border.all(color: AppTheme.primaryOrange.withOpacity(0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6.w,
            runSpacing: 6.h,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 3.h),
                decoration: BoxDecoration(
                  color: AppTheme.primaryOrange.withOpacity(0.14),
                  borderRadius: BorderRadius.circular(6.r),
                ),
                child: Text(
                  TestMatchEngine.daySessionLabel(m),
                  style: TextStyle(
                    fontSize: 11.sp,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.primaryOrange,
                  ),
                ),
              ),
              if (m.followOnEnforced)
                Container(
                  padding: EdgeInsets.symmetric(horizontal: 7.w, vertical: 3.h),
                  decoration: BoxDecoration(
                    color: Colors.amber.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(6.r),
                  ),
                  child: Text(
                    'Follow-on Enforced',
                    style: TextStyle(fontSize: 10.sp, fontWeight: FontWeight.bold, color: Colors.amber[900]),
                  ),
                ),
            ],
          ),
          SizedBox(height: 10.h),
          ...innings.map((inn) {
            final isActive = inn.inningsNumber == m.currentInnings && inn.status == 'in_progress';
            return Padding(
              padding: EdgeInsets.only(bottom: 4.h),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      TestMatchEngine.inningsLabel(inn),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.sp,
                        fontWeight: isActive ? FontWeight.w800 : FontWeight.w600,
                        color: th.textPrimary,
                      ),
                    ),
                  ),
                  SizedBox(width: 8.w),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Text(
                        '${inn.scoreWithDeclared} (${inn.score.oversDisplay} ov)',
                        style: TextStyle(
                          fontSize: 13.sp,
                          fontWeight: FontWeight.w800,
                          color: isActive ? AppTheme.primaryOrange : th.textPrimary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
          SizedBox(height: 6.h),
          Text(
            sit.headline,
            style: TextStyle(
              fontSize: 13.sp,
              fontWeight: FontWeight.w800,
              color: AppTheme.primaryOrange,
            ),
          ),
          if (sit.chaseText != null && sit.leadTrailText.isNotEmpty && m.currentInnings == 4)
            Padding(
              padding: EdgeInsets.only(top: 2.h),
              child: Text(
                sit.leadTrailText,
                style: TextStyle(fontSize: 11.5.sp, color: th.textSecondary, fontWeight: FontWeight.w600),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildBestPerformerSection() {
    // Only show Player of the Match section after match is completed
    if (match.status != 'completed') {
      return SizedBox.shrink();
    }

    if (match.matchFormat == 'Test') {
      final declared = (match.result?.manOfMatch ?? '').trim();
      final TestPlayerAggregate? agg = declared.isNotEmpty
          ? TestMatchEngine.findPlayerAggregate(match, declared)
          : TestMatchEngine.calculateManOfMatch(match, winnerTeamId: match.winnerTeamId);
      final displayName = declared.isNotEmpty ? declared : (agg?.playerName ?? '');
      if (displayName.isEmpty) return const SizedBox.shrink();
      final batStat = agg != null && agg.momBattingSummary.isNotEmpty ? agg.momBattingSummary : null;
      final bowlStat = agg != null && agg.momBowlingSummary.isNotEmpty ? agg.momBowlingSummary : null;
      return _buildPlayerOfTheMatchCard(
        displayName,
        agg?.playerId.isNotEmpty == true ? agg!.playerId : displayName,
        'PLAYER OF THE MATCH',
        batStat,
        bowlStat,
        teamName: agg?.teamName,
      );
    }

    final team1ScoreToUse = match.isSuperOver && match.mainMatchScores != null
        ? match.mainMatchScores!['team1']!
        : match.team1Score;
    final team2ScoreToUse = match.isSuperOver && match.mainMatchScores != null
        ? match.mainMatchScores!['team2']!
        : match.team2Score;

    ({String playerId, String teamName, String? batStat, String? bowlStat})
        resolvePlayerStats(String targetName) {
      final q = targetName.trim().toLowerCase();
      bool isMatch(String n) {
        final s = n.trim().toLowerCase();
        return s.isNotEmpty && (s == q || s.contains(q) || q.contains(s));
      }

      String id = '';
      String team = '';
      String? bat;
      String? bowl;

      for (final b in team1ScoreToUse.batters) {
        if (isMatch(b.playerName)) {
          if (b.playerId.isNotEmpty) id = b.playerId;
          team = match.team1Name;
          if (b.runs > 0 || b.balls > 0) {
            bat = '${b.runs}${b.isOut ? '' : '*'} (${b.balls})';
          }
          break;
        }
      }
      if (bat == null && team.isEmpty) {
        for (final b in team2ScoreToUse.batters) {
          if (isMatch(b.playerName)) {
            if (b.playerId.isNotEmpty) id = b.playerId;
            team = match.team2Name;
            if (b.runs > 0 || b.balls > 0) {
              bat = '${b.runs}${b.isOut ? '' : '*'} (${b.balls})';
            }
            break;
          }
        }
      }
      for (final bw in team1ScoreToUse.bowlers) {
        if (isMatch(bw.playerName)) {
          if (id.isEmpty && bw.playerId.isNotEmpty) id = bw.playerId;
          if (team.isEmpty) team = match.team2Name;
          if (bw.wickets > 0 || bw.balls > 0 || bw.overs > 0) {
            bowl = '${bw.wickets}/${bw.runs} (${bw.oversDisplay} ov)';
          }
          break;
        }
      }
      if (bowl == null) {
        for (final bw in team2ScoreToUse.bowlers) {
          if (isMatch(bw.playerName)) {
            if (id.isEmpty && bw.playerId.isNotEmpty) id = bw.playerId;
            if (team.isEmpty) team = match.team1Name;
            if (bw.wickets > 0 || bw.balls > 0 || bw.overs > 0) {
              bowl = '${bw.wickets}/${bw.runs} (${bw.oversDisplay} ov)';
            }
            break;
          }
        }
      }
      if (id.isEmpty) {
        for (final ball in match.ballByBall) {
          if (isMatch(ball.batsmanName) && ball.batsmanId.isNotEmpty) {
            id = ball.batsmanId;
            break;
          }
          if (isMatch(ball.bowlerName) && ball.bowlerId.isNotEmpty) {
            id = ball.bowlerId;
            break;
          }
        }
      }
      if (id.isEmpty) id = targetName.trim();
      return (playerId: id, teamName: team, batStat: bat, bowlStat: bowl);
    }

    // 1. Check if Man of the Match is declared
    if (match.result?.manOfMatch != null && match.result!.manOfMatch.trim().isNotEmpty) {
      final declaredName = match.result!.manOfMatch.trim();
      final info = resolvePlayerStats(declaredName);
      return _buildPlayerOfTheMatchCard(
        declaredName,
        info.playerId,
        'PLAYER OF THE MATCH',
        info.batStat,
        info.bowlStat,
        teamName: info.teamName,
      );
    }

    // 2. Auto-select Player of the Match across winning team (or both teams on tie/draw)
    TeamScore? winningBatScore;
    TeamScore? winningBowlScore;
    String winningTeamName = '';
    if (match.winnerTeamId == match.team1Id) {
      winningBatScore = team1ScoreToUse;
      winningBowlScore = team2ScoreToUse;
      winningTeamName = match.team1Name;
    } else if (match.winnerTeamId == match.team2Id) {
      winningBatScore = team2ScoreToUse;
      winningBowlScore = team1ScoreToUse;
      winningTeamName = match.team2Name;
    } else if (team1ScoreToUse.runs > team2ScoreToUse.runs) {
      winningBatScore = team1ScoreToUse;
      winningBowlScore = team2ScoreToUse;
      winningTeamName = match.team1Name;
    } else if (team2ScoreToUse.runs > team1ScoreToUse.runs) {
      winningBatScore = team2ScoreToUse;
      winningBowlScore = team1ScoreToUse;
      winningTeamName = match.team2Name;
    }

    final candidatesBat = winningBatScore != null
        ? winningBatScore.batters
        : [...team1ScoreToUse.batters, ...team2ScoreToUse.batters];
    final candidatesBowl = winningBowlScore != null
        ? winningBowlScore.bowlers
        : [...team1ScoreToUse.bowlers, ...team2ScoreToUse.bowlers];

    final Map<String, ({String name, String id, double pts})> scores = {};
    for (final b in candidatesBat) {
      final key = b.playerId.isNotEmpty ? b.playerId : b.playerName.trim().toLowerCase();
      if (key.isEmpty) continue;
      final pts = (b.runs * 1.0) + b.fours + (b.sixes * 2.0);
      final prev = scores[key];
      scores[key] = (
        name: b.playerName,
        id: b.playerId.isNotEmpty ? b.playerId : (prev?.id ?? ''),
        pts: (prev?.pts ?? 0) + pts,
      );
    }
    for (final bw in candidatesBowl) {
      final key = bw.playerId.isNotEmpty ? bw.playerId : bw.playerName.trim().toLowerCase();
      if (key.isEmpty) continue;
      final pts = (bw.wickets * 20.0) + (bw.maidens * 10.0);
      final prev = scores[key];
      scores[key] = (
        name: prev?.name ?? bw.playerName,
        id: bw.playerId.isNotEmpty ? bw.playerId : (prev?.id ?? ''),
        pts: (prev?.pts ?? 0) + pts,
      );
    }
    if (scores.isEmpty) return const SizedBox.shrink();

    final ranked = scores.values.toList()..sort((a, b) => b.pts.compareTo(a.pts));
    final best = ranked.first;
    if (best.pts <= 0) return const SizedBox.shrink();
    final info = resolvePlayerStats(best.name);

    return _buildPlayerOfTheMatchCard(
      best.name,
      best.id.isNotEmpty ? best.id : info.playerId,
      'PLAYER OF THE MATCH',
      info.batStat,
      info.bowlStat,
      teamName: info.teamName.isNotEmpty ? info.teamName : winningTeamName,
    );
  }

  Widget _buildPlayerOfTheMatchCard(
    String playerName,
    String playerId,
    String title,
    String? stat1,
    String? stat2, {
    String? teamName,
  }) {
    final th = ThemeHelper.of(context);
    final effectiveId = playerId.isNotEmpty ? playerId : playerName;
    final cleanTeam = (teamName ?? '').trim();
    final gold = Colors.amber.shade700;

    return GestureDetector(
      onTap: () {
        if (effectiveId.isNotEmpty) {
          _navigateToPlayerProfile(effectiveId, context);
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Player profile is not available or not linked.')),
          );
        }
      },
      child: Container(
        width: double.infinity,
        padding: EdgeInsets.all(16.w),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              th.isDark ? const Color(0xFF2B2212) : const Color(0xFFFFFBEB),
              th.cardBg,
            ],
          ),
          borderRadius: BorderRadius.circular(16.r),
          border: Border.all(
            color: Colors.amber.withValues(alpha: th.isDark ? 0.4 : 0.45),
            width: 1.3,
          ),
          boxShadow: [
            BoxShadow(
              color: th.isDark ? Colors.transparent : Colors.amber.withValues(alpha: 0.1),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  padding: const EdgeInsets.all(2.5),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.amber.shade600, width: 2),
                  ),
                  child: PlayerAvatarWidget(
                    playerId: effectiveId,
                    playerName: playerName,
                    size: 54.sp,
                    enableProfileView: true,
                  ),
                ),
                Positioned(
                  right: -2,
                  bottom: -2,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: Colors.amber.shade600,
                      shape: BoxShape.circle,
                      border: Border.all(color: th.cardBg, width: 1.5),
                    ),
                    child: Icon(Icons.star_rounded, size: 12.sp, color: Colors.white),
                  ),
                ),
              ],
            ),
            SizedBox(width: 14.w),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Wrap(
                    spacing: 6.w,
                    runSpacing: 4.h,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Container(
                        padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 3.h),
                        decoration: BoxDecoration(
                          color: Colors.amber.withValues(alpha: th.isDark ? 0.25 : 0.18),
                          borderRadius: BorderRadius.circular(6.r),
                        ),
                        child: Text(
                          title.toUpperCase(),
                          style: TextStyle(
                            color: th.isDark ? Colors.amber.shade300 : Colors.amber.shade900,
                            fontSize: 10.sp,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ),
                      if (cleanTeam.isNotEmpty)
                        Container(
                          padding: EdgeInsets.symmetric(horizontal: 7.w, vertical: 3.h),
                          decoration: BoxDecoration(
                            color: th.isDark
                                ? Colors.white.withValues(alpha: 0.08)
                                : Colors.black.withValues(alpha: 0.05),
                            borderRadius: BorderRadius.circular(6.r),
                          ),
                          child: Text(
                            cleanTeam,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: th.textSecondary,
                              fontSize: 10.sp,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                    ],
                  ),
                  SizedBox(height: 6.h),
                  Text(
                    playerName,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: th.textPrimary,
                      fontSize: 18.sp,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  if (stat1 != null || stat2 != null) ...[
                    SizedBox(height: 8.h),
                    Wrap(
                      spacing: 8.w,
                      runSpacing: 6.h,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (stat1 != null)
                          _buildMomStatPill(
                            th,
                            Icons.sports_cricket_rounded,
                            stat1,
                            AppTheme.primaryOrange,
                          ),
                        if (stat2 != null)
                          _buildMomStatPill(
                            th,
                            Icons.sports_baseball_rounded,
                            stat2,
                            Colors.blue.shade600,
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            SizedBox(width: 8.w),
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: gold.withValues(alpha: th.isDark ? 0.18 : 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.chevron_right_rounded,
                size: 18.sp,
                color: th.isDark ? Colors.amber.shade300 : Colors.amber.shade900,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMomStatPill(ThemeHelper th, IconData icon, String text, Color accent) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 9.w, vertical: 5.h),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: th.isDark ? 0.16 : 0.08),
        borderRadius: BorderRadius.circular(8.r),
        border: Border.all(color: accent.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13.sp, color: accent),
          SizedBox(width: 5.w),
          Flexible(
            child: Text(
              text,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: th.textPrimary,
                fontWeight: FontWeight.w700,
                fontSize: 12.sp,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBatterHeader() {
    final th = ThemeHelper.of(context);
    final headerBg = th.isDark ? th.containerColor : const Color(0xFFF3F5FC);
    final headerFg = th.isDark ? th.textPrimary : const Color(0xFF1A3365);
    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 14.h),
      decoration: BoxDecoration(
        color: headerBg,
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(8.r),
          topRight: Radius.circular(8.r),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
           Expanded(
             flex: 2,
             child: Text(
               'BATTER',
               style: TextStyle(fontSize: 12.sp, fontWeight: FontWeight.w900, color: headerFg, letterSpacing: 1),
               maxLines: 1,
               overflow: TextOverflow.ellipsis,
             ),
           ),
           SizedBox(width: 6.w),
           Flexible(
             flex: 3,
             child: FittedBox(
               fit: BoxFit.scaleDown,
               alignment: Alignment.centerRight,
               child: Row(
                 mainAxisSize: MainAxisSize.min,
                 children: [
                    SizedBox(width: 35.w, child: FittedBox(fit: BoxFit.scaleDown, child: Text("R", textAlign: TextAlign.center, style: TextStyle(fontSize: 12.sp, fontWeight: FontWeight.bold, color: headerFg)))),
                    SizedBox(width: 35.w, child: FittedBox(fit: BoxFit.scaleDown, child: Text("B", textAlign: TextAlign.center, style: TextStyle(fontSize: 12.sp, fontWeight: FontWeight.bold, color: headerFg)))),
                    SizedBox(width: 35.w, child: FittedBox(fit: BoxFit.scaleDown, child: Text("4S", textAlign: TextAlign.center, style: TextStyle(fontSize: 12.sp, fontWeight: FontWeight.bold, color: headerFg)))),
                    SizedBox(width: 35.w, child: FittedBox(fit: BoxFit.scaleDown, child: Text("6S", textAlign: TextAlign.center, style: TextStyle(fontSize: 12.sp, fontWeight: FontWeight.bold, color: headerFg)))),
                    SizedBox(width: 45.w, child: FittedBox(fit: BoxFit.scaleDown, child: Text("SR", textAlign: TextAlign.center, style: TextStyle(fontSize: 12.sp, fontWeight: FontWeight.bold, color: headerFg)))),
                 ],
               ),
             ),
           )
        ],
      ),
    );
  }

  Widget _buildBatterRow(BatterStats batter) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 16.h),
      decoration: BoxDecoration(
        color: batter.isOnStrike ? (ThemeHelper.of(context).isDark ? Color(0xFF3E2723) : const Color(0xFFFFF7E6)) : ThemeHelper.of(context).cardBg,
        border: Border(bottom: BorderSide(color: ThemeHelper.of(context).dividerColor)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            flex: 2,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _navigateToPlayerProfile(batter.playerId, context),
              child: Row(
                children: [
                  Flexible(
                    child: Text(
                      batter.playerName,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14.sp,
                        color: batter.isOut ? ThemeHelper.of(context).textSecondary : AppTheme.primaryOrange,
                        decoration: batter.isOut ? TextDecoration.lineThrough : TextDecoration.none,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (batter.isOnStrike)
                    Container(
                      margin: EdgeInsets.only(left: 6.w),
                      child: Icon(Icons.sports_cricket, size: 14.sp, color: AppTheme.primaryOrange),
                    ),
                ],
              ),
            ),
          ),
          SizedBox(width: 6.w),
          Flexible(
            flex: 3,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                   SizedBox(width: 35.w, child: FittedBox(fit: BoxFit.scaleDown, child: Text('${batter.runs}', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w900, color: ThemeHelper.of(context).textPrimary, fontSize: 14.sp)))),
                   SizedBox(width: 35.w, child: FittedBox(fit: BoxFit.scaleDown, child: Text('${batter.balls}', textAlign: TextAlign.center, style: TextStyle(color: ThemeHelper.of(context).textSecondary, fontSize: 14.sp)))),
                   SizedBox(width: 35.w, child: FittedBox(fit: BoxFit.scaleDown, child: Text('${batter.fours}', textAlign: TextAlign.center, style: TextStyle(color: ThemeHelper.of(context).textSecondary, fontSize: 14.sp)))),
                   SizedBox(width: 35.w, child: FittedBox(fit: BoxFit.scaleDown, child: Text('${batter.sixes}', textAlign: TextAlign.center, style: TextStyle(color: ThemeHelper.of(context).textSecondary, fontSize: 14.sp)))),
                   SizedBox(width: 45.w, child: FittedBox(fit: BoxFit.scaleDown, child: Text(batter.strikeRate.toStringAsFixed(1), textAlign: TextAlign.center, style: TextStyle(fontSize: 12.sp, color: ThemeHelper.of(context).textPrimary, fontWeight: FontWeight.w500)))),
                ],
              ),
            ),
          )
        ],
      ),
    );
  }
  
  Widget _buildBowlerHeader() {
    final th = ThemeHelper.of(context);
    final headerBg = th.isDark ? th.containerColor : const Color(0xFFF3F5FC);
    final headerFg = th.isDark ? th.textPrimary : const Color(0xFF1A3365);
    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 14.h),
      decoration: BoxDecoration(
        color: headerBg,
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(8.r),
          topRight: Radius.circular(8.r),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
           Expanded(
             flex: 2,
             child: Text(
               'BOWLER',
               style: TextStyle(fontSize: 12.sp, fontWeight: FontWeight.w900, color: headerFg, letterSpacing: 1),
               maxLines: 1,
               overflow: TextOverflow.ellipsis,
             ),
           ),
           SizedBox(width: 6.w),
           Flexible(
             flex: 3,
             child: FittedBox(
               fit: BoxFit.scaleDown,
               alignment: Alignment.centerRight,
               child: Row(
                 mainAxisSize: MainAxisSize.min,
                 children: [
                    SizedBox(width: 35.w, child: FittedBox(fit: BoxFit.scaleDown, child: Text("O", textAlign: TextAlign.center, style: TextStyle(fontSize: 12.sp, fontWeight: FontWeight.bold, color: headerFg)))),
                    SizedBox(width: 25.w, child: FittedBox(fit: BoxFit.scaleDown, child: Text("M", textAlign: TextAlign.center, style: TextStyle(fontSize: 12.sp, fontWeight: FontWeight.bold, color: headerFg)))),
                    SizedBox(width: 35.w, child: FittedBox(fit: BoxFit.scaleDown, child: Text("R", textAlign: TextAlign.center, style: TextStyle(fontSize: 12.sp, fontWeight: FontWeight.bold, color: headerFg)))),
                    SizedBox(width: 35.w, child: FittedBox(fit: BoxFit.scaleDown, child: Text("W", textAlign: TextAlign.center, style: TextStyle(fontSize: 12.sp, fontWeight: FontWeight.bold, color: headerFg)))),
                    SizedBox(width: 45.w, child: FittedBox(fit: BoxFit.scaleDown, child: Text("ECO", textAlign: TextAlign.center, style: TextStyle(fontSize: 12.sp, fontWeight: FontWeight.bold, color: headerFg)))),
                 ],
               ),
             ),
           )
        ],
      ),
    );
  }

  Widget _buildBowlerRow(BowlerStats bowler) {
     return Container(
       padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 16.h),
       child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            flex: 2,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _navigateToPlayerProfile(bowler.playerId, context),
              child: Text(bowler.playerName, style: TextStyle(
                fontWeight: FontWeight.bold, color: AppTheme.primaryOrange, fontSize: 14.sp,
              ),
              overflow: TextOverflow.ellipsis,
            ),
            )
          ),
          SizedBox(width: 6.w),
          Flexible(
            flex: 3,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                   SizedBox(width: 35.w, child: FittedBox(fit: BoxFit.scaleDown, child: Text(bowler.oversDisplay, textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w900, color: ThemeHelper.of(context).textPrimary, fontSize: 14.sp)))),
                   SizedBox(width: 25.w, child: FittedBox(fit: BoxFit.scaleDown, child: Text('${bowler.maidens}', textAlign: TextAlign.center, style: TextStyle(color: ThemeHelper.of(context).textSecondary, fontSize: 14.sp)))),
                   SizedBox(width: 35.w, child: FittedBox(fit: BoxFit.scaleDown, child: Text('${bowler.runs}', textAlign: TextAlign.center, style: TextStyle(color: ThemeHelper.of(context).textSecondary, fontSize: 14.sp)))),
                   SizedBox(width: 35.w, child: FittedBox(fit: BoxFit.scaleDown, child: Text('${bowler.wickets}', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w900, color: ThemeHelper.of(context).textPrimary, fontSize: 14.sp)))),
                   SizedBox(width: 45.w, child: FittedBox(fit: BoxFit.scaleDown, child: Text(bowler.economy.toStringAsFixed(1), textAlign: TextAlign.center, style: TextStyle(fontSize: 12.sp, color: ThemeHelper.of(context).textPrimary, fontWeight: FontWeight.w500)))),
                ],
              ),
            ),
          )
        ],
      ),
    );
  }
  
  Widget _buildRecentBallsSection() {
    final currentTeamId = match.currentBattingTeam == 'team1' ? match.team1Id : match.team2Id;

    // Get this over balls strictly isolated to active innings
    final thisOverBalls = (match.matchFormat == 'Test'
            ? TestMatchEngine.ballsForInnings(match, match.currentInnings)
            : match.ballByBall.where((b) => !b.isSystemEvent && b.battingTeam == currentTeamId))
        .where((b) => b.overNumber == match.currentOver)
        .toList();
    
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(16.w),
      decoration: BoxDecoration(
        color: ThemeHelper.of(context).cardBg,
        borderRadius: BorderRadius.circular(8.r),
        border: Border.all(color: const Color(0xFFD6DBE9)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('RECENT BALLS (THIS OVER)', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12.sp, color: Color(0xFF1A3365))),
          SizedBox(height: 12.h),
          if (thisOverBalls.isEmpty)
             Text('No balls bowled yet in this over', style: TextStyle(color: ThemeHelper.of(context).textSecondary, fontStyle: FontStyle.italic))
          else
            _buildBallsRow(thisOverBalls),
        ],
      ),
    );
  }

  Widget _buildLiveCommentaryFeed() {
    // Get all balls from the match history
    final allBalls = match.ballByBall.toList(); 
        
    // Show last 30 events (or more users might want to scroll, but let's cap for performance first, or just show all reversed)
    // User asked for "kept two innings comantry one playce", implying full history or at least mixed.
    // Let's show all reversed.
    final displayBalls = allBalls.reversed.toList();
    
    if (displayBalls.isEmpty) return SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 4.w),
          child: Text('FULL MATCH COMMENTARY', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13.sp, color: AppTheme.primaryOrange, letterSpacing: 1.2)),
        ),
        SizedBox(height: 12.h),
        Container(
          decoration: BoxDecoration(
            color: ThemeHelper.of(context).cardBg,
            borderRadius: BorderRadius.circular(16.r),
             boxShadow: [
                BoxShadow(
                  color: ThemeHelper.of(context).isDark ? Colors.transparent : Colors.black.withOpacity(0.05),
                  blurRadius: 10,
                  offset: Offset(0, 4),
                ),
              ],
          ),
          child: Column(
            children: displayBalls.asMap().entries.map((entry) {
              final index = entry.key;
              final ball = entry.value;
              final isLast = index == displayBalls.length - 1;
              
              // Color coding based on event
              Color markerColor = ThemeHelper.of(context).dividerColor;
              Color textColor = ThemeHelper.of(context).textPrimary;
              
              if (ball.wicket != null) {
                markerColor = Colors.red;
                textColor = Colors.red;
              } else if (ball.runs == 4 || ball.runs == 6) {
                markerColor = ball.runs == 6 ? AppTheme.primaryOrange : Colors.blue;
                textColor = markerColor;
              }
              
              return Column(
                children: [
                   Container(
                    padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 12.h),
                    decoration: BoxDecoration(
                      border: isLast && ball.ballNumber != 1 ? null : Border(bottom: BorderSide(color: ThemeHelper.of(context).dividerColor)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Ball Number (or Event pill for system events)
                        if (ball.isSystemEvent)
                          Container(
                            margin: EdgeInsets.only(right: 10.w),
                            padding: EdgeInsets.symmetric(horizontal: 6.w, vertical: 2.h),
                            decoration: BoxDecoration(
                              color: AppTheme.primaryOrange.withOpacity(0.14),
                              borderRadius: BorderRadius.circular(4.r),
                            ),
                            child: Text(
                              ball.dayNumber != null ? 'D${ball.dayNumber}' : 'EVENT',
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 10.sp, color: AppTheme.primaryOrange),
                            ),
                          )
                        else ...[
                          Container(
                            constraints: BoxConstraints(minWidth: 36.w),
                            padding: EdgeInsets.only(top: 2.h, right: 8.w),
                            child: Text(
                              '${ball.overNumber}.${ball.ballNumber}',
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.sp, color: ThemeHelper.of(context).textSecondary),
                            ),
                          ),

                          // Marker
                          Padding(
                            padding: EdgeInsets.only(top: 6.h, right: 12.w),
                            child: CircleAvatar(radius: 3, backgroundColor: markerColor),
                          ),
                        ],

                        // Commentary Text
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                ball.commentary,
                                style: TextStyle(
                                  fontSize: 13.sp,
                                  color: ThemeHelper.of(context).textPrimary,
                                  fontWeight: ball.isSystemEvent || ball.wicket != null || ball.runs == 4 || ball.runs == 6
                                      ? FontWeight.w600
                                      : FontWeight.normal,
                                  height: 1.4,
                                ),
                              ),
                              if (!ball.isSystemEvent && ball.scoreSnapshot != null)
                                Padding(
                                  padding: EdgeInsets.only(top: 3.h),
                                  child: Text(
                                    '${ball.scoreSnapshot}${ball.dayNumber != null ? ' • Day ${ball.dayNumber}' : ''}',
                                    style: TextStyle(fontSize: 10.5.sp, color: ThemeHelper.of(context).textSecondary, fontWeight: FontWeight.w600),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        
                        // Runs Badge
                        if (ball.wicket != null || ball.runs > 0 || ball.extraType != null)
                          Container(
                            margin: EdgeInsets.only(left: 8.w),
                            padding: EdgeInsets.symmetric(horizontal: 6.w, vertical: 2.h),
                            decoration: BoxDecoration(
                               color: markerColor.withOpacity(0.1),
                               borderRadius: BorderRadius.circular(4.r),
                               border: Border.all(color: markerColor.withOpacity(0.3))
                            ),
                            child: Text(
                              ball.wicket != null ? 'W' : (ball.extraType != null ? ball.extraType![0].toUpperCase() : '${ball.runs}'),
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 10.sp, color: markerColor),
                            ),
                          )
                      ],
                    ),
                  ),
                  
                  // Bowler Change Announcement (if start of over)
                   if (ball.ballNumber == 1)
                     Container(
                       width: double.infinity,
                       padding: EdgeInsets.symmetric(vertical: 8.h, horizontal: 16.w),
                       decoration: BoxDecoration(
                         color: ThemeHelper.of(context).dividerColor,
                         border: isLast ? null : Border(bottom: BorderSide(color: ThemeHelper.of(context).dividerColor)),
                       ),
                       child: Row(
                         children: [
                           Icon(Icons.sports_cricket, size: 14.sp, color: AppTheme.primaryOrange),
                           SizedBox(width: 8.w),
                           Expanded(
                             child: Text(
                               '${ball.bowlerName} into the attack',
                               maxLines: 1,
                               overflow: TextOverflow.ellipsis,
                               style: TextStyle(fontSize: 12.sp, fontWeight: FontWeight.bold, color: ThemeHelper.of(context).textSecondary, fontStyle: FontStyle.italic),
                             ),
                           ),
                         ],
                       ),
                     ),
                ],
              );
            }).toList(),
          ),
        ),
      ],
    );
  }
  
  Widget _buildBallsRow(List<BallEvent> balls) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: balls.map((ball) {
          final th = ThemeHelper.of(context);
          Color bgColor = th.cardBg;
          Color textColor = th.textPrimary;
          Color borderColor = th.isDark ? th.borderColor : const Color(0xFFD6DBE9);
          String label = ball.displayString;
          
          if (ball.wicket != null) { 
            bgColor = th.isDark ? Colors.red.withValues(alpha: 0.22) : const Color(0xFFFFEBEE); 
            textColor = th.isDark ? Colors.red.shade300 : Colors.red.shade700;
            borderColor = th.isDark ? Colors.red.shade400 : Colors.red.shade700;
            label = 'W';
          } else if (ball.runs == 4 && ball.extraType == null) { 
            bgColor = const Color(0xFF1565C0);
            textColor = Colors.white; 
            borderColor = const Color(0xFF1565C0);
          } else if (ball.runs == 6 && ball.extraType == null) { 
            bgColor = const Color(0xFF2E7D32);
            textColor = Colors.white; 
            borderColor = const Color(0xFF2E7D32);
          } else if (ball.runs == 0 && ball.extraType == null) {
            bgColor = th.isDark ? th.containerColor : const Color(0xFFEEF2FA);
            textColor = th.isDark ? th.textPrimary : const Color(0xFF1A3365);
            borderColor = th.isDark ? th.borderColor : const Color(0xFFD6DBE9);
          } else if (ball.extraType == 'wide' || ball.extraType == 'no-ball') {
            bgColor = Colors.amber.shade700;
            textColor = Colors.white;
            borderColor = Colors.amber.shade900;
          }
          
          return Container(
            margin: EdgeInsets.only(right: 8.w),
            padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 8.h),
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(16.r),
              border: Border.all(color: borderColor, width: 1.w),
            ),
            child: Center(
              child: Text(
                label, 
                style: TextStyle(
                  color: textColor, 
                  fontWeight: FontWeight.w900, 
                  fontSize: 13.sp,
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
  
  Widget _buildPartnershipCard(Partnership partnership) {
    return Container(
      padding: EdgeInsets.all(20.w),
      decoration: BoxDecoration(
         color: ThemeHelper.of(context).cardBg,
         borderRadius: BorderRadius.circular(16.r),
         boxShadow: [
            BoxShadow(color: ThemeHelper.of(context).isDark ? Colors.transparent : Colors.black.withOpacity(0.05), blurRadius: 10, offset: Offset(0, 4)),
         ],
         border: Border.all(color: AppTheme.primaryOrange.withOpacity(0.1)),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text('PARTNERSHIP', style: TextStyle(fontSize: 12.sp, fontWeight: FontWeight.w900, color: AppTheme.primaryOrange, letterSpacing: 1.5), maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
              SizedBox(width: 8.w),
              Flexible(
                child: Text('${partnership.wicketNumber}${_getOrdinalSuffix(partnership.wicketNumber)} Wicket'.toUpperCase(),
                    style: TextStyle(fontSize: 11.sp, color: ThemeHelper.of(context).textSecondary, fontWeight: FontWeight.bold),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
              ),
            ],
          ),
          SizedBox(height: 20.h),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                '${partnership.runs}', 
                style: TextStyle(fontSize: 42.sp, fontWeight: FontWeight.w900, color: ThemeHelper.of(context).textPrimary),
              ),
              SizedBox(width: 8.w),
              Text(
                '(${partnership.balls})', 
                style: TextStyle(fontSize: 22.sp, fontWeight: FontWeight.bold, color: ThemeHelper.of(context).textSecondary),
              ),
            ],
          ),
          SizedBox(height: 20.h),
          
          // Contribution bar
          ClipRRect(
            borderRadius: BorderRadius.circular(10.r),
            child: Row(
              children: [
                Expanded(
                  flex: partnership.batter1Contribution.toInt() == 0 ? 1 : partnership.batter1Contribution.toInt(),
                  child: Container(
                    height: 12.h,
                    color: AppTheme.primaryOrange,
                  ),
                ),
                Container(width: 2.w, height: 12.h, color: Colors.white),
                Expanded(
                  flex: partnership.batter2Contribution.toInt() == 0 ? 1 : partnership.batter2Contribution.toInt(),
                  child: Container(
                    height: 12.h,
                    color: Colors.blueAccent,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(height: 16.h),
          
          // Batter names and individual contributions
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    GestureDetector(
                      onTap: () => _navigateToPlayerProfile(partnership.batter1Id, context),
                      child: Text(partnership.batter1Name.split(' ').last.toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontWeight: FontWeight.w900, color: AppTheme.primaryOrange, fontSize: 13.sp, decoration: TextDecoration.underline, decorationColor: Color(0x4DFF9800), decorationStyle: TextDecorationStyle.dotted)),
                    ),
                    Text('${partnership.batter1Runs} (${partnership.batter1Balls})',
                        style: TextStyle(fontSize: 13.sp, color: ThemeHelper.of(context).textSecondary, fontWeight: FontWeight.bold)),
                  ],
                ),
              ),
              SizedBox(width: 12.w),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    GestureDetector(
                      onTap: () => _navigateToPlayerProfile(partnership.batter2Id, context),
                      child: Text(partnership.batter2Name.split(' ').last.toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.end,
                        style: TextStyle(fontWeight: FontWeight.w900, color: Colors.blueAccent, fontSize: 13.sp, decoration: TextDecoration.underline, decorationColor: Color(0x4D448AFF), decorationStyle: TextDecorationStyle.dotted)),
                    ),
                    Text('${partnership.batter2Runs} (${partnership.batter2Balls})',
                        style: TextStyle(fontSize: 13.sp, color: ThemeHelper.of(context).textSecondary, fontWeight: FontWeight.bold)),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
  
  Widget _buildSimplePartnershipCard(BatterStats b1, BatterStats b2) {
    final currentBattingTeamId = widget.match.currentBattingTeam == 'team1' ? widget.match.team1Id : widget.match.team2Id;
    final currentInningsBalls = widget.match.ballByBall.where((b) => b.battingTeam == currentBattingTeamId).toList();
    
    int totalRuns = 0;
    int totalBalls = 0;
    int b1Runs = 0;
    
    for (int i = currentInningsBalls.length - 1; i >= 0; i--) {
      final ball = currentInningsBalls[i];
      if (ball.wicket != null) break;
      
      totalRuns += ball.totalRuns;
      if (ball.extraType == null || ball.extraType == 'lb' || ball.extraType == 'b') {
        totalBalls++;
      }
      if (ball.batsmanId == b1.playerId) {
        b1Runs += ball.runs;
      }
    }
    
    final b1Contribution = totalRuns > 0 ? (b1Runs / totalRuns) * 100 : 50.0;
    
    return Container(
      padding: EdgeInsets.all(20.w),
      decoration: BoxDecoration(
         color: ThemeHelper.of(context).cardBg,
         borderRadius: BorderRadius.circular(16.r),
         boxShadow: [
            BoxShadow(color: ThemeHelper.of(context).isDark ? Colors.transparent : Colors.black.withOpacity(0.05), blurRadius: 10, offset: Offset(0, 4)),
         ],
         border: Border.all(color: AppTheme.primaryOrange.withOpacity(0.1)),
      ),
      child: Column(
        children: [
          Text('PARTNERSHIP', style: TextStyle(fontSize: 12.sp, fontWeight: FontWeight.w900, color: AppTheme.primaryOrange, letterSpacing: 1.5)),
          SizedBox(height: 16.h),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: GestureDetector(
                  onTap: () => _navigateToPlayerProfile(b1.playerId, context),
                  child: Text(b1.playerName.split(' ').last.toUpperCase(), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.bold, color: AppTheme.primaryOrange, fontSize: 14.sp, decoration: TextDecoration.underline, decorationColor: Color(0x4DFF9800), decorationStyle: TextDecorationStyle.dotted)),
                ),
              ),
              SizedBox(width: 8.w),
              Text('$totalRuns', style: TextStyle(fontSize: 28.sp, fontWeight: FontWeight.w900, color: ThemeHelper.of(context).textPrimary)),
              Text(' ($totalBalls)', style: TextStyle(fontSize: 18.sp, fontWeight: FontWeight.bold, color: ThemeHelper.of(context).textSecondary)),
              SizedBox(width: 8.w),
              Flexible(
                child: GestureDetector(
                  onTap: () => _navigateToPlayerProfile(b2.playerId, context),
                  child: Text(b2.playerName.split(' ').last.toUpperCase(), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.bold, color: Colors.blueAccent, fontSize: 14.sp, decoration: TextDecoration.underline, decorationColor: Color(0x4D448AFF), decorationStyle: TextDecorationStyle.dotted)),
                ),
              ),
            ],
          ),
          SizedBox(height: 16.h),
           ClipRRect(
            borderRadius: BorderRadius.circular(10.r),
            child: Row(
              children: [
                Expanded(
                  flex: b1Contribution.toInt() == 0 ? 1 : b1Contribution.toInt(),
                  child: Container(
                    height: 10.h,
                    color: AppTheme.primaryOrange,
                  ),
                ),
                Container(width: 2.w, height: 10.h, color: Colors.white),
                Expanded(
                  flex: (100 - b1Contribution).toInt() == 0 ? 1 : (100 - b1Contribution).toInt(),
                  child: Container(
                    height: 10.h,
                    color: Colors.blueAccent,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
  
  Widget _buildLastWicketCard(LastWicket wicket) {
    return Container(
      padding: EdgeInsets.all(16.w),
      decoration: BoxDecoration(
         color: ThemeHelper.of(context).isDark ? Color(0xFF3B1D1D) : Colors.red.shade50,
         borderRadius: BorderRadius.circular(16.r),
         boxShadow: [
            BoxShadow(color: Colors.red.withOpacity(0.1), blurRadius: 10, offset: Offset(0, 4)),
         ],
         border: Border.all(color: Colors.red.withOpacity(0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text('LAST WICKET', style: TextStyle(fontSize: 12.sp, fontWeight: FontWeight.w900, color: Colors.red, letterSpacing: 1.5), maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
              SizedBox(width: 8.w),
              Flexible(
                child: Text('FOW: ${wicket.teamScore}/${wicket.wicketNumber} (${wicket.overs.toStringAsFixed(1)} OV)'.toUpperCase(),
                    style: TextStyle(fontSize: 11.sp, color: Colors.redAccent, fontWeight: FontWeight.bold),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
              ),
            ],
          ),
          SizedBox(height: 16.h),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                flex: 3,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    GestureDetector(
                      onTap: () => _navigateToPlayerProfile(wicket.playerId, context),
                      child: Text(
                        wicket.playerName.toUpperCase(),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w900, fontSize: 18.sp, letterSpacing: 0.5, color: ThemeHelper.of(context).textPrimary,
                          decoration: TextDecoration.underline,
                          decorationColor: Color(0x4DFF9800),
                          decorationStyle: TextDecorationStyle.dotted,
                        ),
                      ),
                    ),
                    SizedBox(height: 4.h),
                    Text(
                      wicket.dismissalString,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: ThemeHelper.of(context).isDark ? Colors.red.shade300 : Colors.red.shade800, fontSize: 13.sp, fontStyle: FontStyle.italic, fontWeight: FontWeight.w500),
                    ),
                  ],
                ),
              ),
              SizedBox(width: 8.w),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Container(
                    padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 10.h),
                    decoration: BoxDecoration(
                      color: ThemeHelper.of(context).cardBg,
                      borderRadius: BorderRadius.circular(12.r),
                      border: Border.all(color: Colors.red.withOpacity(0.2)),
                      boxShadow: [
                        BoxShadow(color: Colors.red.withOpacity(0.05), blurRadius: 5),
                      ]
                    ),
                    child: Text(
                      '${wicket.runs} (${wicket.balls})',
                      style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16.sp, color: Colors.redAccent),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
  
  Widget _buildExtrasCard(Extras extras) {
    if (extras.total == 0) return SizedBox.shrink();
    
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 14.h),
      decoration: BoxDecoration(
         color: ThemeHelper.of(context).cardBg,
         borderRadius: BorderRadius.circular(12.r),
         border: Border.all(color: ThemeHelper.of(context).dividerColor),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('EXTRAS: ', style: TextStyle(color: AppTheme.primaryOrange, fontWeight: FontWeight.w900, fontSize: 12.sp, letterSpacing: 1)),
          Text('${extras.total}', style: TextStyle(fontWeight: FontWeight.w900, color: ThemeHelper.of(context).textPrimary, fontSize: 15.sp)),
          SizedBox(width: 8.w),
          Container(width: 1.w, height: 16.h, color: ThemeHelper.of(context).dividerColor),
          SizedBox(width: 8.w),
          Flexible(
            child: Text(
              'WD ${extras.wides}, NB ${extras.noBalls}, B ${extras.byes}, LB ${extras.legByes}',
              style: TextStyle(color: ThemeHelper.of(context).textSecondary, fontSize: 11.sp, fontWeight: FontWeight.bold),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
  
  String _getOrdinalSuffix(int number) {
    if (number >= 11 && number <= 13) return 'th';
    switch (number % 10) {
      case 1: return 'st';
      case 2: return 'nd';
      case 3: return 'rd';
      default: return 'th';
    }
  }

  /// Navigate to player profile when a player name is tapped
  Future<void> _navigateToPlayerProfile(String playerId, BuildContext context) async {
    if (playerId.isEmpty) return;
    
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );
    
    try {
      UserModel? user = await FirebaseDataService.instance.findUserByAnyId(playerId);
      
      // Fallback: If not found, assume playerId might actually be the player's name (or a missing ID)
      if (user == null) {
        user = await FirebaseDataService.instance.resolveTemporaryPlayer('', playerId);
      }
      
      if (!context.mounted) return;
      Navigator.pop(context);
      
      if (user != null) {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => PlayerProfileScreen(player: user!),
          ),
        );
      } else {
        if (playerId.startsWith('p_') || playerId.startsWith('manual_') || playerId.startsWith('player_')) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Player profile not available for manually added players')),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Player profile not found')),
          );
        }
      }
    } catch (e) {
      if (context.mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Error loading profile')),
        );
      }
    }
  }

  String _formatOvers(int balls) {
    if (balls == 0) return '0.0';
    return '${balls ~/ 6}.${balls % 6}';
  }
}
