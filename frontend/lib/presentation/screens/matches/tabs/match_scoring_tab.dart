import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:provider/provider.dart';
import 'package:lottie/lottie.dart' as lottie;
import 'package:firebase_auth/firebase_auth.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/models/match_model.dart';
import '../../../../data/services/match_service.dart';
import '../../../../data/services/firebase_data_service.dart';
import '../../../../data/services/test_match_engine.dart';
import '../../../providers/scoring_provider.dart';
import '../../../widgets/player_selection_dialogs.dart';
import '../../../widgets/match_initialization_dialog.dart';
import '../../matches/match_highlights_generator_screen.dart';
import '../../../widgets/dialogs/super_over_tie_dialog.dart';
import '../poster/match_summary_poster_screen.dart';
import '../match_summary_screen.dart';
import 'scoring_theme.dart';


class MatchScoringTab extends StatefulWidget {
  final MatchModel match;

  const MatchScoringTab({super.key, required this.match});

  @override
  State<MatchScoringTab> createState() => _MatchScoringTabState();
}

class _MatchScoringTabState extends State<MatchScoringTab> {
  ScoringTheme get _scoringTheme => ScoringThemeController.instance.current;

  bool _hasCheckedInitialization = false;
  int _lastCompletedOver = -1;
  bool _inningsEndDialogShown = false;
  bool _followOnDialogShown = false;
  bool _matchEndDialogShown = false;
  int _lastInnings = 1;
  
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<ScoringProvider>().onMatchTie = _handleMatchTie;
        context.read<ScoringProvider>().onSuperOverTie = _handleSuperOverTie;
      }
    });
  }
  
  void _handleMatchTie(MatchModel match) {
    final provider = context.read<ScoringProvider>();
    
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Color(0xFF1C1C22),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16.r), side: BorderSide(color: Colors.grey.withOpacity(0.2))),
        title: Row(
          children: [
            Icon(Icons.sports_cricket, color: Colors.amber, size: 28.sp),
            SizedBox(width: 12.w),
            Text('Match Tied!', style: TextStyle(color: ThemeHelper.of(context).cardBg, fontWeight: FontWeight.bold)),
          ],
        ),
        content: Text(
          'Scores are level at ${match.team1Score.runs}/${match.team1Score.wickets}.\n\nDo you want to play a Super Over?',
          style: TextStyle(color: Colors.white70, fontSize: 16.sp),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(dialogContext);
              provider.resolveTie(match, false);
            },
            child: Text('No, End as Tie', style: TextStyle(color: ThemeHelper.of(context).textSecondary)),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(dialogContext);
              provider.resolveTie(match, true);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFFF6B00),
              foregroundColor: Colors.white,
            ),
            child: const Text('Yes, Super Over'),
          ),
        ],
      ),
    );
  }

  void _handleSuperOverTie(MatchModel match) async {
    final provider = context.read<ScoringProvider>();
    
    final decision = await showDialog<SuperOverTieDecision>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => SuperOverTieDialog(match: match),
    );
    
    if (decision == null) return; // Should not happen (barrierDismissible: false)
    
    switch (decision) {
      case SuperOverTieDecision.playAnother:
        provider.resolveSuperOverTie(match, playAnother: true);
        break;
      case SuperOverTieDecision.declareTie:
        provider.resolveSuperOverTie(match, playAnother: false);
        break;
    }
  }
  

  @override
  Widget build(BuildContext context) {
    // Note: ScoringProvider is provided by the parent LiveScoringScreen
    final match = widget.match;
    final matchService = MatchService();
    
    // Check if match needs initialization (no batters playing)
    _checkMatchInitialization(context, match);
    
    // Check if over completed (for bowler change)
    _checkOverCompletion(context, match);
    
    // Check for innings end
    _checkInningsEnd(context, match);
    
    // Check for match end
    _checkMatchEnd(context, match);
    
    final isTeam1Batting = match.currentBattingTeam == 'team1';
    final battingTeamName = isTeam1Batting ? match.team1Name : match.team2Name;
    final bowlingTeamName = isTeam1Batting ? match.team2Name : match.team1Name;
    final score = isTeam1Batting ? match.team1Score : match.team2Score;
    final bowlingScore = isTeam1Batting ? match.team2Score : match.team1Score;
    
    // Get current batters
    final currentBatters = score.batters.where((b) => b.isPlaying && !b.isOut).toList();
    final striker = currentBatters.firstWhere((b) => b.isOnStrike, 
        orElse: () => currentBatters.isNotEmpty ? currentBatters.first : BatterStats(playerId: '', playerName: 'Select Striker'));
    final nonStriker = currentBatters.where((b) => !b.isOnStrike).firstOrNull ?? 
        BatterStats(playerId: '', playerName: 'Select Non-Striker');
    
    // Get current bowler
    final currentBowler = bowlingScore.bowlers.firstWhere((b) => b.isBowling, 
        orElse: () => BowlerStats(playerId: '', playerName: 'Select Bowler'));
    
    // Get this over balls (innings-scoped so Test 1st & 2nd innings overs never mix)
    final thisOverBalls = (match.matchFormat == 'Test'
            ? TestMatchEngine.ballsForInnings(match, match.currentInnings)
            : match.ballByBall.where((b) =>
                !b.isSystemEvent &&
                b.battingTeam ==
                    (match.currentBattingTeam == 'team1'
                        ? match.team1Id
                        : match.team2Id)))
        .where((b) => b.overNumber == match.currentOver)
        .toList();

    return ListenableBuilder(
      listenable: ScoringThemeController.instance,
      builder: (context, _) {
        final st = _scoringTheme;
        return SingleChildScrollView(
          child: Column(
            children: [
              // Score Card Area with Options Button
              Stack(
                alignment: Alignment.topRight,
                children: [
                  _buildScoreHeader(match, battingTeamName, bowlingTeamName, score),
                  Padding(
                    padding: EdgeInsets.all(8.0.w),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: Icon(Icons.swap_horiz, color: st.headerTextSecondary),
                          tooltip: 'Swap Strike',
                          onPressed: () {
                            context.read<ScoringProvider>().swapStrike();
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Strike swapped'), duration: Duration(seconds: 1)),
                            );
                          },
                        ),
                        IconButton(
                          icon: Icon(Icons.more_vert, color: st.headerTextSecondary),
                          onPressed: () => _showMoreOptions(context, matchService),
                        ),
                      ],
                    ),
                  ),
                ],
              ),

              if (match.matchFormat == 'Test' && match.status != 'completed')
                _buildTestScorerControlStrip(context, match),
              
              // Current Players Section
              _buildPlayersSection(context, match, striker, nonStriker, currentBowler, score, bowlingScore, thisOverBalls),

              SizedBox(height: 12.h),

              // Scoring Keypad
              Consumer<ScoringProvider>(
                builder: (context, provider, _) {
                  if (provider.isLoading) {
                    return Center(child: Padding(
                      padding: EdgeInsets.all(32.0.w),
                      child: const CircularProgressIndicator(),
                    ));
                  }
                  
                  return _buildScoringKeypad(context, provider, match, score, bowlingScore);
                },
              ),
            ],
          ),
        );
      },
    );
  }
  
  /// Check if match needs initialization (opening batsmen and bowler)
  void _checkMatchInitialization(BuildContext context, MatchModel match) {
    if (_hasCheckedInitialization) return;
    
    final provider = context.read<ScoringProvider>();
    final isTeam1Batting = match.currentBattingTeam == 'team1';
    final score = isTeam1Batting ? match.team1Score : match.team2Score;
    final bowlingScore = isTeam1Batting ? match.team2Score : match.team1Score;
    
    // Check if batters are playing
    final hasPlayingBatters = score.batters.any((b) => b.isPlaying && !b.isOut);

    if (match.matchFormat == 'Test' &&
        (match.followOnDecisionPending || match.playState != 'in_play')) {
      return;
    }

    // If no batters playing and match has no current progress (0 balls), show initialization dialog
    if (!hasPlayingBatters && match.currentOver == 0 && match.currentBall == 0 && match.status != 'completed') {
      _hasCheckedInitialization = true;
      
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        final result = await showDialog<Map<String, dynamic>>(
          context: context,
          barrierDismissible: false,
          builder: (ctx) => MatchInitializationDialog(match: match),
        );
        
        if (result != null && context.mounted) {
          // Initialize players in provider
          provider.setCurrentPlayers(
            strikerId: result['strikerId'],
            strikerName: result['strikerName'],
            nonStrikerId: result['nonStrikerId'],
            nonStrikerName: result['nonStrikerName'],
            bowlerId: result['bowlerId'],
            bowlerName: result['bowlerName'],
            matchId: match.id,
          );
          
          // Save opening players to Firebase
          await _saveOpeningPlayers(match, result);
          
          // Trigger match start notification to followers
          if (match.currentInnings == 1 && match.currentOver == 0 && match.currentBall == 0) {
            await FirebaseDataService.instance.notifyFollowersOfMatchStart(match);
          }
        }
      });
    } else {
      _hasCheckedInitialization = true;
      // Restore current players to provider from match data
      final striker = score.batters.where((b) => b.isPlaying && b.isOnStrike).firstOrNull;
      final nonStriker = score.batters.where((b) => b.isPlaying && !b.isOnStrike).firstOrNull;
      final bowler = bowlingScore.bowlers.where((b) => b.isBowling).firstOrNull;
      
      if (provider.currentStrikerId == null && striker != null) {
        provider.setCurrentPlayers(
          strikerId: striker.playerId, 
          strikerName: striker.playerName,
          matchId: match.id,
        );
      }
      if (provider.currentNonStrikerId == null && nonStriker != null) {
        provider.setCurrentPlayers(
          nonStrikerId: nonStriker.playerId, 
          nonStrikerName: nonStriker.playerName,
          matchId: match.id,
        );
      }
      if (provider.currentBowlerId == null && bowler != null) {
        provider.setCurrentPlayers(
          bowlerId: bowler.playerId, 
          bowlerName: bowler.playerName,
          matchId: match.id,
        );
      }
    }
  }
  
  Future<void> _saveOpeningPlayers(MatchModel match, Map<String, dynamic> players) async {
    final isTeam1Batting = match.currentBattingTeam == 'team1';
    final score = isTeam1Batting ? match.team1Score : match.team2Score;
    final bowlingScore = isTeam1Batting ? match.team2Score : match.team1Score;
    
    // Update batting squad - preserve existing but mark openers
    final updatedBatters = [...score.batters];
    
    // Find or add striker
    final strikerId = players['strikerId'];
    final strikerIndex = updatedBatters.indexWhere((b) => b.playerId == strikerId);
    if (strikerIndex >= 0) {
      updatedBatters[strikerIndex] = updatedBatters[strikerIndex].copyWith(
        isPlaying: true,
        isOnStrike: true,
      );
    } else {
      updatedBatters.add(BatterStats(
        playerId: strikerId,
        playerName: players['strikerName'],
        isPlaying: true,
        isOnStrike: true,
      ));
    }
    
    // Find or add non-striker
    final nonStrikerId = players['nonStrikerId'];
    final nonStrikerIndex = updatedBatters.indexWhere((b) => b.playerId == nonStrikerId);
    if (nonStrikerIndex >= 0) {
      updatedBatters[nonStrikerIndex] = updatedBatters[nonStrikerIndex].copyWith(
        isPlaying: true,
        isOnStrike: false,
      );
    } else {
      updatedBatters.add(BatterStats(
        playerId: nonStrikerId,
        playerName: players['nonStrikerName'],
        isPlaying: true,
        isOnStrike: false,
      ));
    }
    
    // Update bowling squad - preserve existing but mark current bowler
    final updatedBowlers = [...bowlingScore.bowlers];
    final bowlerId = players['bowlerId'];
    final bowlerIndex = updatedBowlers.indexWhere((b) => b.playerId == bowlerId);
    if (bowlerIndex >= 0) {
      updatedBowlers[bowlerIndex] = updatedBowlers[bowlerIndex].copyWith(
        isBowling: true,
      );
    } else {
      updatedBowlers.add(BowlerStats(
        playerId: bowlerId,
        playerName: players['bowlerName'],
        isBowling: true,
      ));
    }
    
    // Update batting & bowling scores atomically via ScoringProvider
    final updatedBattingScore = score.copyWith(batters: updatedBatters);
    final updatedBowlingScore = bowlingScore.copyWith(bowlers: updatedBowlers);
    final provider = context.read<ScoringProvider>();
    await provider.persistPlayersAndScores(
      match,
      team1Score: isTeam1Batting ? updatedBattingScore : updatedBowlingScore,
      team2Score: isTeam1Batting ? updatedBowlingScore : updatedBattingScore,
      strikerId: players['strikerId'],
      nonStrikerId: players['nonStrikerId'],
      bowlerId: players['bowlerId'],
    );
  }
  
  /// Check if innings has ended and prompt for follow-on decision or transition
  void _checkInningsEnd(BuildContext context, MatchModel match) {
    if (match.matchFormat == 'Test') {
      if (match.followOnDecisionPending && !_followOnDialogShown && match.status != 'completed') {
        _followOnDialogShown = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _showFollowOnDecisionDialog(context, match);
        });
      } else if (!match.followOnDecisionPending) {
        _followOnDialogShown = false;
      }

      if (match.playState == 'innings_break' &&
          match.currentInnings < 4 &&
          !match.followOnDecisionPending &&
          !_inningsEndDialogShown &&
          match.status != 'completed') {
        final isTeam1Batting = match.currentBattingTeam == 'team1';
        final score = isTeam1Batting ? match.team1Score : match.team2Score;
        _inningsEndDialogShown = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _showInningsEndDialog(context, match, score);
        });
      }
    } else {
      // Limited Overs Logic
      // Check for end of 1st innings
      if (match.currentInnings == 1 && !_inningsEndDialogShown) {
        final isTeam1Batting = match.currentBattingTeam == 'team1';
        final score = isTeam1Batting ? match.team1Score : match.team2Score;
        
        final isAllOut = score.wickets >= 10 && score.wickets > 0;
        final areOversComplete = score.overs >= match.oversPerSide;
        
        if (isAllOut || areOversComplete) {
          _inningsEndDialogShown = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            _showInningsEndDialog(context, match, score);
          });
        }
      }
    }
    
    // Reset flag on innings change
    if (match.currentInnings != _lastInnings) {
      _lastInnings = match.currentInnings;
      _inningsEndDialogShown = false;
      _followOnDialogShown = false;
      _hasCheckedInitialization = false;
      _lastCompletedOver = -1;
    }
  }

  /// Check if match has ended and show result dialog
  void _checkMatchEnd(BuildContext context, MatchModel match) {
    if (match.status == 'completed' && !_matchEndDialogShown) {
      _matchEndDialogShown = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _showMatchEndDialog(context, match);
      });
    }
  }

  void _showMatchEndDialog(BuildContext context, MatchModel match) {
    final scoringProvider = context.read<ScoringProvider>();
    final winner = match.winnerTeam ?? 'Match Complete';
    final margin = match.winningMargin;
    final isTied = winner == 'Match Tied';

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24.r)),
        child: Container(
          padding: EdgeInsets.all(24.w),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24.r),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Colors.white,
                AppTheme.primaryOrange.withOpacity(0.05),
              ],
            ),
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
              // Celebration Animation
              SizedBox(
                height: 180.h,
                child: lottie.Lottie.network(
                  'https://assets9.lottiefiles.com/packages/lf20_toum7guv.json', // Trophy/Celebration
                  fit: BoxFit.contain,
                  repeat: true,
                  errorBuilder: (context, error, stackTrace) => Icon(
                    Icons.emoji_events, 
                    size: 100.sp, 
                    color: AppTheme.primaryOrange
                  ),
                ),
              ),
              SizedBox(height: 16.h),
              Text(
                'Congratulations!',
                style: TextStyle(
                  fontSize: 16.sp,
                  color: ThemeHelper.of(context).textSecondary,
                  letterSpacing: 1.2,
                  fontWeight: FontWeight.w500,
                ),
              ),
              SizedBox(height: 8.h),
              Text(
                winner,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 28.sp,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.primaryOrange,
                ),
              ),
              if (match.matchFormat == 'Test') ...[
                SizedBox(height: 8.h),
                Text(
                  TestMatchEngine.formatMatchResult(match),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 16.sp,
                    fontWeight: FontWeight.w500,
                    color: Colors.orange,
                  ),
                ),
              ] else if (!isTied && margin.isNotEmpty) ...[
                SizedBox(height: 8.h),
                Text(
                  'won by $margin',
                  style: TextStyle(
                    fontSize: 20.sp,
                    fontWeight: FontWeight.w500,
                    color: Colors.orange,
                  ),
                ),
              ],
              SizedBox(height: 24.h),
              // Match Summary Row
              Container(
                padding: EdgeInsets.all(16.w),
                decoration: BoxDecoration(
                  color: ThemeHelper.of(context).dividerColor,
                  borderRadius: BorderRadius.circular(16.r),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _buildTeamFinalScore(
                      match.team1Name,
                      match.team1Score,
                      overrideScore: match.matchFormat == 'Test'
                          ? TestMatchEngine.groupedTeamScoreDisplay(match, 'team1')
                          : null,
                    ),
                    Container(height: 30.h, width: 1.w, color: ThemeHelper.of(context).dividerColor),
                    _buildTeamFinalScore(
                      match.team2Name,
                      match.team2Score,
                      overrideScore: match.matchFormat == 'Test'
                          ? TestMatchEngine.groupedTeamScoreDisplay(match, 'team2')
                          : null,
                    ),
                  ],
                ),
              ),
              if (match.matchFormat == 'Test') ...[
                Builder(builder: (_) {
                  final declaredMom = (match.result?.manOfMatch ?? '').trim();
                  final agg = declaredMom.isNotEmpty
                      ? TestMatchEngine.findPlayerAggregate(match, declaredMom)
                      : TestMatchEngine.calculateManOfMatch(match, winnerTeamId: match.winnerTeamId);
                  final momName = declaredMom.isNotEmpty ? declaredMom : (agg?.playerName ?? '');
                  if (momName.isEmpty) return const SizedBox.shrink();
                  final details = <String>[
                    if (agg != null && agg.momBattingSummary.isNotEmpty) agg.momBattingSummary,
                    if (agg != null && agg.momBowlingSummary.isNotEmpty) agg.momBowlingSummary,
                  ].join(' • ');
                  return Container(
                    margin: EdgeInsets.only(top: 14.h),
                    padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 10.h),
                    decoration: BoxDecoration(
                      color: Colors.amber.withOpacity(0.14),
                      borderRadius: BorderRadius.circular(12.r),
                      border: Border.all(color: Colors.amber.withOpacity(0.45)),
                    ),
                    child: Column(
                      children: [
                        Text(
                          'PLAYER OF THE MATCH: ${momName.toUpperCase()}',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 12.sp, fontWeight: FontWeight.w800, color: Colors.amber[900]),
                        ),
                        if (details.isNotEmpty) ...[
                          SizedBox(height: 3.h),
                          Text(
                            details,
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 11.sp, fontWeight: FontWeight.w600, color: ThemeHelper.of(context).textSecondary),
                          ),
                        ],
                      ],
                    ),
                  );
                }),
              ],
              SizedBox(height: 24.h),
              if (FirebaseAuth.instance.currentUser != null &&
                  (match.createdBy == FirebaseAuth.instance.currentUser!.uid ||
                   match.adminIds.contains(FirebaseAuth.instance.currentUser!.uid))) ...[
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx); // Close dialog first
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => MatchHighlightsGeneratorScreen(matchId: match.id),
                        ),
                      );
                    },
                    icon: Icon(Icons.auto_awesome),
                    label: const Text('GENERATE HIGHLIGHTS'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppTheme.primaryOrange,
                      side: BorderSide(color: AppTheme.primaryOrange, width: 2),
                      padding: EdgeInsets.symmetric(vertical: 16.h),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12.r)),
                    ),
                  ),
                ),
                SizedBox(height: 12.h),
              ],
              // Match Summary Poster button (visible to all users for completed matches)
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx); // Close dialog first
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => MatchSummaryPosterScreen(matchId: match.id),
                      ),
                    );
                  },
                  icon: Icon(Icons.image),
                  label: const Text('MATCH SUMMARY POSTER'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.deepPurple,
                    side: BorderSide(color: Colors.deepPurple, width: 2),
                    padding: EdgeInsets.symmetric(vertical: 16.h),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12.r)),
                  ),
                ),
              ),
              SizedBox(height: 10.h),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => MatchSummaryScreen(matchId: match.id),
                      ),
                    );
                  },
                  icon: const Icon(Icons.summarize_outlined),
                  label: const Text('MATCH SUMMARY SHEET'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.teal,
                    side: const BorderSide(color: Colors.teal, width: 2),
                    padding: EdgeInsets.symmetric(vertical: 14.h),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12.r)),
                  ),
                ),
              ),
              SizedBox(height: 12.h),
              SizedBox(
                width: double.infinity,
                child: ListenableBuilder(
                  listenable: scoringProvider,
                  builder: (dialogCtx, _) {
                    final updatingStats = scoringProvider.isLoading;
                    return ElevatedButton(
                      onPressed: updatingStats
                          ? null
                          : () {
                              Navigator.pop(dialogCtx); // Close dialog
                              Navigator.pop(context); // Exit Live Scoring screen
                            },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primaryOrange,
                        foregroundColor: Colors.white,
                        padding: EdgeInsets.symmetric(vertical: 16.h),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12.r)),
                        elevation: 0,
                      ),
                      child: updatingStats
                          ? Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                SizedBox(
                                  width: 16.w,
                                  height: 16.w,
                                  child: const CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                ),
                                SizedBox(width: 10.w),
                                Text(
                                  'Updating Player Stats...',
                                  style: TextStyle(fontSize: 15.sp, fontWeight: FontWeight.bold),
                                ),
                              ],
                            )
                          : Text(
                              'Back to Matches',
                              style: TextStyle(fontSize: 16.sp, fontWeight: FontWeight.bold),
                            ),
                    );
                  },
                ),
              ),
            ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTeamFinalScore(String name, TeamScore score, {String? overrideScore}) {
    return Column(
      children: [
        Text(
          name,
          style: TextStyle(fontSize: 12.sp, fontWeight: FontWeight.w500, color: ThemeHelper.of(context).textSecondary),
        ),
        SizedBox(height: 4.h),
        Text(
          overrideScore ?? score.scoreDisplay,
          style: TextStyle(fontSize: 18.sp, fontWeight: FontWeight.bold),
        ),
      ],
    );
  }

  void _showInningsEndDialog(BuildContext context, MatchModel match, TeamScore score) {
    final isTeam1Batting = match.currentBattingTeam == 'team1';
    final teamName = isTeam1Batting ? match.team1Name : match.team2Name;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => InningsEndDialog(
        match: match,
        score: score,
        teamName: teamName,
        onStartSecondInnings: () {
          final provider = context.read<ScoringProvider>();
          if (match.matchFormat == 'Test') {
            provider.startNextInnings(match);
          } else {
            provider.changeInnings(match);
          }
        },
      ),
    );
  }

  void _showFollowOnDecisionDialog(BuildContext context, MatchModel match) {
    final provider = context.read<ScoringProvider>();
    final innings = TestMatchEngine.resolveInnings(match);
    if (innings.length < 2) return;
    final inn1 = innings[0];
    final inn2 = innings[1];
    final lead = inn1.runs - inn2.runs;
    final threshold = TestMatchEngine.followOnThresholdForDuration(
      matchDurationDays: match.matchDurationDays,
      firstPlayDay: match.firstPlayDay,
    );

    final th = ThemeHelper.of(context);
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: th.cardBg,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16.r)),
        title: Row(
          children: [
            const Icon(Icons.gavel, color: Colors.amber),
            SizedBox(width: 8.w),
            Expanded(child: Text('Follow-On Decision', style: TextStyle(fontWeight: FontWeight.bold, color: th.textPrimary))),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${inn1.teamName} – 1st Innings: ${inn1.scoreWithDeclared}',
                style: TextStyle(fontWeight: FontWeight.w600, color: th.textPrimary)),
            SizedBox(height: 4.h),
            Text('${inn2.teamName} – 1st Innings: ${inn2.scoreWithDeclared}',
                style: TextStyle(fontWeight: FontWeight.w600, color: th.textPrimary)),
            SizedBox(height: 10.h),
            Container(
              padding: EdgeInsets.all(10.w),
              decoration: BoxDecoration(
                color: Colors.amber.withOpacity(0.12),
                borderRadius: BorderRadius.circular(10.r),
              ),
              child: Text(
                '${inn1.teamName} lead by $lead runs (min $threshold required for a ${match.effectiveDaysForFollowOn}-day match).\n\nOnce confirmed, the follow-on decision cannot be reversed.',
                style: TextStyle(fontSize: 12.5.sp, color: th.textPrimary),
              ),
            ),
          ],
        ),
        actions: [
          OutlinedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              await provider.decideFollowOn(match, enforce: false);
            },
            style: OutlinedButton.styleFrom(foregroundColor: th.textPrimary, side: BorderSide(color: th.borderColor)),
            child: Text('${inn1.teamName} Bat Again'),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              await provider.decideFollowOn(match, enforce: true);
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.amber[800], foregroundColor: Colors.white),
            child: const Text('Enforce Follow-On'),
          ),
        ],
      ),
    );
  }

  /// Check if over is completed and prompt for next bowler
  void _checkOverCompletion(BuildContext context, MatchModel match) {
    // When ball goes to 0 and over increases, it means over just completed
    if (match.currentBall == 0 && match.currentOver > _lastCompletedOver && match.currentOver > 0) {
      final isTeam1Batting = match.currentBattingTeam == 'team1';
      final score = isTeam1Batting ? match.team1Score : match.team2Score;
      
      // Only prompt for bowler change if innings is still going (not all out or overs complete)
      // FIX: Default to 10 wickets check
      final isAllOut = score.wickets >= 10;
      final areOversComplete = !match.isUnlimitedOvers && match.oversPerSide > 0 && score.overs >= match.oversPerSide;
      if (isAllOut || areOversComplete) return; 
      
      _lastCompletedOver = match.currentOver;
      
      final provider = context.read<ScoringProvider>();
      // isTeam1Batting is already declared above
      final bowlingScore = isTeam1Batting ? match.team2Score : match.team1Score;
      
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        // Get available bowlers - first check if we have them in the score
        List<BowlerStats> availableBowlers = [...bowlingScore.bowlers];
        
        // If scorecard only has the previous bowler, try to fetch the full team
        final isTeam1Bowling = match.bowlingTeam == 'team1';
        final teamId = isTeam1Bowling ? match.team1Id : match.team2Id;
        
        if (teamId.isNotEmpty && teamId != 't1' && teamId != 't2') {
          final team = await FirebaseDataService.instance.getTeamById(teamId);
          if (team != null) {
            // Find players not already in the bowlers list
            final existingBowlerIds = availableBowlers.map((b) => b.playerId).toSet();
            final teamBowlers = team.players
                .where((p) {
                  final playerId = p.userId.isNotEmpty ? p.userId : 'p_${p.name.replaceAll(' ', '_')}';
                  return !existingBowlerIds.contains(playerId);
                })
                .map((p) => BowlerStats(
                  playerId: p.userId.isNotEmpty ? p.userId : 'p_${p.name.replaceAll(' ', '_')}',
                  playerName: p.name,
                ))
                .toList();
            
            availableBowlers.addAll(teamBowlers);
          }
        }
        
        if (!context.mounted) return;

        // NEW: Also check batters list of the bowling team (useful for 2nd innings or if players added via batting)
        // If Team 1 is bowling, their players are in team1Score.batters
        final scoreOfBowlingTeam = isTeam1Batting ? match.team1Score : match.team2Score; // This is BATTING team
        final bowlingTeamScore = isTeam1Batting ? match.team2Score : match.team1Score; // This is BOWLING team
        
        // We want potential bowlers from the team that is currently BOWLING.
        // If it's 2nd innings, the bowling team (Team 1) has already batted, so their players are in team1Score.batters.
        // Even if 1st innings, if we added players to squad, they might be in batters list (as "yet to bat").
        
        final potentialBowlersFromBatting = bowlingTeamScore.batters;
        final existingBowlerIds = availableBowlers.map((b) => b.playerId).toSet();
        
        for (var batter in potentialBowlersFromBatting) {
           if (!existingBowlerIds.contains(batter.playerId) && batter.playerName != 'Batsman') {
             availableBowlers.add(BowlerStats(
               playerId: batter.playerId,
               playerName: batter.playerName,
             ));
             existingBowlerIds.add(batter.playerId); 
           }
        }


        final result = await showDialog<BowlerStats>(
          context: context,
          barrierDismissible: false,
          builder: (ctx) => EndOfOverBowlerDialog(
            bowlers: availableBowlers,
            lastBowlerId: provider.currentBowlerId,
          ),
        );
        
        if (result != null && context.mounted) {
          await _applySelectedBowler(
            context,
            provider,
            match,
            bowlingScore: bowlingScore,
            bowlerPool: availableBowlers,
            selected: result,
          );
        }
      });
    } else if (_lastCompletedOver < 0) {
      _lastCompletedOver = match.currentOver;
    }
  }
  
  // Cricbuzz-Style Theme Colors
  static const Color _stadiumBlack = Color(0xFF0A0A0F);
  static const Color _charcoal = Color(0xFF141418);
  static const Color _cardDark = Color(0xFF1C1C22);
  static const Color _glowOrange = Color(0xFFFF6B00);
  static const Color _glowOrangeDim = Color(0xFFCC5500);
  static const Color _liveRed = Color(0xFFFF3B30);
  static const Color _successGreen = Color(0xFF34C759);
  static const Color _boundaryBlue = Color(0xFF007AFF);
  static const Color _sixPurple = Color(0xFFAF52DE);
  static const Color _textPrimary = Color(0xFFFFFFFF);
  static const Color _textSecondary = Color(0xFF8E8E93);
  static const Color _glassWhite = Color(0x1AFFFFFF);

  String _getInningsLabel(int innings, [String? matchFormat]) {
    if (innings == 1) return '1ST INNINGS';
    if (innings == 2) return '2ND INNINGS';
    if (matchFormat == 'Test') {
      if (innings == 3) return '3RD INNINGS';
      if (innings == 4) return '4TH INNINGS';
    }
    if (innings == 3) return 'SUPER OVER 1';
    if (innings == 4) return 'SUPER OVER 2';
    return 'INNINGS $innings';
  }      

  Widget _buildScoreHeader(MatchModel match, String battingTeamName, String bowlingTeamName, TeamScore score) {
    final crr = match.currentRunRate;
    final st = _scoringTheme;
    
    return Padding(
      padding: EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Column(
        children: [
          // Header Texts (padded right so top-right action buttons never overlap)
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 64.w),
            child: Text(
              '${match.team1Name} vs ${match.team2Name}'.toUpperCase(),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: st.headerTextPrimary,
                fontSize: 15.sp,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.5,
              ),
            ),
          ),
          SizedBox(height: 3.h),
          Text(
            match.matchFormat == 'Test'
                ? TestMatchEngine.daySessionLabel(match).toUpperCase()
                : match.matchType.toUpperCase(),
            textAlign: TextAlign.center,
            style: TextStyle(color: st.headerTextSecondary, fontSize: 11.sp, fontWeight: FontWeight.w600, letterSpacing: 1),
          ),
          if (match.matchFormat == 'Test') ...[
            SizedBox(height: 4.h),
            GestureDetector(
              onTap: () => _showDaySessionSheet(context, match),
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 3.h),
                decoration: BoxDecoration(
                  color: st.testPillBg,
                  borderRadius: BorderRadius.circular(10.r),
                  border: Border.all(color: st.panelAccent.withOpacity(0.45)),
                ),
                child: Text(
                  'Day ${match.currentDay} of ${match.maxScheduledDays} • ${TestMatchEngine.computeSituation(match).headline}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: Colors.amberAccent, fontSize: 11.sp, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ],
          if (match.currentPowerplay != null) ...[
            SizedBox(height: 8.h),
            Container(
              padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 4.h),
              decoration: BoxDecoration(
                color: st.powerplayBg,
                borderRadius: BorderRadius.circular(12.r),
                border: Border.all(color: st.powerplayBorder, width: 1.w),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.bolt, size: 14.sp, color: st.scoreRunsColor),
                  SizedBox(width: 6.w),
                  Text(
                    '${match.currentPowerplay!.name.toUpperCase()} (${match.currentPowerplay!.startOver}-${match.currentPowerplay!.endOver})',
                    style: TextStyle(
                      color: st.powerplayText,
                      fontSize: 11.sp,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
          
          SizedBox(height: 10.h),
          
          // Main Score Card
          Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.bottomCenter,
            children: [
              Container(
                margin: EdgeInsets.only(bottom: 12.h),
                padding: EdgeInsets.fromLTRB(14, 18, 14, 24),
                decoration: BoxDecoration(
                  color: st.cardBg,
                  borderRadius: BorderRadius.circular(16.r),
                  border: Border.all(color: st.cardBorder),
                  boxShadow: [
                    BoxShadow(color: Colors.black.withOpacity(st.isDark ? 0.25 : 0.08), blurRadius: 8, offset: Offset(0, 4)),
                  ],
                ),
                child: Row(
                  children: [
                    // Batting Team Column
                    Expanded(
                      child: Column(
                        children: [
                          Text(
                            battingTeamName,
                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14.sp, color: st.cardTextPrimary),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                          ),
                          SizedBox(height: 8.h),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.baseline,
                              textBaseline: TextBaseline.alphabetic,
                              children: [
                                Text('${score.runs}', style: TextStyle(color: st.scoreRunsColor, fontSize: 44.sp, fontWeight: FontWeight.bold, height: 1.1)),
                                Text('/${score.wickets}${score.isDeclared ? 'd' : ''}', style: TextStyle(color: st.cardTextPrimary, fontSize: 24.sp, fontWeight: FontWeight.bold)),
                              ],
                            ),
                          ),
                          Text('${score.oversDisplay} Overs', style: TextStyle(color: st.scoreRunsColor, fontWeight: FontWeight.bold, fontSize: 12.sp)),
                          SizedBox(height: 6.h),
                          if (match.matchFormat == 'Test') ...[
                            Builder(builder: (_) {
                              final teamInn = TestMatchEngine.resolveInnings(match)
                                  .where((i) => i.teamKey == match.currentBattingTeam && i.inningsNumber < match.currentInnings)
                                  .toList();
                              if (teamInn.isEmpty) {
                                return Text('CRR ${crr.toStringAsFixed(2)}', style: TextStyle(color: st.cardTextSecondary, fontSize: 11.sp, fontWeight: FontWeight.w600));
                              }
                              return Text(
                                '1st Inn: ${teamInn.first.scoreWithDeclared}',
                                style: TextStyle(color: st.cardTextSecondary, fontSize: 11.sp, fontWeight: FontWeight.w600),
                              );
                            }),
                          ] else
                            Text('CRR ${crr.toStringAsFixed(2)}', style: TextStyle(color: st.cardTextSecondary, fontSize: 11.sp, fontWeight: FontWeight.w600)),
                        ],
                      ),
                    ),
                    
                    // VS Circle
                    Container(
                      width: 32.w,
                      height: 32.h,
                      decoration: BoxDecoration(
                        color: st.cardBg,
                        shape: BoxShape.circle,
                        border: Border.all(color: st.cardDivider, width: 1.w),
                        boxShadow: [BoxShadow(color: st.isDark ? Colors.transparent : Colors.black.withOpacity(0.05), blurRadius: 4)],
                      ),
                      child: Center(
                        child: Text('VS', style: TextStyle(fontSize: 10.sp, fontWeight: FontWeight.w800, color: st.cardTextSecondary)),
                      ),
                    ),
                    
                    // Bowling Team Column
                    Expanded(
                      child: Column(
                        children: [
                          Text(
                            bowlingTeamName,
                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14.sp, color: st.cardTextPrimary),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                          ),
                          SizedBox(height: 8.h),
                          if (match.matchFormat == 'Test') ...[
                            Builder(builder: (_) {
                              final bowlInns = TestMatchEngine.resolveInnings(match)
                                  .where((i) => i.teamKey == match.bowlingTeam)
                                  .toList();
                              if (bowlInns.isEmpty) {
                                return Column(
                                  children: [
                                    Text('--', style: TextStyle(color: st.cardTextPrimary, fontSize: 36.sp, fontWeight: FontWeight.bold, height: 1.1, letterSpacing: -1)),
                                    Text('Yet to bat', style: TextStyle(color: st.cardTextSecondary, fontSize: 12.sp, fontWeight: FontWeight.w600)),
                                  ],
                                );
                              }
                              final summary = TestMatchEngine.groupedTeamScoreDisplay(match, match.bowlingTeam);
                              final latestBowlInn = bowlInns.last;
                              return Column(
                                children: [
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      summary,
                                      style: TextStyle(color: st.cardTextPrimary, fontSize: 26.sp, fontWeight: FontWeight.bold, height: 1.2),
                                    ),
                                  ),
                                  Text('${latestBowlInn.score.oversDisplay} Overs', style: TextStyle(color: st.cardTextSecondary, fontWeight: FontWeight.bold, fontSize: 12.sp)),
                                  SizedBox(height: 6.h),
                                  Text(
                                    'Inn: ${latestBowlInn.score.runs}',
                                    style: TextStyle(color: st.cardTextSecondary, fontSize: 11.sp, fontWeight: FontWeight.w600),
                                  ),
                                ],
                              );
                            }),
                          ] else if (match.currentInnings == 1) ...[
                            Text('--', style: TextStyle(color: st.cardTextPrimary, fontSize: 36.sp, fontWeight: FontWeight.bold, height: 1.1, letterSpacing: -1)),
                            Text('Yet to bat', style: TextStyle(color: st.cardTextSecondary, fontSize: 12.sp, fontWeight: FontWeight.w600)),
                            SizedBox(height: 8.h),
                            Text('RRR -', style: TextStyle(color: st.cardTextSecondary, fontSize: 11.sp, fontWeight: FontWeight.w600)),
                          ] else ...[
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.baseline,
                                textBaseline: TextBaseline.alphabetic,
                                children: [
                                  Text('${match.currentBattingTeam == 'team1' ? match.team2Score.runs : match.team1Score.runs}', style: TextStyle(color: st.cardTextPrimary, fontSize: 36.sp, fontWeight: FontWeight.bold, height: 1.1)),
                                  Text('/${match.currentBattingTeam == 'team1' ? match.team2Score.wickets : match.team1Score.wickets}', style: TextStyle(color: st.cardTextPrimary, fontSize: 16.sp, fontWeight: FontWeight.bold)),
                                ],
                              ),
                            ),
                            Text('${match.currentBattingTeam == 'team1' ? match.team2Score.oversDisplay : match.team1Score.oversDisplay} Overs', style: TextStyle(color: st.cardTextSecondary, fontWeight: FontWeight.bold, fontSize: 12.sp)),
                            SizedBox(height: 8.h),
                            Text('RRR ${match.requiredRunRate.toStringAsFixed(2)}', style: TextStyle(color: st.cardTextSecondary, fontSize: 11.sp, fontWeight: FontWeight.w600)),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              
              // Innings Badge (Overlapping bottom)
              Positioned(
                bottom: 0.h,
                child: Container(
                  padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 6.h),
                  decoration: BoxDecoration(
                    color: st.inningsBadgeBg,
                    borderRadius: BorderRadius.circular(12.r),
                    boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.15), blurRadius: 4, offset: Offset(0, 2))],
                  ),
                  child: Text(
                    match.matchFormat == 'Test'
                        ? TestMatchEngine.currentInningsLabel(match).toUpperCase()
                        : _getInningsLabel(match.currentInnings, match.matchFormat).toUpperCase(),
                    style: TextStyle(color: st.inningsBadgeText, fontSize: 11.sp, fontWeight: FontWeight.bold, letterSpacing: 0.5),
                  ),
                ),
              ),
            ],
          ),
          
          if ((match.currentInnings == 2 && match.target != null && match.matchFormat != 'Test') ||
              (match.currentInnings == 4 && match.target != null && match.matchFormat == 'Test')) ...[
             SizedBox(height: 12.h),
             Builder(builder: (context) {
               final runsNeeded = match.target! - score.runs;
               if (runsNeeded <= 0) return SizedBox.shrink();

               if (match.matchFormat == 'Test') {
                 return Container(
                   padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 8.h),
                   decoration: BoxDecoration(
                     color: st.chasePillBg,
                     borderRadius: BorderRadius.circular(20.r),
                   ),
                   child: Text(
                     '$battingTeamName needs $runsNeeded runs to win',
                     style: TextStyle(
                       color: st.chasePillText,
                       fontSize: 14.sp,
                       fontWeight: FontWeight.bold,
                     ),
                   ),
                 );
               }
               
               // Calculate actual balls bowled in the current over
               final overStr = score.overs.toStringAsFixed(1);
               final parts = overStr.split('.');
               final completedOvers = int.parse(parts[0]);
               final ballsInCurrentOver = parts.length > 1 ? int.parse(parts[1]) : 0;
               final ballsBowled = (completedOvers * 6) + ballsInCurrentOver;
               
               final totalBalls = match.oversPerSide * 6;
               final ballsRemaining = totalBalls - ballsBowled;
               
               if (ballsRemaining <= 0) return SizedBox.shrink();
               
               return Container(
                 padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 8.h),
                 decoration: BoxDecoration(
                   color: st.chasePillBg,
                   borderRadius: BorderRadius.circular(20.r),
                 ),
                 child: Text(
                   '$battingTeamName needs $runsNeeded runs in $ballsRemaining balls',
                   style: TextStyle(
                     color: st.chasePillText,
                     fontSize: 14.sp,
                     fontWeight: FontWeight.bold,
                   ),
                 ),
               );
             }),
          ],

          SizedBox(height: 12.h),

          // Stats Bar Card
          Container(
            padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 12.h),
            decoration: BoxDecoration(
              color: st.cardBg,
              borderRadius: BorderRadius.circular(12.r),
              border: Border.all(color: st.cardBorder),
              boxShadow: [
                BoxShadow(color: st.isDark ? Colors.transparent : Colors.black.withOpacity(0.05), blurRadius: 8, offset: Offset(0, 4)),
              ],
            ),
            child: Row(
              children: [
                Expanded(child: _buildStatColumnCricbuzz('CRR', crr.toStringAsFixed(2))),
                Container(height: 36.h, width: 1.w, color: st.cardDivider),
                Expanded(
                  flex: 2,
                  child: _buildStatColumnCricbuzz(
                    'EXTRAS',
                    '${score.extras.total}',
                    subtext: '(B ${score.extras.byes}, LB ${score.extras.legByes}, WD ${score.extras.wides}, NB ${score.extras.noBalls})',
                  ),
                ),
                Container(height: 36.h, width: 1.w, color: st.cardDivider),
                Expanded(
                  child: match.matchFormat == 'Test'
                      ? _buildTestMatchStatus(match)
                      : _buildStatColumnCricbuzz('OVERS', '${match.oversPerSide}'),
                ),
              ],
            ),
          ),
          
          SizedBox(height: 12.h),
        ],
      ),
    );
  }

  Widget _buildStatColumnCricbuzz(String label, String value, {String? subtext}) {
    final st = _scoringTheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: TextStyle(color: st.cardTextSecondary, fontSize: 10.sp, fontWeight: FontWeight.w600, letterSpacing: 0.5)),
        SizedBox(height: 2.h),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(value, style: TextStyle(color: st.cardTextPrimary, fontSize: 16.sp, fontWeight: FontWeight.bold)),
        ),
        if (subtext != null) ...[
          SizedBox(height: 2.h),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 4.w),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(subtext, style: TextStyle(color: st.cardTextSecondary, fontSize: 9.sp, fontWeight: FontWeight.w500)),
            ),
          ),
        ]
      ],
    );
  }

  Widget _buildStatColumn(String label, String value) {
    return Column(
      children: [
        Text(label, style: TextStyle(color: _textSecondary, fontSize: 10.sp, fontWeight: FontWeight.w500, letterSpacing: 0.5)),
        SizedBox(height: 4.h),
        Text(value, style: TextStyle(color: _glowOrange, fontSize: 16.sp, fontWeight: FontWeight.bold, fontFamily: 'monospace')),
      ],
    );
  }

  Widget _buildTestMatchStatus(MatchModel match) {
    final sit = TestMatchEngine.computeSituation(match);
    String label = 'SESSION';
    String value = 'D${match.currentDay} S${match.currentSession}';

    if (match.currentInnings == 4 && sit.runsNeededToWin != null) {
      label = 'NEED';
      value = '${sit.runsNeededToWin}';
    } else if (match.currentInnings > 1) {
      if (sit.battingLead == 0) {
        label = 'LEVEL';
        value = '0';
      } else if (sit.battingLead > 0) {
        label = 'LEAD BY';
        value = '${sit.battingLead}';
      } else {
        label = 'TRAIL BY';
        value = '${-sit.battingLead}';
      }
    }

    return InkWell(
      onTap: () => _showDaySessionSheet(context, match),
      borderRadius: BorderRadius.circular(8.r),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 6.w, vertical: 2.h),
        child: _buildStatColumnCricbuzz(
          label,
          value,
          subtext: 'Day ${match.currentDay} • S${match.currentSession}',
        ),
      ),
    );
  }

  Widget _buildTestScorerControlStrip(BuildContext context, MatchModel match) {
    final st = _scoringTheme;
    final provider = context.read<ScoringProvider>();
    final isStumps = match.playState == 'stumps';
    final isPaused = match.playState == 'lunch' ||
        match.playState == 'tea' ||
        match.playState == 'drinks' ||
        match.playState == 'rain_delay' ||
        match.playState == 'bad_light';

    return Container(
      width: double.infinity,
      margin: EdgeInsets.fromLTRB(12.w, 4.h, 12.w, 8.h),
      padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 8.h),
      decoration: BoxDecoration(
        color: st.testStripBg,
        borderRadius: BorderRadius.circular(12.r),
        border: Border.all(color: st.testStripBorder),
      ),
      child: Wrap(
        spacing: 8.w,
        runSpacing: 6.h,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Material(
            color: st.testPillBg,
            borderRadius: BorderRadius.circular(20.r),
            child: InkWell(
              onTap: () => _showDaySessionSheet(context, match),
              borderRadius: BorderRadius.circular(20.r),
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 6.h),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20.r),
                  border: Border.all(color: Colors.amberAccent.withOpacity(0.55)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.schedule, size: 14.sp, color: Colors.amberAccent),
                    SizedBox(width: 5.w),
                    ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: 165.w),
                      child: Text(
                        TestMatchEngine.daySessionLabel(match),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: st.testPillText,
                          fontSize: 11.sp,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    SizedBox(width: 2.w),
                    Icon(Icons.arrow_drop_down, size: 16.sp, color: Colors.amberAccent),
                  ],
                ),
              ),
            ),
          ),
          if (isPaused)
            ElevatedButton.icon(
              onPressed: () => provider.manageSession(match, playState: 'in_play'),
              icon: const Icon(Icons.play_arrow, size: 16),
              label: Text('Resume', style: TextStyle(fontSize: 11.sp, fontWeight: FontWeight.bold)),
              style: ElevatedButton.styleFrom(
                backgroundColor: _successGreen,
                foregroundColor: Colors.white,
                padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 6.h),
                minimumSize: Size.zero,
              ),
            )
          else
            Wrap(
              spacing: 6.w,
              runSpacing: 6.h,
              children: [
                if (!isStumps && match.isBallDeadForDeclaration && match.currentInnings <= 4)
                  OutlinedButton.icon(
                    onPressed: () => _showInningsChangeDialog(context, provider, match),
                    icon: const Icon(Icons.flag_outlined, size: 15, color: Colors.orangeAccent),
                    label: Text('Declare', style: TextStyle(color: Colors.orangeAccent, fontSize: 11.sp, fontWeight: FontWeight.bold)),
                    style: OutlinedButton.styleFrom(
                      backgroundColor: Colors.orange.withOpacity(0.12),
                      side: const BorderSide(color: Colors.orangeAccent),
                      padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 6.h),
                      minimumSize: Size.zero,
                    ),
                  ),
                if (!isStumps)
                  OutlinedButton.icon(
                    onPressed: () => _confirmStumpsDialog(context, match),
                    icon: const Icon(Icons.nights_stay_outlined, size: 15, color: Colors.amberAccent),
                    label: Text('End Day', style: TextStyle(color: Colors.amberAccent, fontSize: 11.sp, fontWeight: FontWeight.bold)),
                    style: OutlinedButton.styleFrom(
                      backgroundColor: Colors.amber.withOpacity(0.12),
                      side: const BorderSide(color: Colors.amberAccent),
                      padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 6.h),
                      minimumSize: Size.zero,
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildSessionSheetPill({
    required BuildContext context,
    required String label,
    required bool selected,
    required VoidCallback onTap,
    IconData? icon,
    Color activeColor = const Color(0xFFFF8D48),
  }) {
    final th = ThemeHelper.of(context);
    return Material(
      color: selected ? activeColor : th.containerColor,
      borderRadius: BorderRadius.circular(20.r),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20.r),
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 8.h),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20.r),
            border: Border.all(
              color: selected ? activeColor : th.borderColor,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 15.sp, color: selected ? Colors.white : activeColor),
                SizedBox(width: 6.w),
              ],
              Text(
                label,
                style: TextStyle(
                  color: selected ? Colors.white : th.textPrimary,
                  fontSize: 12.sp,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showDaySessionSheet(BuildContext context, MatchModel match) async {
    final provider = context.read<ScoringProvider>();
    final th = ThemeHelper.of(context);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: th.cardBg,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20.r))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(16.w, 12.h, 16.w, 16.h),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40.w,
                    height: 4.h,
                    margin: EdgeInsets.only(bottom: 12.h),
                    decoration: BoxDecoration(
                      color: th.dividerColor,
                      borderRadius: BorderRadius.circular(2.r),
                    ),
                  ),
                ),
                Text(
                  'Day ${match.currentDay} of ${match.maxScheduledDays} • Session Management',
                  style: TextStyle(fontSize: 16.sp, fontWeight: FontWeight.bold, color: th.textPrimary),
                ),
                SizedBox(height: 4.h),
                Text(
                  'Current Status: ${TestMatchEngine.daySessionLabel(match)}',
                  style: TextStyle(fontSize: 12.sp, color: AppTheme.primaryOrange, fontWeight: FontWeight.w700),
                ),
                SizedBox(height: 14.h),
                Text('Match Day', style: TextStyle(fontSize: 12.sp, fontWeight: FontWeight.w700, color: th.textSecondary)),
                SizedBox(height: 8.h),
                Wrap(
                  spacing: 8.w,
                  runSpacing: 8.h,
                  children: List.generate(match.maxScheduledDays, (i) => i + 1).map((day) {
                    final selected = match.currentDay == day;
                    final label = (match.reserveDays > 0 && day > match.matchDurationDays)
                        ? 'Day $day (Reserve)'
                        : 'Day $day';
                    return _buildSessionSheetPill(
                      context: ctx,
                      label: label,
                      selected: selected,
                      icon: Icons.calendar_today,
                      onTap: () async {
                        Navigator.pop(ctx);
                        await provider.manageSession(match, dayNumber: day, playState: 'in_play');
                      },
                    );
                  }).toList(),
                ),
                SizedBox(height: 14.h),
                Text('Active Session', style: TextStyle(fontSize: 12.sp, fontWeight: FontWeight.w700, color: th.textSecondary)),
                SizedBox(height: 8.h),
                Wrap(
                  spacing: 8.w,
                  runSpacing: 8.h,
                  children: [1, 2, 3].map((sess) {
                    final selected = match.currentSession == sess && match.playState == 'in_play';
                    return _buildSessionSheetPill(
                      context: ctx,
                      label: 'Session $sess (${TestMatchEngine.sessionTimeOfDay(sess)})',
                      selected: selected,
                      icon: selected ? Icons.check_circle : Icons.schedule,
                      onTap: () async {
                        Navigator.pop(ctx);
                        await provider.manageSession(match, sessionNumber: sess, playState: 'in_play');
                      },
                    );
                  }).toList(),
                ),
                SizedBox(height: 16.h),
                Text('Play State, Breaks & Interruptions', style: TextStyle(fontSize: 12.sp, fontWeight: FontWeight.w700, color: th.textSecondary)),
                SizedBox(height: 8.h),
                Wrap(
                  spacing: 8.w,
                  runSpacing: 8.h,
                  children: [
                    ('in_play', 'In Play / Resume', Icons.play_arrow, _successGreen),
                    ('lunch', 'Lunch Break', Icons.restaurant, Colors.orange),
                    ('tea', 'Tea Break', Icons.free_breakfast, Colors.orange),
                    ('drinks', 'Drinks', Icons.local_drink, Colors.orange),
                    ('rain_delay', 'Rain Delay', Icons.cloudy_snowing, Colors.lightBlue),
                    ('bad_light', 'Bad Light', Icons.wb_twilight, Colors.amber),
                  ].map((item) {
                    final active = match.playState == item.$1;
                    return _buildSessionSheetPill(
                      context: ctx,
                      label: item.$2,
                      selected: active,
                      icon: item.$3,
                      activeColor: item.$4,
                      onTap: () async {
                        Navigator.pop(ctx);
                        await provider.manageSession(match, playState: item.$1);
                      },
                    );
                  }).toList(),
                ),
                SizedBox(height: 16.h),
                Divider(color: th.dividerColor),
                Text('Day & Match Actions', style: TextStyle(fontSize: 12.sp, fontWeight: FontWeight.w700, color: th.textSecondary)),
                SizedBox(height: 4.h),
                if (match.playState != 'stumps')
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.nights_stay, color: Colors.amber),
                    title: Text('End Day ${match.currentDay} – Stumps', style: TextStyle(color: th.textPrimary, fontWeight: FontWeight.w600)),
                    subtitle: Text('Pause scoring and preserve exact match position', style: TextStyle(color: th.textSecondary, fontSize: 12.sp)),
                    onTap: () {
                      Navigator.pop(ctx);
                      _confirmStumpsDialog(context, match);
                    },
                  )
                else ...[
                  if (match.currentDay < match.maxScheduledDays)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.wb_sunny, color: Colors.orange),
                      title: Text('Start Day ${match.currentDay + 1}', style: TextStyle(color: th.textPrimary, fontWeight: FontWeight.w600)),
                      subtitle: Text('Begin Session 1 (Morning) and restore state', style: TextStyle(color: th.textSecondary, fontSize: 12.sp)),
                      onTap: () {
                        Navigator.pop(ctx);
                        _confirmStartNextDayDialog(context, match);
                      },
                    ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.undo, color: Colors.blue),
                    title: Text('Reopen Day ${match.stumpsDay ?? match.currentDay}', style: TextStyle(color: th.textPrimary, fontWeight: FontWeight.w600)),
                    subtitle: Text('Continue play if Stumps was tapped early', style: TextStyle(color: th.textSecondary, fontSize: 12.sp)),
                    onTap: () {
                      Navigator.pop(ctx);
                      _confirmReopenDayDialog(context, match);
                    },
                  ),
                ],
                if (match.playState != 'stumps' && match.isBallDeadForDeclaration && match.currentInnings <= 4)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.flag, color: Colors.orange),
                    title: Text('Declare Innings', style: TextStyle(color: th.textPrimary, fontWeight: FontWeight.w600)),
                    subtitle: Text(
                      'Close ${TestMatchEngine.currentInningsLabel(match)} as ${(match.currentBattingTeam == 'team1' ? match.team1Score : match.team2Score).runs}/${(match.currentBattingTeam == 'team1' ? match.team1Score : match.team2Score).wickets}d',
                      style: TextStyle(color: th.textSecondary, fontSize: 12.sp),
                    ),
                    onTap: () {
                      Navigator.pop(ctx);
                      _showInningsChangeDialog(context, provider, match);
                    },
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _confirmStumpsDialog(BuildContext context, MatchModel match) async {
    final provider = context.read<ScoringProvider>();
    final sit = TestMatchEngine.computeSituation(match);
    final th = ThemeHelper.of(context);
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: th.cardBg,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16.r)),
        title: Text('End Day ${match.currentDay} – Stumps?', style: TextStyle(color: th.textPrimary, fontWeight: FontWeight.bold)),
        content: Text(
          'Scoring will be locked until Day ${match.currentDay + 1} begins or you reopen Day ${match.currentDay}.\n\nCurrent state: ${sit.headline}',
          style: TextStyle(color: th.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('CANCEL', style: TextStyle(color: th.textSecondary)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.amber[800], foregroundColor: Colors.white),
            child: const Text('CONFIRM STUMPS'),
          ),
        ],
      ),
    );
    if (confirm == true) {
      await provider.endDayStumps(match);
    }
  }

  Future<void> _confirmStartNextDayDialog(BuildContext context, MatchModel match) async {
    final provider = context.read<ScoringProvider>();
    final nextDay = match.currentDay + 1;
    final th = ThemeHelper.of(context);
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: th.cardBg,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16.r)),
        title: Text('Start Day $nextDay?', style: TextStyle(color: th.textPrimary, fontWeight: FontWeight.bold)),
        content: Text(
          'Resume play on Day $nextDay – Session 1 (Morning) with the exact saved batters, bowler, score, and innings?',
          style: TextStyle(color: th.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('CANCEL', style: TextStyle(color: th.textSecondary)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primaryOrange, foregroundColor: Colors.white),
            child: Text('START DAY $nextDay'),
          ),
        ],
      ),
    );
    if (confirm == true) {
      await provider.startNextDay(match, targetDay: nextDay);
    }
  }

  Future<void> _confirmReopenDayDialog(BuildContext context, MatchModel match) async {
    final provider = context.read<ScoringProvider>();
    final day = match.stumpsDay ?? match.currentDay;
    final th = ThemeHelper.of(context);
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: th.cardBg,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16.r)),
        title: Text('Reopen Day $day?', style: TextStyle(color: th.textPrimary, fontWeight: FontWeight.bold)),
        content: Text(
          'Unlock scoring and resume Day $day (${TestMatchEngine.sessionName(match.currentSession)})?',
          style: TextStyle(color: th.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('CANCEL', style: TextStyle(color: th.textSecondary)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.blue, foregroundColor: Colors.white),
            child: const Text('REOPEN PLAY'),
          ),
        ],
      ),
    );
    if (confirm == true) {
      await provider.reopenDay(match);
    }
  }
  
  Widget _buildGlassStatCard(String label, String value, Color color) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 10.h),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(12.r),
        border: Border.all(color: color.withOpacity(0.3)),
        boxShadow: [BoxShadow(color: color.withOpacity(0.15), blurRadius: 12)],
      ),
      child: Column(
        children: [
          Text(label, style: TextStyle(color: _textSecondary, fontSize: 10.sp, fontWeight: FontWeight.w600, letterSpacing: 1)),
          SizedBox(height: 2.h),
          Text(value, style: TextStyle(color: color, fontSize: 18.sp, fontWeight: FontWeight.bold, fontFamily: 'monospace',
            shadows: [Shadow(color: color.withOpacity(0.5), blurRadius: 8)])),
        ],
      ),
    );
  }
  
  Widget _buildStatItem(String label, String value, Color color) {
    return Column(
      children: [
        Text(label, style: TextStyle(color: _textSecondary, fontSize: 10.sp, fontWeight: FontWeight.w500, letterSpacing: 0.5)),
        SizedBox(height: 2.h),
        Text(value, style: TextStyle(color: color, fontSize: 18.sp, fontWeight: FontWeight.bold)),
      ],
    );
  }
  
  Widget _buildPlayersSection(
    BuildContext context, 
    MatchModel match,
    BatterStats striker, 
    BatterStats nonStriker, 
    BowlerStats bowler,
    TeamScore battingScore,
    TeamScore bowlingScore,
    List<BallEvent> thisOverBalls,
  ) {
    final st = _scoringTheme;
    return Container(
      margin: EdgeInsets.symmetric(horizontal: 12.w),
      padding: EdgeInsets.all(16.w),
      decoration: BoxDecoration(
        color: st.cardBg,
        borderRadius: BorderRadius.circular(12.r),
        border: Border.all(color: st.cardBorder),
        boxShadow: [
          BoxShadow(color: st.isDark ? Colors.transparent : Colors.black.withOpacity(0.05), blurRadius: 8, offset: Offset(0, 4)),
        ],
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Batsmen Panel
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.sports_cricket,
                        size: 14.sp,
                        color: st.sectionAccent,
                      ),
                      SizedBox(width: 6.w),
                      Flexible(
                        child: Text(
                          'BATSMEN',
                          style: TextStyle(
                            color: st.sectionAccent,
                            fontSize: 11.sp,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 12.h),
                  _buildBatsmanRowCricbuzz(striker, isStriker: true, onTap: () => _showBatterSelector(context, match, battingScore, 'striker')),
                  Padding(
                    padding: EdgeInsets.symmetric(vertical: 8.h),
                    child: Divider(height: 1.h, color: st.cardDivider),
                  ),
                  _buildBatsmanRowCricbuzz(nonStriker, isStriker: false, onTap: () => _showBatterSelector(context, match, battingScore, 'non-striker')),
                ],
              ),
            ),
            Container(width: 1.w, color: st.cardDivider, margin: EdgeInsets.symmetric(horizontal: 12.w)),
            // Bowler Panel
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.sports_baseball,
                        size: 14.sp,
                        color: st.sectionAccent,
                      ),
                      SizedBox(width: 6.w),
                      Flexible(
                        child: Text(
                          'BOWLER',
                          style: TextStyle(
                            color: st.sectionAccent,
                            fontSize: 11.sp,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 12.h),
                  _buildBowlerRowCricbuzz(bowler, onTap: () => _showBowlerSelector(context, match, bowlingScore)),
                  Spacer(),
                  SizedBox(height: 12.h),
                  // This Over inline
                  Row(
                    children: [
                      ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: 68.w),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            'This Over:',
                            style: TextStyle(color: st.cardTextSecondary, fontSize: 10.sp, fontWeight: FontWeight.w600),
                          ),
                        ),
                      ),
                      SizedBox(width: 4.w),
                      Expanded(
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: thisOverBalls.map((b) => _buildMiniBallCircle(b)).toList(),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBatsmanRowCricbuzz(BatterStats batter, {required bool isStriker, VoidCallback? onTap}) {
    final st = _scoringTheme;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Row(
        children: [
          if (isStriker)
            Container(
              margin: EdgeInsets.only(right: 6.w),
              padding: EdgeInsets.all(2.w),
              decoration: BoxDecoration(color: st.sixBtnBg, shape: BoxShape.circle),
              child: Icon(Icons.star, size: 10.sp, color: st.sixBtnText),
            )
          else
            SizedBox(width: 20.w),
          Expanded(
            flex: 3,
            child: Text(
              batter.playerName,
              style: TextStyle(
                color: st.cardTextPrimary,
                fontSize: 13.sp,
                fontWeight: isStriker ? FontWeight.bold : FontWeight.w600,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          SizedBox(width: 4.w),
          Flexible(
            flex: 2,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    '${batter.runs}',
                    style: TextStyle(color: st.cardTextPrimary, fontSize: 14.sp, fontWeight: FontWeight.bold),
                  ),
                  Text(
                    ' (${batter.balls})',
                    style: TextStyle(color: st.cardTextSecondary, fontSize: 10.sp, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBowlerRowCricbuzz(BowlerStats bowler, {VoidCallback? onTap}) {
    final st = _scoringTheme;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            flex: 3,
            child: Text(
              bowler.playerName,
              style: TextStyle(color: st.cardTextPrimary, fontSize: 13.sp, fontWeight: FontWeight.bold),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          SizedBox(width: 4.w),
          Flexible(
            flex: 2,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text(
                '${bowler.oversDisplay}-${bowler.maidens}-${bowler.runs}-${bowler.wickets}',
                style: TextStyle(color: st.bowlerFigureColor, fontSize: 12.sp, fontWeight: FontWeight.bold),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMiniBallCircle(BallEvent ball) {
    final st = _scoringTheme;
    Color bgColor = st.miniDotBg;
    Color textColor = st.miniDotText;
    String label = '${ball.runs}';
    
    if (ball.wicket != null) {
      bgColor = st.wicketBtnBg;
      textColor = st.wicketBtnText;
      label = 'W';
    } else if (ball.extraType == 'wide') {
      bgColor = Colors.orange;
      textColor = Colors.white;
      label = ball.totalRuns > 1 ? 'WD+${ball.totalRuns - 1}' : 'WD';
    } else if (ball.extraType == 'no-ball') {
      bgColor = Colors.orange;
      textColor = Colors.white;
      label = ball.totalRuns > 1 ? 'NB+${ball.runs}' : 'NB';
    } else if (ball.extraType == 'bye' || ball.extraType == 'leg-bye') {
      bgColor = Colors.purple.shade100;
      textColor = Colors.purple.shade800;
      label = '${ball.totalRuns}${ball.extraType == 'leg-bye' ? 'LB' : 'B'}';
    } else if (ball.runs == 4) {
      bgColor = st.fourBtnBg;
      textColor = st.fourBtnText;
      label = '4';
    } else if (ball.runs == 6) {
      bgColor = st.sixBtnBg;
      textColor = st.sixBtnText;
      label = '6';
    }

    return Container(
      margin: EdgeInsets.only(right: 4.w),
      constraints: BoxConstraints(minWidth: 18, minHeight: 18),
      padding: EdgeInsets.symmetric(horizontal: 3.w, vertical: 2.h),
      decoration: BoxDecoration(color: bgColor, borderRadius: BorderRadius.circular(9.r)),
      child: Center(
        child: Text(
          label,
          style: TextStyle(color: textColor, fontSize: 8.sp, fontWeight: FontWeight.bold),
        ),
      ),
    );
  }
  
  Widget _buildCyberPlayerCard(BuildContext context, {
    required IconData icon,
    required String label,
    required String stats,
    required String detail,
    required bool isActive,
    required Color color,
    VoidCallback? onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.all(12.w),
        decoration: BoxDecoration(
          color: color.withOpacity(0.08),
          borderRadius: BorderRadius.circular(12.r),
          border: Border.all(color: color.withOpacity(isActive ? 0.5 : 0.2)),
          boxShadow: isActive ? [BoxShadow(color: color.withOpacity(0.15), blurRadius: 12)] : null,
        ),
        child: Row(
          children: [
            Container(
              padding: EdgeInsets.all(8.w),
              decoration: BoxDecoration(
                color: color.withOpacity(0.15),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 18.sp, color: color),
            ),
            SizedBox(width: 10.w),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13.sp,
                      color: isActive ? color : _textSecondary,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                  SizedBox(height: 2.h),
                  Row(
                    children: [
                      Text(stats, style: TextStyle(fontSize: 14.sp, color: _textPrimary, fontWeight: FontWeight.w600, fontFamily: 'monospace')),
                      SizedBox(width: 8.w),
                      Text(detail, style: TextStyle(fontSize: 10.sp, color: _textSecondary)),
                    ],
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right, size: 18.sp, color: color.withOpacity(0.5)),
          ],
        ),
      ),
    );
  }
  
  Widget _buildPlayerChip(BuildContext context, {
    required IconData icon,
    required String label,
    required String sublabel,
    required bool isActive,
    Color? color,
    VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8.r),
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 8.h),
        decoration: BoxDecoration(
          color: color ?? (isActive ? _glowOrange.withOpacity(0.1) : _cardDark),
          borderRadius: BorderRadius.circular(8.r),
          border: Border.all(
            color: isActive ? _glowOrange.withOpacity(0.5) : _textSecondary.withOpacity(0.3),
          ),
        ),
        child: Row(
          children: [
            Icon(icon, size: 18.sp, color: isActive ? _glowOrange : _textSecondary),
            SizedBox(width: 8.w),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13.sp,
                      color: isActive ? _glowOrange : _textSecondary,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    sublabel,
                    style: TextStyle(fontSize: 11.sp, color: _textSecondary),
                  ),
                ],
              ),
            ),
            Icon(Icons.edit, size: 14.sp, color: _textSecondary.withOpacity(0.5)),
          ],
        ),
      ),
    );
  }
  
  void _showBatterSelector(BuildContext context, MatchModel match, TeamScore battingScore, String type) async {
    final provider = context.read<ScoringProvider>();
    final excludeId = type == 'striker' ? provider.currentNonStrikerId : provider.currentStrikerId;
    
    // Get batters - first check if we have them in the score, otherwise fetch from team
    List<BatterStats> availableBatters = [...battingScore.batters];
    
    // If no batters in score, try to fetch from team
    if (availableBatters.isEmpty) {
      final isTeam1Batting = match.currentBattingTeam == 'team1';
      final teamId = isTeam1Batting ? match.team1Id : match.team2Id;
      
      if (teamId.isNotEmpty && teamId != 't1' && teamId != 't2') {
        final team = await FirebaseDataService.instance.getTeamById(teamId);
        if (team != null) {
          availableBatters = team.players.map((p) => BatterStats(
            playerId: p.userId.isNotEmpty ? p.userId : 'p_${p.name.replaceAll(' ', '_')}',
            playerName: p.name,
          )).toList();
        }
      }
    }
    
    if (!context.mounted) return;

    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => PlayerSelectionDialog(
        title: type == 'striker' ? 'Select Striker' : 'Select Non-Striker',
        batters: availableBatters,
        excludePlayerId: excludeId,
        showBatters: true,
        showBowlers: false,
      ),
    );
    
    if (result != null && result['player'] is BatterStats) {
      final batter = result['player'] as BatterStats;
      final isNew = result['isNew'] == true;
      final isTeam1Batting = match.currentBattingTeam == 'team1';
      
      // Always update the match with the selected player
      final currentScore = isTeam1Batting ? match.team1Score : match.team2Score;
      final existingBatter = currentScore.batters.where((b) => b.playerId == batter.playerId).firstOrNull;
      
      if (existingBatter == null || isNew) {
        // Add new player to match batters via ScoringProvider (preserve stats if already present)
        final baseBatter = existingBatter ?? batter;
        final newBatter = baseBatter.copyWith(isPlaying: true, isOnStrike: type == 'striker');
        final updatedBatters = [...currentScore.batters.where((b) => b.playerId != batter.playerId), newBatter];
        final updatedScore = currentScore.copyWith(batters: updatedBatters);

        await provider.persistPlayersAndScores(
          match,
          team1Score: isTeam1Batting ? updatedScore : null,
          team2Score: isTeam1Batting ? null : updatedScore,
          strikerId: type == 'striker' ? batter.playerId : null,
          nonStrikerId: type == 'striker' ? null : batter.playerId,
        );
      }
      
      if (type == 'striker') {
        provider.setCurrentPlayers(
          strikerId: batter.playerId, 
          strikerName: batter.playerName,
          matchId: match.id,
        );
      } else {
        provider.setCurrentPlayers(
          nonStrikerId: batter.playerId, 
          nonStrikerName: batter.playerName,
          matchId: match.id,
        );
      }
    }
  }
  
  void _showBowlerSelector(BuildContext context, MatchModel match, TeamScore bowlingScore) async {
    final provider = context.read<ScoringProvider>();
    
    // Get bowlers - first check if we have them in the score, otherwise fetch from team
    List<BowlerStats> availableBowlers = [...bowlingScore.bowlers];
    
    // If no bowlers in score, try to fetch from team
    if (availableBowlers.isEmpty) {
      final isTeam1Bowling = match.bowlingTeam == 'team1';
      final teamId = isTeam1Bowling ? match.team1Id : match.team2Id;
      
      if (teamId.isNotEmpty && teamId != 't1' && teamId != 't2') {
        final team = await FirebaseDataService.instance.getTeamById(teamId);
        if (team != null) {
          availableBowlers = team.players.map((p) => BowlerStats(
            playerId: p.userId.isNotEmpty ? p.userId : 'p_${p.name.replaceAll(' ', '_')}',
            playerName: p.name,
          )).toList();
        }
      }
    }
    
    if (!context.mounted) return;

    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => PlayerSelectionDialog(
        title: 'Select Bowler',
        bowlers: availableBowlers,
        excludePlayerId: provider.lastOverBowlerId, // Can't bowl consecutive overs
        showBatters: false,
        showBowlers: true,
      ),
    );
    
    if (result != null && result['player'] is BowlerStats) {
      final bowler = result['player'] as BowlerStats;
      final isNew = result['isNew'] == true;
      final isTeam1Bowling = match.bowlingTeam == 'team1';
      
      // Always update the match with the selected bowler
      final currentScore = isTeam1Bowling ? match.team1Score : match.team2Score;
      final existingBowler = currentScore.bowlers.where((b) => b.playerId == bowler.playerId).firstOrNull;
      
      if (existingBowler == null || isNew) {
        // Add or activate bowler via ScoringProvider (preserve existing stats)
        final baseBowler = existingBowler ?? bowler;
        final newBowler = baseBowler.copyWith(isBowling: true);
        final updatedBowlers = [
          ...currentScore.bowlers
              .where((b) => b.playerId != bowler.playerId)
              .map((b) => b.copyWith(isBowling: false)),
          newBowler,
        ];
        final updatedScore = currentScore.copyWith(bowlers: updatedBowlers);

        await provider.persistPlayersAndScores(
          match,
          team1Score: isTeam1Bowling ? updatedScore : null,
          team2Score: isTeam1Bowling ? null : updatedScore,
          bowlerId: bowler.playerId,
        );
      }
      
      provider.setCurrentPlayers(
        bowlerId: bowler.playerId, 
        bowlerName: bowler.playerName,
        matchId: match.id,
      );
    }
  }
  
  Widget _buildThisOverSection(BuildContext context, List<BallEvent> balls, MatchModel match) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 14.h),
      color: _stadiumBlack,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Text('OVER ${match.currentOver + 1}', 
                    style: TextStyle(color: _glowOrange, fontWeight: FontWeight.bold, fontSize: 12.sp, letterSpacing: 1.5,
                      shadows: [Shadow(color: _glowOrange.withOpacity(0.5), blurRadius: 6)])),
                  SizedBox(width: 12.w),
                  Container(
                    padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 3.h),
                    decoration: BoxDecoration(
                      color: _glassWhite,
                      borderRadius: BorderRadius.circular(10.r),
                    ),
                    child: Text('${balls.length}/6', style: TextStyle(color: _textSecondary, fontSize: 11.sp, fontFamily: 'monospace')),
                  ),
                ],
              ),
              if (balls.length >= 6)
                SizedBox.shrink(),
            ],
          ),
          SizedBox(height: 12.h),
          SizedBox(
            height: 42.h,
            child: balls.isEmpty 
              ? Center(child: Text('AWAITING DELIVERY', style: TextStyle(color: _textSecondary.withOpacity(0.5), fontSize: 12.sp, letterSpacing: 1)))
              : ListView.builder(
                  scrollDirection: Axis.horizontal,
                  itemCount: balls.length,
                  itemBuilder: (context, index) {
                    final ball = balls[index];
                    return _buildCyberBallChip(ball);
                  },
                ),
          ),
        ],
      ),
    );
  }
  
  Widget _buildCyberBallChip(BallEvent ball) {
    Color color = _glowOrange;
    String label = ball.displayString;
    
    if (ball.wicket != null) { 
      color = _liveRed;
      label = 'W';
    } else if (ball.runs == 4 && ball.extraType == null) { 
      color = const Color(0xFF3B82F6);
    } else if (ball.runs == 6 && ball.extraType == null) { 
      color = _sixPurple;
    } else if (ball.extraType == 'wide' || ball.extraType == 'no-ball') {
      color = _glowOrangeDim;
    } else if (ball.extraType == 'bye' || ball.extraType == 'leg-bye') {
      color = const Color(0xFFA855F7);
    } else if (ball.runs == 0) {
      color = _textSecondary;
    }
    
    return Container(
      margin: EdgeInsets.only(right: 10.w),
      constraints: BoxConstraints(minWidth: 42),
      padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 8.h),
      decoration: BoxDecoration(
        color: color.withOpacity(0.15),
        borderRadius: BorderRadius.circular(20.r),
        border: Border.all(color: color.withOpacity(0.5), width: 1.5.w),
        boxShadow: [BoxShadow(color: color.withOpacity(0.25), blurRadius: 10)],
      ),
      child: Center(
        child: Text(
          label, 
          style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 14.sp, fontFamily: 'monospace',
            shadows: [Shadow(color: color.withOpacity(0.7), blurRadius: 6)]),
        ),
      ),
    );
  }
  
  Widget _buildBallChip(BallEvent ball) {
    Color bgColor = _cardDark;
    Color textColor = _textPrimary;
    String label = ball.displayString;
    
    if (ball.wicket != null) { 
      bgColor = _liveRed.withOpacity(0.2);
      textColor = _liveRed;
      label = 'W';
    } else if (ball.runs == 4 && ball.extraType == null) { 
      bgColor = const Color(0xFF3B82F6).withOpacity(0.2);
      textColor = const Color(0xFF3B82F6);
    } else if (ball.runs == 6 && ball.extraType == null) { 
      bgColor = _sixPurple.withOpacity(0.2);
      textColor = _sixPurple;
    } else if (ball.extraType == 'wide' || ball.extraType == 'no-ball') {
      bgColor = _glowOrangeDim.withOpacity(0.2);
      textColor = _glowOrangeDim;
    } else if (ball.extraType == 'bye' || ball.extraType == 'leg-bye') {
      bgColor = const Color(0xFFA855F7).withOpacity(0.2);
      textColor = const Color(0xFFA855F7);
    }
    
    return Container(
      margin: EdgeInsets.only(right: 8.w),
      constraints: BoxConstraints(minWidth: 36),
      padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 6.h),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(18.r),
        border: Border.all(color: textColor.withOpacity(0.4)),
      ),
      child: Center(
        child: Text(
          label, 
          style: TextStyle(color: textColor, fontWeight: FontWeight.bold, fontSize: 13.sp),
        ),
      ),
    );
  }
  
  Future<void> _applySelectedBowler(
    BuildContext context,
    ScoringProvider provider,
    MatchModel match, {
    required TeamScore bowlingScore,
    required List<BowlerStats> bowlerPool,
    required BowlerStats selected,
  }) async {
    provider.changeBowler(
      selected.playerId,
      bowlerName: selected.playerName,
      matchId: match.id,
    );

    final alreadyInPool = bowlerPool.any((b) => b.playerId == selected.playerId);
    final updatedBowlers = [
      ...bowlerPool.map(
        (b) => b.copyWith(isBowling: b.playerId == selected.playerId),
      ),
      if (!alreadyInPool) selected.copyWith(isBowling: true),
    ];

    final isTeam1Batting = match.currentBattingTeam == 'team1';
    final updatedBowlScore = bowlingScore.copyWith(bowlers: updatedBowlers);
    await provider.persistPlayersAndScores(
      match,
      team1Score: isTeam1Batting ? null : updatedBowlScore,
      team2Score: isTeam1Batting ? updatedBowlScore : null,
      bowlerId: selected.playerId,
    );
  }

  void _showEndOverDialog(BuildContext context, MatchModel match) async {
    final provider = context.read<ScoringProvider>();
    final isTeam1Batting = match.currentBattingTeam == 'team1';
    final bowlingScore = isTeam1Batting ? match.team2Score : match.team1Score;
    
    final result = await showDialog<BowlerStats>(
      context: context,
      builder: (ctx) => ChangeBowlerDialog(
        bowlers: bowlingScore.bowlers,
        currentBowlerId: provider.currentBowlerId,
        lastOverBowlerId: provider.currentBowlerId, // Current bowler can't bowl next over
      ),
    );
    
    if (result != null && context.mounted) {
      await _applySelectedBowler(
        context,
        provider,
        match,
        bowlingScore: bowlingScore,
        bowlerPool: bowlingScore.bowlers,
        selected: result,
      );
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${result.playerName} will bowl the next over'),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    }
  }
  
  Widget _buildTargetInfo(MatchModel match) {
    return Container(
      margin: EdgeInsets.symmetric(horizontal: 16.w),
      padding: EdgeInsets.all(12.w),
      decoration: BoxDecoration(
        color: Colors.orange.shade50,
        borderRadius: BorderRadius.circular(8.r),
        border: Border.all(color: Colors.orange.shade200),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          Column(
            children: [
              Text('Need', style: TextStyle(fontSize: 12.sp, color: ThemeHelper.of(context).textSecondary)),
              Text('${match.runsRequired}', style: TextStyle(fontSize: 18.sp, fontWeight: FontWeight.bold)),
            ],
          ),
          Container(width: 1.w, height: 30.h, color: Colors.orange.shade200),
          Column(
            children: [
              Text('From', style: TextStyle(fontSize: 12.sp, color: ThemeHelper.of(context).textSecondary)),
              Text('${match.ballsRemaining}', style: TextStyle(fontSize: 18.sp, fontWeight: FontWeight.bold)),
            ],
          ),
          Container(width: 1.w, height: 30.h, color: Colors.orange.shade200),
          Column(
            children: [
              Text('RRR', style: TextStyle(fontSize: 12.sp, color: ThemeHelper.of(context).textSecondary)),
              Text(match.requiredRunRate.toStringAsFixed(2), 
                  style: TextStyle(fontSize: 18.sp, fontWeight: FontWeight.bold, color: Colors.orange)),
            ],
          ),
        ],
      ),
    );
  }
  
  Widget _buildScoringKeypad(
    BuildContext context, 
    ScoringProvider provider, 
    MatchModel match,
    TeamScore battingScore,
    TeamScore bowlingScore,
  ) {
    final isTestMatch = match.matchFormat == 'Test';
    // Check end & pause conditions
    final maxWickets = (!isTestMatch && match.currentInnings > 2) ? 2 : 10; // Super Over = 2 wickets
    final isAllOut = battingScore.wickets >= maxWickets;
    final areOversComplete = !match.isUnlimitedOvers && match.oversPerSide > 0 && battingScore.overs >= match.oversPerSide;
    final targetReached = (isTestMatch ? match.currentInnings == 4 : (match.currentInnings == 2 || match.currentInnings == 4)) &&
        match.target != null &&
        battingScore.runs >= match.target!;
    final matchFinished = match.status == 'completed';
    final isSuperOver = !isTestMatch && match.currentInnings >= 3;

    final st = _scoringTheme;
    final panelGradient = LinearGradient(
      colors: [st.panelBg, _stadiumBlack],
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
    );

    if (isTestMatch && !matchFinished && match.playState == 'stumps') {
      final sDay = match.stumpsDay ?? match.currentDay;
      final sit = TestMatchEngine.computeSituation(match);
      return Container(
        margin: EdgeInsets.all(12.w),
        padding: EdgeInsets.all(20.w),
        decoration: BoxDecoration(
          gradient: panelGradient,
          borderRadius: BorderRadius.circular(16.r),
          border: Border.all(color: Colors.amberAccent.withOpacity(0.4)),
        ),
        child: Column(
          children: [
            Icon(Icons.nights_stay, color: Colors.amberAccent, size: 32.sp),
            SizedBox(height: 8.h),
            Text(
              'STUMPS – DAY $sDay',
              style: TextStyle(fontSize: 18.sp, fontWeight: FontWeight.bold, color: Colors.amberAccent, letterSpacing: 1.5),
            ),
            SizedBox(height: 6.h),
            Text(
              sit.headline,
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white70, fontSize: 13.sp),
            ),
            SizedBox(height: 16.h),
            if (sDay < match.maxScheduledDays) ...[
              SizedBox(
                width: double.infinity,
                child: _buildNeonButton(
                  'START DAY ${sDay + 1} – SESSION 1',
                  () => _confirmStartNextDayDialog(context, match),
                  _glowOrange,
                ),
              ),
              SizedBox(height: 10.h),
            ],
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _confirmReopenDayDialog(context, match),
                    style: OutlinedButton.styleFrom(side: const BorderSide(color: Colors.white54), foregroundColor: Colors.white),
                    child: Text('Reopen Day $sDay', maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                ),
                SizedBox(width: 10.w),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _showEndMatchDialog(context, match),
                    style: OutlinedButton.styleFrom(side: const BorderSide(color: Colors.redAccent), foregroundColor: Colors.redAccent),
                    child: const Text('End / Draw', maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    if (isTestMatch && !matchFinished && match.followOnDecisionPending) {
      final innings = TestMatchEngine.resolveInnings(match);
      final inn1 = innings.isNotEmpty ? innings[0] : null;
      final inn2 = innings.length >= 2 ? innings[1] : null;
      final lead = inn1 != null && inn2 != null ? inn1.runs - inn2.runs : 0;
      return Container(
        margin: EdgeInsets.all(12.w),
        padding: EdgeInsets.all(20.w),
        decoration: BoxDecoration(
          gradient: panelGradient,
          borderRadius: BorderRadius.circular(16.r),
          border: Border.all(color: Colors.amber.withOpacity(0.5)),
        ),
        child: Column(
          children: [
            Text(
              'FOLLOW-ON AVAILABLE',
              style: TextStyle(fontSize: 18.sp, fontWeight: FontWeight.bold, color: Colors.amber, letterSpacing: 1.5),
            ),
            SizedBox(height: 6.h),
            Text(
              '${inn1?.teamName ?? ''} lead by $lead runs (threshold ${match.followOnThreshold}). Choice is irreversible once confirmed.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white70, fontSize: 12.sp),
            ),
            SizedBox(height: 16.h),
            SizedBox(
              width: double.infinity,
              child: _buildNeonButton(
                'ENFORCE FOLLOW-ON',
                () => _showFollowOnDecisionDialog(context, match),
                Colors.amber[800]!,
              ),
            ),
            SizedBox(height: 10.h),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: () => provider.decideFollowOn(match, enforce: false),
                style: OutlinedButton.styleFrom(side: BorderSide(color: _glowOrange), foregroundColor: Colors.white),
                child: Text('${inn1?.teamName ?? 'Team 1'} Bat 2nd Innings'),
              ),
            ),
          ],
        ),
      );
    }

    if (isTestMatch &&
        !matchFinished &&
        (match.playState == 'lunch' ||
            match.playState == 'tea' ||
            match.playState == 'drinks' ||
            match.playState == 'rain_delay' ||
            match.playState == 'bad_light')) {
      return Container(
        margin: EdgeInsets.all(12.w),
        padding: EdgeInsets.all(20.w),
        decoration: BoxDecoration(
          gradient: panelGradient,
          borderRadius: BorderRadius.circular(16.r),
          border: Border.all(color: Colors.lightBlueAccent.withOpacity(0.4)),
        ),
        child: Column(
          children: [
            const Icon(Icons.pause_circle_outline, color: Colors.lightBlueAccent, size: 34),
            SizedBox(height: 8.h),
            Text(
              TestMatchEngine.daySessionLabel(match).toUpperCase(),
              style: TextStyle(fontSize: 16.sp, fontWeight: FontWeight.bold, color: Colors.white, letterSpacing: 1.2),
            ),
            SizedBox(height: 6.h),
            Text(
              'Scoring is paused during break/interruption.',
              style: TextStyle(color: Colors.white70, fontSize: 12.sp),
            ),
            SizedBox(height: 16.h),
            SizedBox(
              width: double.infinity,
              child: _buildNeonButton(
                'RESUME PLAY',
                () => provider.manageSession(match, playState: 'in_play'),
                _successGreen,
              ),
            ),
          ],
        ),
      );
    }

    if (isTestMatch && !matchFinished && match.playState == 'innings_break') {
      final nextOrd = match.currentInnings == 1
          ? '${match.bowlingTeam == 'team1' ? match.team1Name : match.team2Name} – 1st Innings'
          : 'Next Innings';
      return Container(
        padding: EdgeInsets.all(24.w),
        decoration: BoxDecoration(
          gradient: panelGradient,
        ),
        child: Column(
          children: [
            Text(
              '${TestMatchEngine.currentInningsLabel(match).toUpperCase()} COMPLETE\n${battingScore.scoreDisplay}',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 18.sp, fontWeight: FontWeight.bold, color: _liveRed, letterSpacing: 1.5),
            ),
            SizedBox(height: 16.h),
            SizedBox(
              width: double.infinity,
              child: _buildNeonButton(
                'START $nextOrd'.toUpperCase(),
                () => provider.startNextInnings(match),
                st.panelAccent,
              ),
            ),
          ],
        ),
      );
    }
    
    // Determine the result state for display
    if (matchFinished || isAllOut || areOversComplete || targetReached) {
      String message = "";
      
      // For 1st innings end, show innings complete
      if (match.currentInnings == 1 && (isAllOut || areOversComplete)) {
        message = isTestMatch ? "1ST INNINGS COMPLETE" : "INNINGS COMPLETE";
        
        return Container(
          padding: EdgeInsets.all(24.w),
          decoration: BoxDecoration(
            gradient: panelGradient,
            boxShadow: [BoxShadow(color: st.panelAccent.withOpacity(0.1), blurRadius: 20, offset: Offset(0, -5))],
          ),
          child: Column(
            children: [
              Text(message, style: TextStyle(fontSize: 22.sp, fontWeight: FontWeight.bold, color: _liveRed, letterSpacing: 2,
                shadows: [Shadow(color: _liveRed.withOpacity(0.5), blurRadius: 12)])),
              SizedBox(height: 20.h),
              SizedBox(
                width: double.infinity,
                child: _buildNeonButton(
                  'START 2ND INNINGS',
                  () => _showInningsEndDialog(context, match, battingScore),
                  st.panelAccent,
                ),
              ),
            ],
          ),
        );
      }

      // For Test match 2nd innings end
      if (isTestMatch && match.currentInnings == 2 && isAllOut) {
        final canFollowOn = match.canEnforceFollowOn;
        message = "2ND INNINGS COMPLETE\n${battingScore.runs}/${battingScore.wickets}";

        return Container(
          padding: EdgeInsets.all(24.w),
          decoration: BoxDecoration(
            gradient: panelGradient,
            boxShadow: [BoxShadow(color: st.panelAccent.withOpacity(0.1), blurRadius: 20, offset: Offset(0, -5))],
          ),
          child: Column(
            children: [
              Text(message, textAlign: TextAlign.center, style: TextStyle(fontSize: 22.sp, fontWeight: FontWeight.bold, color: _liveRed, letterSpacing: 2,
                shadows: [Shadow(color: _liveRed.withOpacity(0.5), blurRadius: 12)])),
              SizedBox(height: 20.h),
              if (canFollowOn) ...[
                SizedBox(
                  width: double.infinity,
                  child: _buildNeonButton(
                    'ENFORCE FOLLOW-ON',
                    () => provider.changeInnings(match, enforceFollowOn: true),
                    Colors.amber,
                  ),
                ),
                SizedBox(height: 12.h),
              ],
              SizedBox(
                width: double.infinity,
                child: _buildNeonButton(
                  'START 3RD INNINGS',
                  () => _showInningsEndDialog(context, match, battingScore),
                  st.panelAccent,
                ),
              ),
            ],
          ),
        );
      }

      // For Test match 3rd innings end
      if (isTestMatch && match.currentInnings == 3 && isAllOut && !matchFinished) {
        message = "3RD INNINGS COMPLETE\n${battingScore.runs}/${battingScore.wickets}";

        return Container(
          padding: EdgeInsets.all(24.w),
          decoration: BoxDecoration(
            gradient: panelGradient,
            boxShadow: [BoxShadow(color: st.panelAccent.withOpacity(0.1), blurRadius: 20, offset: Offset(0, -5))],
          ),
          child: Column(
            children: [
              Text(message, textAlign: TextAlign.center, style: TextStyle(fontSize: 22.sp, fontWeight: FontWeight.bold, color: _liveRed, letterSpacing: 2,
                shadows: [Shadow(color: _liveRed.withOpacity(0.5), blurRadius: 12)])),
              SizedBox(height: 20.h),
              SizedBox(
                width: double.infinity,
                child: _buildNeonButton(
                  'START 4TH INNINGS (CHASE)',
                  () => provider.changeInnings(match),
                  st.panelAccent,
                ),
              ),
            ],
          ),
        );
      }
      
      // For Super Over 1st innings (innings 3) end
      if (!isTestMatch && match.currentInnings == 3 && (isAllOut || areOversComplete)) {
        message = "SUPER OVER\n${battingScore.runs}/${battingScore.wickets}";
        
        return Container(
          padding: EdgeInsets.all(24.w),
          decoration: BoxDecoration(
            gradient: panelGradient,
            boxShadow: [BoxShadow(color: Colors.amber.withOpacity(0.2), blurRadius: 20, offset: Offset(0, -5))],
          ),
          child: Column(
            children: [
              Text(message, textAlign: TextAlign.center, style: TextStyle(fontSize: 22.sp, fontWeight: FontWeight.bold, color: Colors.amber, letterSpacing: 2,
                shadows: [Shadow(color: Colors.amber.withOpacity(0.5), blurRadius: 12)])),
              SizedBox(height: 20.h),
              SizedBox(
                width: double.infinity,
                child: _buildNeonButton(
                  'START CHASE',
                  () => context.read<ScoringProvider>().changeInnings(match),
                  Colors.amber,
                ),
              ),
            ],
          ),
        );
      }
      
      // For completed matches or chase endings
      if (matchFinished && match.winnerTeam != null) {
        if (match.winnerTeam == 'Match Drawn') {
          message = "MATCH DRAWN";
        } else if (match.winnerTeam == 'Match Tied') {
          message = "MATCH TIED";
        } else if (match.winnerTeam == 'Match Abandoned') {
          message = "MATCH ABANDONED";
        } else {
          message = "${match.winnerTeam!.toUpperCase()} WON\nBY ${match.winningMargin.toUpperCase()}";
        }
      } else if (targetReached) {
        final winningTeam = match.currentBattingTeam == 'team1' ? match.team1Name : match.team2Name;
        final remainingWickets = maxWickets - battingScore.wickets;
        final marginText = isSuperOver ? 'Super Over ($remainingWickets wickets)' : '$remainingWickets WICKETS';
        message = "${winningTeam.toUpperCase()} WON\nBY $marginText";
      } else if (isAllOut || areOversComplete) {
        final target = match.target ?? 0;
        if (target > 0 && battingScore.runs == target - 1) {
          message = isSuperOver ? "SUPER OVER TIED" : "MATCH TIED";
        } else {
          final winningTeam = match.currentBattingTeam == 'team1' ? match.team2Name : match.team1Name;
          final runDiff = (target - 1) - battingScore.runs;
          final marginText = isSuperOver ? 'Super Over ($runDiff runs)' : '$runDiff RUNS';
          message = "${winningTeam.toUpperCase()} WON\nBY $marginText";
        }
      }

      return Container(
        padding: EdgeInsets.all(24.w),
        decoration: BoxDecoration(
          gradient: panelGradient,
          boxShadow: [BoxShadow(color: st.panelAccent.withOpacity(0.1), blurRadius: 20, offset: Offset(0, -5))],
        ),
        child: Column(
          children: [
            Text(message, textAlign: TextAlign.center, style: TextStyle(fontSize: 22.sp, fontWeight: FontWeight.bold, color: _liveRed, letterSpacing: 2,
              shadows: [Shadow(color: _liveRed.withOpacity(0.5), blurRadius: 12)])),
            SizedBox(height: 20.h),
            SizedBox(
              width: double.infinity,
              child: _buildNeonButton(
                'VIEW RESULT',
                () => _showMatchEndDialog(context, match),
                st.panelAccent,
              ),
            ),
            if (FirebaseAuth.instance.currentUser != null &&
                (match.createdBy == FirebaseAuth.instance.currentUser!.uid ||
                 match.adminIds.contains(FirebaseAuth.instance.currentUser!.uid))) ...[
              SizedBox(height: 12.h),
              SizedBox(
                width: double.infinity,
                child: _buildNeonButton(
                  'GENERATE HIGHLIGHTS',
                  () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => MatchHighlightsGeneratorScreen(matchId: match.id),
                      ),
                    );
                  },
                  Colors.amber,
                ),
              ),
            ],
          ],
        ),
      );
    }

    return Container(
      padding: EdgeInsets.all(16.w),
      decoration: BoxDecoration(
        color: st.keypadBg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(top: BorderSide(color: st.keypadBorder)),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(st.isDark ? 0.35 : 0.1), blurRadius: 20, offset: const Offset(0, -5))],
      ),
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            // Row 1: Singles/Dots
            Row(
              children: [
                Expanded(child: _buildPillBtn('0', () => provider.scoreBall(match, runs: 0), bgColor: st.runBtnBg, textColor: st.runBtnText, borderColor: st.runBtnBorder)),
                SizedBox(width: 8.w),
                Expanded(child: _buildPillBtn('1', () => provider.scoreBall(match, runs: 1), bgColor: st.runBtnBg, textColor: st.runBtnText, borderColor: st.runBtnBorder)),
                SizedBox(width: 8.w),
                Expanded(child: _buildPillBtn('2', () => provider.scoreBall(match, runs: 2), bgColor: st.runBtnBg, textColor: st.runBtnText, borderColor: st.runBtnBorder)),
                SizedBox(width: 8.w),
                Expanded(child: _buildPillBtn('3', () => provider.scoreBall(match, runs: 3), bgColor: st.runBtnBg, textColor: st.runBtnText, borderColor: st.runBtnBorder)),
              ],
            ),
            SizedBox(height: 12.h),
            // Row 2: Boundaries
            Row(
              children: [
                Expanded(child: _buildPillBtn('4', () => provider.scoreBall(match, runs: 4), bgColor: st.fourBtnBg, textColor: st.fourBtnText)),
                SizedBox(width: 8.w),
                Expanded(child: _buildPillBtn('6', () => provider.scoreBall(match, runs: 6), bgColor: st.sixBtnBg, textColor: st.sixBtnText)),
              ],
            ),
            SizedBox(height: 12.h),
            // Row 2: Extras
            Row(
              children: [
                Expanded(child: _buildPillBtn('WIDE', () => _showWideDialog(context, provider, match), bgColor: st.extraBtnBg, textColor: st.extraBtnText, borderColor: st.extraBtnBorder)),
                SizedBox(width: 8.w),
                Expanded(child: _buildPillBtn('NO BALL', () => _showNoBallDialog(context, provider, match), bgColor: st.extraBtnBg, textColor: st.extraBtnText, borderColor: st.extraBtnBorder)),
                SizedBox(width: 8.w),
                Expanded(child: _buildPillBtn('BYES', () => _showByeDialog(context, provider, match, false), bgColor: st.extraBtnBg, textColor: st.extraBtnText, borderColor: st.extraBtnBorder)),
                SizedBox(width: 8.w),
                Expanded(child: _buildPillBtn('LEG BYES', () => _showByeDialog(context, provider, match, true), bgColor: st.extraBtnBg, textColor: st.extraBtnText, borderColor: st.extraBtnBorder)),
              ],
            ),
            SizedBox(height: 12.h),
            // Row 3: Wicket & Undo
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: _buildPillBtn('WICKET', () => _showWicketDialog(context, provider, match, battingScore, bowlingScore), bgColor: st.wicketBtnBg, textColor: st.wicketBtnText),
                ),
                SizedBox(width: 12.w),
                Expanded(
                  child: _buildPillBtn(
                    'UNDO',
                    () async {
                      final success = await provider.undoLastBall(match);
                      if (success && context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Last ball undone'), duration: Duration(seconds: 1)),
                        );
                      }
                    },
                    bgColor: st.undoBtnBg,
                    textColor: provider.canUndo ? st.undoBtnText : st.cardTextSecondary,
                    borderColor: st.undoBtnBorder,
                    icon: Icons.undo,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPillBtn(
    String label, 
    VoidCallback onTap, {
    required Color bgColor, 
    required Color textColor, 
    Color? borderColor,
    IconData? icon,
  }) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: EdgeInsets.symmetric(vertical: 14.h, horizontal: 4.w),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(8.r),
          border: borderColor != null ? Border.all(color: borderColor) : null,
          boxShadow: [
            if (borderColor == null) // Add slight shadow for solid colored buttons
              BoxShadow(color: bgColor.withOpacity(0.3), blurRadius: 4, offset: Offset(0, 2)),
          ],
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, color: textColor, size: 16.sp),
                SizedBox(width: 6.w),
              ],
              Text(
                label,
                style: TextStyle(
                  color: textColor,
                  fontSize: 13.sp,
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }


  Widget _buildNeonButton(String label, VoidCallback onTap, Color color) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.symmetric(vertical: 16.h),
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: [color.withOpacity(0.3), color.withOpacity(0.15)]),
          borderRadius: BorderRadius.circular(12.r),
          border: Border.all(color: color.withOpacity(0.6), width: 2.w),
          boxShadow: [BoxShadow(color: color.withOpacity(0.3), blurRadius: 16)],
        ),
        child: Center(
          child: Text(label, style: TextStyle(color: color, fontSize: 16.sp, fontWeight: FontWeight.bold, letterSpacing: 2,
            shadows: [Shadow(color: color.withOpacity(0.7), blurRadius: 8)])),
        ),
      ),
    );
  }

  
  void _showWideDialog(BuildContext context, ScoringProvider provider, MatchModel match) {
    showModalBottomSheet(
      context: context,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Container(
        padding: EdgeInsets.all(20.w),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Wide Ball', style: TextStyle(fontSize: 18.sp, fontWeight: FontWeight.bold)),
            SizedBox(height: 16.h),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                _buildExtraOption('WD', () {
                  Navigator.pop(ctx);
                  provider.scoreWide(match, additionalRuns: 0);
                }),
                _buildExtraOption('WD+1', () {
                  Navigator.pop(ctx);
                  provider.scoreWide(match, additionalRuns: 1);
                }),
                _buildExtraOption('WD+2', () {
                  Navigator.pop(ctx);
                  provider.scoreWide(match, additionalRuns: 2);
                }),
                _buildExtraOption('WD+3', () {
                  Navigator.pop(ctx);
                  provider.scoreWide(match, additionalRuns: 3);
                }),
                _buildExtraOption('WD+4', () {
                  Navigator.pop(ctx);
                  provider.scoreWide(match, additionalRuns: 4);
                }),
              ],
            ),
            SizedBox(height: 20.h),
          ],
        ),
          ),
      ),
    );
  }
  
  void _showNoBallDialog(BuildContext context, ScoringProvider provider, MatchModel match) {
    showModalBottomSheet(
      context: context,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Container(
        padding: EdgeInsets.all(20.w),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('No Ball', style: TextStyle(fontSize: 18.sp, fontWeight: FontWeight.bold)),
            SizedBox(height: 16.h),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                _buildExtraOption('NB', () {
                  Navigator.pop(ctx);
                  provider.scoreNoBall(match, batsmanRuns: 0);
                }),
                _buildExtraOption('NB+1', () {
                  Navigator.pop(ctx);
                  provider.scoreNoBall(match, batsmanRuns: 1);
                }),
                _buildExtraOption('NB+2', () {
                  Navigator.pop(ctx);
                  provider.scoreNoBall(match, batsmanRuns: 2);
                }),
                _buildExtraOption('NB+4', () {
                  Navigator.pop(ctx);
                  provider.scoreNoBall(match, batsmanRuns: 4);
                }),
                _buildExtraOption('NB+6', () {
                  Navigator.pop(ctx);
                  provider.scoreNoBall(match, batsmanRuns: 6);
                }),
              ],
            ),
            SizedBox(height: 20.h),
          ],
        ),
          ),
      ),
    );
  }
  
  void _showByeDialog(BuildContext context, ScoringProvider provider, MatchModel match, bool isLegBye) {
    final title = isLegBye ? 'Leg Bye' : 'Bye';
    final prefix = isLegBye ? 'LB' : 'B';
    
    showModalBottomSheet(
      context: context,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Container(
        padding: EdgeInsets.all(20.w),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(title, style: TextStyle(fontSize: 18.sp, fontWeight: FontWeight.bold)),
            SizedBox(height: 16.h),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                _buildExtraOption('${prefix}1', () {
                  Navigator.pop(ctx);
                  if (isLegBye) {
                    provider.scoreLegBye(match, runs: 1);
                  } else {
                    provider.scoreBye(match, runs: 1);
                  }
                }),
                _buildExtraOption('${prefix}2', () {
                  Navigator.pop(ctx);
                  if (isLegBye) {
                    provider.scoreLegBye(match, runs: 2);
                  } else {
                    provider.scoreBye(match, runs: 2);
                  }
                }),
                _buildExtraOption('${prefix}3', () {
                  Navigator.pop(ctx);
                  if (isLegBye) {
                    provider.scoreLegBye(match, runs: 3);
                  } else {
                    provider.scoreBye(match, runs: 3);
                  }
                }),
                _buildExtraOption('${prefix}4', () {
                  Navigator.pop(ctx);
                  if (isLegBye) {
                    provider.scoreLegBye(match, runs: 4);
                  } else {
                    provider.scoreBye(match, runs: 4);
                  }
                }),
              ],
            ),
            SizedBox(height: 20.h),
          ],
        ),
          ),
      ),
    );
  }
  
  Widget _buildExtraOption(String label, VoidCallback onTap) {
    return ElevatedButton(
      onPressed: onTap,
      style: ElevatedButton.styleFrom(
        backgroundColor: Colors.orange,
        foregroundColor: Colors.white,
        minimumSize: Size(70, 50),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10.r)),
      ),
      child: Text(label, style: TextStyle(fontWeight: FontWeight.bold)),
    );
  }
  
  void _showWicketDialog(
    BuildContext context, 
    ScoringProvider provider, 
    MatchModel match,
    TeamScore battingScore,
    TeamScore bowlingScore,
  ) async {
    // Check if free hit
    bool isFreeHit = false;
    for (int i = match.ballByBall.length - 1; i >= 0; i--) {
      final b = match.ballByBall[i];
      if (b.extraType == 'no-ball') {
        isFreeHit = true;
        break;
      }
      if (b.isLegalBall) {
        break;
      }
    }
    
    if (isFreeHit) {
      final proceed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Potential Free Hit!'),
          content: const Text('The previous delivery was a No-Ball. If this match has the Free Hit rule enabled, the batter can generally only be dismissed via Run Out.\n\nAre you sure you want to proceed with recording a wicket?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
              child: const Text('Proceed'),
            ),
          ],
        ),
      );
      if (proceed != true || !context.mounted) return;
    }

    // 0. Get current batsmen
    final currentBatters = battingScore.batters.where((b) => b.isPlaying && !b.isOut).toList();
    if (currentBatters.length < 2) return; // Should not happen
    
    final striker = currentBatters.firstWhere((b) => b.isOnStrike, orElse: () => currentBatters[0]);
    final nonStriker = currentBatters.firstWhere((b) => !b.isOnStrike, orElse: () => currentBatters[1]);

    // Step 1: Show dismissal type dialog
    final dismissalResult = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => const DismissalTypeDialog(),
    );
    
    if (dismissalResult == null || !context.mounted) return;
    
    final String dismissalType = dismissalResult['type'];
    final bool needsFielder = dismissalResult['needsFielder'] ?? false;
    String? playerOutId;
    String? fielderId;
    String? fielderName;
    bool crossed = false;
    int runsCompleted = 0;

    // Step 2: "Who is out?" (Crucial for Run Out, useful for others)
    if (dismissalType == 'run_out') {
      playerOutId = await showDialog<String>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => WhoIsOutDialog(striker: striker, nonStriker: nonStriker),
      );
      if (playerOutId == null || !context.mounted) return;

      // Ask for runs completed
      runsCompleted = await showDialog<int>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => const RunOutRunsDialog(),
      ) ?? 0;
    } else {
      playerOutId = striker.playerId; // Default for most wickets
    }
    
    // Step 3: "Did they cross?" (For Caught and Run Out)
    if ((dismissalType == 'caught' || dismissalType == 'run_out') && context.mounted) {
      crossed = await showDialog<bool>(
        context: context,
        builder: (ctx) => const CrossingDialog(),
      ) ?? false;
    }

    // Step 4: If caught/stumped/run out, ask for fielder
    if (needsFielder && context.mounted) {
      // Get fielding team players
      List<BowlerStats> fieldingPlayers = [...bowlingScore.bowlers];
      
      // If no bowlers in score, try to fetch from team
      if (fieldingPlayers.isEmpty) {
        final isTeam1Bowling = match.bowlingTeam == 'team1';
        final teamId = isTeam1Bowling ? match.team1Id : match.team2Id;
        
        if (teamId.isNotEmpty && teamId != 't1' && teamId != 't2') {
          final team = await FirebaseDataService.instance.getTeamById(teamId);
          if (team != null) {
            fieldingPlayers = team.players.map((p) => BowlerStats(
              playerId: p.userId.isNotEmpty ? p.userId : 'p_${p.name.replaceAll(' ', '_')}',
              playerName: p.name,
            )).toList();
          }
        }
      }
      
      if (context.mounted) {
        final fielderLabel = dismissalType == 'stumped' ? 'Wicket Keeper' : 'Fielder';
        final selectedFielder = await showDialog<BowlerStats>(
          context: context,
          builder: (context) => FielderSelectionDialog(
            fieldingTeamPlayers: fieldingPlayers,
            fielderLabel: fielderLabel,
          ),
        );
        
        if (selectedFielder == null || !context.mounted) return;
        fielderId = selectedFielder.playerId;
        fielderName = selectedFielder.playerName;
      }
    }
    
    // Step 5: Score the wicket ball
    await provider.scoreBall(
      match, 
      runs: runsCompleted, 
      isWicket: true, 
      wicketType: dismissalType,
      fielderId: fielderId,
      fielderName: fielderName,
      playerOutId: playerOutId,
      crossed: crossed,
    );
    
    // Step 6: Show next batsman selection
    if (context.mounted) {
      await _showNewBatsmanDialog(context, provider, match, battingScore, playerOutId);
    }
  }
  
  Future<void> _showNewBatsmanDialog(
    BuildContext context, 
    ScoringProvider provider, 
    MatchModel initialMatch,
    TeamScore initialBattingScore,
    String? playerOutId,
  ) async {
    // Fetch latest match data to avoid overwriting wicket count from scoreBall
    final match = await FirebaseDataService.instance.getMatchById(initialMatch.id) ?? initialMatch;
    final isTeam1Batting = match.currentBattingTeam == 'team1';
    final battingScore = isTeam1Batting ? match.team1Score : match.team2Score;
    
    final teamName = isTeam1Batting ? match.team1Name : match.team2Name;
    final teamId = isTeam1Batting ? match.team1Id : match.team2Id;
    
    // Get available batters - those not currently playing and not out
    List<BatterStats> availableBatters = battingScore.batters.where(
      (b) => !b.isPlaying && !b.isOut
    ).toList();
    
    // If no available batters, try to fetch from team
    if (availableBatters.isEmpty && teamId.isNotEmpty && teamId != 't1' && teamId != 't2') {
      final team = await FirebaseDataService.instance.getTeamById(teamId);
      if (team != null) {
        // Find players not already in the match batters list
        final existingPlayerIds = battingScore.batters.map((b) => b.playerId).toSet();
        final teamBatters = team.players
            .where((p) {
              final playerId = p.userId.isNotEmpty ? p.userId : 'p_${p.name.replaceAll(' ', '_')}';
              return !existingPlayerIds.contains(playerId);
            })
            .map((p) => BatterStats(
              playerId: p.userId.isNotEmpty ? p.userId : 'p_${p.name.replaceAll(' ', '_')}',
              playerName: p.name,
            ))
            .toList();
        
        availableBatters.addAll(teamBatters);
      }
    }
    
    if (!context.mounted) return;
    
    final blockedPlayerIds = battingScore.batters
        .where((b) => b.isPlaying || b.isOut)
        .map((b) => b.playerId)
        .toSet();

    final result = await showDialog<BatterStats>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => NextBatsmanDialog(
        availableBatters: availableBatters,
        teamName: teamName,
        blockedPlayerIds: blockedPlayerIds,
      ),
    );
    
    if (result != null && context.mounted) {
      // Determine strike for the new batsman
      // If striker was out, new batsman usually takes strike (unless crossed in run out)
      // The provider already handled 'crossed' swap, so we just need to see who is currently 'isOnStrike'
      // in the latest match data for the remaining player.
      
      final remainingPlayer = battingScore.batters
          .where((b) => b.isPlaying && !b.isOut && b.playerId != playerOutId)
          .firstOrNull;
      final newBatterIsOnStrike = remainingPlayer != null ? !remainingPlayer.isOnStrike : true;

      final updatedBatters = [...battingScore.batters];
      
      // Add new batter if not already in list, else preserve existing entry and mark active
      final index = updatedBatters.indexWhere((b) => b.playerId == result.playerId);
      final BatterStats activeNewBatter;
      if (index >= 0) {
        activeNewBatter = updatedBatters[index].copyWith(
          isPlaying: true,
          isOnStrike: newBatterIsOnStrike,
        );
        updatedBatters[index] = activeNewBatter;
      } else {
        activeNewBatter = result.copyWith(
          isPlaying: true,
          isOnStrike: newBatterIsOnStrike,
        );
        updatedBatters.add(activeNewBatter);
      }
      
      // Save to Firebase via ScoringProvider
      final updatedScore = battingScore.copyWith(batters: updatedBatters);
      final String? newStrikerId = remainingPlayer != null
          ? (newBatterIsOnStrike ? activeNewBatter.playerId : remainingPlayer.playerId)
          : activeNewBatter.playerId;
      final String? newNonStrikerId = remainingPlayer != null
          ? (newBatterIsOnStrike ? remainingPlayer.playerId : activeNewBatter.playerId)
          : null;
      await provider.persistPlayersAndScores(
        match,
        team1Score: isTeam1Batting ? updatedScore : null,
        team2Score: isTeam1Batting ? null : updatedScore,
        strikerId: newStrikerId,
        nonStrikerId: newNonStrikerId,
      );
      
      // Update provider and link registered/manual player ID to match
      provider.setCurrentPlayers(
        strikerId: newStrikerId,
        strikerName: newStrikerId == activeNewBatter.playerId ? activeNewBatter.playerName : remainingPlayer?.playerName,
        nonStrikerId: newNonStrikerId,
        nonStrikerName: newNonStrikerId != null
            ? (newNonStrikerId == activeNewBatter.playerId ? activeNewBatter.playerName : remainingPlayer?.playerName)
            : null,
        matchId: match.id,
      );
      
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${result.playerName} is the new batsman'),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    }
  }
  
  Widget _buildDismissalChip(String label, bool isSelected, VoidCallback onTap) {
    return ChoiceChip(
      label: Text(label),
      selected: isSelected,
      onSelected: (_) => onTap(),
      selectedColor: Colors.red.shade100,
      labelStyle: TextStyle(
        color: isSelected ? Colors.red : ThemeHelper.of(context).textPrimary,
        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
      ),
    );
  }
  
  void _showMoreOptions(BuildContext context, MatchService matchService) async {
    final provider = context.read<ScoringProvider>();
    final match = widget.match;
    
    if (!context.mounted) return;
    
    final th = ThemeHelper.of(context);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: th.cardBg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Container(
        padding: EdgeInsets.all(20.w),
        child: SingleChildScrollView(
          child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(Icons.palette_outlined, color: AppTheme.primaryOrange),
              title: Text('Scoring Theme', style: TextStyle(color: th.textPrimary, fontWeight: FontWeight.w600)),
              subtitle: Text('Active: ${_scoringTheme.name}', style: TextStyle(color: th.textSecondary)),
              onTap: () {
                Navigator.pop(ctx);
                showScoringThemePickerSheet(context);
              },
            ),
            ListTile(
              leading: Icon(Icons.repeat, color: AppTheme.primaryOrange),
              title: Text('End Over', style: TextStyle(color: th.textPrimary, fontWeight: FontWeight.w600)),
              subtitle: Text('Change to next bowler', style: TextStyle(color: th.textSecondary)),
              onTap: () {
                Navigator.pop(context);
                _showEndOverDialog(context, match);
              },
            ),
            if (match.matchFormat == 'Test') ...[
              ListTile(
                leading: const Icon(Icons.schedule, color: Colors.amber),
                title: Text('Day & Session Controls', style: TextStyle(color: th.textPrimary, fontWeight: FontWeight.w600)),
                subtitle: Text(TestMatchEngine.daySessionLabel(match), style: TextStyle(color: th.textSecondary)),
                onTap: () {
                  Navigator.pop(context);
                  _showDaySessionSheet(context, match);
                },
              ),
              if (match.playState != 'stumps')
                ListTile(
                  leading: const Icon(Icons.nights_stay, color: Colors.amber),
                  title: Text('End Day ${match.currentDay} / Stumps', style: TextStyle(color: th.textPrimary, fontWeight: FontWeight.w600)),
                  subtitle: Text('Close play for the day and pause scoring', style: TextStyle(color: th.textSecondary)),
                  onTap: () {
                    Navigator.pop(context);
                    _confirmStumpsDialog(context, match);
                  },
                ),
            ],
            // Allow declaring/changing innings if permitted
            if (match.matchFormat == 'Test'
                ? match.isBallDeadForDeclaration && match.currentInnings <= 4
                : match.currentInnings == 1)
              ListTile(
                leading: const Icon(Icons.flag, color: Colors.orange),
                title: Text(match.matchFormat == 'Test' ? 'Declare Innings' : 'Change Innings', style: TextStyle(color: th.textPrimary, fontWeight: FontWeight.w600)),
                subtitle: Text(match.matchFormat == 'Test'
                    ? 'Close innings as ${match.currentBattingTeam == 'team1' ? match.team1Score.runs : match.team2Score.runs}/${match.currentBattingTeam == 'team1' ? match.team1Score.wickets : match.team2Score.wickets}d'
                    : 'End current innings manually',
                  style: TextStyle(color: th.textSecondary),
                ),
                onTap: () async {
                  Navigator.pop(context);
                  _showInningsChangeDialog(context, provider, match);
                },
              ),
            ListTile(
              leading: const Icon(Icons.flag, color: Colors.red),
              title: Text('End Match', style: TextStyle(color: th.textPrimary, fontWeight: FontWeight.w600)),
              subtitle: Text('Complete the match with result', style: TextStyle(color: th.textSecondary)),
              onTap: () {
                Navigator.pop(context);
                _showEndMatchDialog(context, match);
              },
            ),
          ],
          ),
        ),
      ),
    );
  }
  
  void _showInningsChangeDialog(BuildContext context, ScoringProvider provider, MatchModel match) async {
    final isTeam1Batting = match.currentBattingTeam == 'team1';
    final battingTeamName = isTeam1Batting ? match.team1Name : match.team2Name;
    final battingScore = isTeam1Batting ? match.team1Score : match.team2Score;
    final isTestMatch = match.matchFormat == 'Test';

    if (isTestMatch) {
      final err = TestMatchEngine.declarationValidationError(match);
      if (err != null) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
        return;
      }
      final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: ThemeHelper.of(context).cardBg,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16.r)),
          title: Row(
            children: [
              const Icon(Icons.flag, color: Colors.orange),
              SizedBox(width: 8.w),
              Text('Declare Innings?', style: TextStyle(color: ThemeHelper.of(context).textPrimary, fontWeight: FontWeight.bold)),
            ],
          ),
          content: Text(
            'Declare ${TestMatchEngine.currentInningsLabel(match)} closed at ${battingScore.runs}/${battingScore.wickets}d (${battingScore.oversDisplay} overs)?\n\nNo remaining batters will be marked out.',
            style: TextStyle(color: ThemeHelper.of(context).textSecondary, fontSize: 14.sp),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text('CANCEL', style: TextStyle(color: ThemeHelper.of(context).textSecondary)),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primaryOrange),
              child: const Text('CONFIRM DECLARE', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      );

      if (confirm == true) {
        final res = await provider.declareInnings(match);
        if (context.mounted && res != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(res.announcement ?? '$battingTeamName declared ${battingScore.runs}/${battingScore.wickets}d.')),
          );
        }
      }
      return;
    }

    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => InningsChangeDialog(
        team1Name: isTeam1Batting ? match.team1Name : match.team2Name,
        team2Name: isTeam1Batting ? match.team2Name : match.team1Name,
        team1Score: battingScore.runs,
        team1Wickets: battingScore.wickets,
        team1Overs: battingScore.overs,
      ),
    );
    
    if (result == true) {
      await provider.changeInnings(match);
      if (context.mounted) {
        final nextInns = match.currentInnings + 1;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Innings $nextInns started.'),
            duration: const Duration(seconds: 3),
          ),
        );
      }
    }
  }
  
  void _showEndMatchDialog(BuildContext context, MatchModel match) async {
    final provider = context.read<ScoringProvider>();
    final isTest = match.matchFormat == 'Test';

    showModalBottomSheet(
      context: context,
      backgroundColor: ThemeHelper.of(context).cardBg,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20.r))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 20.w, vertical: 16.h),
          child: SingleChildScrollView(
            child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('End Match & Set Result', style: TextStyle(color: ThemeHelper.of(context).textPrimary, fontSize: 18.sp, fontWeight: FontWeight.bold)),
              SizedBox(height: 12.h),
              if (isTest) ...[
                ListTile(
                  leading: const Icon(Icons.handshake, color: Colors.blue),
                  title: const Text('Match Drawn'),
                  subtitle: const Text('End Test match as a draw (time expired)'),
                  onTap: () async {
                    Navigator.pop(ctx);
                    await provider.endMatchManually(match, resultType: 'draw');
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.gavel, color: Colors.deepOrange),
                  title: Text('${match.team1Name} Won (Conceded / Forfeited)'),
                  subtitle: Text('${match.team2Name} conceded or forfeited the match'),
                  onTap: () async {
                    Navigator.pop(ctx);
                    await provider.endMatchManually(match, resultType: 'conceded', winnerTeamId: match.team1Id);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.gavel, color: Colors.deepOrange),
                  title: Text('${match.team2Name} Won (Conceded / Forfeited)'),
                  subtitle: Text('${match.team1Name} conceded or forfeited the match'),
                  onTap: () async {
                    Navigator.pop(ctx);
                    await provider.endMatchManually(match, resultType: 'conceded', winnerTeamId: match.team2Id);
                  },
                ),
              ],
              ListTile(
                leading: const Icon(Icons.balance, color: Colors.amber),
                title: const Text('Match Tied'),
                subtitle: const Text('Aggregate scores are level at end of play'),
                onTap: () async {
                  Navigator.pop(ctx);
                  await provider.endMatchManually(match, resultType: 'tie');
                },
              ),
              if (!isTest) ...[
                ListTile(
                  leading: const Icon(Icons.emoji_events, color: AppTheme.primaryOrange),
                  title: Text('${match.team1Name} Won'),
                  subtitle: const Text('Declare Team 1 as winner'),
                  onTap: () async {
                    Navigator.pop(ctx);
                    await provider.endMatchManually(match, resultType: 'winner', winnerTeamId: match.team1Id);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.emoji_events, color: AppTheme.primaryOrange),
                  title: Text('${match.team2Name} Won'),
                  subtitle: const Text('Declare Team 2 as winner'),
                  onTap: () async {
                    Navigator.pop(ctx);
                    await provider.endMatchManually(match, resultType: 'winner', winnerTeamId: match.team2Id);
                  },
                ),
                if (match.currentInnings == 2)
                  ListTile(
                    leading: const Icon(Icons.cloud, color: Colors.teal),
                    title: const Text('DLS Result (Rain)'),
                    subtitle: const Text('Decide winner by DLS par score'),
                    onTap: () async {
                      Navigator.pop(ctx);
                      await provider.endMatchManually(match, resultType: 'dls');
                    },
                  ),
              ],
              ListTile(
                leading: const Icon(Icons.cancel_outlined, color: Colors.red),
                title: const Text('Abandon Match / No Result'),
                subtitle: const Text('Rain, bad light, or called off without result'),
                onTap: () async {
                  Navigator.pop(ctx);
                  await provider.endMatchManually(match, resultType: 'no_result');
                },
              ),
            ],
            ),
          ),
        ),
      ),
    );
  }
}
