import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:scorepatner/core/theme/app_theme.dart';
import 'package:scorepatner/data/models/match_model.dart';
import 'package:scorepatner/data/models/team_model.dart';
import 'package:scorepatner/data/services/firebase_data_service.dart';
import 'package:scorepatner/presentation/providers/auth_provider.dart' as app_auth;
import 'package:scorepatner/presentation/screens/profile/umpire_profile_screen.dart';
import 'package:scorepatner/presentation/widgets/match/umpire_picker_section.dart';
import 'package:scorepatner/presentation/widgets/player_avatar_widget.dart';

/// Dedicated "Umpires" tab inside Match Details.
/// Displays assigned match umpires, lets match admins add/remove umpires by
/// SP-P ID or mobile number, and lets players rate umpires with 1–5 stars.
class UmpiresTab extends StatefulWidget {
  final MatchModel match;
  final bool isAdmin;

  const UmpiresTab({
    super.key,
    required this.match,
    required this.isAdmin,
  });

  @override
  State<UmpiresTab> createState() => _UmpiresTabState();
}

class _UmpiresTabState extends State<UmpiresTab> {
  late Stream<List<MatchUmpireReview>> _reviewsStream;
  Set<String> _participantIds = {};

  @override
  void initState() {
    super.initState();
    _reviewsStream =
        FirebaseDataService.instance.streamMatchUmpireReviews(widget.match.id);
    _loadParticipantIds();
  }

  @override
  void didUpdateWidget(UmpiresTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.match.id != widget.match.id) {
      _reviewsStream = FirebaseDataService.instance
          .streamMatchUmpireReviews(widget.match.id);
      _loadParticipantIds();
    } else if (oldWidget.match.team1Id != widget.match.team1Id ||
        oldWidget.match.team2Id != widget.match.team2Id) {
      _loadParticipantIds();
    }
  }

  Future<void> _loadParticipantIds() async {
    final ids = <String>{
      ...widget.match.playerIds,
      ...widget.match.team1Score.batters.map((b) => b.playerId),
      ...widget.match.team1Score.bowlers.map((b) => b.playerId),
      ...widget.match.team2Score.batters.map((b) => b.playerId),
      ...widget.match.team2Score.bowlers.map((b) => b.playerId),
    };

    try {
      final service = FirebaseDataService.instance;
      final fetched = await Future.wait([
        widget.match.team1Id.isNotEmpty
            ? service.getTeamById(widget.match.team1Id)
            : Future<TeamModel?>.value(null),
        widget.match.team2Id.isNotEmpty
            ? service.getTeamById(widget.match.team2Id)
            : Future<TeamModel?>.value(null),
      ]);
      for (final team in fetched) {
        if (team == null) continue;
        for (final p in team.players) {
          if (p.userId.isNotEmpty) ids.add(p.userId);
        }
      }
    } catch (_) {}

    ids.removeWhere((id) =>
        id.isEmpty ||
        id == 't1' ||
        id == 't2' ||
        id.startsWith('p_') ||
        id.startsWith('manual_') ||
        id.startsWith('player_'));

    if (mounted) {
      setState(() => _participantIds = ids);
    }
  }

  Future<void> _openManageUmpiresSheet() async {
    final messenger = ScaffoldMessenger.of(context);
    List<MatchUmpire> draftUmpires = List.from(widget.match.umpires);
    bool saving = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        final th = ThemeHelper.of(sheetCtx);
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return Container(
              decoration: BoxDecoration(
                color: th.cardBg,
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(24)),
              ),
              padding: EdgeInsets.fromLTRB(
                18,
                14,
                18,
                MediaQuery.of(ctx).viewInsets.bottom + 20,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: th.textSecondary.withValues(alpha: 0.35),
                          borderRadius: BorderRadius.circular(100),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        const Icon(
                          Icons.gavel_rounded,
                          color: AppTheme.primaryOrange,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Manage Match Umpires',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: th.textPrimary,
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.pop(ctx),
                          icon: Icon(Icons.close, color: th.textSecondary),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    UmpirePickerSection(
                      needsUmpire: true,
                      onNeedsUmpireChanged: (_) {},
                      umpires: draftUmpires,
                      onUmpiresChanged: (updated) {
                        setSheetState(() => draftUmpires = updated);
                      },
                      showToggle: false,
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton.icon(
                      onPressed: saving
                          ? null
                          : () async {
                              setSheetState(() => saving = true);
                              final ok = await FirebaseDataService.instance
                                  .updateMatchUmpires(
                                widget.match.id,
                                draftUmpires,
                              );
                              if (!ctx.mounted) return;
                              setSheetState(() => saving = false);
                              Navigator.pop(ctx);
                              messenger.showSnackBar(
                                SnackBar(
                                  content: Text(
                                    ok
                                        ? 'Match umpires updated'
                                        : 'Failed to update umpires',
                                  ),
                                  backgroundColor:
                                      ok ? Colors.green : Colors.red,
                                ),
                              );
                            },
                      icon: saving
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.check_circle_rounded),
                      label: const Text(
                        'Save Umpires',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primaryOrange,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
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

  Future<void> _openRateSheet(
    MatchUmpire umpire, {
    required int initialRating,
    MatchUmpireReview? existingReview,
  }) async {
    final authUser = FirebaseAuth.instance.currentUser;
    if (authUser == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please sign in to rate an umpire')),
      );
      return;
    }

    final appUser =
        Provider.of<app_auth.AuthProvider>(context, listen: false).user;
    final reviewerName = (appUser?.name.trim().isNotEmpty == true)
        ? appUser!.name.trim()
        : (authUser.displayName?.trim().isNotEmpty == true
            ? authUser.displayName!.trim()
            : 'Player');

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _RateUmpireSheet(
        matchId: widget.match.id,
        umpire: umpire,
        reviewerId: authUser.uid,
        reviewerName: reviewerName,
        initialRating: existingReview?.rating ?? initialRating,
        initialComment: existingReview?.comment ?? '',
      ),
    );
  }

  void _openUmpireProfile(MatchUmpire umpire) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => UmpireProfileScreen(umpire: umpire),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final th = ThemeHelper.of(context);
    final currentUid = FirebaseAuth.instance.currentUser?.uid;
    final umpires = widget.match.umpires;

    return StreamBuilder<List<MatchUmpireReview>>(
      stream: _reviewsStream,
      builder: (context, snapshot) {
        final mergedReviews = MatchModel.mergeUmpireReviews(
          widget.match.umpireReviews,
          snapshot.data ?? const [],
        );

        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Section Header
              Row(
                children: [
                  const Icon(
                    Icons.gavel_rounded,
                    color: AppTheme.primaryOrange,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'MATCH UMPIRES (${umpires.length})',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.9,
                        color: th.textPrimary,
                      ),
                    ),
                  ),
                  if (widget.isAdmin)
                    TextButton.icon(
                      onPressed: _openManageUmpiresSheet,
                      icon: const Icon(Icons.person_add_alt_1_rounded, size: 17),
                      label: Text(
                        umpires.isEmpty ? 'Add Umpire' : 'Manage',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      style: TextButton.styleFrom(
                        foregroundColor: AppTheme.primaryOrange,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),

              if (umpires.isEmpty)
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: th.cardBg,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: th.borderColor),
                  ),
                  child: Column(
                    children: [
                      Icon(
                        Icons.gavel_rounded,
                        size: 46,
                        color: th.textSecondary.withValues(alpha: 0.55),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        widget.match.needsUmpire
                            ? 'No Umpire Added Yet'
                            : 'No Umpire Assigned',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: th.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        widget.isAdmin
                            ? 'Add an umpire using their SP-P ID or mobile number so players can review them with stars.'
                            : 'No umpire has been linked to this match yet.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: th.textSecondary,
                          height: 1.4,
                        ),
                      ),
                      if (widget.isAdmin) ...[
                        const SizedBox(height: 16),
                        ElevatedButton.icon(
                          onPressed: _openManageUmpiresSheet,
                          icon: const Icon(Icons.add_rounded),
                          label: const Text('Add Umpire (SP-P ID / Mobile)'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.primaryOrange,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 12,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                )
              else
                ...umpires.map((umpire) {
                  final umpReviews = mergedReviews
                      .where((r) => r.umpireId == umpire.userId)
                      .toList();
                  final avgRating = MatchModel.averageRatingForUmpireFrom(
                    umpire.userId,
                    mergedReviews,
                  );
                  MatchUmpireReview? myReview;
                  if (currentUid != null) {
                    for (final r in umpReviews) {
                      if (r.reviewerId == currentUid) {
                        myReview = r;
                        break;
                      }
                    }
                  }

                  return _UmpireCard(
                    umpire: umpire,
                    reviews: umpReviews,
                    averageRating: avgRating,
                    myReview: myReview,
                    currentUid: currentUid,
                    participantIds: _participantIds,
                    onTapProfile: () => _openUmpireProfile(umpire),
                    onTapStar: (stars) => _openRateSheet(
                      umpire,
                      initialRating: stars,
                      existingReview: myReview,
                    ),
                  );
                }),
            ],
          ),
        );
      },
    );
  }
}

class _UmpireCard extends StatelessWidget {
  final MatchUmpire umpire;
  final List<MatchUmpireReview> reviews;
  final double averageRating;
  final MatchUmpireReview? myReview;
  final String? currentUid;
  final Set<String> participantIds;
  final VoidCallback onTapProfile;
  final ValueChanged<int> onTapStar;

  const _UmpireCard({
    required this.umpire,
    required this.reviews,
    required this.averageRating,
    required this.myReview,
    required this.currentUid,
    required this.participantIds,
    required this.onTapProfile,
    required this.onTapStar,
  });

  @override
  Widget build(BuildContext context) {
    final th = ThemeHelper.of(context);
    final isSelf = currentUid != null && currentUid == umpire.userId;

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: th.cardBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: AppTheme.primaryOrange.withValues(alpha: 0.28),
        ),
        boxShadow: [
          BoxShadow(
            color: th.shadowColor,
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top profile row
          InkWell(
            onTap: onTapProfile,
            borderRadius: BorderRadius.circular(12),
            child: Row(
              children: [
                PlayerAvatarWidget(
                  profileImageUrl: umpire.profileImageUrl.isNotEmpty
                      ? umpire.profileImageUrl
                      : null,
                  playerId: umpire.userId,
                  playerName: umpire.name,
                  size: 50,
                  enableProfileView: false,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        umpire.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: th.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color:
                                  AppTheme.primaryOrange.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              umpire.role.toUpperCase(),
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                color: AppTheme.primaryOrange,
                              ),
                            ),
                          ),
                          if (umpire.spPId.isNotEmpty)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: th.containerColor,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                umpire.spPId,
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: th.textSecondary,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),

                // Overall star rating pill
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF8E1),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: const Color(0xFFF59E0B).withValues(alpha: 0.5),
                    ),
                  ),
                  child: Column(
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.star_rounded,
                            size: 16,
                            color: Color(0xFFF59E0B),
                          ),
                          const SizedBox(width: 3),
                          Text(
                            reviews.isEmpty
                                ? '--'
                                : averageRating.toStringAsFixed(1),
                            style: const TextStyle(
                              color: Color(0xFF92400E),
                              fontSize: 14,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ],
                      ),
                      Text(
                        '${reviews.length} ${reviews.length == 1 ? 'review' : 'reviews'}',
                        style: const TextStyle(
                          color: Color(0xFFB45309),
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 14),
          Divider(color: th.dividerColor, height: 1),
          const SizedBox(height: 12),

          // Star rating action box
          if (currentUid == null)
            Text(
              'Sign in to review this umpire with stars.',
              style: TextStyle(fontSize: 12, color: th.textSecondary),
            )
          else if (isSelf)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: th.containerColor,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                'You are assigned as an umpire for this match.',
                style: TextStyle(fontSize: 12, color: th.textSecondary),
              ),
            )
          else
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: th.containerColor,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          myReview != null
                              ? 'Your Rating (${myReview!.rating}/5 Stars)'
                              : 'Review Umpire by Stars',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            color: th.textPrimary,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: () =>
                            onTapStar(myReview?.rating ?? 5),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: Text(
                          myReview != null ? 'Edit Review' : 'Write Note',
                          style: const TextStyle(
                            color: AppTheme.primaryOrange,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: List.generate(5, (idx) {
                      final starValue = idx + 1;
                      final filled =
                          myReview != null && starValue <= myReview!.rating;
                      return IconButton(
                        onPressed: () => onTapStar(starValue),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 40,
                          minHeight: 36,
                        ),
                        icon: Icon(
                          filled
                              ? Icons.star_rounded
                              : Icons.star_outline_rounded,
                          size: 30,
                          color: filled
                              ? const Color(0xFFF59E0B)
                              : th.textSecondary.withValues(alpha: 0.6),
                        ),
                      );
                    }),
                  ),
                ],
              ),
            ),

          // Player Reviews List
          if (reviews.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text(
              'PLAYER REVIEWS',
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.8,
                color: th.textSecondary,
              ),
            ),
            const SizedBox(height: 8),
            ...reviews.map((r) {
              final isMatchPlayer = participantIds.contains(r.reviewerId);
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: th.scaffoldBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: th.borderColor),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Row(
                            children: [
                              Flexible(
                                child: Text(
                                  r.reviewerName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12.5,
                                    color: th.textPrimary,
                                  ),
                                ),
                              ),
                              if (isMatchPlayer) ...[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF10B981)
                                        .withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: const Text(
                                    'PLAYER',
                                    style: TextStyle(
                                      color: Color(0xFF10B981),
                                      fontSize: 9,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        Text(
                          DateFormat('dd MMM').format(r.createdAt),
                          style: TextStyle(
                            fontSize: 10,
                            color: th.textSecondary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: List.generate(
                        5,
                        (i) => Icon(
                          i < r.rating
                              ? Icons.star_rounded
                              : Icons.star_border_rounded,
                          size: 14,
                          color: const Color(0xFFF59E0B),
                        ),
                      ),
                    ),
                    if (r.comment.isNotEmpty) ...[
                      const SizedBox(height: 5),
                      Text(
                        r.comment,
                        style: TextStyle(
                          fontSize: 12,
                          color: th.textPrimary,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ],
                ),
              );
            }),
          ],
        ],
      ),
    );
  }
}

class _RateUmpireSheet extends StatefulWidget {
  final String matchId;
  final MatchUmpire umpire;
  final String reviewerId;
  final String reviewerName;
  final int initialRating;
  final String initialComment;

  const _RateUmpireSheet({
    required this.matchId,
    required this.umpire,
    required this.reviewerId,
    required this.reviewerName,
    required this.initialRating,
    required this.initialComment,
  });

  @override
  State<_RateUmpireSheet> createState() => _RateUmpireSheetState();
}

class _RateUmpireSheetState extends State<_RateUmpireSheet> {
  static const List<String> _quickTags = [
    'Fair Decisions',
    'Calm & Clear',
    'Great Signals',
    'Good Match Control',
  ];

  static const Map<int, String> _ratingLabels = {
    1: 'Needs Improvement',
    2: 'Below Average',
    3: 'Good Umpiring',
    4: 'Great Decision Making',
    5: 'Outstanding Umpire!',
  };

  late int _rating;
  late TextEditingController _commentCtrl;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _rating = widget.initialRating.clamp(1, 5);
    _commentCtrl = TextEditingController(text: widget.initialComment);
  }

  @override
  void dispose() {
    _commentCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    setState(() => _submitting = true);
    try {
      await FirebaseDataService.instance.submitUmpireReview(
        matchId: widget.matchId,
        umpireId: widget.umpire.userId,
        reviewerId: widget.reviewerId,
        reviewerName: widget.reviewerName,
        rating: _rating,
        comment: _commentCtrl.text.trim(),
      );
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Submitted $_rating-star review for ${widget.umpire.name}',
          ),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not save review: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final th = ThemeHelper.of(context);
    return Container(
      decoration: BoxDecoration(
        color: th.cardBg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(
        20,
        14,
        20,
        MediaQuery.of(context).viewInsets.bottom + 22,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: th.textSecondary.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(100),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Rate ${widget.umpire.name}',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: th.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              _ratingLabels[_rating] ?? '',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: Color(0xFFF59E0B),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(5, (index) {
                final value = index + 1;
                final filled = value <= _rating;
                return IconButton(
                  onPressed: () => setState(() => _rating = value),
                  iconSize: 40,
                  icon: Icon(
                    filled ? Icons.star_rounded : Icons.star_outline_rounded,
                    color: filled
                        ? const Color(0xFFF59E0B)
                        : th.textSecondary.withValues(alpha: 0.5),
                  ),
                );
              }),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              alignment: WrapAlignment.center,
              children: _quickTags.map((tag) {
                return ActionChip(
                  label: Text(tag, style: const TextStyle(fontSize: 11.5)),
                  onPressed: () {
                    final cur = _commentCtrl.text.trim();
                    if (cur.contains(tag)) return;
                    _commentCtrl.text = cur.isEmpty ? tag : '$cur • $tag';
                  },
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _commentCtrl,
              maxLength: 300,
              maxLines: 3,
              decoration: InputDecoration(
                labelText: 'Review Note (Optional)',
                hintText: 'Share quick feedback on umpiring decisions...',
                filled: true,
                fillColor: th.containerColor,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            const SizedBox(height: 14),
            ElevatedButton.icon(
              onPressed: _submitting ? null : _submit,
              icon: _submitting
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.star_rounded),
              label: Text(
                'Submit $_rating-Star Review',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primaryOrange,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
