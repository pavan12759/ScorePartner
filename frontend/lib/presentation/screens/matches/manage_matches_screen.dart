import 'dart:async' show unawaited;
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:scorepatner/data/models/match_model.dart';
import 'package:scorepatner/data/models/team_model.dart';
import 'package:scorepatner/data/services/api_service.dart';
import 'package:scorepatner/data/services/firebase_data_service.dart';
import 'package:scorepatner/data/services/test_match_engine.dart';
import 'package:scorepatner/core/constants/app_constants.dart';
import 'package:scorepatner/core/theme/app_theme.dart';
import 'package:scorepatner/presentation/screens/matches/create_match_screen.dart';
import 'package:scorepatner/presentation/screens/matches/live_scoring_screen.dart';
import 'package:scorepatner/presentation/screens/matches/match_detail_screen.dart';
import 'package:share_plus/share_plus.dart';
import 'package:scorepatner/presentation/widgets/state/scorepartner_skeleton.dart';
import 'package:scorepatner/presentation/widgets/state/scorepartner_empty_state.dart';
import 'package:scorepatner/presentation/widgets/team_logo_widget.dart';

class ManageMatchesScreen extends StatefulWidget {
  const ManageMatchesScreen({super.key});

  @override
  State<ManageMatchesScreen> createState() => _ManageMatchesScreenState();
}

class _ManageMatchesScreenState extends State<ManageMatchesScreen> {
  final TextEditingController _searchController = TextEditingController();
  final FirebaseDataService _dataService = FirebaseDataService.instance;
  String _searchQuery = '';
  bool _isLoading = true;
  List<MatchModel> _matches = [];
  final Map<String, Future<TeamModel?>> _teamFutureCache = {};

  Future<TeamModel?> _getTeam(String teamId) {
    if (teamId.isEmpty || teamId == 't1' || teamId == 't2') {
      return Future.value(null);
    }
    return _teamFutureCache.putIfAbsent(teamId, () async {
      try {
        return await _dataService.getTeamById(teamId);
      } catch (_) {
        _teamFutureCache.remove(teamId);
        return null;
      }
    });
  }

  @override
  void initState() {
    super.initState();
    unawaited(ApiService.instance.warmUp());
    _fetchMatches();
  }

  Future<void> _fetchMatches() async {
    final userId = FirebaseAuth.instance.currentUser?.uid;
    if (userId == null) {
      if (mounted) setState(() => _isLoading = false);
      return;
    }

    final dataService = FirebaseDataService.instance;
    
    // Get created matches ONLY
    final createdMatches = await dataService.getUserMatches(userId);
    
    // Sort created matches by date
    createdMatches.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    
    if (mounted) {
      setState(() {
        _matches = createdMatches;
        _isLoading = false;
      });
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<MatchModel> get _filteredMatches {
    if (_searchQuery.isEmpty) return _matches;
    return _matches.where((m) =>
      m.matchName.toLowerCase().contains(_searchQuery.toLowerCase()) || 
      m.team1Name.toLowerCase().contains(_searchQuery.toLowerCase()) ||
      m.team2Name.toLowerCase().contains(_searchQuery.toLowerCase())
    ).toList();
  }

  @override
  Widget build(BuildContext context) {
    final th = ThemeHelper.of(context);
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: th.scaffoldBg,
        appBar: AppBar(
        title: Text(
          'Manage Matches',
          style: TextStyle(
            color: th.textPrimary,
            fontSize: 24.sp,
            fontWeight: FontWeight.bold,
            letterSpacing: -0.5,
          ),
        ),
        backgroundColor: th.scaffoldBg,
        centerTitle: false,
        elevation: 0,
        iconTheme: IconThemeData(color: th.textPrimary),
        actions: [
          IconButton(
            icon: Icon(Icons.refresh, color: th.textPrimary),
            onPressed: () {
              setState(() => _isLoading = true);
              _fetchMatches();
            },
          ),
        ],
        bottom: PreferredSize(
            preferredSize: Size.fromHeight(110),
            child: Column(
              children: [
                // Search Bar
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 8.h),
                  child: Container(
                    height: 44.h,
                    decoration: BoxDecoration(
                      color: ThemeHelper.of(context).dividerColor,
                      borderRadius: BorderRadius.circular(12.r),
                    ),
                    child: TextField(
                      controller: _searchController,
                      onChanged: (value) => setState(() => _searchQuery = value),
                      decoration: InputDecoration(
                        hintText: 'Search your matches...',
                        hintStyle: TextStyle(color: ThemeHelper.of(context).textSecondary, fontSize: 14.sp),
                        prefixIcon: Icon(Icons.search, color: ThemeHelper.of(context).textSecondary, size: 20.sp),
                        suffixIcon: _searchQuery.isNotEmpty
                          ? IconButton(
                              icon: Icon(Icons.clear, color: ThemeHelper.of(context).textSecondary, size: 18.sp),
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _searchQuery = '');
                              },
                            )
                          : null,
                        border: InputBorder.none,
                        contentPadding: EdgeInsets.symmetric(vertical: 12.h),
                      ),
                    ),
                  ),
                ),
                // Tabs
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 16.0.w, vertical: 8.0.h),
                child: Container(
                  decoration: BoxDecoration(
                    color: ThemeHelper.of(context).dividerColor,
                    borderRadius: BorderRadius.circular(12.r),
                  ),
                  child: TabBar(
                    indicatorSize: TabBarIndicatorSize.tab,
                    dividerColor: Colors.transparent,
                    indicator: BoxDecoration(
                      color: AppTheme.primaryOrange,
                      borderRadius: BorderRadius.circular(12.r),
                    ),
                    labelColor: Colors.white,
                    unselectedLabelColor: ThemeHelper.of(context).textSecondary,
                    labelStyle: TextStyle(fontWeight: FontWeight.w600, fontSize: 14.sp),
                    tabs: const [
                      Tab(text: 'Live'),
                      Tab(text: 'Completed'),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
        body: _isLoading 
          ? ListView.builder(
              padding: EdgeInsets.all(16.w),
              itemCount: 4,
              itemBuilder: (_, __) => Padding(
                padding: EdgeInsets.only(bottom: 12.h),
                child: ScorePartnerSkeleton(
                  width: double.infinity,
                  height: 140.h,
                  borderRadius: 16.r,
                ),
              ),
            )
          : TabBarView(
          children: [
            _buildMatchList('live'),
            _buildMatchList('completed'),
          ],
        ),
        floatingActionButton: FloatingActionButton(
          onPressed: () {
            Navigator.push(
              context, 
              MaterialPageRoute(builder: (context) => const CreateMatchScreen()),
            ).then((_) => _fetchMatches()); // Refresh list on return
          },
          backgroundColor: AppTheme.primaryOrange,
          child: Icon(Icons.add, color: Colors.white),
        ),
      ),
    );
  }

  Widget _buildMatchList(String status) {
    // Filter matches by status
    List<MatchModel> matches;
    
    if (status == 'live') {
      // Live tab: include 'live' and 'ongoing' statuses
      matches = _filteredMatches.where((m) => 
        m.status == 'live' || m.status == 'ongoing'
      ).toList();
    } else if (status == 'scheduled') {
      // Upcoming tab: include 'scheduled', 'upcoming', 'pending' statuses
      matches = _filteredMatches.where((m) => 
        m.status == 'scheduled' || 
        m.status == 'upcoming' || 
        m.status == 'pending' ||
        m.status == 'not_started'
      ).toList();
    } else {
      // Completed tab
      matches = _filteredMatches.where((m) => m.status == status).toList();
    }
    
    if (matches.isEmpty) {
      return _buildEmptyState(status);
    }

    return ListView.builder(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 100),
      itemCount: matches.length,
      itemBuilder: (context, index) => _buildMatchCard(matches[index]),
    );
  }

  Widget _buildEmptyState(String status) {
    IconData icon;
    String title;
    String subtitle;

    switch (status) {
      case 'live':
      case 'ongoing':
        icon = Icons.sports_cricket_outlined;
        title = 'No live matches';
        subtitle = 'Start a match to see it here.';
        break;
      case 'scheduled':
      case 'upcoming':
        icon = Icons.event_outlined;
        title = 'No upcoming matches';
        subtitle = 'Create a match to schedule it.';
        break;
      default:
        icon = Icons.history;
        title = 'No completed matches';
        subtitle = 'Completed matches will appear here.';
    }

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 24.w),
      child: ScorePartnerEmptyState(
        title: title,
        description: subtitle,
        icon: icon,
        primaryButtonText: 'Create Match',
        onPrimaryAction: () {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (context) => const CreateMatchScreen()),
          ).then((_) => _fetchMatches());
        },
      ),
    );
  }


  void _openMatch(MatchModel match) {
    final statusLower = match.status.toLowerCase();
    final isLive = statusLower == 'live' || statusLower == 'ongoing';
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => isLive
            ? LiveScoringScreen(matchId: match.id)
            : MatchDetailScreen(matchId: match.id),
      ),
    ).then((_) => _fetchMatches());
  }

  Future<void> _confirmAndDeleteMatch(MatchModel match) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Delete Match'),
        content: const Text(
          'Are you sure you want to delete this match? Any completed stats for this match will be rolled back. This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogCtx, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Delete', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirm != true || !mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Deleting match & rolling back player stats...'),
        duration: Duration(seconds: 2),
      ),
    );
    final success = await _dataService.deleteMatch(match.id);
    if (!mounted) return;

    if (success) {
      setState(() {
        _matches.removeWhere((m) => m.id == match.id);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('✅ Match deleted & stats rolled back')),
      );
      _fetchMatches();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('❌ Failed to delete match on server. Check internet and try again.'),
        ),
      );
    }
  }

  Widget _buildManageTeamRow(
    ThemeHelper th, {
    required MatchModel match,
    required String teamKey,
    required String teamId,
    required String teamName,
    required TeamScore score,
    required bool isBatting,
    required bool isWinner,
    required bool isUpcoming,
  }) {
    final scoreText = isUpcoming
        ? 'Yet to play'
        : (match.matchFormat == 'Test'
            ? TestMatchEngine.groupedTeamScoreDisplay(match, teamKey)
            : '${score.runs}/${score.wickets} (${score.oversDisplay})');

    return Row(
      children: [
        FutureBuilder<TeamModel?>(
          future: _getTeam(teamId),
          builder: (context, snap) => TeamLogoWidget(
            logoUrl: snap.data?.logoUrl,
            teamName: teamName,
            size: 30.w,
          ),
        ),
        SizedBox(width: 10.w),
        Expanded(
          child: Row(
            children: [
              Flexible(
                child: Text(
                  teamName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14.5.sp,
                    fontWeight: isWinner || isBatting ? FontWeight.w700 : FontWeight.w600,
                    color: th.textPrimary,
                  ),
                ),
              ),
              if (isBatting) ...[
                SizedBox(width: 6.w),
                Container(
                  width: 7.w,
                  height: 7.w,
                  decoration: const BoxDecoration(
                    color: AppTheme.primaryOrange,
                    shape: BoxShape.circle,
                  ),
                ),
              ],
              if (isWinner) ...[
                SizedBox(width: 5.w),
                Icon(Icons.emoji_events_rounded, size: 15.sp, color: const Color(0xFFF59E0B)),
              ],
            ],
          ),
        ),
        SizedBox(width: 8.w),
        ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: match.matchFormat == 'Test' ? 165.w : 125.w,
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: Text(
              scoreText,
              maxLines: 1,
              style: TextStyle(
                fontSize: 13.5.sp,
                fontWeight: isBatting || isWinner ? FontWeight.w800 : FontWeight.w600,
                color: isUpcoming
                    ? th.textSecondary
                    : (isBatting ? AppTheme.primaryOrange : th.textPrimary),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget? _buildResultOrLiveStrip(ThemeHelper th, MatchModel match, bool isLive, bool isCompleted) {
    if (isCompleted) {
      String summary = '';
      if (match.matchFormat == 'Test') {
        summary = TestMatchEngine.formatMatchResult(match);
      } else if (match.result != null) {
        final w = match.result!.winner;
        if (w == 'Match Tied' || w == 'Match Drawn' || w == 'No Result' || w == 'Match Abandoned') {
          summary = w;
        } else if (w.isNotEmpty) {
          summary = match.result!.margin.isNotEmpty ? '$w won by ${match.result!.margin}' : '$w won';
        }
      }
      final mom = (match.result?.manOfMatch ?? '').trim();
      if (summary.isEmpty && mom.isEmpty) return null;

      return Container(
        width: double.infinity,
        padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 7.h),
        decoration: BoxDecoration(
          color: const Color(0xFF2E7D32).withValues(alpha: th.isDark ? 0.18 : 0.08),
          borderRadius: BorderRadius.circular(10.r),
          border: Border.all(color: const Color(0xFF2E7D32).withValues(alpha: 0.22)),
        ),
        child: Row(
          children: [
            Icon(Icons.verified_rounded, size: 14.sp, color: const Color(0xFF2E7D32)),
            SizedBox(width: 6.w),
            Expanded(
              child: Text(
                mom.isNotEmpty && summary.isNotEmpty
                    ? '$summary • MOTM: $mom'
                    : (summary.isNotEmpty ? summary : 'MOTM: $mom'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5.sp,
                  fontWeight: FontWeight.w700,
                  color: th.isDark ? const Color(0xFF81C784) : const Color(0xFF1B5E20),
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (isLive) {
      String liveText;
      if (match.matchFormat == 'Test') {
        liveText = TestMatchEngine.computeSituation(match).headline;
      } else if (match.currentInnings == 2 && match.target != null) {
        final isT1Bat = match.currentBattingTeam == 'team1' ||
            match.currentBattingTeam == match.team1Id ||
            match.currentBattingTeam == match.team1Name;
        final chasing = isT1Bat ? match.team1Score : match.team2Score;
        final chasingName = isT1Bat ? match.team1Name : match.team2Name;
        final needed = (match.target! - chasing.runs).clamp(0, 9999);
        liveText = needed > 0 ? '$chasingName need $needed runs to win' : '$chasingName chasing ${match.target}';
      } else {
        final isT1Bat = match.currentBattingTeam == 'team1' ||
            match.currentBattingTeam == match.team1Id ||
            match.currentBattingTeam == match.team1Name;
        liveText = '${isT1Bat ? match.team1Name : match.team2Name} batting';
      }

      return Container(
        width: double.infinity,
        padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 7.h),
        decoration: BoxDecoration(
          color: AppTheme.primaryOrange.withValues(alpha: th.isDark ? 0.16 : 0.08),
          borderRadius: BorderRadius.circular(10.r),
          border: Border.all(color: AppTheme.primaryOrange.withValues(alpha: 0.25)),
        ),
        child: Row(
          children: [
            Icon(Icons.bolt_rounded, size: 14.sp, color: AppTheme.primaryOrange),
            SizedBox(width: 6.w),
            Expanded(
              child: Text(
                liveText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5.sp,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.primaryOrange,
                ),
              ),
            ),
          ],
        ),
      );
    }
    return null;
  }

  Widget _buildMatchCard(MatchModel match) {
    final th = ThemeHelper.of(context);
    final statusLower = match.status.toLowerCase();
    final isLive = statusLower == 'live' || statusLower == 'ongoing';
    final isUpcoming = statusLower == 'scheduled' || statusLower == 'upcoming' || statusLower == 'pending';
    final isCompleted = !isLive && !isUpcoming;

    final Color statusColor;
    final String statusText;
    if (isLive) {
      statusColor = const Color(0xFFE53935);
      statusText = 'LIVE';
    } else if (isUpcoming) {
      statusColor = const Color(0xFF1E88E5);
      statusText = 'UPCOMING';
    } else {
      statusColor = const Color(0xFF2E7D32);
      statusText = 'COMPLETED';
    }

    final isT1Bat = isLive &&
        (match.currentBattingTeam == 'team1' ||
            match.currentBattingTeam == match.team1Id ||
            match.currentBattingTeam == match.team1Name);
    final isT2Bat = isLive &&
        (match.currentBattingTeam == 'team2' ||
            match.currentBattingTeam == match.team2Id ||
            match.currentBattingTeam == match.team2Name);

    final isT1Winner = isCompleted && (match.winnerTeam == match.team1Name || match.winnerTeamId == match.team1Id);
    final isT2Winner = isCompleted && (match.winnerTeam == match.team2Name || match.winnerTeamId == match.team2Id);

    final formatLabel = match.matchFormat == 'Test'
        ? (isLive ? 'Test • ${TestMatchEngine.daySessionLabel(match)}' : 'Test • ${match.matchDurationDays}-Day')
        : (match.oversPerSide > 0
            ? '${match.matchFormat.isNotEmpty ? match.matchFormat : "Match"} • ${match.oversPerSide} Ov'
            : (match.matchFormat.isNotEmpty ? match.matchFormat : 'Match'));

    final venueText = match.ground.isNotEmpty
        ? (match.location.isNotEmpty ? '${match.ground}, ${match.location}' : match.ground)
        : (match.location.isNotEmpty ? match.location : 'Cricket Ground');

    final banner = _buildResultOrLiveStrip(th, match, isLive, isCompleted);

    return Container(
      margin: EdgeInsets.only(bottom: 14.h),
      decoration: BoxDecoration(
        color: th.cardBg,
        borderRadius: BorderRadius.circular(18.r),
        border: Border.all(
          color: isLive
              ? AppTheme.primaryOrange.withValues(alpha: 0.35)
              : (th.isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.07)),
          width: isLive ? 1.2 : 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: th.isDark ? Colors.black.withValues(alpha: 0.3) : Colors.black.withValues(alpha: 0.05),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _openMatch(match),
          borderRadius: BorderRadius.circular(18.r),
          child: Padding(
            padding: EdgeInsets.all(14.w),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. Status Pill, Format Pill, Admin Badge, Quick Menu
                Row(
                  children: [
                    Container(
                      padding: EdgeInsets.symmetric(horizontal: 9.w, vertical: 4.h),
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(100.r),
                        border: Border.all(color: statusColor.withValues(alpha: 0.35)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (isLive) ...[
                            Container(
                              width: 6.5.w,
                              height: 6.5.w,
                              decoration: BoxDecoration(color: statusColor, shape: BoxShape.circle),
                            ),
                            SizedBox(width: 5.w),
                          ],
                          Text(
                            statusText,
                            style: TextStyle(
                              color: statusColor,
                              fontSize: 10.sp,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(width: 6.w),
                    Flexible(
                      child: Container(
                        padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 4.h),
                        decoration: BoxDecoration(
                          color: th.dividerColor.withValues(alpha: 0.45),
                          borderRadius: BorderRadius.circular(100.r),
                        ),
                        child: Text(
                          formatLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10.sp,
                            fontWeight: FontWeight.w600,
                            color: th.textSecondary,
                          ),
                        ),
                      ),
                    ),
                    SizedBox(width: 6.w),
                    Container(
                      padding: EdgeInsets.symmetric(horizontal: 7.w, vertical: 4.h),
                      decoration: BoxDecoration(
                        color: AppTheme.primaryOrange.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(100.r),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.admin_panel_settings, size: 11.sp, color: AppTheme.primaryOrange),
                          SizedBox(width: 3.w),
                          Text(
                            'Admin',
                            style: TextStyle(
                              fontSize: 10.sp,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.primaryOrange,
                            ),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(width: 2.w),
                    PopupMenuButton<String>(
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      icon: Icon(Icons.more_vert, color: th.textSecondary, size: 20.sp),
                      onSelected: (value) async {
                        if (value == 'delete') {
                          await _confirmAndDeleteMatch(match);
                        } else if (value == 'share') {
                          Share.share(
                            'Check out this match on ScorePartner: ${match.team1Name} vs ${match.team2Name}!\n\nMatch Link: ${AppConstants.matchUrl(match.id)}',
                          );
                        }
                      },
                      itemBuilder: (BuildContext context) => <PopupMenuEntry<String>>[
                        PopupMenuItem<String>(
                          value: 'share',
                          child: Row(
                            children: [
                              Icon(Icons.share_outlined, color: th.textPrimary, size: 18.sp),
                              SizedBox(width: 8.w),
                              const Text('Share Match'),
                            ],
                          ),
                        ),
                        PopupMenuItem<String>(
                          value: 'delete',
                          child: Row(
                            children: [
                              Icon(Icons.delete_outline, color: Colors.red, size: 18.sp),
                              SizedBox(width: 8.w),
                              const Text('Delete Match', style: TextStyle(color: Colors.red)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),

                // 2. Tournament / Custom Match Subtitle
                if (match.tournamentName != null && match.tournamentName!.trim().isNotEmpty) ...[
                  SizedBox(height: 8.h),
                  Row(
                    children: [
                      Icon(Icons.emoji_events_outlined, size: 13.sp, color: const Color(0xFFD97706)),
                      SizedBox(width: 5.w),
                      Expanded(
                        child: Text(
                          match.tournamentName!.trim(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5.sp,
                            fontWeight: FontWeight.w700,
                            color: th.isDark ? Colors.amber[300] : const Color(0xFFB45309),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],

                SizedBox(height: 10.h),

                // 3. Teams & Scores Card Container
                Container(
                  padding: EdgeInsets.symmetric(horizontal: 11.w, vertical: 10.h),
                  decoration: BoxDecoration(
                    color: th.dividerColor.withValues(alpha: th.isDark ? 0.25 : 0.35),
                    borderRadius: BorderRadius.circular(14.r),
                  ),
                  child: Column(
                    children: [
                      _buildManageTeamRow(
                        th,
                        match: match,
                        teamKey: 'team1',
                        teamId: match.team1Id,
                        teamName: match.team1Name,
                        score: match.team1Score,
                        isBatting: isT1Bat,
                        isWinner: isT1Winner,
                        isUpcoming: isUpcoming,
                      ),
                      Padding(
                        padding: EdgeInsets.symmetric(vertical: 7.h),
                        child: Divider(height: 1, thickness: 0.8, color: th.dividerColor.withValues(alpha: 0.6)),
                      ),
                      _buildManageTeamRow(
                        th,
                        match: match,
                        teamKey: 'team2',
                        teamId: match.team2Id,
                        teamName: match.team2Name,
                        score: match.team2Score,
                        isBatting: isT2Bat,
                        isWinner: isT2Winner,
                        isUpcoming: isUpcoming,
                      ),
                    ],
                  ),
                ),

                if (banner != null) ...[
                  SizedBox(height: 10.h),
                  banner,
                ],

                SizedBox(height: 10.h),

                // 4. Footer: Venue, Date, Action CTA
                Row(
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Flexible(
                            child: _buildInfoChip(Icons.location_on_outlined, venueText),
                          ),
                          SizedBox(width: 10.w),
                          _buildInfoChip(
                            Icons.calendar_today_outlined,
                            '${match.scheduledDate.day}/${match.scheduledDate.month}',
                          ),
                        ],
                      ),
                    ),
                    SizedBox(width: 8.w),
                    Container(
                      padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 5.h),
                      decoration: BoxDecoration(
                        color: isLive
                            ? AppTheme.primaryOrange
                            : th.dividerColor.withValues(alpha: 0.55),
                        borderRadius: BorderRadius.circular(100.r),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            isLive ? Icons.sports_cricket : Icons.scoreboard_outlined,
                            size: 13.sp,
                            color: isLive ? Colors.white : th.textPrimary,
                          ),
                          SizedBox(width: 4.w),
                          Text(
                            isLive ? 'Score Live' : 'Scorecard',
                            style: TextStyle(
                              fontSize: 11.sp,
                              fontWeight: FontWeight.w700,
                              color: isLive ? Colors.white : th.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildInfoChip(IconData icon, String text) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14.sp, color: ThemeHelper.of(context).textSecondary),
        SizedBox(width: 4.w),
        Flexible(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: ThemeHelper.of(context).textSecondary, fontSize: 12.sp),
          ),
        ),
      ],
    );
  }
}
