import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:provider/provider.dart';
import 'package:scorepatner/core/theme/app_theme.dart';
import 'package:scorepatner/core/utils/image_utils.dart';
import 'package:scorepatner/core/utils/location_hierarchy.dart';
import 'package:scorepatner/data/models/user_model.dart';
import 'package:scorepatner/data/services/firebase_data_service.dart';
import 'package:scorepatner/presentation/providers/auth_provider.dart';
import 'package:scorepatner/presentation/screens/profile/player_profile_screen.dart';

/// Location tier arrangement for leaderboard rankings, ordered local -> global.
enum LeaderboardScope {
  district('District', Icons.location_city_rounded),
  state('State', Icons.map_rounded),
  country('Country', Icons.public_rounded),
  global('Global', Icons.emoji_events_rounded);

  final String label;
  final IconData icon;
  const LeaderboardScope(this.label, this.icon);
}

class RegionBucket {
  final String name;
  final int playerCount;
  final bool isUserRegion;

  const RegionBucket({
    required this.name,
    required this.playerCount,
    this.isUserRegion = false,
  });
}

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

/// Player Leaderboard Screen - Arranged by District, State, Country, and Global
/// across Runs, Wickets, Strike Rate, and Economy categories.
class LeaderboardScreen extends StatefulWidget {
  final Future<List<UserModel>> Function()? playersLoader;
  final LeaderboardScope initialScope;
  final String? initialRegion;
  final UserModel? currentUser;

  const LeaderboardScreen({
    super.key,
    this.playersLoader,
    this.initialScope = LeaderboardScope.global,
    this.initialRegion,
    this.currentUser,
  });

  @override
  State<LeaderboardScreen> createState() => _LeaderboardScreenState();

  /// Minimum balls faced/bowled to qualify when at least one player meets it.
  static const int minQualifiedBalls = 12;

  /// Extracts region value from [user] for a given [scope].
  static String regionForUser(UserModel user, LeaderboardScope scope) {
    final loc = user.resolvedLocation;
    switch (scope) {
      case LeaderboardScope.district:
        return loc.district;
      case LeaderboardScope.state:
        return loc.state;
      case LeaderboardScope.country:
        return loc.country;
      case LeaderboardScope.global:
        return '';
    }
  }

  /// Filters [users] to [scope] and optional specific [region].
  static List<UserModel> filterByScope(
    List<UserModel> users, {
    LeaderboardScope scope = LeaderboardScope.global,
    String? region,
  }) {
    if (scope == LeaderboardScope.global) return users;
    final cleanTarget = (region ?? '').trim();

    return users.where((u) {
      final value = regionForUser(u, scope);
      if (value.isEmpty) return false;
      if (cleanTarget.isEmpty) return true;
      return LocationHierarchy.matchesRegion(value, cleanTarget);
    }).toList();
  }

  /// Collects sorted region buckets present among [users] for [scope].
  static List<RegionBucket> extractRegions(
    List<UserModel> users,
    LeaderboardScope scope, {
    String? preferredRegion,
  }) {
    if (scope == LeaderboardScope.global) return const [];

    final Map<String, ({String display, int count})> counts = {};
    for (final user in users) {
      if (user.name.trim().isEmpty) continue;
      final s = user.combinedStats;
      if (s.matches == 0 &&
          s.runs == 0 &&
          s.wickets == 0 &&
          s.balls == 0 &&
          s.ballsBowled == 0) {
        continue;
      }
      final value = regionForUser(user, scope).trim();
      if (value.isEmpty) continue;
      final key = value.toLowerCase();
      final existing = counts[key];
      if (existing == null) {
        counts[key] = (display: value, count: 1);
      } else {
        counts[key] = (display: existing.display, count: existing.count + 1);
      }
    }

    final prefKey = (preferredRegion ?? '').trim().toLowerCase();
    final buckets = counts.entries.map((entry) {
      final isUser = prefKey.isNotEmpty && entry.key == prefKey;
      return RegionBucket(
        name: entry.value.display,
        playerCount: entry.value.count,
        isUserRegion: isUser,
      );
    }).toList();

    buckets.sort((a, b) {
      if (a.isUserRegion != b.isUserRegion) {
        return a.isUserRegion ? -1 : 1;
      }
      final countCmp = b.playerCount.compareTo(a.playerCount);
      if (countCmp != 0) return countCmp;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });

    return buckets;
  }

  /// Ranks [users] for [type] (`runs`, `wickets`, `strikeRate`, `economy`)
  /// optionally filtered by [scope] and [region].
  static List<RankedLeaderboardPlayer> rankPlayers(
    List<UserModel> users,
    String type, {
    int limit = 25,
    LeaderboardScope scope = LeaderboardScope.global,
    String? region,
  }) {
    final scopedUsers = filterByScope(users, scope: scope, region: region);
    final entries = scopedUsers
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
  static const List<({String type, String label})> _statCategories = [
    (type: 'runs', label: 'Most Runs'),
    (type: 'wickets', label: 'Most Wickets'),
    (type: 'strikeRate', label: 'Best SR'),
    (type: 'economy', label: 'Best Eco'),
  ];

  late TabController _tabController;
  late Future<List<UserModel>> _playersFuture;
  late LeaderboardScope _selectedScope;
  final Map<LeaderboardScope, String?> _selectedRegions = {};

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _statCategories.length, vsync: this);
    _selectedScope = widget.initialScope;
    if (widget.initialScope != LeaderboardScope.global &&
        widget.initialRegion != null &&
        widget.initialRegion!.trim().isNotEmpty) {
      _selectedRegions[widget.initialScope] = widget.initialRegion!.trim();
    }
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

  UserModel? _readCurrentUserSafely() {
    if (widget.currentUser != null) return widget.currentUser;
    try {
      return Provider.of<AuthProvider>(context, listen: false).user;
    } catch (_) {
      return null;
    }
  }

  String _preferredRegionForUser(UserModel? user, LeaderboardScope scope) {
    if (user == null) return '';
    return LeaderboardScreen.regionForUser(user, scope);
  }

  /// Resolves the active region string for [scope] using explicit user choice,
  /// signed-in user's area, or the top populated bucket.
  String? _resolveActiveRegion(
    List<RegionBucket> buckets,
    LeaderboardScope scope,
    UserModel? currentUser,
  ) {
    if (scope == LeaderboardScope.global) return null;
    final explicit = _selectedRegions[scope];
    if (explicit != null) {
      // Empty string means "All" within this tier; non-empty is a specific region.
      if (explicit.isEmpty) return '';
      final stillValid = buckets.any(
        (b) => LocationHierarchy.matchesRegion(b.name, explicit),
      );
      if (stillValid || buckets.isEmpty) return explicit;
    }

    final userRegion = _preferredRegionForUser(currentUser, scope);
    if (userRegion.isNotEmpty) {
      final userMatch = buckets.where(
        (b) => LocationHierarchy.matchesRegion(b.name, userRegion),
      );
      if (userMatch.isNotEmpty) return userMatch.first.name;
    }

    return buckets.isNotEmpty ? buckets.first.name : '';
  }

  void _selectScope(LeaderboardScope scope) {
    if (_selectedScope == scope) return;
    setState(() {
      _selectedScope = scope;
    });
  }

  void _selectRegion(LeaderboardScope scope, String? region) {
    setState(() {
      _selectedRegions[scope] = region ?? '';
    });
  }

  @override
  Widget build(BuildContext context) {
    final th = ThemeHelper.of(context);
    final currentUser = _readCurrentUserSafely();

    return Scaffold(
      backgroundColor: th.scaffoldBg,
      appBar: AppBar(
        elevation: 0,
        backgroundColor: th.isDark ? AppTheme.darkAppBar : AppTheme.primaryOrange,
        foregroundColor: Colors.white,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Leaderboard',
              style: TextStyle(
                fontSize: 18.sp,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
            Text(
              _headerSubtitle(currentUser),
              style: TextStyle(
                fontSize: 11.sp,
                fontWeight: FontWeight.w500,
                color: Colors.white.withValues(alpha: 0.85),
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh rankings',
            onPressed: _refreshPlayers,
            icon: const Icon(Icons.refresh_rounded, color: Colors.white),
          ),
        ],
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
            return _buildErrorState(th);
          }

          final players = snapshot.data ?? const <UserModel>[];
          final prefRegion = _preferredRegionForUser(currentUser, _selectedScope);
          final buckets = LeaderboardScreen.extractRegions(
            players,
            _selectedScope,
            preferredRegion: prefRegion,
          );
          final activeRegion = _resolveActiveRegion(
            buckets,
            _selectedScope,
            currentUser,
          );

          return Column(
            children: [
              _buildControlPanel(
                th: th,
                buckets: buckets,
                activeRegion: activeRegion,
              ),
              Expanded(
                child: TabBarView(
                  controller: _tabController,
                  children: _statCategories.map((cat) {
                    return _buildLeaderboardTab(
                      th: th,
                      players: players,
                      type: cat.type,
                      buckets: buckets,
                      activeRegion: activeRegion,
                      currentUser: currentUser,
                    );
                  }).toList(),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  String _headerSubtitle(UserModel? currentUser) {
    final activeExplicit = _selectedRegions[_selectedScope];
    if (_selectedScope == LeaderboardScope.global) {
      return 'Global Rankings • District → State → Country';
    }
    if (activeExplicit != null && activeExplicit.isNotEmpty) {
      return '${_selectedScope.label} • $activeExplicit';
    }
    final userRegion = _preferredRegionForUser(currentUser, _selectedScope);
    if (userRegion.isNotEmpty) {
      return '${_selectedScope.label} • $userRegion';
    }
    return '${_selectedScope.label} Rankings';
  }

  Widget _buildControlPanel({
    required ThemeHelper th,
    required List<RegionBucket> buckets,
    required String? activeRegion,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: th.cardBg,
        border: Border(
          bottom: BorderSide(color: th.borderColor, width: 1),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(12.w, 10.h, 12.w, 6.h),
            child: _buildScopeSegmentedBar(th),
          ),
          if (_selectedScope != LeaderboardScope.global)
            _buildRegionFilterStrip(
              th: th,
              buckets: buckets,
              activeRegion: activeRegion ?? '',
            ),
          TabBar(
            controller: _tabController,
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            indicatorColor: AppTheme.primaryOrange,
            indicatorWeight: 3,
            labelColor: AppTheme.primaryOrange,
            unselectedLabelColor: th.textSecondary,
            dividerColor: Colors.transparent,
            labelStyle: TextStyle(
              fontSize: 13.sp,
              fontWeight: FontWeight.w700,
            ),
            unselectedLabelStyle: TextStyle(
              fontSize: 13.sp,
              fontWeight: FontWeight.w500,
            ),
            tabs: _statCategories
                .map((cat) => Tab(text: cat.label))
                .toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildScopeSegmentedBar(ThemeHelper th) {
    return Container(
      padding: EdgeInsets.all(4.w),
      decoration: BoxDecoration(
        color: th.containerColor,
        borderRadius: BorderRadius.circular(14.r),
        border: Border.all(color: th.borderColor),
      ),
      child: Row(
        children: LeaderboardScope.values.map((scope) {
          final isSelected = _selectedScope == scope;
          return Expanded(
            child: GestureDetector(
              key: ValueKey('scope_${scope.name}'),
              onTap: () => _selectScope(scope),
              behavior: HitTestBehavior.opaque,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: EdgeInsets.symmetric(vertical: 8.h, horizontal: 6.w),
                decoration: BoxDecoration(
                  gradient: isSelected
                      ? const LinearGradient(
                          colors: [AppTheme.primaryOrange, Color(0xFFFF6B2B)],
                        )
                      : null,
                  borderRadius: BorderRadius.circular(10.r),
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        scope.icon,
                        size: 14.sp,
                        color: isSelected ? Colors.white : th.textSecondary,
                      ),
                      SizedBox(width: 4.w),
                      Text(
                        scope.label,
                        style: TextStyle(
                          fontSize: 12.sp,
                          fontWeight:
                              isSelected ? FontWeight.w700 : FontWeight.w600,
                          color: isSelected ? Colors.white : th.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildRegionFilterStrip({
    required ThemeHelper th,
    required List<RegionBucket> buckets,
    required String activeRegion,
  }) {
    if (buckets.isEmpty) {
      return Padding(
        padding: EdgeInsets.fromLTRB(12.w, 2.h, 12.w, 6.h),
        child: Row(
          children: [
            Icon(Icons.info_outline_rounded, size: 14.sp, color: th.textSecondary),
            SizedBox(width: 6.w),
            Expanded(
              child: Text(
                'No players have a ${_selectedScope.label.toLowerCase()} set yet.',
                style: TextStyle(fontSize: 12.sp, color: th.textSecondary),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      );
    }

    return SizedBox(
      height: 38.h,
      child: Row(
        children: [
          Expanded(
            child: ListView(
              key: const ValueKey('region_chips_list'),
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.fromLTRB(12.w, 3.h, 6.w, 3.h),
              children: [
                _RegionChip(
                  th: th,
                  label: 'All ${_selectedScope.label}s',
                  selected: activeRegion.isEmpty,
                  onTap: () => _selectRegion(_selectedScope, ''),
                ),
                ...buckets.map((bucket) {
                  final isSelected = activeRegion.isNotEmpty &&
                      LocationHierarchy.matchesRegion(bucket.name, activeRegion);
                  return Padding(
                    padding: EdgeInsets.only(left: 6.w),
                    child: _RegionChip(
                      th: th,
                      label: '${bucket.name} (${bucket.playerCount})',
                      icon: bucket.isUserRegion
                          ? Icons.my_location_rounded
                          : null,
                      selected: isSelected,
                      onTap: () => _selectRegion(_selectedScope, bucket.name),
                    ),
                  );
                }),
              ],
            ),
          ),
          if (buckets.length > 2)
            Padding(
              padding: EdgeInsets.only(right: 8.w),
              child: IconButton(
                tooltip: 'Browse ${_selectedScope.label.toLowerCase()}s',
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: BoxConstraints(minWidth: 34.w, minHeight: 34.h),
                onPressed: () => _showRegionPickerSheet(buckets, activeRegion),
                icon: Icon(
                  Icons.tune_rounded,
                  size: 18.sp,
                  color: AppTheme.primaryOrange,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _showRegionPickerSheet(
    List<RegionBucket> buckets,
    String activeRegion,
  ) async {
    final th = ThemeHelper.of(context);
    var query = '';

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: th.sheetBg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20.r)),
      ),
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final filtered = query.trim().isEmpty
                ? buckets
                : buckets
                    .where((b) => b.name
                        .toLowerCase()
                        .contains(query.trim().toLowerCase()))
                    .toList();

            return SafeArea(
              child: SizedBox(
                height: MediaQuery.of(ctx).size.height * 0.62,
                child: Column(
                  children: [
                    Padding(
                      padding: EdgeInsets.fromLTRB(16.w, 14.h, 16.w, 10.h),
                      child: Row(
                        children: [
                          Icon(_selectedScope.icon,
                              color: AppTheme.primaryOrange, size: 20.sp),
                          SizedBox(width: 8.w),
                          Expanded(
                            child: Text(
                              'Select ${_selectedScope.label}',
                              style: TextStyle(
                                fontSize: 16.sp,
                                fontWeight: FontWeight.w800,
                                color: th.textPrimary,
                              ),
                            ),
                          ),
                          IconButton(
                            onPressed: () => Navigator.pop(sheetCtx),
                            icon: Icon(Icons.close, color: th.textSecondary),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: 16.w),
                      child: TextField(
                        onChanged: (v) => setSheetState(() => query = v),
                        decoration: InputDecoration(
                          hintText:
                              'Search ${_selectedScope.label.toLowerCase()}...',
                          prefixIcon: const Icon(Icons.search_rounded),
                          isDense: true,
                        ),
                      ),
                    ),
                    SizedBox(height: 8.h),
                    Expanded(
                      child: ListView.builder(
                        itemCount: filtered.length + 1,
                        itemBuilder: (_, idx) {
                          if (idx == 0) {
                            final isAll = activeRegion.isEmpty;
                            return ListTile(
                              leading: Icon(
                                Icons.public_rounded,
                                color: isAll
                                    ? AppTheme.primaryOrange
                                    : th.textSecondary,
                              ),
                              title: Text(
                                'All ${_selectedScope.label}s',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: th.textPrimary,
                                ),
                              ),
                              trailing: isAll
                                  ? const Icon(Icons.check_circle,
                                      color: AppTheme.primaryOrange)
                                  : null,
                              onTap: () {
                                _selectRegion(_selectedScope, '');
                                Navigator.pop(sheetCtx);
                              },
                            );
                          }
                          final b = filtered[idx - 1];
                          final isSelected = activeRegion.isNotEmpty &&
                              LocationHierarchy.matchesRegion(
                                  b.name, activeRegion);
                          return ListTile(
                            leading: Icon(
                              b.isUserRegion
                                  ? Icons.my_location_rounded
                                  : Icons.location_on_outlined,
                              color: isSelected
                                  ? AppTheme.primaryOrange
                                  : th.textSecondary,
                            ),
                            title: Text(
                              b.name,
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                color: th.textPrimary,
                              ),
                            ),
                            subtitle: Text(
                              '${b.playerCount} ${b.playerCount == 1 ? 'player' : 'players'}${b.isUserRegion ? ' • Your ${_selectedScope.label.toLowerCase()}' : ''}',
                              style: TextStyle(
                                  fontSize: 12.sp, color: th.textSecondary),
                            ),
                            trailing: isSelected
                                ? const Icon(Icons.check_circle,
                                    color: AppTheme.primaryOrange)
                                : null,
                            onTap: () {
                              _selectRegion(_selectedScope, b.name);
                              Navigator.pop(sheetCtx);
                            },
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildErrorState(ThemeHelper th) {
    return Center(
      child: Padding(
        padding: EdgeInsets.all(24.w),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.cloud_off_rounded,
              size: 48.sp,
              color: th.textSecondary,
            ),
            SizedBox(height: 12.h),
            Text(
              'Could not load leaderboard',
              style: TextStyle(
                fontSize: 16.sp,
                fontWeight: FontWeight.bold,
                color: th.textPrimary,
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

  Widget _buildLeaderboardTab({
    required ThemeHelper th,
    required List<UserModel> players,
    required String type,
    required List<RegionBucket> buckets,
    required String? activeRegion,
    required UserModel? currentUser,
  }) {
    final ranked = LeaderboardScreen.rankPlayers(
      players,
      type,
      scope: _selectedScope,
      region: activeRegion,
    );

    if (ranked.isEmpty) {
      return _buildEmptyState(th, activeRegion: activeRegion);
    }

    final myIdx = currentUser == null
        ? -1
        : ranked.indexWhere((e) => e.user.uid == currentUser.uid);
    final podiumEntries = ranked.take(3).toList();
    final remainingEntries = ranked.length > 3 ? ranked.sublist(3) : const <RankedLeaderboardPlayer>[];

    return RefreshIndicator(
      color: AppTheme.primaryOrange,
      onRefresh: _refreshPlayers,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(14.w, 12.h, 14.w, 24.h),
        children: [
          if (myIdx >= 0) ...[
            _buildMyStandingBanner(
              th: th,
              rank: myIdx + 1,
              entry: ranked[myIdx],
              scopeLabel: (activeRegion != null && activeRegion.isNotEmpty)
                  ? activeRegion
                  : _selectedScope.label,
            ),
            SizedBox(height: 12.h),
          ],
          _buildPodiumSection(
            th: th,
            podium: podiumEntries,
            currentUid: currentUser?.uid,
          ),
          if (remainingEntries.isNotEmpty) ...[
            SizedBox(height: 14.h),
            Padding(
              padding: EdgeInsets.only(left: 4.w, bottom: 8.h),
              child: Text(
                'Top Contenders',
                style: TextStyle(
                  fontSize: 13.sp,
                  fontWeight: FontWeight.w700,
                  color: th.textSecondary,
                  letterSpacing: 0.3,
                ),
              ),
            ),
            ...List.generate(
              remainingEntries.length,
              (i) => _buildPlayerCard(
                th: th,
                entry: remainingEntries[i],
                rank: i + 4,
                isCurrentUser: currentUser != null &&
                    remainingEntries[i].user.uid == currentUser.uid,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildEmptyState(ThemeHelper th, {String? activeRegion}) {
    final isScoped = _selectedScope != LeaderboardScope.global;
    final regionText =
        (activeRegion != null && activeRegion.isNotEmpty) ? activeRegion : null;
    final emptyMessage = isScoped
        ? (regionText != null
            ? 'No qualified players found in $regionText yet.'
            : 'No players have ${_selectedScope.label.toLowerCase()} stats yet.')
        : 'Complete matches to appear on the ScorePartner leaderboard.';

    return RefreshIndicator(
      color: AppTheme.primaryOrange,
      onRefresh: _refreshPlayers,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          SizedBox(height: 90.h),
          Icon(
            Icons.emoji_events_outlined,
            size: 56.sp,
            color: th.textSecondary,
          ),
          SizedBox(height: 12.h),
          Text(
            'No rankings yet',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 16.sp,
              fontWeight: FontWeight.bold,
              color: th.textPrimary,
            ),
          ),
          SizedBox(height: 6.h),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 32.w),
            child: Text(
              emptyMessage,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13.sp,
                color: th.textSecondary,
              ),
            ),
          ),
          if (isScoped) ...[
            SizedBox(height: 16.h),
            Center(
              child: OutlinedButton.icon(
                onPressed: () => _selectScope(LeaderboardScope.global),
                icon: const Icon(Icons.public_rounded, size: 18),
                label: const Text('View Global Leaderboard'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppTheme.primaryOrange,
                  side: const BorderSide(color: AppTheme.primaryOrange),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMyStandingBanner({
    required ThemeHelper th,
    required int rank,
    required RankedLeaderboardPlayer entry,
    required String scopeLabel,
  }) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 10.h),
      decoration: BoxDecoration(
        color: AppTheme.primaryOrange.withValues(alpha: th.isDark ? 0.16 : 0.1),
        borderRadius: BorderRadius.circular(12.r),
        border: Border.all(
          color: AppTheme.primaryOrange.withValues(alpha: 0.45),
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 4.h),
            decoration: BoxDecoration(
              color: AppTheme.primaryOrange,
              borderRadius: BorderRadius.circular(8.r),
            ),
            child: Text(
              '#$rank',
              style: TextStyle(
                fontSize: 12.sp,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
          ),
          SizedBox(width: 10.w),
          Expanded(
            child: Text(
              'Your standing in $scopeLabel',
              style: TextStyle(
                fontSize: 12.sp,
                fontWeight: FontWeight.w600,
                color: th.textPrimary,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Text(
            '${entry.statValue} ${entry.statLabel}',
            style: TextStyle(
              fontSize: 13.sp,
              fontWeight: FontWeight.w800,
              color: AppTheme.primaryOrange,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPodiumSection({
    required ThemeHelper th,
    required List<RankedLeaderboardPlayer> podium,
    required String? currentUid,
  }) {
    final gradientColors = th.isDark
        ? [const Color(0xFF231710), const Color(0xFF171717)]
        : [const Color(0xFFFFF4EC), const Color(0xFFFFFFFF)];

    return Container(
      padding: EdgeInsets.fromLTRB(10.w, 14.h, 10.w, 14.h),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: gradientColors,
        ),
        borderRadius: BorderRadius.circular(18.r),
        border: Border.all(
          color: AppTheme.primaryOrange.withValues(alpha: th.isDark ? 0.35 : 0.25),
        ),
      ),
      child: podium.length == 1
          ? Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Expanded(
                  child: _buildPodiumSlot(
                    th: th,
                    entry: podium[0],
                    rank: 1,
                    isHighlighted: currentUid != null &&
                        podium[0].user.uid == currentUid,
                  ),
                ),
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                // #2 Left
                Expanded(
                  flex: 10,
                  child: _buildPodiumSlot(
                    th: th,
                    entry: podium[1],
                    rank: 2,
                    isHighlighted: currentUid != null &&
                        podium[1].user.uid == currentUid,
                  ),
                ),
                SizedBox(width: 6.w),
                // #1 Center (elevated)
                Expanded(
                  flex: 12,
                  child: _buildPodiumSlot(
                    th: th,
                    entry: podium[0],
                    rank: 1,
                    isHighlighted: currentUid != null &&
                        podium[0].user.uid == currentUid,
                  ),
                ),
                if (podium.length >= 3) ...[
                  SizedBox(width: 6.w),
                  // #3 Right
                  Expanded(
                    flex: 10,
                    child: _buildPodiumSlot(
                      th: th,
                      entry: podium[2],
                      rank: 3,
                      isHighlighted: currentUid != null &&
                          podium[2].user.uid == currentUid,
                    ),
                  ),
                ],
              ],
            ),
    );
  }

  Widget _buildPodiumSlot({
    required ThemeHelper th,
    required RankedLeaderboardPlayer entry,
    required int rank,
    required bool isHighlighted,
  }) {
    final badgeColor = _rankColor(rank);
    final isFirst = rank == 1;
    final avatarSize = isFirst ? 60.w : 48.w;
    final locLabel = entry.user.resolvedLocation.shortLabel;

    return InkWell(
      borderRadius: BorderRadius.circular(14.r),
      onTap: () => _openProfile(entry.user),
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: 6.w,
          vertical: isFirst ? 12.h : 8.h,
        ),
        decoration: BoxDecoration(
          color: th.cardBg.withValues(alpha: th.isDark ? 0.88 : 0.92),
          borderRadius: BorderRadius.circular(14.r),
          border: Border.all(
            color: isHighlighted
                ? AppTheme.primaryOrange
                : badgeColor.withValues(alpha: isFirst ? 0.8 : 0.55),
            width: isFirst ? 1.8 : 1.2,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.emoji_events, color: badgeColor, size: isFirst ? 18.sp : 15.sp),
                SizedBox(width: 3.w),
                Text(
                  '#$rank',
                  style: TextStyle(
                    fontSize: isFirst ? 13.sp : 11.sp,
                    fontWeight: FontWeight.w800,
                    color: badgeColor,
                  ),
                ),
              ],
            ),
            SizedBox(height: 6.h),
            _LeaderboardAvatar(
              name: entry.user.name,
              imageUrl: entry.user.profileImageUrl,
              size: avatarSize,
              borderColor: badgeColor,
            ),
            SizedBox(height: 7.h),
            Text(
              entry.user.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: isFirst ? 13.sp : 12.sp,
                fontWeight: FontWeight.w700,
                color: th.textPrimary,
              ),
            ),
            if (locLabel.isNotEmpty) ...[
              SizedBox(height: 2.h),
              Text(
                locLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 10.sp,
                  color: th.textSecondary,
                ),
              ),
            ],
            SizedBox(height: 6.h),
            Container(
              padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 3.h),
              decoration: BoxDecoration(
                color: AppTheme.primaryOrange.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(20.r),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '${entry.statValue} ${entry.statLabel}',
                  style: TextStyle(
                    fontSize: isFirst ? 12.sp : 11.sp,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.primaryOrange,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPlayerCard({
    required ThemeHelper th,
    required RankedLeaderboardPlayer entry,
    required int rank,
    required bool isCurrentUser,
  }) {
    final locLabel = entry.user.resolvedLocation.shortLabel;

    return Container(
      margin: EdgeInsets.only(bottom: 8.h),
      decoration: BoxDecoration(
        color: th.cardBg,
        borderRadius: BorderRadius.circular(14.r),
        border: Border.all(
          color: isCurrentUser ? AppTheme.primaryOrange : th.borderColor,
          width: isCurrentUser ? 1.5 : 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14.r),
        onTap: () => _openProfile(entry.user),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 10.h),
          child: Row(
            children: [
              // Numeric rank badge (#4+)
              Container(
                width: 32.w,
                height: 32.w,
                decoration: BoxDecoration(
                  color: th.containerColor,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Text(
                  '$rank',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 13.sp,
                    color: th.textPrimary,
                  ),
                ),
              ),
              SizedBox(width: 10.w),
              _LeaderboardAvatar(
                name: entry.user.name,
                imageUrl: entry.user.profileImageUrl,
                size: 40.w,
                borderColor: th.borderColor,
              ),
              SizedBox(width: 10.w),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            entry.user.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14.sp,
                              color: th.textPrimary,
                            ),
                          ),
                        ),
                        if (isCurrentUser) ...[
                          SizedBox(width: 6.w),
                          Container(
                            padding: EdgeInsets.symmetric(
                                horizontal: 5.w, vertical: 1.h),
                            decoration: BoxDecoration(
                              color: AppTheme.primaryOrange,
                              borderRadius: BorderRadius.circular(4.r),
                            ),
                            child: Text(
                              'YOU',
                              style: TextStyle(
                                fontSize: 9.sp,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    SizedBox(height: 2.h),
                    Text(
                      entry.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.sp,
                        color: th.textSecondary,
                      ),
                    ),
                    if (locLabel.isNotEmpty) ...[
                      SizedBox(height: 2.h),
                      Row(
                        children: [
                          Icon(
                            Icons.location_on_rounded,
                            size: 11.sp,
                            color: AppTheme.primaryOrange,
                          ),
                          SizedBox(width: 3.w),
                          Expanded(
                            child: Text(
                              locLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.sp,
                                fontWeight: FontWeight.w500,
                                color: th.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              SizedBox(width: 8.w),
              Container(
                padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 6.h),
                decoration: BoxDecoration(
                  color: AppTheme.primaryOrange
                      .withValues(alpha: th.isDark ? 0.16 : 0.1),
                  borderRadius: BorderRadius.circular(10.r),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      entry.statValue,
                      style: TextStyle(
                        fontSize: 17.sp,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.primaryOrange,
                      ),
                    ),
                    Text(
                      entry.statLabel,
                      style: TextStyle(
                        fontSize: 10.sp,
                        fontWeight: FontWeight.w600,
                        color: th.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openProfile(UserModel user) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PlayerProfileScreen(player: user),
      ),
    );
  }

  Color _rankColor(int rank) {
    switch (rank) {
      case 1:
        return const Color(0xFFF59E0B);
      case 2:
        return const Color(0xFF94A3B8);
      case 3:
        return const Color(0xFFCD7F32);
      default:
        return AppTheme.primaryOrange;
    }
  }
}

class _RegionChip extends StatelessWidget {
  final ThemeHelper th;
  final String label;
  final IconData? icon;
  final bool selected;
  final VoidCallback onTap;

  const _RegionChip({
    required this.th,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 5.h),
        decoration: BoxDecoration(
          color: selected
              ? AppTheme.primaryOrange.withValues(alpha: th.isDark ? 0.24 : 0.14)
              : th.containerColor,
          borderRadius: BorderRadius.circular(20.r),
          border: Border.all(
            color: selected ? AppTheme.primaryOrange : th.borderColor,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(
                icon,
                size: 13.sp,
                color: selected ? AppTheme.primaryOrange : th.textSecondary,
              ),
              SizedBox(width: 4.w),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 11.sp,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? AppTheme.primaryOrange : th.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LeaderboardAvatar extends StatelessWidget {
  final String name;
  final String imageUrl;
  final double size;
  final Color borderColor;

  const _LeaderboardAvatar({
    required this.name,
    required this.imageUrl,
    required this.size,
    required this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    final trimmedUrl = imageUrl.trim();
    final initials = _initialsFor(name);

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: borderColor, width: 2),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppTheme.primaryOrange, Color(0xFFD97706)],
        ),
      ),
      child: ClipOval(
        child: trimmedUrl.isEmpty
            ? Center(
                child: Text(
                  initials,
                  style: TextStyle(
                    fontSize: size * 0.36,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              )
            : ImageUtils.buildProfileImage(
                trimmedUrl,
                size,
                fallbackColor: Colors.white,
              ),
      ),
    );
  }

  static String _initialsFor(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }
}
