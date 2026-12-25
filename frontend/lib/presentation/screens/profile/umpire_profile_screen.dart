import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:scorepatner/core/theme/app_theme.dart';
import 'package:scorepatner/data/models/match_model.dart';
import 'package:scorepatner/data/models/user_model.dart';
import 'package:scorepatner/data/services/firebase_data_service.dart';
import 'package:scorepatner/presentation/screens/matches/match_detail_screen.dart';
import 'package:scorepatner/presentation/screens/profile/player_profile_screen.dart';
import 'package:scorepatner/presentation/widgets/player_avatar_widget.dart';

/// A player review paired with the match in which the umpire officiated.
class UmpireReviewWithMatch {
  final MatchUmpireReview review;
  final MatchModel match;

  const UmpireReviewWithMatch({
    required this.review,
    required this.match,
  });
}

/// Aggregated career summary for an umpire across matches.
class UmpireCareerSummary {
  final int totalMatches;
  final int completedMatches;
  final int liveMatches;
  final int totalReviews;
  final double averageRating;
  final Map<int, int> starBreakdown;
  final Map<String, int> formatsBreakdown;
  final List<MatchModel> recentMatches;
  final List<UmpireReviewWithMatch> recentReviews;

  const UmpireCareerSummary({
    required this.totalMatches,
    required this.completedMatches,
    required this.liveMatches,
    required this.totalReviews,
    required this.averageRating,
    required this.starBreakdown,
    required this.formatsBreakdown,
    required this.recentMatches,
    required this.recentReviews,
  });

  String get topFormat {
    if (formatsBreakdown.isEmpty) return '--';
    final entries = formatsBreakdown.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return entries.first.key;
  }
}

/// Computes an umpire's career stats, rating breakdown, and reviews from
/// officiated [matches].
UmpireCareerSummary computeUmpireCareerSummary({
  required MatchUmpire umpire,
  required List<MatchModel> matches,
}) {
  final targetId = umpire.userId.trim();
  final targetSpp = umpire.spPId.trim().toUpperCase();

  final Set<String> matchingUmpireIds = {
    if (targetId.isNotEmpty) targetId,
  };

  bool isSameUmpire(MatchUmpire u) {
    if (targetId.isNotEmpty && u.userId == targetId) return true;
    if (targetSpp.isNotEmpty && u.spPId.trim().toUpperCase() == targetSpp) {
      return true;
    }
    return false;
  }

  final List<MatchModel> officiatedMatches = [];
  for (final match in matches) {
    final matchedEntries = match.umpires.where(isSameUmpire).toList();
    if (matchedEntries.isEmpty) continue;
    officiatedMatches.add(match);
    for (final entry in matchedEntries) {
      if (entry.userId.isNotEmpty) matchingUmpireIds.add(entry.userId);
    }
  }

  officiatedMatches.sort((a, b) => b.scheduledDate.compareTo(a.scheduledDate));

  int completed = 0;
  int live = 0;
  final Map<String, int> formats = {};
  final Map<int, int> breakdown = {5: 0, 4: 0, 3: 0, 2: 0, 1: 0};
  final List<UmpireReviewWithMatch> allReviews = [];

  for (final match in officiatedMatches) {
    final statusLower = match.status.toLowerCase();
    if (statusLower == 'completed' ||
        statusLower == 'past' ||
        statusLower == 'finished') {
      completed++;
    } else if (statusLower == 'live') {
      live++;
    }

    final fmt = match.matchFormat.trim().isNotEmpty
        ? match.matchFormat.trim()
        : (match.matchType.trim().isNotEmpty ? match.matchType.trim() : 'Match');
    formats[fmt] = (formats[fmt] ?? 0) + 1;

    final dedupedMatchReviews = MatchModel.mergeUmpireReviews(match.umpireReviews);
    for (final rev in dedupedMatchReviews) {
      if (matchingUmpireIds.contains(rev.umpireId) ||
          (targetSpp.isNotEmpty &&
              rev.umpireId.trim().toUpperCase() == targetSpp)) {
        final stars = rev.rating.clamp(1, 5);
        breakdown[stars] = (breakdown[stars] ?? 0) + 1;
        allReviews.add(UmpireReviewWithMatch(review: rev, match: match));
      }
    }
  }

  allReviews.sort((a, b) => b.review.createdAt.compareTo(a.review.createdAt));

  final totalReviews = allReviews.length;
  final ratingSum =
      allReviews.fold<int>(0, (acc, item) => acc + item.review.rating.clamp(1, 5));
  final average = totalReviews > 0 ? ratingSum / totalReviews : 0.0;

  return UmpireCareerSummary(
    totalMatches: officiatedMatches.length,
    completedMatches: completed,
    liveMatches: live,
    totalReviews: totalReviews,
    averageRating: average,
    starBreakdown: breakdown,
    formatsBreakdown: formats,
    recentMatches: officiatedMatches,
    recentReviews: allReviews,
  );
}

/// Dedicated profile screen for a cricket match umpire displaying officiating
/// career stats, player star reviews, rating distribution, and matches umpired.
class UmpireProfileScreen extends StatefulWidget {
  final MatchUmpire umpire;
  final UserModel? initialUser;
  final List<MatchModel>? initialMatches;

  const UmpireProfileScreen({
    super.key,
    required this.umpire,
    this.initialUser,
    this.initialMatches,
  });

  @override
  State<UmpireProfileScreen> createState() => _UmpireProfileScreenState();
}

class _UmpireProfileScreenState extends State<UmpireProfileScreen> {
  UserModel? _user;
  UmpireCareerSummary? _summary;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _user = widget.initialUser;
    if (widget.initialMatches != null) {
      _summary = computeUmpireCareerSummary(
        umpire: widget.umpire,
        matches: widget.initialMatches!,
      );
      _isLoading = false;
    } else {
      _loadUmpireProfile();
    }
  }

  Future<void> _loadUmpireProfile() async {
    setState(() => _isLoading = true);
    try {
      final service = FirebaseDataService.instance;
      final lookupKey = widget.umpire.userId.isNotEmpty
          ? widget.umpire.userId
          : widget.umpire.spPId;

      final results = await Future.wait<dynamic>([
        _user != null
            ? Future<UserModel?>.value(_user)
            : (lookupKey.isNotEmpty
                ? service.findUserByAnyId(lookupKey)
                : Future<UserModel?>.value(null)),
        service.getMatchesForUmpire(
          userId: widget.umpire.userId,
          spPId: widget.umpire.spPId,
        ),
      ]);

      final resolvedUser = results[0] as UserModel?;
      final matches = results[1] as List<MatchModel>;
      final effectiveUmpire = widget.umpire.copyWith(
        userId: (widget.umpire.userId.isEmpty && resolvedUser != null)
            ? resolvedUser.uid
            : null,
        spPId: (widget.umpire.spPId.isEmpty && resolvedUser != null)
            ? resolvedUser.spPId
            : null,
      );

      final summary = computeUmpireCareerSummary(
        umpire: effectiveUmpire,
        matches: matches,
      );

      if (!mounted) return;
      setState(() {
        _user = resolvedUser;
        _summary = summary;
        _isLoading = false;
      });
    } catch (e) {
      debugPrint('❌ Error loading umpire profile: $e');
      if (!mounted) return;
      setState(() {
        _summary ??= computeUmpireCareerSummary(
          umpire: widget.umpire,
          matches: const [],
        );
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final th = ThemeHelper.of(context);
    final summary = _summary;
    final displayName = _user?.name.trim().isNotEmpty == true
        ? _user!.name.trim()
        : widget.umpire.name;
    final spPId = _user?.spPId.isNotEmpty == true
        ? _user!.spPId
        : widget.umpire.spPId;
    final photoUrl = _user?.profileImageUrl.isNotEmpty == true
        ? _user!.profileImageUrl
        : widget.umpire.profileImageUrl;
    final location = _user?.location.trim() ?? '';

    return Scaffold(
      backgroundColor: th.scaffoldBg,
      appBar: AppBar(
        title: const Text('Umpire Profile'),
        backgroundColor: th.appBarBg,
        foregroundColor: th.textPrimary,
        elevation: 0,
        actions: [
          if (_user != null)
            TextButton.icon(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => PlayerProfileScreen(player: _user!),
                  ),
                );
              },
              icon: const Icon(
                Icons.sports_cricket_rounded,
                size: 16,
                color: AppTheme.primaryOrange,
              ),
              label: const Text(
                'Player Stats',
                style: TextStyle(
                  color: AppTheme.primaryOrange,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
        ],
      ),
      body: RefreshIndicator(
        color: AppTheme.primaryOrange,
        onRefresh: _loadUmpireProfile,
        child: _isLoading && summary == null
            ? const Center(
                child: CircularProgressIndicator(color: AppTheme.primaryOrange),
              )
            : SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Hero Umpire Identity Card
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            Color(0xFF0F172A),
                            Color(0xFF1E293B),
                            Color(0xFF331808),
                          ],
                        ),
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(
                          color: const Color(0xFFF59E0B).withValues(alpha: 0.4),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.28),
                            blurRadius: 18,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      child: Column(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [
                                  AppTheme.primaryOrange,
                                  Color(0xFFF59E0B),
                                ],
                              ),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.gavel_rounded,
                                  size: 14,
                                  color: Colors.white,
                                ),
                                SizedBox(width: 5),
                                Text(
                                  'OFFICIAL MATCH UMPIRE',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 0.9,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                          PlayerAvatarWidget(
                            profileImageUrl:
                                photoUrl.isNotEmpty ? photoUrl : null,
                            playerId: _user?.uid ?? widget.umpire.userId,
                            playerName: displayName,
                            size: 84,
                            border: Border.all(
                              color: const Color(0xFFF59E0B),
                              width: 3,
                            ),
                            enableProfileView: false,
                          ),
                          const SizedBox(height: 12),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Flexible(
                                child: Text(
                                  displayName,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 22,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                              if (_user?.isVerified == true) ...[
                                const SizedBox(width: 6),
                                const Icon(
                                  Icons.verified,
                                  color: Color(0xFF38BDF8),
                                  size: 20,
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            alignment: WrapAlignment.center,
                            children: [
                              _heroPill(
                                widget.umpire.role,
                                const Color(0xFFF59E0B),
                              ),
                              if (spPId.isNotEmpty)
                                GestureDetector(
                                  onTap: () async {
                                    await Clipboard.setData(
                                        ClipboardData(text: spPId));
                                    if (!context.mounted) return;
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                            'ScorePartner ID copied: $spPId'),
                                        duration: const Duration(seconds: 2),
                                      ),
                                    );
                                  },
                                  child: _heroPill(
                                    spPId,
                                    const Color(0xFF38BDF8),
                                    showCopy: true,
                                  ),
                                ),
                              if (location.isNotEmpty)
                                _heroPill(location, Colors.white70),
                            ],
                          ),
                          if (_user != null && _user!.bio.trim().isNotEmpty) ...[
                            const SizedBox(height: 10),
                            Text(
                              _user!.bio.trim(),
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.78),
                                fontSize: 12.5,
                                height: 1.4,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),

                    const SizedBox(height: 18),

                    if (summary != null) ...[
                      // Star Rating Breakdown Card
                      _buildRatingBreakdownCard(th, summary),
                      const SizedBox(height: 16),

                      // Umpire Stats Bento Grid
                      _buildStatsGrid(th, summary),
                      const SizedBox(height: 22),

                      // Player Star Reviews Section
                      _buildSectionHeader(
                        th,
                        Icons.star_rounded,
                        const Color(0xFFF59E0B),
                        'PLAYER STAR REVIEWS (${summary.totalReviews})',
                      ),
                      const SizedBox(height: 10),
                      if (summary.recentReviews.isEmpty)
                        _buildEmptySectionCard(
                          th,
                          Icons.rate_review_outlined,
                          'No player reviews yet',
                          'Star ratings submitted by players in matches officiated by $displayName will appear here.',
                        )
                      else
                        ...summary.recentReviews.map(
                          (item) => _buildReviewCard(context, th, item),
                        ),

                      const SizedBox(height: 22),

                      // Matches Officiated Section
                      _buildSectionHeader(
                        th,
                        Icons.sports_cricket_rounded,
                        AppTheme.primaryOrange,
                        'MATCHES UMPIRED (${summary.totalMatches})',
                      ),
                      const SizedBox(height: 10),
                      if (summary.recentMatches.isEmpty)
                        _buildEmptySectionCard(
                          th,
                          Icons.event_note_outlined,
                          'No matches recorded yet',
                          'Matches where $displayName is assigned as an umpire will show here.',
                        )
                      else
                        ...summary.recentMatches.map(
                          (m) => _buildMatchCard(context, th, m),
                        ),
                    ],
                  ],
                ),
              ),
      ),
    );
  }

  Widget _heroPill(String text, Color accent, {bool showCopy = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: accent.withValues(alpha: 0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            text,
            style: TextStyle(
              color: accent == Colors.white70 ? Colors.white : accent,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (showCopy) ...[
            const SizedBox(width: 4),
            Icon(
              Icons.copy_rounded,
              size: 12,
              color: accent == Colors.white70 ? Colors.white : accent,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildRatingBreakdownCard(
    ThemeHelper th,
    UmpireCareerSummary summary,
  ) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: th.cardBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: const Color(0xFFF59E0B).withValues(alpha: 0.35),
        ),
      ),
      child: Row(
        children: [
          // Big score block
          SizedBox(
            width: 96,
            child: Column(
              children: [
                Text(
                  summary.totalReviews == 0
                      ? '--'
                      : summary.averageRating.toStringAsFixed(1),
                  style: TextStyle(
                    fontSize: 34,
                    fontWeight: FontWeight.w900,
                    color: th.textPrimary,
                    height: 1.0,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(5, (i) {
                    final avg = summary.averageRating;
                    return Icon(
                      avg >= i + 0.75
                          ? Icons.star_rounded
                          : (avg >= i + 0.25
                              ? Icons.star_half_rounded
                              : Icons.star_border_rounded),
                      size: 16,
                      color: const Color(0xFFF59E0B),
                    );
                  }),
                ),
                const SizedBox(height: 4),
                Text(
                  '${summary.totalReviews} ${summary.totalReviews == 1 ? 'review' : 'reviews'}',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: th.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 14),
          // 5 -> 1 bars
          Expanded(
            child: Column(
              children: [5, 4, 3, 2, 1].map((star) {
                final count = summary.starBreakdown[star] ?? 0;
                final ratio =
                    summary.totalReviews > 0 ? count / summary.totalReviews : 0.0;
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2.5),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 24,
                        child: Text(
                          '$star★',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: th.textSecondary,
                          ),
                        ),
                      ),
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(100),
                          child: LinearProgressIndicator(
                            value: ratio,
                            minHeight: 7,
                            backgroundColor: th.containerColor,
                            color: const Color(0xFFF59E0B),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 22,
                        child: Text(
                          '$count',
                          textAlign: TextAlign.end,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: th.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatsGrid(ThemeHelper th, UmpireCareerSummary summary) {
    return GridView.count(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisCount: 2,
      crossAxisSpacing: 10,
      mainAxisSpacing: 10,
      childAspectRatio: 1.85,
      children: [
        _statTile(
          th,
          'Matches Umpired',
          '${summary.totalMatches}',
          Icons.gavel_rounded,
          AppTheme.primaryOrange,
        ),
        _statTile(
          th,
          'Completed Matches',
          '${summary.completedMatches}',
          Icons.check_circle_outline_rounded,
          const Color(0xFF10B981),
        ),
        _statTile(
          th,
          'Star Reviews',
          '${summary.totalReviews}',
          Icons.star_rounded,
          const Color(0xFFF59E0B),
        ),
        _statTile(
          th,
          'Top Format',
          summary.topFormat,
          Icons.sports_cricket_rounded,
          const Color(0xFF38BDF8),
        ),
      ],
    );
  }

  Widget _statTile(
    ThemeHelper th,
    String label,
    String value,
    IconData icon,
    Color accent,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: th.cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: th.borderColor),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: accent),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                    color: th.textPrimary,
                  ),
                ),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: th.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(
    ThemeHelper th,
    IconData icon,
    Color color,
    String title,
  ) {
    return Row(
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 8),
        Text(
          title,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w900,
            letterSpacing: 0.9,
            color: th.textPrimary,
          ),
        ),
      ],
    );
  }

  Widget _buildEmptySectionCard(
    ThemeHelper th,
    IconData icon,
    String title,
    String subtitle,
  ) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: th.cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: th.borderColor),
      ),
      child: Column(
        children: [
          Icon(icon, size: 34, color: th.textSecondary.withValues(alpha: 0.55)),
          const SizedBox(height: 8),
          Text(
            title,
            style: TextStyle(
              fontWeight: FontWeight.w800,
              color: th.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              color: th.textSecondary,
              height: 1.35,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReviewCard(
    BuildContext context,
    ThemeHelper th,
    UmpireReviewWithMatch item,
  ) {
    final rev = item.review;
    final match = item.match;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: th.cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: th.borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  rev.reviewerName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                    color: th.textPrimary,
                  ),
                ),
              ),
              Text(
                DateFormat('dd MMM yyyy').format(rev.createdAt),
                style: TextStyle(fontSize: 11, color: th.textSecondary),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: List.generate(
              5,
              (i) => Icon(
                i < rev.rating
                    ? Icons.star_rounded
                    : Icons.star_border_rounded,
                size: 16,
                color: const Color(0xFFF59E0B),
              ),
            ),
          ),
          if (rev.comment.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              rev.comment,
              style: TextStyle(
                fontSize: 12.5,
                color: th.textPrimary,
                height: 1.35,
              ),
            ),
          ],
          const SizedBox(height: 8),
          InkWell(
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => MatchDetailScreen(matchId: match.id),
                ),
              );
            },
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.sports_cricket_rounded,
                  size: 13,
                  color: AppTheme.primaryOrange,
                ),
                const SizedBox(width: 5),
                Flexible(
                  child: Text(
                    '${match.team1Name} vs ${match.team2Name}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.primaryOrange,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMatchCard(
    BuildContext context,
    ThemeHelper th,
    MatchModel match,
  ) {
    final statusUpper = match.status.toUpperCase();
    final isLive = statusUpper == 'LIVE';
    final assignedRole = match.umpires
            .where((u) =>
                (widget.umpire.userId.isNotEmpty &&
                    u.userId == widget.umpire.userId) ||
                (widget.umpire.spPId.isNotEmpty &&
                    u.spPId.toUpperCase() ==
                        widget.umpire.spPId.toUpperCase()))
            .map((u) => u.role)
            .firstOrNull ??
        widget.umpire.role;

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      color: th.cardBg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: th.borderColor),
      ),
      child: ListTile(
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => MatchDetailScreen(matchId: match.id),
            ),
          );
        },
        title: Text(
          '${match.team1Name} vs ${match.team2Name}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontWeight: FontWeight.w800,
            color: th.textPrimary,
          ),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            [
              assignedRole,
              if (match.matchFormat.isNotEmpty) match.matchFormat,
              if (match.ground.isNotEmpty) match.ground,
              DateFormat('dd MMM yyyy').format(match.scheduledDate),
            ].join(' • '),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 11.5, color: th.textSecondary),
          ),
        ),
        trailing: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: (isLive ? Colors.red : AppTheme.primaryOrange)
                .withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            statusUpper.isEmpty ? 'MATCH' : statusUpper,
            style: TextStyle(
              color: isLive ? Colors.red : AppTheme.primaryOrange,
              fontSize: 10,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ),
    );
  }
}
