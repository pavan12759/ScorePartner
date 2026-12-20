import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:scorepatner/data/models/match_model.dart';
import 'package:scorepatner/data/models/team_model.dart';
import 'package:scorepatner/data/services/firebase_data_service.dart';
import 'package:scorepatner/data/services/test_match_engine.dart';
import 'package:scorepatner/core/theme/app_theme.dart';
import 'package:scorepatner/presentation/screens/profile/player_profile_screen.dart';
import 'package:scorepatner/presentation/widgets/dls_calculator_widget.dart';

class ScorecardTab extends StatefulWidget {
  final MatchModel match;

  const ScorecardTab({super.key, required this.match});
  
  @override
  State<ScorecardTab> createState() => _ScorecardTabState();
}

class _ScorecardTabState extends State<ScorecardTab> with SingleTickerProviderStateMixin {
  TabController? _tabController;
  TeamModel? _team1;
  TeamModel? _team2;
  bool _isLoadingTeams = true;
  final Map<int, bool> _expandedInnings = {};

  @override
  void initState() {
    super.initState();
    _initTabController();
    _fetchTeams();
  }

  void _initTabController() {
    final isTestMatch = widget.match.matchFormat == 'Test';
    if (isTestMatch) {
      _tabController = null;
      return;
    }
    final isSuperOver = widget.match.isSuperOver || widget.match.currentInnings >= 3;
    final tabCount = isSuperOver ? 4 : 2;
    final initialIndex = isSuperOver
        ? (widget.match.currentInnings == 4 ? 3 : 2)
        : (widget.match.currentInnings == 2 ? 1 : 0);

    _tabController = TabController(length: tabCount, vsync: this, initialIndex: initialIndex);
  }

  @override
  void didUpdateWidget(ScorecardTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldIsTest = oldWidget.match.matchFormat == 'Test';
    final newIsTest = widget.match.matchFormat == 'Test';
    final oldIsSuper = !oldIsTest && (oldWidget.match.isSuperOver || oldWidget.match.currentInnings >= 3);
    final newIsSuper = !newIsTest && (widget.match.isSuperOver || widget.match.currentInnings >= 3);
    final oldTabCount = oldIsTest ? 0 : (oldIsSuper ? 4 : 2);
    final newTabCount = newIsTest ? 0 : (newIsSuper ? 4 : 2);

    if (oldTabCount != newTabCount) {
      _tabController?.dispose();
      _initTabController();
    }
    if (newIsTest && oldWidget.match.currentInnings != widget.match.currentInnings) {
      _expandedInnings[widget.match.currentInnings] = true;
    }
  }

  Future<void> _fetchTeams() async {
    try {
      final service = FirebaseDataService.instance;
      final team1 = await service.getTeamById(widget.match.team1Id);
      final team2 = await service.getTeamById(widget.match.team2Id);

      if (mounted) {
        setState(() {
          _team1 = team1;
          _team2 = team2;
          _isLoadingTeams = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isLoadingTeams = false);
      }
    }
  }
  
  @override
  void dispose() {
    _tabController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isTestMatch = widget.match.matchFormat == 'Test';
    if (isTestMatch) {
      return _isLoadingTeams
          ? Center(child: CircularProgressIndicator(color: AppTheme.primaryOrange))
          : _buildTestScorecard();
    }

    final isSuperOver = widget.match.isSuperOver || widget.match.currentInnings >= 3;
    
    // Determine which team batted first
    bool team1BattedFirst = true;
    
    // Prioritize current game state for active innings to ensure UI matches scoring
    if (widget.match.status == 'live' && (widget.match.currentInnings == 1 || widget.match.currentInnings == 2)) {
      if (widget.match.currentInnings == 1) {
        team1BattedFirst = widget.match.currentBattingTeam == 'team1';
      } else {
        // In 2nd innings, the current batting team is batting 2nd
        // So team1 batted first if team1 is NOT currently batting
        team1BattedFirst = widget.match.currentBattingTeam != 'team1';
      }
    } else if (widget.match.tossWinnerId != null && widget.match.tossDecision != null) {
      if (widget.match.tossWinnerId == widget.match.team1Id) {
        team1BattedFirst = widget.match.tossDecision == 'bat';
      } else {
        team1BattedFirst = widget.match.tossDecision == 'field';
      }
    } else {
      // Fallback for edge cases or non-live matches without toss data
      if (widget.match.currentInnings == 2 && widget.match.currentBattingTeam == 'team1') {
        team1BattedFirst = false;
      }
    }

    List<Tab> tabs = [];
    List<Widget> tabViews = [];

    {
      // ================== LIMITED OVERS / SUPER OVER ==================
      final mainTeam1Score = isSuperOver && widget.match.mainMatchScores != null
          ? widget.match.mainMatchScores!['team1']!
          : widget.match.team1Score;
      final mainTeam2Score = isSuperOver && widget.match.mainMatchScores != null
          ? widget.match.mainMatchScores!['team2']!
          : widget.match.team2Score;

      final firstInningsView = team1BattedFirst 
          ? _buildScorecardView(widget.match.team1Name, widget.match.team2Name, mainTeam1Score, mainTeam2Score, _team1)
          : _buildScorecardView(widget.match.team2Name, widget.match.team1Name, mainTeam2Score, mainTeam1Score, _team2);
          
      final secondInningsView = team1BattedFirst
          ? _buildScorecardView(widget.match.team2Name, widget.match.team1Name, mainTeam2Score, mainTeam1Score, _team2)
          : _buildScorecardView(widget.match.team1Name, widget.match.team2Name, mainTeam1Score, mainTeam2Score, _team1);

      Widget? superOverFirstInningsView;
      Widget? superOverSecondInningsView;
      
      if (isSuperOver) {
        superOverFirstInningsView = _buildScorecardView(
          '${widget.match.team1Name} (SO)',
          '${widget.match.team2Name} (SO)',
          widget.match.team1Score,
          widget.match.team2Score,
          _team1,
          isSuperOverInnings: true,
        );
        superOverSecondInningsView = _buildScorecardView(
          '${widget.match.team2Name} (SO)',
          '${widget.match.team1Name} (SO)',
          widget.match.team2Score,
          widget.match.team1Score,
          _team2,
          isSuperOverInnings: true,
        );
      }

      tabs = isSuperOver
          ? const [
              Tab(text: "1ST INNINGS"),
              Tab(text: "2ND INNINGS"),
              Tab(text: "S.O INN 1"),
              Tab(text: "S.O INN 2"),
            ]
          : const [
              Tab(text: "1ST INNINGS"),
              Tab(text: "2ND INNINGS"),
            ];

      tabViews = isSuperOver
          ? [
              firstInningsView,
              secondInningsView,
              superOverFirstInningsView!,
              superOverSecondInningsView!,
            ]
          : [
              firstInningsView,
              secondInningsView,
            ];
    }

    return Column(
      children: [
        Container(
          color: ThemeHelper.of(context).cardBg.withOpacity(0.95),
          child: TabBar(
            controller: _tabController!,
            labelColor: AppTheme.primaryOrange,
            unselectedLabelColor: ThemeHelper.of(context).textSecondary,
            indicatorColor: AppTheme.primaryOrange,
            indicatorWeight: 3,
            labelStyle: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.sp, letterSpacing: 0.5),
            unselectedLabelStyle: TextStyle(fontWeight: FontWeight.w600, fontSize: 12.sp, letterSpacing: 0.5),
            indicatorSize: TabBarIndicatorSize.tab,
            isScrollable: isSuperOver,
            tabs: tabs,
          ),
        ),
        Expanded(
          child: _isLoadingTeams 
            ? Center(child: CircularProgressIndicator(color: AppTheme.primaryOrange))
            : TabBarView(
                controller: _tabController!,
                children: tabViews,
              ),
        )
      ],
    );
  }
  
  Widget _buildTestScorecard() {
    final innings = TestMatchEngine.resolveInnings(widget.match);
    final situation = TestMatchEngine.computeSituation(widget.match);
    final isDark = ThemeHelper.of(context).isDark;

    if (innings.isEmpty) {
      return Center(
        child: Padding(
          padding: EdgeInsets.all(32.w),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.sports_cricket, size: 56.sp, color: ThemeHelper.of(context).textSecondary.withOpacity(0.3)),
              SizedBox(height: 16.h),
              Text(
                'No innings started yet',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16.sp, color: ThemeHelper.of(context).textPrimary),
              ),
            ],
          ),
        ),
      );
    }

    return ListView(
      padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 16.h),
      children: [
        // Test Match Situation & Day/Session Header Banner
        Container(
          width: double.infinity,
          margin: EdgeInsets.only(bottom: 14.h),
          padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 12.h),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF17223B) : const Color(0xFFFFF7ED),
            borderRadius: BorderRadius.circular(10.r),
            border: Border.all(color: AppTheme.primaryOrange.withOpacity(0.35)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8.w,
                runSpacing: 6.h,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 3.h),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryOrange.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(4.r),
                    ),
                    child: Text(
                      TestMatchEngine.daySessionLabel(widget.match),
                      style: TextStyle(
                        fontSize: 11.sp,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.primaryOrange,
                      ),
                    ),
                  ),
                  if (widget.match.followOnEnforced)
                    Container(
                      padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 3.h),
                      decoration: BoxDecoration(
                        color: Colors.purple.withOpacity(0.14),
                        borderRadius: BorderRadius.circular(4.r),
                      ),
                      child: Text(
                        'FOLLOW-ON ENFORCED',
                        style: TextStyle(
                          fontSize: 10.sp,
                          fontWeight: FontWeight.w800,
                          color: Colors.purple,
                        ),
                      ),
                    ),
                ],
              ),
              SizedBox(height: 6.h),
              Text(
                widget.match.status == 'completed'
                    ? TestMatchEngine.formatMatchResult(widget.match)
                    : situation.headline,
                style: TextStyle(
                  fontSize: 13.sp,
                  fontWeight: FontWeight.w800,
                  color: ThemeHelper.of(context).textPrimary,
                ),
              ),
            ],
          ),
        ),
        ...innings.map((inn) {
          final bool defaultExpanded = widget.match.status == 'completed'
              ? inn.inningsNumber == innings.last.inningsNumber
              : inn.inningsNumber == widget.match.currentInnings;
          final bool isExpanded = _expandedInnings[inn.inningsNumber] ?? defaultExpanded;
          final bool isLiveInn = widget.match.status == 'live' && widget.match.currentInnings == inn.inningsNumber;
          final TeamModel? battingTeamModel = inn.teamKey == 'team1' ? _team1 : _team2;
          final String bowlingTeamName = TestMatchEngine.teamNameForKey(
            widget.match,
            TestMatchEngine.otherTeamKey(inn.teamKey),
          );
          final List<BallEvent> innBalls = TestMatchEngine.ballsForInnings(widget.match, inn.inningsNumber);
          final List<BowlerStats> bowlers = inn.bowlers.isNotEmpty
              ? inn.bowlers
              : _deriveBowlersFromBalls(innBalls);
          final String label = TestMatchEngine.inningsLabel(inn);

          return Container(
            margin: EdgeInsets.only(bottom: 14.h),
            decoration: BoxDecoration(
              color: ThemeHelper.of(context).cardBg,
              borderRadius: BorderRadius.circular(10.r),
              border: Border.all(
                color: isLiveInn
                    ? AppTheme.primaryOrange.withOpacity(0.55)
                    : ThemeHelper.of(context).dividerColor,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                InkWell(
                  borderRadius: BorderRadius.vertical(
                    top: Radius.circular(10.r),
                    bottom: Radius.circular(isExpanded ? 0 : 10.r),
                  ),
                  onTap: () {
                    setState(() {
                      _expandedInnings[inn.inningsNumber] = !isExpanded;
                    });
                  },
                  child: Container(
                    width: double.infinity,
                    padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 13.h),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF1E2A4F) : const Color(0xFFD6E3FF),
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(9.r),
                        bottom: Radius.circular(isExpanded ? 0 : 9.r),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                label,
                                style: TextStyle(
                                  color: ThemeHelper.of(context).textPrimary,
                                  fontWeight: FontWeight.w900,
                                  fontSize: 14.sp,
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              if (inn.isDeclared || isLiveInn) ...[
                                SizedBox(height: 3.h),
                                Wrap(
                                  spacing: 6.w,
                                  children: [
                                    if (inn.isDeclared)
                                      _buildMiniStatusChip('DECLARED', Colors.deepOrange),
                                    if (isLiveInn)
                                      _buildMiniStatusChip('LIVE', Colors.green),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                        SizedBox(width: 8.w),
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerRight,
                            child: Text(
                              '${inn.score.scoreDisplay} (${inn.score.oversDisplay} ov)',
                              style: TextStyle(
                                color: ThemeHelper.of(context).textPrimary,
                                fontWeight: FontWeight.w900,
                                fontSize: 14.sp,
                              ),
                            ),
                          ),
                        ),
                        SizedBox(width: 6.w),
                        Icon(
                          isExpanded ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
                          color: ThemeHelper.of(context).textPrimary,
                          size: 20.sp,
                        ),
                      ],
                    ),
                  ),
                ),
                if (isExpanded)
                  Padding(
                    padding: EdgeInsets.all(12.w),
                    child: _buildInningsDetailsBody(
                      battingTeamName: label,
                      battingTeamId: inn.teamId,
                      bowlingTeamName: bowlingTeamName,
                      battingScore: inn.score,
                      bowlers: bowlers,
                      team: battingTeamModel,
                      scopedBalls: innBalls,
                      testInnings: inn,
                      isTestMatch: true,
                    ),
                  ),
              ],
            ),
          );
        }),
      ],
    );
  }

  Widget _buildMiniStatusChip(String text, Color color) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 6.w, vertical: 2.h),
      decoration: BoxDecoration(
        color: color.withOpacity(0.15),
        borderRadius: BorderRadius.circular(4.r),
      ),
      child: Text(
        text,
        style: TextStyle(fontSize: 9.sp, fontWeight: FontWeight.w800, color: color),
      ),
    );
  }

  List<BowlerStats> _deriveBowlersFromBalls(List<BallEvent> balls) {
    final Map<String, BowlerStats> map = {};
    final Map<int, ({String bowlerId, int legal, int runs, bool single})> overTracker = {};
    for (final b in balls) {
      if (b.isSystemEvent || b.bowlerId.isEmpty) continue;
      final existing = map[b.bowlerId] ??
          BowlerStats(playerId: b.bowlerId, playerName: b.bowlerName.isNotEmpty ? b.bowlerName : 'Bowler');
      final int extraBowlerRuns = (b.extraType == 'bye' || b.extraType == 'leg-bye') ? 0 : b.totalRuns;
      final bool isWide = b.extraType == 'wide';
      final bool isNoBall = b.extraType == 'no-ball';
      final wType = normalizeWicketType(b.wicket?.type);
      final bool creditedWicket = b.wicket != null &&
          !wType.contains('run out') &&
          !wType.contains('retired') &&
          !wType.contains('obstruct');
      int newBalls = existing.balls + (b.isLegalBall ? 1 : 0);
      int newOvers = existing.overs + (newBalls >= 6 ? 1 : 0);
      if (newBalls >= 6) newBalls %= 6;
      map[b.bowlerId] = BowlerStats(
        playerId: existing.playerId,
        playerName: existing.playerName.isNotEmpty ? existing.playerName : b.bowlerName,
        overs: newOvers,
        balls: newBalls,
        maidens: existing.maidens,
        runs: existing.runs + extraBowlerRuns,
        wickets: existing.wickets + (creditedWicket ? 1 : 0),
        wides: existing.wides + (isWide ? 1 : 0),
        noBalls: existing.noBalls + (isNoBall ? 1 : 0),
      );
      final prev = overTracker[b.overNumber];
      overTracker[b.overNumber] = prev == null
          ? (bowlerId: b.bowlerId, legal: b.isLegalBall ? 1 : 0, runs: extraBowlerRuns, single: true)
          : (
              bowlerId: prev.bowlerId,
              legal: prev.legal + (b.isLegalBall ? 1 : 0),
              runs: prev.runs + extraBowlerRuns,
              single: prev.single && prev.bowlerId == b.bowlerId,
            );
    }
    for (final ov in overTracker.values) {
      if (ov.single && ov.legal == 6 && ov.runs == 0 && map.containsKey(ov.bowlerId)) {
        final b = map[ov.bowlerId]!;
        map[ov.bowlerId] = BowlerStats(
          playerId: b.playerId,
          playerName: b.playerName,
          overs: b.overs,
          balls: b.balls,
          maidens: b.maidens + 1,
          runs: b.runs,
          wickets: b.wickets,
          wides: b.wides,
          noBalls: b.noBalls,
        );
      }
    }
    return map.values.toList();
  }

  Widget _buildScorecardView(String battingTeamName, String bowlingTeamName, TeamScore battingScore, TeamScore bowlingScore, TeamModel? team, {bool isSuperOverInnings = false}) {
    if (battingScore.runs == 0 && battingScore.wickets == 0 && battingScore.overs == 0.0 && battingScore.batters.isEmpty) {
      return Center(
        child: Padding(
          padding: EdgeInsets.all(32.w),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.sports_cricket, size: 56.sp, color: ThemeHelper.of(context).textSecondary.withOpacity(0.3)),
              SizedBox(height: 16.h),
              Text(
                '$battingTeamName Innings',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16.sp, color: ThemeHelper.of(context).textPrimary),
              ),
              SizedBox(height: 6.h),
              Text(
                'Innings has not started yet',
                style: TextStyle(fontSize: 13.sp, color: ThemeHelper.of(context).textSecondary),
              ),
            ],
          ),
        ),
      );
    }
    final teamBalls = widget.match.ballByBall.where((b) => b.battingTeam == team?.id && !b.isSystemEvent).toList();

    return SingleChildScrollView(
      padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 20.h),
      child: _buildInningsDetailsBody(
        battingTeamName: battingTeamName,
        battingTeamId: team?.id ?? '',
        bowlingTeamName: bowlingTeamName,
        battingScore: battingScore,
        bowlers: bowlingScore.bowlers,
        team: team,
        scopedBalls: teamBalls,
        isSuperOverInnings: isSuperOverInnings,
        isTestMatch: false,
      ),
    );
  }

  Widget _buildInningsDetailsBody({
    required String battingTeamName,
    required String battingTeamId,
    required String bowlingTeamName,
    required TeamScore battingScore,
    required List<BowlerStats> bowlers,
    required TeamModel? team,
    required List<BallEvent> scopedBalls,
    TestInningsData? testInnings,
    bool isSuperOverInnings = false,
    bool isTestMatch = false,
  }) {
    final Map<String, int> battingPositions = {};
    int wicketsFallen = 0;

    for (final ball in scopedBalls) {
      if (!battingPositions.containsKey(ball.batsmanId) && ball.batsmanId.isNotEmpty) {
        battingPositions[ball.batsmanId] = wicketsFallen == 0 ? (battingPositions.isEmpty ? 1 : 2) : wicketsFallen + 2;
      }

      if (ball.wicket != null) {
        if (!battingPositions.containsKey(ball.wicket!.playerId)) {
          battingPositions[ball.wicket!.playerId] = wicketsFallen == 0 ? (battingPositions.isEmpty ? 1 : 2) : wicketsFallen + 2;
        }
        wicketsFallen++;
      }
    }

    // Filter active batters
    final activeBatters = battingScore.batters.where((b) =>
      b.balls > 0 || b.runs > 0 || b.isOut || b.isPlaying || b.isOnStrike
    ).toList();

    // Assign missing positions to non-strikers who haven't faced a ball
    final List<int> takenPositions = battingPositions.values.toList();
    final List<int> availablePositions = [];
    int expectedBatters = wicketsFallen + 2;
    if (activeBatters.length < expectedBatters) expectedBatters = activeBatters.length;

    for (int i = 1; i <= expectedBatters; i++) {
      if (!takenPositions.contains(i)) availablePositions.add(i);
    }
    availablePositions.sort();

    final List<BatterStats> missingBatters = activeBatters.where((b) => !battingPositions.containsKey(b.playerId)).toList();
    for (int i = 0; i < missingBatters.length; i++) {
      battingPositions[missingBatters[i].playerId] = i < availablePositions.length ? availablePositions[i] : 999;
    }

    // Sort by batting position
    activeBatters.sort((a, b) {
      final int posA = battingPositions[a.playerId] ?? 999;
      final int posB = battingPositions[b.playerId] ?? 999;
      return posA.compareTo(posB);
    });

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Batting Section
        Container(
          decoration: BoxDecoration(
            color: ThemeHelper.of(context).cardBg,
            borderRadius: BorderRadius.circular(8.r),
            border: Border.all(color: ThemeHelper.of(context).dividerColor),
          ),
          child: Column(
            children: [
              if (!isTestMatch)
                Container(
                  width: double.infinity,
                  padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 14.h),
                  decoration: BoxDecoration(
                    color: isSuperOverInnings
                        ? (ThemeHelper.of(context).isDark ? const Color(0xFF1565C0) : const Color(0xFF1976D2))
                        : (ThemeHelper.of(context).isDark ? const Color(0xFF1E2A4F) : const Color(0xFFD6E3FF)),
                    borderRadius: BorderRadius.only(
                      topLeft: Radius.circular(8.r),
                      topRight: Radius.circular(8.r),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          battingTeamName.toUpperCase(),
                          style: TextStyle(
                            color: isSuperOverInnings ? Colors.white : ThemeHelper.of(context).textPrimary,
                            fontWeight: FontWeight.w900,
                            fontSize: 15.sp,
                            letterSpacing: 0.5,
                          ),
                          overflow: TextOverflow.ellipsis,
                          maxLines: 1,
                        ),
                      ),
                      SizedBox(width: 8.w),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerRight,
                          child: Text(
                            '${battingScore.scoreDisplay} (${battingScore.oversDisplay} OV)',
                            style: TextStyle(
                              color: isSuperOverInnings ? Colors.white : ThemeHelper.of(context).textPrimary,
                              fontWeight: FontWeight.w900,
                              fontSize: 16.sp,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

              _buildBatterHeader(),
              ...activeBatters.map((b) => _buildBatterRow(b, battingTeamId, scopedBalls: scopedBalls)),

              Divider(height: 1.h, color: const Color(0xFFEEEEEE)),

              // Extras & Total
              _buildExtrasRow(battingScore),
              _buildTotalRow(battingScore),
            ],
          ),
        ),

        if (team != null && !isSuperOverInnings) ...[
          SizedBox(height: 16.h),
          _buildYetToBatSection(activeBatters, team),
        ],

        SizedBox(height: 20.h),

        // Bowling Section
        Container(
          decoration: BoxDecoration(
            color: ThemeHelper.of(context).cardBg,
            borderRadius: BorderRadius.circular(8.r),
            border: Border.all(color: ThemeHelper.of(context).dividerColor),
          ),
          child: Column(
            children: [
              Container(
                width: double.infinity,
                padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 14.h),
                decoration: BoxDecoration(
                  color: isSuperOverInnings
                      ? (ThemeHelper.of(context).isDark ? const Color(0xFF1565C0) : const Color(0xFF1976D2))
                      : (ThemeHelper.of(context).isDark ? const Color(0xFF1E2A4F) : const Color(0xFFD6E3FF)),
                  borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(8.r),
                    topRight: Radius.circular(8.r),
                  ),
                ),
                child: Text(
                  '${bowlingTeamName.toUpperCase()} BOWLERS',
                  style: TextStyle(
                    color: isSuperOverInnings ? Colors.white : ThemeHelper.of(context).textPrimary,
                    fontWeight: FontWeight.w900,
                    fontSize: 14.sp,
                    letterSpacing: 0.5,
                  ),
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                ),
              ),

              _buildBowlerHeader(),
              if (bowlers.isEmpty)
                Padding(
                  padding: EdgeInsets.all(24.w),
                  child: Text('No bowling data', style: TextStyle(color: ThemeHelper.of(context).textSecondary)),
                )
              else
                ...bowlers.where((b) => b.overs > 0 || b.balls > 0 || b.isBowling).map((b) => _buildBowlerRow(b)),
            ],
          ),
        ),

        SizedBox(height: 16.h),
        _buildFallOfWickets(team, battingTeamName, testInnings: testInnings),

        SizedBox(height: 20.h),
        if (team != null) _buildPartnerships(team, battingScore, testInnings: testInnings),

        if (!isTestMatch && !isSuperOverInnings) ...[
          SizedBox(height: 24.h),
          _buildPowerplayInfo(),
          SizedBox(height: 24.h),
          DlsCalculatorCard(match: widget.match),
        ],

        SizedBox(height: 16.h),
      ],
    );
  }

  Widget _buildFallOfWickets(TeamModel? team, String battingTeamName, {TestInningsData? testInnings}) {
    if (testInnings == null && team == null) return SizedBox.shrink();

    List<Map<String, dynamic>> fowList = [];
    if (testInnings != null) {
      fowList = TestMatchEngine.fallOfWicketsForInnings(widget.match, testInnings)
          .map((e) => {
                'score': e.runs,
                'wicket': e.wicketNumber,
                'player': e.batterName,
                'playerId': e.batterId,
                'over': e.overs,
              })
          .toList();
    } else {
      int runningScore = 0;
      int wickets = 0;
      final teamBalls = widget.match.ballByBall
          .where((b) => b.battingTeam == team!.id && !b.isSystemEvent)
          .toList();
      for (var ball in teamBalls) {
        runningScore += ball.totalRuns;
        if (ball.wicket != null) {
          wickets++;
          fowList.add({
            'score': runningScore,
            'wicket': wickets,
            'player': ball.batsmanName.isNotEmpty ? ball.batsmanName : 'Batter',
            'playerId': ball.wicket!.playerId,
            'over': '${ball.overNumber}.${ball.ballNumber}'
          });
        }
      }
    }

    if (fowList.isEmpty) return SizedBox.shrink();

    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(16.w),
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
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'FALL OF WICKETS',
            style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13.sp, color: AppTheme.primaryOrange, letterSpacing: 0.5),
          ),
          SizedBox(height: 12.h),
          SizedBox(height: 12.h),
          ...fowList.map((fow) {
             return Padding(
               padding: EdgeInsets.symmetric(vertical: 6.h),
               child: Row(
                 children: [
                   Container(
                     padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 4.h),
                     decoration: BoxDecoration(
                       color: AppTheme.primaryOrange.withOpacity(0.1),
                       borderRadius: BorderRadius.circular(4.r),
                     ),
                     child: Text(
                       "${fow['score']}-${fow['wicket']}",
                       style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.sp, color: AppTheme.primaryOrange),
                     ),
                   ),
                   SizedBox(width: 12.w),
                   Expanded(
                     child: GestureDetector(
                       onTap: () => _navigateToPlayerProfile(fow['playerId'] ?? ''),
                       child: Text(
                         "${fow['player']}",
                         maxLines: 1,
                         overflow: TextOverflow.ellipsis,
                         style: TextStyle(
                           fontSize: 14.sp, fontWeight: FontWeight.w600, color: ThemeHelper.of(context).textPrimary,
                           decoration: TextDecoration.underline,
                           decorationColor: Color(0x4DFF9800),
                           decorationStyle: TextDecorationStyle.dotted,
                         ),
                       ),
                     ),
                   ),

                   Text(
                     "Over ${fow['over']}",
                     style: TextStyle(fontSize: 13.sp, color: ThemeHelper.of(context).textSecondary),
                   ),
                 ],
               ),
             );
          }).toList(),
        ],
      ),
    );
  }

  Widget _buildPartnerships(TeamModel team, TeamScore battingScore, {TestInningsData? testInnings}) {
    final teamPartnerships = testInnings != null
        ? TestMatchEngine.partnershipsForInnings(widget.match, testInnings)
        : _calculatePartnershipsFallback(team, battingScore.batters.map((b) => b.playerId).toSet());

    if (teamPartnerships.isEmpty) return SizedBox.shrink();

    return Container(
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
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Text(
              'PARTNERSHIPS',
              style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13.sp, color: AppTheme.primaryOrange, letterSpacing: 0.5),
            ),
          ),
          const Divider(),
          ...teamPartnerships.map((p) => Padding(
            padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 8.h),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(child: GestureDetector(
                      onTap: () => _navigateToPlayerProfile(p.batter1Id),
                      child: Text(p.batter1Name, textAlign: TextAlign.right, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12.sp, decoration: TextDecoration.underline, decorationColor: Color(0x4DFF9800), decorationStyle: TextDecorationStyle.dotted)),
                    )),
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: 8.w),
                      child: Icon(Icons.compare_arrows, size: 16.sp, color: ThemeHelper.of(context).textSecondary),
                    ),
                    Expanded(child: GestureDetector(
                      onTap: () => _navigateToPlayerProfile(p.batter2Id),
                      child: Text(p.batter2Name, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12.sp, decoration: TextDecoration.underline, decorationColor: Color(0x4DFF9800), decorationStyle: TextDecorationStyle.dotted)),
                    )),
                  ],
                ),
                SizedBox(height: 4.h),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                     Text('${p.runs}', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14.sp)),
                     Text(' (${p.balls})', style: TextStyle(color: ThemeHelper.of(context).textSecondary, fontSize: 12.sp)),
                  ],
                ),
                SizedBox(height: 8.h),
                // Visualization bar
                ClipRRect(
                  borderRadius: BorderRadius.circular(4.r),
                  child: Row(
                    children: [
                      Expanded(
                        flex: p.runs > 0 ? (p.batter1Runs * 100 ~/ p.runs) : 1,
                        child: Container(height: 6.h, color: Colors.blue),
                      ),
                      SizedBox(width: 2.w),
                      Expanded(
                        flex: p.runs > 0 ? (p.batter2Runs * 100 ~/ p.runs) : 1,
                        child: Container(height: 6.h, color: AppTheme.primaryOrange),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          )).toList(),
          SizedBox(height: 16.h),
        ],
      ),
    );
  }

  Widget _buildPowerplayInfo() {
    if (widget.match.powerplayConfig.isEmpty) return SizedBox.shrink();

    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(16.w),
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
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'POWERPLAY',
            style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13.sp, color: AppTheme.primaryOrange, letterSpacing: 0.5),
          ),
          SizedBox(height: 12.h),
          ...widget.match.powerplayConfig.map((pp) => Padding(
            padding: EdgeInsets.only(bottom: 4.h),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Text(
                    '${pp.name} (${pp.startOver}-${pp.endOver})',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.sp),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                SizedBox(width: 8.w),
                Flexible(
                  child: Text(
                    pp.description ?? 'Mandatory',
                    style: TextStyle(color: ThemeHelper.of(context).textSecondary, fontSize: 12.sp),
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.end,
                  ),
                ),
              ],
            ),
          )).toList(),
        ],
      ),
    );
  }

  List<Partnership> _calculatePartnershipsFallback(TeamModel team, Set<String> battingPlayerIds) {
    List<Partnership> calculated = [];
    final teamBalls = widget.match.ballByBall.where((b) => b.battingTeam == team.id).toList();
    
    if (teamBalls.isEmpty) return [];

    Set<String> currentPair = {};
    // Try to find the opener non-striker if possible, otherwise we build the pair as they face balls
    
    int runs = 0;
    int balls = 0;
    Map<String, int> batterRuns = {};
    Map<String, int> batterBalls = {};

    for (var ball in teamBalls) {
       currentPair.add(ball.batsmanId);
       // Note: we can't easily find non-striker until they face a ball or are involved in wicket.
       
       runs += ball.totalRuns;
       // Count legal balls for partnership duration? Usually partnership counts all deliveries.
       balls++; 
       
       // Update individual contribution
       int pRuns = ball.runs; 
       // Extras logic: generally extras are credited to team but for partnership contribution usually batter runs are summed. 
       // Total partnership runs include extras. 
       
       batterRuns[ball.batsmanId] = (batterRuns[ball.batsmanId] ?? 0) + pRuns;
       if (ball.extraType == null || ball.extraType == 'lb' || ball.extraType == 'b') {
          batterBalls[ball.batsmanId] = (batterBalls[ball.batsmanId] ?? 0) + 1;
       }

       if (ball.wicket != null) {
          // Partnership ended
          if (currentPair.isNotEmpty) {
             String b1 = currentPair.first;
             String b2 = currentPair.length > 1 ? currentPair.last : 'Unknown';
             
             // Get names
             String b1Name = team.players.firstWhere((p) => p.userId == b1, orElse: () => TeamPlayer(userId: b1, name: 'Batter', role: 'Batsman')).name;
             // If we don't have name in players list (maybe sub?), try ball event name
             if (b1Name == 'Batter' && ball.batsmanId == b1) b1Name = ball.batsmanName;
             
             String b2Name = team.players.firstWhere((p) => p.userId == b2, orElse: () => TeamPlayer(userId: b2, name: 'Batter', role: 'Batsman')).name;

             calculated.add(Partnership(
               batter1Id: b1, batter1Name: b1Name,
               batter2Id: b2, batter2Name: b2Name,
               runs: runs, balls: balls,
               batter1Runs: batterRuns[b1] ?? 0, batter1Balls: batterBalls[b1] ?? 0,
               batter2Runs: batterRuns[b2] ?? 0, batter2Balls: batterBalls[b2] ?? 0,
             ));
          }
          
          // Reset for next partnership
          runs = 0;
          balls = 0;
          batterRuns.clear();
          batterBalls.clear();
          
          // Remove dismissed player
          String dismissedId = ball.wicket!.playerId;
          currentPair.remove(dismissedId);
       }
    }

    // Add current unfinished partnership
    if (runs > 0 || currentPair.isNotEmpty) {
        String b1 = currentPair.isNotEmpty ? currentPair.first : '';
        String b2 = currentPair.length > 1 ? currentPair.last : '';
        if (b1.isNotEmpty) {
           String b1Name = team.players.firstWhere((p) => p.userId == b1, orElse: () => TeamPlayer(userId: b1, name: 'Batter', role: 'Batsman')).name;
             if (b1Name == 'Batter' && teamBalls.last.batsmanId == b1) b1Name = teamBalls.last.batsmanName;

           String b2Name = b2.isNotEmpty ? team.players.firstWhere((p) => p.userId == b2, orElse: () => TeamPlayer(userId: b2, name: 'Batter', role: 'Batsman')).name : 'Partner';

           calculated.add(Partnership(
             batter1Id: b1, batter1Name: b1Name, 
             batter2Id: b2, batter2Name: b2Name,
             runs: runs, balls: balls,
             batter1Runs: batterRuns[b1] ?? 0, batter1Balls: batterBalls[b1] ?? 0,
             batter2Runs: batterRuns[b2] ?? 0, batter2Balls: batterBalls[b2] ?? 0,
             isActive: true
           ));
        }
    }
    return calculated;
  }

  String _getEnhancedDismissalString(
    BatterStats b,
    String battingTeamId, {
    List<BallEvent>? scopedBalls,
  }) {
    if (!b.isOut) {
      return (b.isPlaying || b.isOnStrike || b.balls > 0 || b.runs > 0)
          ? 'not out'
          : 'yet to bat';
    }

    try {
      final searchPool = scopedBalls ?? widget.match.ballByBall;
      final wicketBallList = searchPool
          .where((ball) => ball.wicket != null && ball.wicket!.playerId == b.playerId)
          .toList();
      if (wicketBallList.isEmpty) return b.dismissalString;
      final wicketBall = wicketBallList.last;
       
       String type = normalizeWicketType(wicketBall.wicket!.type);
       String bowler = wicketBall.bowlerName.trim();
       String bowlerId = wicketBall.bowlerId;
       String fielderId = wicketBall.wicket!.fielderId ?? '';
       String fielder = (wicketBall.wicket!.fielderName ?? '').trim();
       
       final bowlingTeam = widget.match.team1Id == battingTeamId ? _team2 : _team1;
       
       // Fallback lookup if names are missing in BallEvent
       if (bowlingTeam != null) {
           if (bowler.isEmpty && bowlerId.isNotEmpty) {
               try { bowler = bowlingTeam.players.firstWhere((p) => p.userId == bowlerId).name.trim(); } catch (_) {}
           }
           if (fielder.isEmpty && fielderId.isNotEmpty) {
               try { fielder = bowlingTeam.players.firstWhere((p) => p.userId == fielderId).name.trim(); } catch (_) { fielder = fielderId; }
           }
       } else if (fielder.isEmpty && fielderId.isNotEmpty) {
           fielder = fielderId;
       }
       
       if (type.contains('caught and bowled') || (type.contains('caught') && fielder == bowler && fielder.isNotEmpty)) {
         return "c & b $bowler";
       }
       if (type.contains('caught') || type == 'c' || type == 'catch') {
         if (fielder.isNotEmpty && bowler.isNotEmpty) return "c $fielder b $bowler";
         if (fielder.isNotEmpty) return "c $fielder";
         if (bowler.isNotEmpty) return "c unknown b $bowler";
         return "caught";
       }
       if (type.contains('bowled') || type == 'b') return "b $bowler";
       if (type.contains('lbw')) return "lbw b $bowler";
       if (type.contains('run out') || type == 'ro') return fielder.isNotEmpty ? "run out ($fielder)" : "run out";
       if (type.contains('stumped') || type == 'st') {
         if (fielder.isNotEmpty && bowler.isNotEmpty) return "st $fielder b $bowler";
         if (fielder.isNotEmpty) return "st $fielder";
         if (bowler.isNotEmpty) return "st b $bowler";
         return "stumped";
       }
       if (type.contains('hit wicket')) return "hit wicket b $bowler";
       return type;
    } catch (e) {
       return b.dismissalString; 
    }
  }

  Widget _buildBatterRow(
    BatterStats b,
    String battingTeamId, {
    List<BallEvent>? scopedBalls,
  }) {
    final bool hasBatted = b.isOut || b.isPlaying || b.isOnStrike || b.balls > 0 || b.runs > 0;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 14.h),
      decoration: BoxDecoration(
        color: b.isOnStrike ? (ThemeHelper.of(context).isDark ? Color(0xFF3E2723) : const Color(0xFFFFF7E6)) : ThemeHelper.of(context).cardBg,
        border: Border(bottom: BorderSide(color: ThemeHelper.of(context).dividerColor, width: 1.w)),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _navigateToPlayerProfile(b.playerId),
              child: Row(
                children: [
                  Flexible(
                    child: Text(
                      b.playerName,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: b.isOut ? ThemeHelper.of(context).textSecondary : AppTheme.primaryOrange,
                        fontSize: 13.sp,
                        decoration: TextDecoration.none,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (b.isOnStrike)
                    Container(
                      margin: EdgeInsets.only(left: 4.w),
                      child: Icon(Icons.sports_cricket, size: 12.sp, color: AppTheme.primaryOrange),
                    ),
                ],
              ),
            ),
          ),
          Expanded(
            flex: 4,
            child: Padding(
              padding: EdgeInsets.only(left: 4.w),
              child: Text(
                hasBatted ? _getEnhancedDismissalString(b, battingTeamId, scopedBalls: scopedBalls) : '',
                style: TextStyle(
                  color: ThemeHelper.of(context).textSecondary,
                  fontSize: 11.sp,
                  fontWeight: FontWeight.w500,
                  fontStyle: FontStyle.italic,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
          Expanded(flex: 1, child: Text('${b.runs}', textAlign: TextAlign.right, style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13.sp, color: ThemeHelper.of(context).textPrimary))),
          Expanded(flex: 1, child: Text('${b.balls}', textAlign: TextAlign.right, style: TextStyle(fontSize: 13.sp, color: ThemeHelper.of(context).textSecondary))),
          Expanded(flex: 1, child: Text('${b.fours}', textAlign: TextAlign.right, style: TextStyle(fontSize: 13.sp, color: ThemeHelper.of(context).textSecondary))),
          Expanded(flex: 1, child: Text('${b.sixes}', textAlign: TextAlign.right, style: TextStyle(fontSize: 13.sp, color: ThemeHelper.of(context).textSecondary))),
          Expanded(flex: 2, child: Text(b.strikeRate.toStringAsFixed(2), textAlign: TextAlign.right, style: TextStyle(fontSize: 11.sp, color: ThemeHelper.of(context).textPrimary, fontWeight: FontWeight.w500))),
        ],
      ),
    );
  }
  
  Widget _buildBowlerRow(BowlerStats b) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 14.h),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: const Color(0xFFD6DBE9), width: 1.w)),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 5, 
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _navigateToPlayerProfile(b.playerId),
              child: Row(
                children: [
                  Flexible(
                    child: Text(
                      b.playerName, 
                      style: TextStyle(
                        fontWeight: FontWeight.bold, 
                        fontSize: 13.sp, 
                        color: AppTheme.primaryOrange,
                        decoration: TextDecoration.none,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(flex: 1, child: Text(b.oversDisplay, textAlign: TextAlign.right, style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13.sp, color: ThemeHelper.of(context).textPrimary))),
          Expanded(flex: 1, child: Text('${b.maidens}', textAlign: TextAlign.right, style: TextStyle(fontSize: 13.sp, color: ThemeHelper.of(context).textSecondary))),
          Expanded(flex: 1, child: Text('${b.runs}', textAlign: TextAlign.right, style: TextStyle(fontSize: 13.sp, color: ThemeHelper.of(context).textSecondary))),
          Expanded(flex: 1, child: Text('${b.wickets}', textAlign: TextAlign.right, style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13.sp, color: ThemeHelper.of(context).textPrimary))),
          Expanded(flex: 2, child: Text(b.economy.toStringAsFixed(2), textAlign: TextAlign.right, style: TextStyle(fontSize: 11.sp, color: ThemeHelper.of(context).textPrimary, fontWeight: FontWeight.w500))),
        ],
      ),
    );
  }
  
  Widget _buildExtrasRow(TeamScore score) {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 14.h),
      child: Row(
        children: [
          Expanded(
            flex: 4,
            child: Text('EXTRAS', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 11.sp, color: ThemeHelper.of(context).textSecondary)),
          ),
          Expanded(
            flex: 7,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text(
                '${score.extras.total} (b ${score.extras.byes}, lb ${score.extras.legByes}, w ${score.extras.wides}, nb ${score.extras.noBalls}, p 0)',
                style: TextStyle(fontSize: 12.sp, color: ThemeHelper.of(context).textPrimary, fontWeight: FontWeight.w500),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTotalRow(TeamScore score) {
    final rr = score.runRate;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 14.h),
      decoration: BoxDecoration(
        color: AppTheme.primaryOrange.withOpacity(0.08),
        borderRadius: BorderRadius.only(bottomLeft: Radius.circular(8.r), bottomRight: Radius.circular(8.r)),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 4,
            child: Text(
              score.isDeclared ? 'TOTAL (DECLARED)' : 'TOTAL',
              style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12.sp, color: AppTheme.primaryOrange),
            ),
          ),
          Expanded(
            flex: 7,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text(
                '${score.scoreDisplay} (${score.oversDisplay} OV, RR: ${rr.toStringAsFixed(2)})',
                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14.sp, color: ThemeHelper.of(context).textPrimary),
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
    final headerBorder = th.isDark ? th.dividerColor : const Color(0xFFD6DBE9);
    final headerText = th.isDark ? th.textPrimary : const Color(0xFF1A3365);
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 12.h),
      decoration: BoxDecoration(
        color: headerBg,
        border: Border(bottom: BorderSide(color: headerBorder)),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 7,
            child: Text('BATTER', style: TextStyle(fontSize: 11.sp, fontWeight: FontWeight.w900, color: headerText, letterSpacing: 1)),
          ),
          _buildStatHeader('R', flex: 1),
          _buildStatHeader('B', flex: 1),
          _buildStatHeader('4s', flex: 1),
          _buildStatHeader('6s', flex: 1),
          _buildStatHeader('SR', flex: 2),
        ],
      ),
    );
  }

  Widget _buildBowlerHeader() {
    final th = ThemeHelper.of(context);
    final headerBg = th.isDark ? th.containerColor : const Color(0xFFF3F5FC);
    final headerBorder = th.isDark ? th.dividerColor : const Color(0xFFD6DBE9);
    final headerText = th.isDark ? th.textPrimary : const Color(0xFF1A3365);
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 12.h),
      decoration: BoxDecoration(
        color: headerBg,
        border: Border(bottom: BorderSide(color: headerBorder)),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 5,
            child: Text('BOWLER', style: TextStyle(fontSize: 11.sp, fontWeight: FontWeight.w900, color: headerText, letterSpacing: 1)),
          ),
          _buildStatHeader('O', flex: 1),
          _buildStatHeader('M', flex: 1),
          _buildStatHeader('R', flex: 1),
          _buildStatHeader('W', flex: 1),
          _buildStatHeader('ECO', flex: 2),
        ],
      ),
    );
  }

  Widget _buildStatHeader(String label, {int flex = 1}) {
    final th = ThemeHelper.of(context);
    return Expanded(
      flex: flex,
      child: Text(
        label,
        textAlign: TextAlign.right,
        style: TextStyle(
          fontSize: 11.sp,
          fontWeight: FontWeight.w800,
          color: th.isDark ? th.textSecondary : const Color(0xFF1A3365),
        ),
      ),
    );
  }

  Widget _buildYetToBatSection(List<BatterStats> activeBatters, TeamModel team) {
    final playingPlayerIds = activeBatters.map((b) => b.playerId).toSet();
    final yetToBat = team.players.where((p) => !playingPlayerIds.contains(p.userId)).toList();

    if (yetToBat.isEmpty) return SizedBox.shrink();

    return Container(
      padding: EdgeInsets.all(16.w),
      decoration: BoxDecoration(
         color: ThemeHelper.of(context).cardBg,
         borderRadius: BorderRadius.circular(12.r),
         boxShadow: [
           BoxShadow(
             color: ThemeHelper.of(context).isDark ? Colors.transparent : Colors.black.withOpacity(0.05),
             blurRadius: 8,
             offset: Offset(0, 2),
           ),
         ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 100.w,
            child: Text(
              'DID NOT BAT', 
              style: TextStyle(fontSize: 11.sp, fontWeight: FontWeight.bold, color: ThemeHelper.of(context).textSecondary, letterSpacing: 1)
            ),
          ),
          Expanded(
            child: Wrap(
              children: yetToBat.map((p) => Padding(
                padding: EdgeInsets.only(right: 8.w),
                child: GestureDetector(
                  onTap: () => _navigateToPlayerProfile(p.userId),
                  child: Text(
                    '${p.name}${p == yetToBat.last ? "" : ","}',
                    style: TextStyle(
                      fontSize: 13.sp, color: ThemeHelper.of(context).textPrimary, fontWeight: FontWeight.w500,
                      decoration: TextDecoration.underline,
                      decorationColor: Color(0x4DFF9800),
                      decorationStyle: TextDecorationStyle.dotted,
                    ),
                  ),
                ),
              )).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _navigateToPlayerProfile(String playerId) async {
    if (playerId.isEmpty) return;

    // Show loading indicator
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => Center(child: CircularProgressIndicator(color: AppTheme.primaryOrange)),
    );
    
    try {
      final user = await FirebaseDataService.instance.findUserByAnyId(playerId);
      if (!mounted) return;
      Navigator.pop(context); // Dismiss loading dialog
      
      if (user != null) {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => PlayerProfileScreen(player: user),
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
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Error loading profile')),
        );
      }
    }
  }
}
