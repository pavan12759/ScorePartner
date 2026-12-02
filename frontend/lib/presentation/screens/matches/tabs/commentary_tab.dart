import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:scorepatner/core/theme/app_theme.dart';
import 'package:scorepatner/data/models/match_model.dart';
import 'package:scorepatner/data/services/test_match_engine.dart';

class CommentaryTab extends StatefulWidget {
  final MatchModel match;

  const CommentaryTab({super.key, required this.match});

  @override
  State<CommentaryTab> createState() => _CommentaryTabState();
}

class _CommentaryTabState extends State<CommentaryTab> {
  int? _selectedInningsFilter; // null = All (Chronological Timeline & Balls)
  bool _timelineOnly = false;

  @override
  Widget build(BuildContext context) {
    final match = widget.match;
    final th = ThemeHelper.of(context);
    final isTest = match.matchFormat == 'Test';
    final testInnings = isTest ? TestMatchEngine.resolveInnings(match) : const <TestInningsData>[];

    if (match.ballByBall.isEmpty && match.timelineEvents.isEmpty) {
      return Center(
        child: Text(
          'No commentary available',
          style: TextStyle(color: th.textSecondary, fontStyle: FontStyle.italic),
        ),
      );
    }

    // Build chronological feed preserving exact play order (never mixing innings by overNumber!)
    final List<_FeedItem> feed = [];
    int inferredInn = 1;
    String? lastKey;

    // Collect deliveries with resolved innings number
    for (int i = 0; i < match.ballByBall.length; i++) {
      final ball = match.ballByBall[i];
      int innNum;
      if (ball.inningsNumber != null && ball.inningsNumber! > 0) {
        innNum = ball.inningsNumber!;
        if (!ball.isSystemEvent && ball.battingTeam != 'SYSTEM') {
          inferredInn = innNum;
          lastKey = TestMatchEngine.teamKeyForIdOrKey(match, ball.battingTeam);
        }
      } else if (!ball.isSystemEvent && ball.battingTeam != 'SYSTEM') {
        final thisKey = TestMatchEngine.teamKeyForIdOrKey(match, ball.battingTeam);
        if (lastKey != null && lastKey != thisKey) {
          inferredInn++;
        }
        lastKey = thisKey;
        innNum = inferredInn;
      } else {
        innNum = inferredInn;
      }

      if (_timelineOnly && !ball.isSystemEvent) continue;
      if (_selectedInningsFilter != null && innNum != _selectedInningsFilter) {
        continue;
      }

      feed.add(_FeedItem.ball(
        ball: ball,
        inningsNumber: innNum,
        orderSeq: i.toDouble(),
      ));
    }

    // Merge structured Test timeline milestones chronologically using timestamp
    for (int i = 0; i < match.timelineEvents.length; i++) {
      final ev = match.timelineEvents[i];
      if (_selectedInningsFilter != null &&
          ev.inningsNumber != null &&
          ev.inningsNumber != _selectedInningsFilter) {
        continue;
      }
      // Match or append timeline sequence using timestamp comparison when available
      feed.add(_FeedItem.timeline(
        event: ev,
        inningsNumber: ev.inningsNumber ?? match.currentInnings,
        orderSeq: match.ballByBall.length + (i * 0.001),
      ));
    }

    // Sort newest first by timestamp (preserve insert order as stable tiebreaker)
    feed.sort((a, b) {
      final tCmp = b.timestamp.compareTo(a.timestamp);
      if (tCmp != 0) return tCmp;
      return b.orderSeq.compareTo(a.orderSeq);
    });

    return Column(
      children: [
        if (isTest && (testInnings.isNotEmpty || match.timelineEvents.isNotEmpty))
          Container(
            width: double.infinity,
            padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 8.h),
            decoration: BoxDecoration(
              color: th.cardBg,
              border: Border(bottom: BorderSide(color: th.dividerColor)),
            ),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  ChoiceChip(
                    label: Text(
                      'All',
                      style: TextStyle(
                        color: (_selectedInningsFilter == null && !_timelineOnly)
                            ? AppTheme.primaryOrange
                            : th.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    selected: _selectedInningsFilter == null && !_timelineOnly,
                    backgroundColor: th.containerColor,
                    selectedColor: AppTheme.primaryOrange.withOpacity(0.2),
                    onSelected: (_) => setState(() {
                      _selectedInningsFilter = null;
                      _timelineOnly = false;
                    }),
                  ),
                  SizedBox(width: 6.w),
                  ChoiceChip(
                    label: Text(
                      'Timeline',
                      style: TextStyle(
                        color: _timelineOnly ? AppTheme.primaryOrange : th.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    selected: _timelineOnly,
                    backgroundColor: th.containerColor,
                    selectedColor: AppTheme.primaryOrange.withOpacity(0.2),
                    onSelected: (_) => setState(() {
                      _timelineOnly = !_timelineOnly;
                      if (_timelineOnly) _selectedInningsFilter = null;
                    }),
                  ),
                  ...testInnings.map((inn) {
                    final selected = !_timelineOnly && _selectedInningsFilter == inn.inningsNumber;
                    return Padding(
                      padding: EdgeInsets.only(left: 6.w),
                      child: ChoiceChip(
                        label: Text(
                          TestMatchEngine.inningsLabel(inn, abbreviated: true),
                          style: TextStyle(
                            color: selected ? AppTheme.primaryOrange : th.textPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        selected: selected,
                        backgroundColor: th.containerColor,
                        selectedColor: AppTheme.primaryOrange.withOpacity(0.2),
                        onSelected: (_) => setState(() {
                          _timelineOnly = false;
                          _selectedInningsFilter = selected ? null : inn.inningsNumber;
                        }),
                      ),
                    );
                  }),
                ],
              ),
            ),
          ),
        Expanded(
          child: feed.isEmpty
              ? Center(
                  child: Text(
                    'No events recorded for this selection yet',
                    style: TextStyle(color: th.textSecondary, fontStyle: FontStyle.italic),
                  ),
                )
              : ListView.separated(
                  padding: EdgeInsets.all(16.w),
                  itemCount: feed.length,
                  separatorBuilder: (_, __) => SizedBox(height: 10.h),
                  itemBuilder: (context, index) {
                    final item = feed[index];
                    if (item.timeline != null) {
                      return _buildTimelineCard(context, th, item.timeline!);
                    }
                    final ball = item.ball!;
                    if (ball.isSystemEvent) {
                      return _buildSystemBannerCard(context, th, ball, match, item.inningsNumber);
                    }
                    return _buildBallCard(context, th, ball, match, item.inningsNumber, isTest);
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildTimelineCard(BuildContext context, ThemeHelper th, MatchTimelineEvent ev) {
    Color accent = AppTheme.primaryOrange;
    IconData icon = Icons.info_outline;
    switch (ev.type) {
      case 'declaration':
        accent = Colors.deepOrange;
        icon = Icons.flag;
        break;
      case 'follow_on_enforced':
      case 'follow_on_declined':
      case 'follow_on_eligible':
        accent = Colors.amber[800]!;
        icon = Icons.gavel;
        break;
      case 'day_end_stumps':
        accent = Colors.indigo;
        icon = Icons.nights_stay;
        break;
      case 'day_start':
      case 'day_reopened':
        accent = Colors.orange;
        icon = Icons.wb_sunny;
        break;
      case 'break_start':
      case 'interruption':
        accent = Colors.blueGrey;
        icon = Icons.pause_circle_outline;
        break;
      case 'match_completed':
        accent = Colors.green;
        icon = Icons.emoji_events;
        break;
    }

    return Container(
      padding: EdgeInsets.all(12.w),
      decoration: BoxDecoration(
        color: accent.withOpacity(0.1),
        borderRadius: BorderRadius.circular(12.r),
        border: Border.all(color: accent.withOpacity(0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: accent, size: 20.sp),
          SizedBox(width: 10.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6.w,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      ev.title,
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.sp, color: accent),
                    ),
                    if (ev.dayNumber != null)
                      Text(
                        'Day ${ev.dayNumber}${ev.sessionNumber != null ? ' • S${ev.sessionNumber}' : ''}',
                        style: TextStyle(fontSize: 10.5.sp, color: th.textSecondary, fontWeight: FontWeight.w600),
                      ),
                  ],
                ),
                SizedBox(height: 4.h),
                Text(
                  ev.description,
                  style: TextStyle(fontSize: 12.5.sp, color: th.textPrimary, height: 1.35),
                ),
                if (ev.leadTrailDisplay != null && ev.leadTrailDisplay!.isNotEmpty)
                  Padding(
                    padding: EdgeInsets.only(top: 4.h),
                    child: Text(
                      ev.leadTrailDisplay!,
                      style: TextStyle(fontSize: 11.sp, fontWeight: FontWeight.w700, color: accent),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSystemBannerCard(
    BuildContext context,
    ThemeHelper th,
    BallEvent event,
    MatchModel match,
    int innNum,
  ) {
    return Container(
      padding: EdgeInsets.all(12.w),
      decoration: BoxDecoration(
        color: AppTheme.primaryOrange.withOpacity(0.08),
        borderRadius: BorderRadius.circular(10.r),
        border: Border.all(color: AppTheme.primaryOrange.withOpacity(0.3)),
      ),
      child: Row(
        children: [
          Icon(Icons.campaign_outlined, color: AppTheme.primaryOrange, size: 18.sp),
          SizedBox(width: 10.w),
          Expanded(
            child: Text(
              event.commentary,
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5.sp, color: th.textPrimary),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBallCard(
    BuildContext context,
    ThemeHelper th,
    BallEvent event,
    MatchModel match,
    int innNum,
    bool isTest,
  ) {
    final bool isWicket = event.wicket != null;
    final bool isBoundary = event.runs == 4 || event.runs == 6;

    String? innShortTag;
    if (isTest) {
      final matchInns = TestMatchEngine.resolveInnings(match)
          .where((i) => i.inningsNumber == innNum)
          .toList();
      if (matchInns.isNotEmpty) {
        innShortTag =
            '${TestMatchEngine.teamAbbreviation(matchInns.first.teamName)} ${matchInns.first.ordinalLabel}';
      }
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Over.Ball & Day/Session column
        Container(
          width: 56.w,
          padding: EdgeInsets.symmetric(vertical: 4.h),
          child: Column(
            children: [
              Text(
                '${event.overNumber}.${event.ballNumber}',
                style: TextStyle(
                  fontSize: 12.sp,
                  color: AppTheme.primaryOrange,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.5,
                ),
              ),
              if (isTest && event.dayNumber != null)
                Text(
                  'D${event.dayNumber}${event.sessionNumber != null ? ' S${event.sessionNumber}' : ''}',
                  style: TextStyle(fontSize: 9.5.sp, color: th.textSecondary, fontWeight: FontWeight.w600),
                ),
            ],
          ),
        ),
        Expanded(
          child: Card(
            color: th.cardBg,
            child: Padding(
              padding: EdgeInsets.all(14.w),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (isWicket)
                        Container(
                          padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 3.h),
                          decoration: BoxDecoration(color: Colors.redAccent, borderRadius: BorderRadius.circular(4.r)),
                          child: Text('WICKET', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 10.sp, letterSpacing: 1)),
                        )
                      else if (isBoundary)
                        Container(
                          padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 3.h),
                          decoration: BoxDecoration(
                            color: event.runs == 6 ? AppTheme.primaryOrange : Colors.blueAccent,
                            borderRadius: BorderRadius.circular(4.r),
                          ),
                          child: Text(
                            event.runs == 4 ? 'FOUR' : 'SIX',
                            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 10.sp, letterSpacing: 1),
                          ),
                        )
                      else
                        Text(
                          event.extraType != null
                              ? '${event.extraType!.toUpperCase()} (${event.totalRuns})'
                              : '${event.runs} RUN(S)',
                          style: TextStyle(fontWeight: FontWeight.bold, color: th.textPrimary, fontSize: 11.5.sp, letterSpacing: 0.4),
                        ),
                      const Spacer(),
                      if (innShortTag != null)
                        Container(
                          padding: EdgeInsets.symmetric(horizontal: 6.w, vertical: 2.h),
                          decoration: BoxDecoration(
                            color: th.dividerColor.withOpacity(0.5),
                            borderRadius: BorderRadius.circular(4.r),
                          ),
                          child: Text(
                            innShortTag,
                            style: TextStyle(fontSize: 9.5.sp, fontWeight: FontWeight.w700, color: th.textSecondary),
                          ),
                        ),
                      if (event.scoreSnapshot != null) ...[
                        SizedBox(width: 6.w),
                        Text(
                          event.scoreSnapshot!,
                          style: TextStyle(fontSize: 11.sp, fontWeight: FontWeight.w800, color: th.textPrimary),
                        ),
                      ],
                    ],
                  ),
                  SizedBox(height: 8.h),
                  Text(
                    event.commentary.isNotEmpty ? event.commentary : _generateCommentary(event),
                    style: TextStyle(color: th.textSecondary, height: 1.45, fontSize: 13.sp),
                  ),
                  if (event.situationSnapshot != null && event.situationSnapshot!.isNotEmpty)
                    Padding(
                      padding: EdgeInsets.only(top: 6.h),
                      child: Text(
                        event.situationSnapshot!,
                        style: TextStyle(fontSize: 11.sp, fontWeight: FontWeight.w700, color: AppTheme.primaryOrange),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  String _generateCommentary(BallEvent event) {
    if (event.wicket != null) return "OUT! That's a huge wicket.";
    if (event.runs == 6) return "HUGE! That's gone all the way for six!";
    if (event.runs == 4) return "Great shot found the gap for four.";
    if (event.runs == 0) return "Dot ball, good bowling.";
    return "Takes ${event.runs} run(s).";
  }
}

class _FeedItem {
  final BallEvent? ball;
  final MatchTimelineEvent? timeline;
  final int inningsNumber;
  final double orderSeq;

  _FeedItem._({
    this.ball,
    this.timeline,
    required this.inningsNumber,
    required this.orderSeq,
  });

  factory _FeedItem.ball({
    required BallEvent ball,
    required int inningsNumber,
    required double orderSeq,
  }) =>
      _FeedItem._(ball: ball, inningsNumber: inningsNumber, orderSeq: orderSeq);

  factory _FeedItem.timeline({
    required MatchTimelineEvent event,
    required int inningsNumber,
    required double orderSeq,
  }) =>
      _FeedItem._(timeline: event, inningsNumber: inningsNumber, orderSeq: orderSeq);

  DateTime get timestamp => timeline?.timestamp ?? ball!.timestamp;
}
