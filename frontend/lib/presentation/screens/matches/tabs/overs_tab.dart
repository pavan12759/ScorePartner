import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:scorepatner/core/theme/app_theme.dart';
import 'package:scorepatner/data/models/match_model.dart';
import 'package:scorepatner/data/services/test_match_engine.dart';

class OversTab extends StatefulWidget {
  final MatchModel match;

  const OversTab({super.key, required this.match});

  @override
  State<OversTab> createState() => _OversTabState();
}

class _OversTabState extends State<OversTab> {
  List<BallEvent> _getRegularBalls(List<BallEvent> balls) {
    if (balls.isEmpty) return [];
    if (!widget.match.isSuperOver) return balls;

    final List<BallEvent> regular = [];
    int maxOverSoFar = -1;
    bool isSuperOverPhase = false;
    for (final b in balls) {
      if (b.isSystemEvent || b.battingTeam == 'SYSTEM') continue;
      if (!isSuperOverPhase && b.overNumber < maxOverSoFar) isSuperOverPhase = true;
      if (!isSuperOverPhase && b.overNumber > maxOverSoFar) maxOverSoFar = b.overNumber;
      if (!isSuperOverPhase) regular.add(b);
    }
    return regular;
  }

  List<BallEvent> _getSuperOverBalls(List<BallEvent> balls) {
    if (balls.isEmpty) return [];
    if (!widget.match.isSuperOver) return [];

    final List<BallEvent> superOver = [];
    int maxOverSoFar = -1;
    bool isSuperOverPhase = false;
    for (final b in balls) {
      if (b.isSystemEvent || b.battingTeam == 'SYSTEM') continue;
      if (!isSuperOverPhase && b.overNumber < maxOverSoFar) isSuperOverPhase = true;
      if (!isSuperOverPhase && b.overNumber > maxOverSoFar) maxOverSoFar = b.overNumber;
      if (isSuperOverPhase) superOver.add(b);
    }
    return superOver;
  }

  @override
  Widget build(BuildContext context) {
    final match = widget.match;
    final th = ThemeHelper.of(context);

    if (match.matchFormat == 'Test') {
      final innings = TestMatchEngine.resolveInnings(match);
      if (innings.isEmpty) {
        return Center(
          child: Text('No overs bowled yet', style: TextStyle(color: th.textSecondary)),
        );
      }

      final activeIndex = innings
          .indexWhere((i) => i.inningsNumber == match.currentInnings)
          .clamp(0, innings.length - 1);

      return DefaultTabController(
        key: ValueKey('test_overs_${innings.length}_${match.followOnEnforced}'),
        length: innings.length,
        initialIndex: activeIndex,
        child: Column(
          children: [
            Container(
              color: th.cardBg,
              child: TabBar(
                isScrollable: innings.length > 2,
                labelColor: AppTheme.primaryOrange,
                unselectedLabelColor: th.textSecondary,
                indicatorColor: AppTheme.primaryOrange,
                indicatorWeight: 3,
                labelStyle: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.sp),
                tabs: innings
                    .map((inn) => Tab(
                          text: TestMatchEngine.inningsLabel(inn, abbreviated: true),
                        ))
                    .toList(),
              ),
            ),
            Expanded(
              child: TabBarView(
                children: innings.map((inn) {
                  // Strictly filter balls by this exact inningsNumber (never mixes 1st & 2nd innings!)
                  final innBalls = TestMatchEngine.ballsForInnings(match, inn.inningsNumber);
                  return _buildOversList(
                    innBalls,
                    TestMatchEngine.inningsLabel(inn),
                    isDeclared: inn.isDeclared,
                    teamAbbrev: TestMatchEngine.teamAbbreviation(inn.teamName),
                  );
                }).toList(),
              ),
            ),
          ],
        ),
      );
    }

    // Limited Overs + Super Over
    final nonSystemBalls = match.ballByBall.where((b) => !b.isSystemEvent && b.battingTeam != 'SYSTEM').toList();
    final team1Balls = nonSystemBalls.where((b) => b.battingTeam == match.team1Id).toList();
    final team2Balls = nonSystemBalls.where((b) => b.battingTeam == match.team2Id).toList();

    String firstBattingId = match.team1Id;
    if (nonSystemBalls.isNotEmpty) {
      firstBattingId = nonSystemBalls.first.battingTeam;
    } else if (match.tossWinnerId != null && match.tossDecision != null) {
      if (match.tossWinnerId == match.team1Id) {
        firstBattingId = match.tossDecision == 'bat' ? match.team1Id : match.team2Id;
      } else {
        firstBattingId = match.tossDecision == 'bat' ? match.team2Id : match.team1Id;
      }
    }

    final t1Regular = _getRegularBalls(team1Balls);
    final t2Regular = _getRegularBalls(team2Balls);
    final t1Super = _getSuperOverBalls(team1Balls);
    final t2Super = _getSuperOverBalls(team2Balls);

    final bool firstIsT1 = firstBattingId == match.team1Id;
    final firstInningsBalls = firstIsT1 ? t1Regular : t2Regular;
    final firstInningsTeamName = firstIsT1 ? match.team1Name : match.team2Name;
    final secondInningsBalls = firstIsT1 ? t2Regular : t1Regular;
    final secondInningsTeamName = firstIsT1 ? match.team2Name : match.team1Name;

    final bool hasSuperOver = match.isSuperOver;

    return DefaultTabController(
      length: hasSuperOver ? 3 : 2,
      child: Column(
        children: [
          Container(
            color: th.cardBg,
            child: TabBar(
              labelColor: AppTheme.primaryOrange,
              unselectedLabelColor: th.textSecondary,
              indicatorColor: AppTheme.primaryOrange,
              indicatorWeight: 3,
              labelStyle: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.sp),
              tabs: [
                Tab(text: '${TestMatchEngine.teamAbbreviation(firstInningsTeamName)} – 1ST INN'),
                Tab(text: '${TestMatchEngine.teamAbbreviation(secondInningsTeamName)} – 1ST INN'),
                if (hasSuperOver) const Tab(text: 'SUPER OVER'),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              children: [
                _buildOversList(
                  firstInningsBalls,
                  firstInningsTeamName,
                  teamAbbrev: TestMatchEngine.teamAbbreviation(firstInningsTeamName),
                ),
                _buildOversList(
                  secondInningsBalls,
                  secondInningsTeamName,
                  teamAbbrev: TestMatchEngine.teamAbbreviation(secondInningsTeamName),
                ),
                if (hasSuperOver) _buildSuperOverTab(t1Super, t2Super),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSuperOverTab(List<BallEvent> t1Super, List<BallEvent> t2Super) {
    if (t1Super.isEmpty && t2Super.isEmpty) {
      return Center(
        child: Text(
          'No super over bowled yet',
          style: TextStyle(color: ThemeHelper.of(context).textSecondary),
        ),
      );
    }
    return SingleChildScrollView(
      child: Column(
        children: [
          if (t1Super.isNotEmpty) ...[
            Padding(
              padding: EdgeInsets.only(top: 16.h, left: 16.w, right: 16.w),
              child: Text(
                '${widget.match.team1Name} Super Over',
                style: TextStyle(fontWeight: FontWeight.bold, color: ThemeHelper.of(context).textPrimary, fontSize: 14.sp),
              ),
            ),
            _buildOversList(t1Super, widget.match.team1Name, shrinkWrap: true, isSuperOver: true),
          ],
          if (t2Super.isNotEmpty) ...[
            Padding(
              padding: EdgeInsets.only(top: 16.h, left: 16.w, right: 16.w),
              child: Text(
                '${widget.match.team2Name} Super Over',
                style: TextStyle(fontWeight: FontWeight.bold, color: ThemeHelper.of(context).textPrimary, fontSize: 14.sp),
              ),
            ),
            _buildOversList(t2Super, widget.match.team2Name, shrinkWrap: true, isSuperOver: true),
          ],
        ],
      ),
    );
  }

  Widget _buildOversList(
    List<BallEvent> balls,
    String inningsTitle, {
    bool shrinkWrap = false,
    bool isSuperOver = false,
    bool isDeclared = false,
    String teamAbbrev = '',
  }) {
    final th = ThemeHelper.of(context);
    if (balls.isEmpty) {
      return Center(
        child: Text('No overs bowled yet for $inningsTitle', style: TextStyle(color: th.textSecondary)),
      );
    }

    // Group balls by overNumber chronologically and track cumulative score at end of each over
    final Map<int, List<BallEvent>> oversMap = {};
    final Map<int, int> runningScoreByOver = {};
    final Map<int, int> runningWicketsByOver = {};

    int cumRuns = 0;
    int cumWickets = 0;
    for (final ball in balls) {
      cumRuns += ball.totalRuns;
      if (ball.wicket != null) cumWickets++;
      oversMap.putIfAbsent(ball.overNumber, () => []).add(ball);
      runningScoreByOver[ball.overNumber] = cumRuns;
      runningWicketsByOver[ball.overNumber] = cumWickets;
    }

    final sortedOverNumbers = oversMap.keys.toList()..sort((a, b) => b.compareTo(a));
    final latestOver = sortedOverNumbers.isNotEmpty ? sortedOverNumbers.first : -1;

    // Precompute bowler maidens per bowler up to each over
    int bowlerMaidensUpTo(String bowlerId, int upToOver) {
      int maidens = 0;
      for (final entry in oversMap.entries) {
        if (entry.key > upToOver) continue;
        final ovBalls = entry.value;
        int legal = 0;
        int bowlerRuns = 0;
        bool singleBowler = true;
        for (final b in ovBalls) {
          if (b.bowlerId != bowlerId) {
            singleBowler = false;
            break;
          }
          if (b.isLegalBall) legal++;
          if (b.extraType != 'bye' && b.extraType != 'leg-bye') {
            bowlerRuns += b.totalRuns;
          }
        }
        if (singleBowler && legal >= 6 && bowlerRuns == 0) maidens++;
      }
      return maidens;
    }

    return ListView.builder(
      physics: shrinkWrap ? const NeverScrollableScrollPhysics() : null,
      shrinkWrap: shrinkWrap,
      padding: EdgeInsets.all(16.w),
      itemCount: sortedOverNumbers.length,
      itemBuilder: (context, index) {
        final overNum = sortedOverNumbers[index];
        final overBalls = oversMap[overNum]!;

        int runsInOver = 0;
        int wicketsInOver = 0;
        int extrasInOver = 0;
        final List<String> batterNames = [];

        for (final b in overBalls) {
          runsInOver += b.totalRuns;
          extrasInOver += b.extraRuns;
          if (b.wicket != null) wicketsInOver++;
          if (b.batsmanName.isNotEmpty && !batterNames.contains(b.batsmanName)) {
            batterNames.add(b.batsmanName);
          }
        }

        // Bowler spell up to this over including real maidens
        int bowlerBalls = 0;
        int bowlerRuns = 0;
        int bowlerWickets = 0;
        final String bowlerName = overBalls.isNotEmpty && overBalls.first.bowlerName.isNotEmpty
            ? overBalls.first.bowlerName
            : 'Bowler';
        final String bowlerId = overBalls.isNotEmpty ? overBalls.first.bowlerId : '';
        final int bowlerMaidens = bowlerId.isNotEmpty ? bowlerMaidensUpTo(bowlerId, overNum) : 0;

        if (bowlerId.isNotEmpty) {
          for (final b in balls) {
            if (b.bowlerId == bowlerId && b.overNumber <= overNum) {
              if (b.isLegalBall) bowlerBalls++;
              if (b.extraType != 'bye' && b.extraType != 'leg-bye') {
                bowlerRuns += b.totalRuns;
              }
              if (b.wicket != null && !normalizeWicketType(b.wicket!.type).contains('run out')) {
                bowlerWickets++;
              }
            }
          }
        }

        final String bowlerSpell = '${bowlerBalls ~/ 6}.${bowlerBalls % 6}-$bowlerMaidens-$bowlerRuns-$bowlerWickets';
        final battersText = batterNames.isNotEmpty ? batterNames.join(' & ') : '';
        final headingMatchup = battersText.isNotEmpty ? '$bowlerName to $battersText' : bowlerName;

        final rScore = runningScoreByOver[overNum] ?? cumRuns;
        final rWkts = runningWicketsByOver[overNum] ?? cumWickets;
        final declSuffix = (isDeclared && overNum == latestOver) ? 'd' : '';
        final runningScoreText = '${teamAbbrev.isNotEmpty ? '$teamAbbrev ' : ''}$rScore/$rWkts$declSuffix';
        final overDay = overBalls.firstWhere((b) => b.dayNumber != null, orElse: () => overBalls.first).dayNumber;

        String summaryText = '';
        IconData summaryIcon = Icons.info_outline;
        Color summaryColor = th.textSecondary;

        final wicketBalls = overBalls.where((b) => b.wicket != null).toList();
        if (wicketBalls.isNotEmpty) {
          summaryText = 'Wicket! ${wicketBalls.last.batsmanName.isNotEmpty ? wicketBalls.last.batsmanName : 'Batter'} dismissed.';
          summaryIcon = Icons.person_remove_outlined;
          summaryColor = const Color(0xFFC62828);
        } else if (runsInOver == 0 && overBalls.where((b) => b.isLegalBall).length >= 6) {
          summaryText = 'Maiden over by $bowlerName.';
          summaryIcon = Icons.lock_outline;
          summaryColor = Colors.teal;
        } else if (runsInOver >= 10) {
          summaryText = 'Big over ($runsInOver runs${wicketsInOver > 0 ? ', $wicketsInOver wkt' : ''}).';
          summaryIcon = Icons.trending_up;
          summaryColor = Colors.green;
        } else {
          summaryText = extrasInOver > 0
              ? 'Over total: $runsInOver runs (Extras: $extrasInOver)'
              : 'Over total: $runsInOver runs';
          summaryIcon = Icons.analytics_outlined;
        }

        return GestureDetector(
          onTap: () => _showOverCommentary(context, overNum, overBalls),
          child: Container(
            margin: EdgeInsets.only(bottom: 12.h),
            padding: EdgeInsets.all(16.w),
            decoration: BoxDecoration(
              color: isSuperOver
                  ? (th.isDark ? const Color(0xFF1E2A4F) : const Color(0xFFD6E3FF))
                  : th.cardBg,
              borderRadius: BorderRadius.circular(10.r),
              border: Border.all(color: th.dividerColor),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                'OVER ${overNum + 1}',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: AppTheme.primaryOrange,
                                  fontSize: 12.sp,
                                  letterSpacing: 0.5,
                                ),
                              ),
                              if (overDay != null) ...[
                                SizedBox(width: 6.w),
                                Text(
                                  '• Day $overDay',
                                  style: TextStyle(fontSize: 11.sp, color: th.textSecondary, fontWeight: FontWeight.w600),
                                ),
                              ],
                              SizedBox(width: 8.w),
                              Container(
                                padding: EdgeInsets.symmetric(horizontal: 6.w, vertical: 2.h),
                                decoration: BoxDecoration(
                                  color: th.dividerColor.withOpacity(0.5),
                                  borderRadius: BorderRadius.circular(4.r),
                                ),
                                child: Text(
                                  runningScoreText,
                                  style: TextStyle(fontSize: 10.5.sp, fontWeight: FontWeight.w800, color: th.textPrimary),
                                ),
                              ),
                            ],
                          ),
                          SizedBox(height: 5.h),
                          Text(
                            headingMatchup,
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              color: th.textPrimary,
                              fontSize: 15.sp,
                              height: 1.25,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          SizedBox(height: 2.h),
                          Text(
                            'Spell: $bowlerSpell',
                            style: TextStyle(
                              fontWeight: FontWeight.w500,
                              color: th.textSecondary,
                              fontSize: 11.5.sp,
                            ),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(width: 8.w),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          runsInOver.toString().padLeft(2, '0'),
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            color: runsInOver >= 10 ? AppTheme.primaryOrange : th.textPrimary,
                            fontSize: 28.sp,
                            height: 1.0,
                          ),
                        ),
                        Text(
                          'RUNS',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: th.textSecondary,
                            fontSize: 10.sp,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                SizedBox(height: 14.h),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: overBalls
                        .map((b) => Padding(
                              padding: EdgeInsets.only(right: 8.0.w),
                              child: _buildBallCircle(context, b),
                            ))
                        .toList(),
                  ),
                ),
                Divider(color: th.dividerColor, height: 22.h),
                Row(
                  children: [
                    Icon(summaryIcon, color: summaryColor, size: 16.sp),
                    SizedBox(width: 8.w),
                    Expanded(
                      child: Text(
                        summaryText,
                        style: TextStyle(color: th.textPrimary, fontSize: 12.5.sp),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildBallCircle(BuildContext context, BallEvent ball) {
    final th = ThemeHelper.of(context);
    Color bgColor = th.cardBg;
    Color textColor = th.textPrimary;
    Color borderColor = th.dividerColor;
    String label = ball.runs == 0 && ball.extraType == null && ball.wicket == null
        ? '•'
        : ball.displayString;

    if (ball.wicket != null) {
      bgColor = const Color(0xFFC62828);
      textColor = Colors.white;
      borderColor = Colors.transparent;
      label = 'W';
    } else if (ball.runs == 6 && ball.extraType == null) {
      bgColor = const Color(0xFF1B5E20);
      textColor = Colors.white;
      borderColor = Colors.transparent;
    } else if (ball.runs == 4 && ball.extraType == null) {
      bgColor = const Color(0xFF1565C0);
      textColor = Colors.white;
      borderColor = Colors.transparent;
    } else if (ball.extraType == 'wide') {
      textColor = const Color(0xFFC62828);
      label = ball.extraRuns > 1 ? 'wd+${ball.extraRuns - 1}' : 'wd';
    } else if (ball.extraType == 'no-ball') {
      textColor = const Color(0xFFE65100);
      label = ball.runs > 0 ? 'nb+${ball.runs}' : 'nb';
    }

    return Container(
      constraints: BoxConstraints(minWidth: 36.w, minHeight: 36.h),
      padding: EdgeInsets.symmetric(horizontal: 6.w),
      decoration: BoxDecoration(
        color: bgColor,
        shape: label.length <= 2 ? BoxShape.circle : BoxShape.rectangle,
        borderRadius: label.length <= 2 ? null : BorderRadius.circular(18.r),
        border: Border.all(color: borderColor),
      ),
      child: Center(
        child: Text(
          label,
          style: TextStyle(color: textColor, fontWeight: FontWeight.bold, fontSize: 12.5.sp),
        ),
      ),
    );
  }

  void _showOverCommentary(BuildContext context, int overNum, List<BallEvent> balls) {
    final th = ThemeHelper.of(context);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        final sortedBalls = List<BallEvent>.from(balls);
        return Container(
          decoration: BoxDecoration(
            color: th.cardBg,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          ),
          constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.7),
          child: Column(
            children: [
              Container(
                padding: EdgeInsets.all(16.w),
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: th.dividerColor)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'OVER ${overNum + 1} COMMENTARY',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16.sp, color: th.textPrimary),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.pop(context),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView.separated(
                  padding: EdgeInsets.all(16.w),
                  itemCount: sortedBalls.length,
                  separatorBuilder: (_, __) => SizedBox(height: 12.h),
                  itemBuilder: (context, index) {
                    final event = sortedBalls[index];
                    final bool isWicket = event.wicket != null;
                    final bool isBoundary = event.runs == 4 || event.runs == 6;

                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildBallCircle(context, event),
                        SizedBox(width: 12.w),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    '${event.overNumber}.${event.ballNumber}',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: AppTheme.primaryOrange,
                                      fontSize: 12.sp,
                                    ),
                                  ),
                                  SizedBox(width: 8.w),
                                  if (isWicket)
                                    Container(
                                      padding: EdgeInsets.symmetric(horizontal: 6.w, vertical: 2.h),
                                      decoration: BoxDecoration(color: Colors.redAccent, borderRadius: BorderRadius.circular(4.r)),
                                      child: Text('WICKET', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 9.sp)),
                                    )
                                  else if (isBoundary)
                                    Container(
                                      padding: EdgeInsets.symmetric(horizontal: 6.w, vertical: 2.h),
                                      decoration: BoxDecoration(
                                        color: event.runs == 6 ? AppTheme.primaryOrange : Colors.blueAccent,
                                        borderRadius: BorderRadius.circular(4.r),
                                      ),
                                      child: Text(
                                        event.runs == 4 ? 'FOUR' : 'SIX',
                                        style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 9.sp),
                                      ),
                                    )
                                  else
                                    Text(
                                      '${event.totalRuns} RUN(S)',
                                      style: TextStyle(fontWeight: FontWeight.bold, color: th.textSecondary, fontSize: 11.sp),
                                    ),
                                ],
                              ),
                              SizedBox(height: 4.h),
                              Text(
                                event.commentary.isNotEmpty ? event.commentary : _generateCommentaryFallback(event),
                                style: TextStyle(color: th.textPrimary, height: 1.4, fontSize: 13.sp),
                              ),
                            ],
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  String _generateCommentaryFallback(BallEvent event) {
    if (event.wicket != null) return "OUT! That's a huge wicket.";
    if (event.runs == 6) return "HUGE! That's gone all the way for six!";
    if (event.runs == 4) return "Great shot found the gap for four.";
    if (event.runs == 0) return "Dot ball, good bowling.";
    return "Takes ${event.runs} run(s).";
  }
}
