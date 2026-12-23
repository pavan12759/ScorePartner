import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:scorepatner/core/theme/app_theme.dart';
import 'package:scorepatner/data/models/user_model.dart';
import 'package:scorepatner/data/services/firebase_data_service.dart';
import 'package:scorepatner/presentation/screens/profile/player_profile_screen.dart';

class RankedLeaderboardPlayer {
  final UserModel user;
  final String statLabel;
  final String statValue;
  final String subtitle;

  const RankedLeaderboardPlayer({
    required this.user,
    required this.statLabel,
    required this.statValue,
    required this.subtitle,
  });
}

/// Player Leaderboard Screen - Rankings by runs, wickets, strike rate, and economy.
class LeaderboardScreen extends StatefulWidget {
  final Future<List<UserModel>> Function()? playersLoader;

  const LeaderboardScreen({super.key, this.playersLoader});

  @override
  State<LeaderboardScreen> createState() => _LeaderboardScreenState();

  /// Minimum balls faced/bowled to qualify when at least one player meets it.
  static const int minQualifiedBalls = 12;

  /// Ranks [users] for a given leaderboard [type] (`runs`, `wickets`, `strikeRate`, `economy`).
  static List<RankedLeaderboardPlayer> rankPlayers(
    List<UserModel> users,
    String type, {
    int limit = 25,
  }) {
    final entries = users
        .where((u) => u.name.trim().isNotEmpty)
        .map((u) => (user: u, stats: u.combinedStats))
        .toList();

    switch (type) {
      case 'runs':
        final filtered = entries.where((e) => e.stats.runs > 0).toList()
          ..sort((a, b) {
            final runCmp = b.stats.runs.compareTo(a.stats.runs);
            if (runCmp != 0) return runCmp;
            final matchCmp = a.stats.matches.compareTo(b.stats.matches);
            if (matchCmp != 0) return matchCmp;
            return b.stats.strikeRate.compareTo(a.stats.strikeRate);
          });
        return filtered.take(limit).map((e) {
          final avg = e.stats.matches > 0
              ? e.stats.runs / e.stats.matches
              : e.stats.runs.toDouble();
          return RankedLeaderboardPlayer(
            user: e.user,
            statLabel: 'Runs',
            statValue: '${e.stats.runs}',
            subtitle:
                '${e.stats.matches} matches • Avg: ${avg.toStringAsFixed(1)}',
          );
        }).toList();

      case 'wickets':
        final filtered = entries.where((e) => e.stats.wickets > 0).toList()
          ..sort((a, b) {
            final wktCmp = b.stats.wickets.compareTo(a.stats.wickets);
            if (wktCmp != 0) return wktCmp;
            return a.stats.economy.compareTo(b.stats.economy);
          });
        return filtered.take(limit).map((e) {
          final avg = e.stats.wickets > 0
              ? e.stats.runsConceded / e.stats.wickets
              : 0.0;
          return RankedLeaderboardPlayer(
            user: e.user,
            statLabel: 'Wickets',
            statValue: '${e.stats.wickets}',
            subtitle:
                '${e.stats.matches} matches • Avg: ${avg.toStringAsFixed(1)}',
          );
        }).toList();

      case 'strikeRate':
        final withRuns = entries
            .where((e) => e.stats.runs > 0 && e.stats.strikeRate > 0)
            .toList();
        final qualified =
            withRuns.where((e) => e.stats.balls >= minQualifiedBalls).toList();
        final pool = qualified.isNotEmpty ? qualified : withRuns;
        pool.sort((a, b) {
          final srCmp = b.stats.strikeRate.compareTo(a.stats.strikeRate);
          if (srCmp != 0) return srCmp;
          return b.stats.runs.compareTo(a.stats.runs);
        });
        return pool.take(limit).map((e) {
          return RankedLeaderboardPlayer(
            user: e.user,
            statLabel: 'SR',
            statValue: e.stats.strikeRate.toStringAsFixed(1),
            subtitle: '${e.stats.matches} matches • ${e.stats.runs} runs',
          );
        }).toList();

      case 'economy':
        final withOvers = entries
            .where((e) =>
                e.stats.ballsBowled > 0 ||
                (e.stats.wickets > 0 && e.stats.economy >= 0))
            .toList();
        final qualified = withOvers
            .where((e) => e.stats.ballsBowled >= minQualifiedBalls)
            .toList();
        final pool = qualified.isNotEmpty ? qualified : withOvers;
        pool.sort((a, b) {
          final ecoCmp = a.stats.economy.compareTo(b.stats.economy);
          if (ecoCmp != 0) return ecoCmp;
          return b.stats.wickets.compareTo(a.stats.wickets);
        });
        return pool.take(limit).map((e) {
          return RankedLeaderboardPlayer(
            user: e.user,
            statLabel: 'Eco',
            statValue: e.stats.economy.toStringAsFixed(2),
            subtitle: '${e.stats.matches} matches • ${e.stats.wickets} wkts',
          );
        }).toList();

      default:
        return const [];
    }
  }
}

class _LeaderboardScreenState extends State<LeaderboardScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  late Future<List<UserModel>> _playersFuture;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _playersFuture = _fetchPlayers();
  }

  Future<List<UserModel>> _fetchPlayers() async {
    if (widget.playersLoader != null) {
      return widget.playersLoader!();
    }
    return FirebaseDataService.instance.getGlobalLeaderboardUsers();
  }

  Future<void> _refreshPlayers() async {
    final future = _fetchPlayers();
    setState(() {
      _playersFuture = future;
    });
    await future.catchError((_) => <UserModel>[]);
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
      appBar: AppBar(
        title: const Text('Leaderboard'),
        backgroundColor: AppTheme.primaryOrange,
        foregroundColor: Colors.white,
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: Colors.white,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          isScrollable: true,
          tabs: const [
            Tab(text: 'Most Runs'),
            Tab(text: 'Most Wickets'),
            Tab(text: 'Best SR'),
            Tab(text: 'Best Eco'),
          ],
        ),
      ),
      body: FutureBuilder<List<UserModel>>(
        future: _playersFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(color: AppTheme.primaryOrange),
            );
          }

          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: EdgeInsets.all(24.w),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.cloud_off_rounded,
                      size: 48.sp,
                      color: ThemeHelper.of(context).textSecondary,
                    ),
                    SizedBox(height: 12.h),
                    Text(
                      'Could not load leaderboard',
                      style: TextStyle(
                        fontSize: 16.sp,
                        fontWeight: FontWeight.bold,
                        color: ThemeHelper.of(context).textPrimary,
                      ),
                    ),
                    SizedBox(height: 12.h),
                    ElevatedButton(
                      onPressed: _refreshPlayers,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primaryOrange,
                        foregroundColor: Colors.white,
                      ),
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            );
          }

          final players = snapshot.data ?? const <UserModel>[];

          return TabBarView(
            controller: _tabController,
            children: [
              _buildLeaderboardList(players, 'runs'),
              _buildLeaderboardList(players, 'wickets'),
              _buildLeaderboardList(players, 'strikeRate'),
              _buildLeaderboardList(players, 'economy'),
            ],
          );
        },
      ),
    );
  }

  Widget _buildLeaderboardList(List<UserModel> players, String type) {
    final ranked = LeaderboardScreen.rankPlayers(players, type);

    if (ranked.isEmpty) {
      return RefreshIndicator(
        color: AppTheme.primaryOrange,
        onRefresh: _refreshPlayers,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            SizedBox(height: 120.h),
            Icon(
              Icons.emoji_events_outlined,
              size: 56.sp,
              color: ThemeHelper.of(context).textSecondary,
            ),
            SizedBox(height: 12.h),
            Text(
              'No rankings yet',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16.sp,
                fontWeight: FontWeight.bold,
                color: ThemeHelper.of(context).textPrimary,
              ),
            ),
            SizedBox(height: 6.h),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 32.w),
              child: Text(
                'Complete matches to appear on the ScorePartner leaderboard.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13.sp,
                  color: ThemeHelper.of(context).textSecondary,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      color: AppTheme.primaryOrange,
      onRefresh: _refreshPlayers,
      child: ListView.builder(
        padding: EdgeInsets.all(16.w),
        itemCount: ranked.length,
        itemBuilder: (context, index) {
          return _buildPlayerCard(ranked[index], index + 1);
        },
      ),
    );
  }

  Widget _buildPlayerCard(RankedLeaderboardPlayer entry, int rank) {
    final th = ThemeHelper.of(context);
    Color rankColor;
    if (rank == 1) {
      rankColor = Colors.amber;
    } else if (rank == 2) {
      rankColor = const Color(0xFF94A3B8);
    } else if (rank == 3) {
      rankColor = Colors.brown[300]!;
    } else {
      rankColor = th.dividerColor;
    }

    return Card(
      margin: EdgeInsets.only(bottom: 8.h),
      elevation: rank <= 3 ? 4 : 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12.r),
        side: rank <= 3
            ? BorderSide(color: rankColor, width: 2)
            : BorderSide.none,
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12.r),
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => PlayerProfileScreen(player: entry.user),
            ),
          );
        },
        child: Padding(
          padding: EdgeInsets.all(12.w),
          child: Row(
            children: [
              // Rank Badge
              Container(
                width: 40.w,
                height: 40.h,
                decoration: BoxDecoration(
                  color: rankColor,
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: rank <= 3
                      ? Icon(
                          Icons.emoji_events,
                          color: Colors.white,
                          size: 20.sp,
                        )
                      : Text(
                          '$rank',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14.sp,
                            color: th.textPrimary,
                          ),
                        ),
                ),
              ),
              SizedBox(width: 12.w),

              // Player Info
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.user.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16.sp,
                        color: th.textPrimary,
                      ),
                    ),
                    SizedBox(height: 2.h),
                    Text(
                      entry.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.sp,
                        color: th.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),

              // Stat Value
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    entry.statValue,
                    style: TextStyle(
                      fontSize: 22.sp,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.primaryOrange,
                    ),
                  ),
                  Text(
                    entry.statLabel,
                    style: TextStyle(
                      fontSize: 11.sp,
                      color: th.textSecondary,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
