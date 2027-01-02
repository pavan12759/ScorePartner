import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:provider/provider.dart';
import 'package:scorepatner/core/theme/app_theme.dart';
import 'package:scorepatner/core/utils/location_hierarchy.dart';
import 'package:scorepatner/data/models/match_model.dart';
import 'package:scorepatner/data/services/firebase_data_service.dart';
import 'package:scorepatner/presentation/providers/auth_provider.dart';
import 'package:scorepatner/presentation/screens/matches/match_detail_screen.dart';
import 'package:scorepatner/presentation/widgets/match/match_card.dart';
import 'package:scorepatner/presentation/widgets/state/scorepartner_empty_state.dart';
import 'package:scorepatner/presentation/widgets/state/scorepartner_error_state.dart';
import 'package:scorepatner/presentation/widgets/state/scorepartner_skeleton.dart';

/// Bucket of matches grouped under a single resolved district name.
class DistrictMatchGroup {
  final String district;
  final List<MatchModel> matches;
  final bool isUserDistrict;

  const DistrictMatchGroup({
    required this.district,
    required this.matches,
    this.isUserDistrict = false,
  });
}

const String kOtherDistrictLabel = 'Other Districts';

/// Resolves a match's district cleanly from its location (and ground fallback).
String resolveMatchDistrict(MatchModel match) {
  final fromLocation = LocationHierarchy.resolve(location: match.location);
  if (fromLocation.hasDistrict) {
    return fromLocation.district;
  }

  final trimmedGround = match.ground.trim();
  if (trimmedGround.isNotEmpty) {
    final fromGround = LocationHierarchy.resolve(location: trimmedGround);
    if (fromGround.hasDistrict &&
        fromGround.district.toLowerCase() != 'unknown' &&
        (trimmedGround.contains(',') || fromGround.hasState)) {
      return fromGround.district;
    }
  }

  if (fromLocation.hasState) {
    return fromLocation.state;
  }

  final trimmedLoc = match.location.trim();
  if (trimmedLoc.isNotEmpty && trimmedLoc.toLowerCase() != 'unknown') {
    return trimmedLoc;
  }

  return kOtherDistrictLabel;
}

/// Groups [matches] by resolved district, putting [preferredDistrict] first,
/// then districts ordered by match count descending and name ascending,
/// and [kOtherDistrictLabel] last.
List<DistrictMatchGroup> groupMatchesByDistrict(
  List<MatchModel> matches, {
  String? preferredDistrict,
}) {
  final buckets = <String, List<MatchModel>>{};
  final displayNames = <String, String>{};

  for (final match in matches) {
    final district = resolveMatchDistrict(match);
    final key = district.toLowerCase();
    displayNames.putIfAbsent(key, () => district);
    buckets.putIfAbsent(key, () => <MatchModel>[]).add(match);
  }

  final preferredKey = (preferredDistrict ?? '').trim().toLowerCase();
  final otherKey = kOtherDistrictLabel.toLowerCase();

  final groups = buckets.entries
      .map(
        (entry) => DistrictMatchGroup(
          district: displayNames[entry.key]!,
          matches: entry.value,
          isUserDistrict:
              preferredKey.isNotEmpty && entry.key == preferredKey,
        ),
      )
      .toList();

  groups.sort((a, b) {
    if (a.isUserDistrict != b.isUserDistrict) {
      return a.isUserDistrict ? -1 : 1;
    }
    final aIsOther = a.district.toLowerCase() == otherKey;
    final bIsOther = b.district.toLowerCase() == otherKey;
    if (aIsOther != bIsOther) {
      return aIsOther ? 1 : -1;
    }
    final countCmp = b.matches.length.compareTo(a.matches.length);
    if (countCmp != 0) return countCmp;
    return a.district.toLowerCase().compareTo(b.district.toLowerCase());
  });

  return groups;
}

/// Full list of Live or Past matches grouped and filterable by District.
class DistrictMatchesScreen extends StatefulWidget {
  final bool isLive;
  final Stream<List<MatchModel>>? matchesStreamOverride;
  final Future<List<MatchModel>> Function()? refreshFetcherOverride;
  final String? preferredDistrictOverride;

  const DistrictMatchesScreen({
    super.key,
    required this.isLive,
    this.matchesStreamOverride,
    this.refreshFetcherOverride,
    this.preferredDistrictOverride,
  });

  @override
  State<DistrictMatchesScreen> createState() => _DistrictMatchesScreenState();
}

class _DistrictMatchesScreenState extends State<DistrictMatchesScreen> {
  FirebaseDataService get _dataService => FirebaseDataService.instance;
  final TextEditingController _searchController = TextEditingController();
  late Stream<List<MatchModel>> _matchesStream;
  String? _selectedDistrict;
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _matchesStream = _createStream();
  }

  Stream<List<MatchModel>> _createStream() {
    if (widget.matchesStreamOverride != null) {
      return widget.matchesStreamOverride!;
    }
    return widget.isLive
        ? _dataService.streamLiveMatches()
        : _dataService.streamPastMatches();
  }

  Future<void> _handleRefresh() async {
    if (mounted) {
      setState(() {
        _matchesStream = _createStream();
      });
    }
    if (widget.refreshFetcherOverride != null) {
      await widget.refreshFetcherOverride!();
      return;
    }
    await (widget.isLive
            ? _dataService.getLiveMatches()
            : _dataService.getPastMatches())
        .catchError((_) => <MatchModel>[]);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String? _resolvePreferredDistrict(BuildContext context) {
    final override = widget.preferredDistrictOverride;
    if (override != null && override.trim().isNotEmpty) {
      return override.trim();
    }
    try {
      final auth = Provider.of<AuthProvider>(context, listen: false);
      final userDistrict = auth.user?.resolvedLocation.district ?? '';
      return userDistrict.isNotEmpty ? userDistrict : null;
    } catch (_) {
      return null;
    }
  }

  bool _matchesQuery(MatchModel match, String district, String q) {
    if (q.isEmpty) return true;
    return match.team1Name.toLowerCase().contains(q) ||
        match.team2Name.toLowerCase().contains(q) ||
        match.matchName.toLowerCase().contains(q) ||
        match.ground.toLowerCase().contains(q) ||
        match.location.toLowerCase().contains(q) ||
        (match.tournamentName ?? '').toLowerCase().contains(q) ||
        district.toLowerCase().contains(q);
  }

  @override
  Widget build(BuildContext context) {
    final th = ThemeHelper.of(context);
    final title = widget.isLive ? 'Live Matches' : 'Past Matches';
    final preferredDistrict = _resolvePreferredDistrict(context);

    return Scaffold(
      backgroundColor: th.scaffoldBg,
      appBar: AppBar(
        backgroundColor: th.scaffoldBg,
        elevation: 0,
        iconTheme: IconThemeData(color: th.textPrimary),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: TextStyle(
                color: th.textPrimary,
                fontWeight: FontWeight.bold,
                fontSize: 18.sp,
              ),
            ),
            Text(
              'District-wise matches',
              style: TextStyle(
                color: Colors.grey[500],
                fontSize: 11.sp,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(16.w, 6.h, 16.w, 8.h),
            child: TextField(
              controller: _searchController,
              onChanged: (value) {
                setState(() => _searchQuery = value.trim().toLowerCase());
              },
              style: TextStyle(color: th.textPrimary, fontSize: 13.sp),
              decoration: InputDecoration(
                hintText: 'Search team, ground, or district...',
                hintStyle: TextStyle(color: Colors.grey[500], fontSize: 13.sp),
                prefixIcon: Icon(Icons.search_rounded, size: 20.sp, color: Colors.grey[500]),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: Icon(Icons.close_rounded, size: 18.sp),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _searchQuery = '');
                        },
                      )
                    : null,
                filled: true,
                fillColor: th.cardBg,
                contentPadding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 10.h),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12.r),
                  borderSide: BorderSide(color: th.dividerColor),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12.r),
                  borderSide: BorderSide(color: th.dividerColor),
                ),
              ),
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              color: AppTheme.primaryOrange,
              onRefresh: _handleRefresh,
              child: StreamBuilder<List<MatchModel>>(
                stream: _matchesStream,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting &&
                      !snapshot.hasData) {
                    return ListView.builder(
                      padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 8.h),
                      itemCount: 4,
                      itemBuilder: (context, _) => Padding(
                        padding: EdgeInsets.only(bottom: 12.h),
                        child: ScorePartnerSkeleton(
                          width: double.infinity,
                          height: 150.h,
                          borderRadius: 16.r,
                        ),
                      ),
                    );
                  }

                  if (snapshot.hasError) {
                    return ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        SizedBox(height: 60.h),
                        Padding(
                          padding: EdgeInsets.symmetric(horizontal: 16.w),
                          child: ScorePartnerErrorState(
                            message: snapshot.error.toString(),
                          ),
                        ),
                      ],
                    );
                  }

                  final allMatches = snapshot.data ?? const <MatchModel>[];
                  final allGroups = groupMatchesByDistrict(
                    allMatches,
                    preferredDistrict: preferredDistrict,
                  );

                  if (allGroups.isEmpty) {
                    return ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        SizedBox(height: 80.h),
                        ScorePartnerEmptyState(
                          title: widget.isLive
                              ? 'NO LIVE MATCHES RIGHT NOW'
                              : 'NO PAST MATCHES YET',
                          description: 'Check back soon for matches in your district.',
                          icon: Icons.sports_cricket,
                        ),
                      ],
                    );
                  }

                  // Reset selected filter if that district no longer has matches.
                  final activeDistrict = allGroups.any((g) => g.district == _selectedDistrict)
                      ? _selectedDistrict
                      : null;

                  final filteredGroups = allGroups
                      .where((g) => activeDistrict == null || g.district == activeDistrict)
                      .map((g) {
                        final matches = g.matches
                            .where((m) => _matchesQuery(m, g.district, _searchQuery))
                            .toList();
                        return DistrictMatchGroup(
                          district: g.district,
                          matches: matches,
                          isUserDistrict: g.isUserDistrict,
                        );
                      })
                      .where((g) => g.matches.isNotEmpty)
                      .toList();

                  return CustomScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    slivers: [
                      SliverToBoxAdapter(
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 4.h),
                          child: Row(
                            children: [
                              Padding(
                                padding: EdgeInsets.only(right: 8.w),
                                child: ChoiceChip(
                                  label: Text('All (${allMatches.length})'),
                                  selected: activeDistrict == null,
                                  selectedColor: AppTheme.primaryOrange.withValues(alpha: 0.18),
                                  labelStyle: TextStyle(
                                    fontSize: 12.sp,
                                    fontWeight: FontWeight.w600,
                                    color: activeDistrict == null
                                        ? AppTheme.primaryOrange
                                        : th.textPrimary,
                                  ),
                                  onSelected: (_) => setState(() => _selectedDistrict = null),
                                ),
                              ),
                              ...allGroups.map((group) {
                                final isSelected = activeDistrict == group.district;
                                return Padding(
                                  padding: EdgeInsets.only(right: 8.w),
                                  child: ChoiceChip(
                                    label: Text(
                                      '${group.district} (${group.matches.length})',
                                    ),
                                    selected: isSelected,
                                    selectedColor: AppTheme.primaryOrange.withValues(alpha: 0.18),
                                    labelStyle: TextStyle(
                                      fontSize: 12.sp,
                                      fontWeight: FontWeight.w600,
                                      color: isSelected
                                          ? AppTheme.primaryOrange
                                          : th.textPrimary,
                                    ),
                                    onSelected: (_) => setState(() {
                                      _selectedDistrict = isSelected ? null : group.district;
                                    }),
                                  ),
                                );
                              }),
                            ],
                          ),
                        ),
                      ),
                      if (filteredGroups.isEmpty)
                        SliverFillRemaining(
                          hasScrollBody: false,
                          child: Center(
                            child: Padding(
                              padding: EdgeInsets.all(24.w),
                              child: const ScorePartnerEmptyState(
                                title: 'NO MATCHING MATCHES',
                                description: 'Try clearing your search or choosing another district.',
                                icon: Icons.search_off_rounded,
                              ),
                            ),
                          ),
                        )
                      else
                        SliverPadding(
                          padding: EdgeInsets.fromLTRB(16.w, 8.h, 16.w, 24.h),
                          sliver: SliverList(
                            delegate: SliverChildBuilderDelegate(
                              (context, sectionIndex) {
                                final group = filteredGroups[sectionIndex];
                                final matchCount = group.matches.length;
                                return Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Padding(
                                      padding: EdgeInsets.only(top: sectionIndex == 0 ? 4.h : 12.h, bottom: 10.h),
                                      child: Row(
                                        children: [
                                          Icon(
                                            Icons.location_on_rounded,
                                            size: 18.sp,
                                            color: AppTheme.primaryOrange,
                                          ),
                                          SizedBox(width: 6.w),
                                          Flexible(
                                            child: Text(
                                              group.district,
                                              style: TextStyle(
                                                fontSize: 15.sp,
                                                fontWeight: FontWeight.bold,
                                                color: th.textPrimary,
                                              ),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                          if (group.isUserDistrict) ...[
                                            SizedBox(width: 8.w),
                                            Container(
                                              padding: EdgeInsets.symmetric(
                                                horizontal: 8.w,
                                                vertical: 2.h,
                                              ),
                                              decoration: BoxDecoration(
                                                color: AppTheme.primaryOrange.withValues(alpha: 0.15),
                                                borderRadius: BorderRadius.circular(100.r),
                                              ),
                                              child: Text(
                                                'YOUR DISTRICT',
                                                style: TextStyle(
                                                  fontSize: 9.sp,
                                                  fontWeight: FontWeight.w800,
                                                  color: AppTheme.primaryOrange,
                                                  letterSpacing: 0.4,
                                                ),
                                              ),
                                            ),
                                          ],
                                          const Spacer(),
                                          Text(
                                            '$matchCount ${matchCount == 1 ? 'match' : 'matches'}',
                                            style: TextStyle(
                                              fontSize: 12.sp,
                                              color: Colors.grey[500],
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    ...group.matches.map(
                                      (match) => MatchCard(
                                        match: match,
                                        fullWidth: true,
                                        onTap: () {
                                          Navigator.push(
                                            context,
                                            MaterialPageRoute(
                                              builder: (_) =>
                                                  MatchDetailScreen(matchId: match.id),
                                            ),
                                          );
                                        },
                                      ),
                                    ),
                                  ],
                                );
                              },
                              childCount: filteredGroups.length,
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}
