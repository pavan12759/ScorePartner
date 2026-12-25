import 'package:flutter/material.dart';
import 'package:scorepatner/presentation/widgets/common/scorepartner_app_bar.dart';
import 'package:scorepatner/core/theme/app_theme.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/models/match_model.dart';
import '../../../data/services/firebase_data_service.dart';
import '../matches/match_detail_screen.dart';

/// Live Feed Screen - Shows all live matches publicly
class LiveFeedScreen extends StatefulWidget {
  const LiveFeedScreen({super.key});

  @override
  State<LiveFeedScreen> createState() => _LiveFeedScreenState();
}

class _LiveFeedScreenState extends State<LiveFeedScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final FirebaseDataService _dataService = FirebaseDataService.instance;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ThemeHelper.of(context).scaffoldBg,
      appBar: ScorePartnerAppBar(
        titleText: 'Matches',
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: Colors.white,
          indicatorWeight: 3,
          dividerColor: Colors.transparent,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          labelStyle: const TextStyle(fontWeight: FontWeight.w700),
          tabs: const [
            Tab(text: 'LIVE'),
            Tab(text: 'Upcoming'),
            Tab(text: 'Completed'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildMatchList('live'),
          _buildMatchList('scheduled'),
          _buildMatchList('completed'),
        ],
      ),
    );
  }

  Widget _buildMatchList(String status) {
    return FutureBuilder<List<MatchModel>>(
      future: _getMatchesByStatus(status),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        if (!snapshot.hasData || snapshot.data!.isEmpty) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  status == 'live' ? Icons.sports_cricket : Icons.calendar_today,
                  size: 64.sp,
                  color: ThemeHelper.of(context).textSecondary,
                ),
                SizedBox(height: 16.h),
                Text(
                  status == 'live'
                      ? 'No live matches right now'
                      : status == 'scheduled'
                          ? 'No upcoming matches'
                          : 'No completed matches',
                  style: TextStyle(
                    fontSize: 16.sp,
                    color: ThemeHelper.of(context).textSecondary,
                  ),
                ),
              ],
            ),
          );
        }

        final matches = snapshot.data!;

        return RefreshIndicator(
          onRefresh: () async {
            setState(() {});
          },
          child: ListView.builder(
            padding: EdgeInsets.all(16.w),
            itemCount: matches.length,
            itemBuilder: (context, index) {
              return _buildMatchCard(matches[index]);
            },
          ),
        );
      },
    );
  }

  Future<List<MatchModel>> _getMatchesByStatus(String status) async {
    if (status == 'live') {
      return await _dataService.getLiveMatches();
    } else if (status == 'scheduled') {
      return await _dataService.getUpcomingMatches();
    } else {
      // For completed matches
      return [];
    }
  }

  Widget _buildMatchCard(MatchModel match) {
    final isLive = match.status == 'live';

    return Card(
      margin: EdgeInsets.only(bottom: 12.h),
      elevation: 3,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16.r)),
      child: InkWell(
        borderRadius: BorderRadius.circular(16.r),
        onTap: () {
          // Navigate to the new Match Detail Screen for all matches to show the premium UI
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => MatchDetailScreen(matchId: match.id),
            ),
          );
        },
        child: Padding(
          padding: EdgeInsets.all(16.w),
          child: Column(
            children: [
              // Header Row
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  if (isLive)
                    Container(
                      padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 4.h),
                      decoration: BoxDecoration(
                        color: Colors.red,
                        borderRadius: BorderRadius.circular(12.r),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.circle, color: ThemeHelper.of(context).cardBg, size: 8.sp),
                          SizedBox(width: 4.w),
                          Text(
                            'LIVE',
                            style: TextStyle(
                              color: ThemeHelper.of(context).cardBg,
                              fontSize: 11.sp,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    Flexible(
                      child: Text(
                        match.status.toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.sp,
                          fontWeight: FontWeight.bold,
                          color: ThemeHelper.of(context).textSecondary,
                        ),
                      ),
                    ),
                  SizedBox(width: 8.w),
                  Flexible(
                    child: Text(
                      match.matchType,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12.sp, color: ThemeHelper.of(context).textSecondary),
                    ),
                  ),
                ],
              ),
              SizedBox(height: 16.h),

              // Teams & Scores
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          match.team1Name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16.sp,
                          ),
                        ),
                        SizedBox(height: 4.h),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            '${match.team1Score.runs}/${match.team1Score.wickets} (${match.team1Score.overs.toStringAsFixed(1)})',
                            style: TextStyle(
                              fontSize: 18.sp,
                              fontWeight: FontWeight.bold,
                              color: match.currentBattingTeam == 'team1' ? AppTheme.primaryOrange : ThemeHelper.of(context).textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(width: 8.w),
                  Container(
                    padding: EdgeInsets.all(8.w),
                    decoration: BoxDecoration(
                      color: ThemeHelper.of(context).dividerColor!,
                      shape: BoxShape.circle,
                    ),
                    child: const Text('vs', style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                  SizedBox(width: 8.w),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          match.team2Name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.end,
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16.sp,
                          ),
                        ),
                        SizedBox(height: 4.h),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerRight,
                          child: Text(
                            '${match.team2Score.runs}/${match.team2Score.wickets} (${match.team2Score.overs.toStringAsFixed(1)})',
                            style: TextStyle(
                              fontSize: 18.sp,
                              fontWeight: FontWeight.bold,
                              color: match.currentBattingTeam == 'team2' ? AppTheme.primaryOrange : ThemeHelper.of(context).textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              SizedBox(height: 12.h),

              // Match Info Footer
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Icon(Icons.location_on, size: 14.sp, color: ThemeHelper.of(context).textSecondary),
                        SizedBox(width: 4.w),
                        Flexible(
                          child: Text(
                            match.ground,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12.sp, color: ThemeHelper.of(context).textSecondary),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (isLive) ...[
                    SizedBox(width: 8.w),
                    Text(
                      'Over ${match.currentOver}.${match.currentBall}',
                      style: TextStyle(
                        fontSize: 12.sp,
                        fontWeight: FontWeight.w500,
                        color: AppTheme.primaryOrange,
                      ),
                    ),
                  ],
                ],
              ),

              // Required Run Rate (for 2nd innings)
              if (isLive && match.currentInnings == 2) ...[
                SizedBox(height: 8.h),
                Container(
                  padding: EdgeInsets.all(8.w),
                  decoration: BoxDecoration(
                    color: Colors.orange.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8.r),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.trending_up, size: 16.sp, color: Colors.orange[700]),
                      SizedBox(width: 8.w),
                      Text(
                        _getTargetText(match),
                        style: TextStyle(
                          fontSize: 13.sp,
                          fontWeight: FontWeight.w500,
                          color: Colors.orange[800],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  String _getTargetText(MatchModel match) {
    final target = match.team1Score.runs + 1;
    final battingScore = match.team2Score;
    final needed = target - battingScore.runs;
    final oversRemaining = match.oversPerSide - battingScore.overs;
    final requiredRR = oversRemaining > 0 ? needed / oversRemaining : 0.0;

    return 'Need $needed runs from ${oversRemaining.toStringAsFixed(1)} overs (RR: ${requiredRR.toStringAsFixed(2)})';
  }
}
