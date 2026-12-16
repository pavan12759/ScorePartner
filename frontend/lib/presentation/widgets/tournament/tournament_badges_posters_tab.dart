import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:scorepatner/core/theme/app_theme.dart';
import 'package:scorepatner/data/models/team_model.dart';
import 'package:scorepatner/data/services/ai_service.dart';
import 'package:scorepatner/data/services/firebase_data_service.dart';
import 'package:scorepatner/presentation/providers/auth_provider.dart';
import 'package:scorepatner/presentation/widgets/player_avatar_widget.dart';
import 'package:scorepatner/presentation/widgets/tournament/performer_poster_widget.dart';

class _RosterQuickPick {
  final String playerId;
  final String playerName;
  final String teamName;

  const _RosterQuickPick({
    required this.playerId,
    required this.playerName,
    required this.teamName,
  });
}

/// Tournament "Badges & Posters" tab showing Top Performer Award Badges
/// and AI/Studio generated performer posters created from player photos.
class TournamentBadgesPostersTab extends StatelessWidget {
  final TournamentModel tournament;
  final Map<String, TeamModel> teamsMap;
  final bool canManage;

  const TournamentBadgesPostersTab({
    super.key,
    required this.tournament,
    required this.teamsMap,
    required this.canManage,
  });

  List<_RosterQuickPick> _collectQuickPicks() {
    final seen = <String>{};
    final list = <_RosterQuickPick>[];

    void addCandidate(String id, String name, String teamName) {
      final cleanName = name.trim();
      if (cleanName.isEmpty) return;
      final key = id.isNotEmpty ? id : cleanName.toLowerCase();
      if (!seen.add(key)) return;
      list.add(_RosterQuickPick(
        playerId: id,
        playerName: cleanName,
        teamName: teamName,
      ));
    }

    for (final e in [
      ...tournament.topRunScorers,
      ...tournament.topWicketTakers,
      ...tournament.topSixHitters,
      ...tournament.topFourHitters,
      ...tournament.bestEconomy,
    ]) {
      addCandidate(e.playerId, e.playerName, e.teamName);
    }

    for (final team in teamsMap.values) {
      for (final p in team.players) {
        addCandidate(p.userId, p.name, team.name);
      }
    }

    return list;
  }

  void _openCreator(
    BuildContext context, {
    TournamentPerformerAward? award,
  }) {
    final quickPicks = _collectQuickPicks();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => _PerformerPosterCreatorSheet(
        tournament: tournament,
        initialAward: award,
        quickPicks: quickPicks,
        canManage: canManage,
      ),
    );
  }

  void _openPosterViewer(
    BuildContext context,
    TournamentPerformerPoster poster,
  ) {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black87,
      builder: (_) => _PosterViewerDialog(
        tournament: tournament,
        poster: poster,
        canManage: canManage,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final th = ThemeHelper.of(context);
    final awards = extractTournamentPerformerAwards(tournament);
    final posters = tournament.performerPosters;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Hero AI Poster Studio Card
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFF0F172A),
                  Color(0xFF1E293B),
                  Color(0xFF431407),
                ],
              ),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: AppTheme.primaryOrange.withValues(alpha: 0.4),
              ),
              boxShadow: [
                BoxShadow(
                  color: AppTheme.primaryOrange.withValues(alpha: 0.14),
                  blurRadius: 20,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [AppTheme.primaryOrange, Color(0xFFFFB703)],
                        ),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(
                        Icons.auto_awesome_rounded,
                        color: Colors.white,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'AI PERFORMER POSTER STUDIO',
                            style: TextStyle(
                              color: Color(0xFFFFD166),
                              fontSize: 12,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 1.0,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Add any player photo & create a ChatGPT-style award poster',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.85),
                              fontSize: 12.5,
                              height: 1.3,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () => _openCreator(
                      context,
                      award: awards.firstWhere(
                        (a) => a.isAssigned,
                        orElse: () => awards.first,
                      ),
                    ),
                    icon: const Icon(Icons.add_photo_alternate_rounded),
                    label: const Text(
                      'Add Photo & Make Poster',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primaryOrange,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 22),

          // Section 1: Award Badges Grid
          Row(
            children: [
              const Icon(
                Icons.workspace_premium_rounded,
                color: Color(0xFFFFB703),
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'TOP PERFORMER BADGES',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.0,
                    color: th.textPrimary,
                  ),
                ),
              ),
              Text(
                'Tap to posterize',
                style: TextStyle(
                  fontSize: 11,
                  color: th.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: awards.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              childAspectRatio: 0.84,
            ),
            itemBuilder: (ctx, index) {
              final award = awards[index];
              return _AwardBadgeTile(
                award: award,
                onCreatePoster: () => _openCreator(context, award: award),
              );
            },
          ),

          const SizedBox(height: 24),

          // Section 2: Published Posters Wall
          Row(
            children: [
              const Icon(
                Icons.photo_library_rounded,
                color: AppTheme.primaryOrange,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'TOURNAMENT POSTERS (${posters.length})',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.0,
                    color: th.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          if (posters.isEmpty)
            Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: th.cardBg,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: th.borderColor),
              ),
              child: Column(
                children: [
                  Icon(
                    Icons.collections_bookmark_rounded,
                    size: 42,
                    color: th.textSecondary.withValues(alpha: 0.6),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'No Saved Posters Yet',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: th.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    canManage
                        ? 'Create a poster from any badge above and tap "Save to Tournament" to showcase your stars here.'
                        : 'Organizers can publish official performer posters here. Meanwhile, tap any badge above to create, save, or share your own!',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      color: th.textSecondary,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            )
          else
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: posters.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
                childAspectRatio: 0.68,
              ),
              itemBuilder: (ctx, index) {
                final poster = posters[index];
                return _SavedPosterGridCard(
                  poster: poster,
                  onTap: () => _openPosterViewer(context, poster),
                );
              },
            ),
        ],
      ),
    );
  }
}

class _AwardBadgeTile extends StatelessWidget {
  final TournamentPerformerAward award;
  final VoidCallback onCreatePoster;

  const _AwardBadgeTile({
    required this.award,
    required this.onCreatePoster,
  });

  @override
  Widget build(BuildContext context) {
    final th = ThemeHelper.of(context);
    final accent = award.accentColor;

    return InkWell(
      onTap: onCreatePoster,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: th.cardBg,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: accent.withValues(alpha: award.isAssigned ? 0.45 : 0.2),
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: accent.withValues(alpha: 0.08),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Badge emblem + Award Title
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.16),
                    shape: BoxShape.circle,
                    border: Border.all(color: accent.withValues(alpha: 0.45)),
                  ),
                  child: Icon(award.icon, size: 15, color: accent),
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        award.title.toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w900,
                          color: accent,
                          letterSpacing: 0.4,
                        ),
                      ),
                      Text(
                        award.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 9.5,
                          color: th.textSecondary,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),

            const Spacer(),

            // Player Avatar + Name
            Row(
              children: [
                PlayerAvatarWidget(
                  playerId: award.isAssigned ? award.playerId : null,
                  playerName: award.playerName,
                  size: 36,
                  enableProfileView: false,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        award.playerName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: th.textPrimary,
                        ),
                      ),
                      if (award.teamName.isNotEmpty)
                        Text(
                          award.teamName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10,
                            color: th.textSecondary,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),

            const SizedBox(height: 8),

            // Stat Pill
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                award.statText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: accent,
                  fontSize: 11,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),

            const SizedBox(height: 8),

            // Action CTA row
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 6),
              decoration: BoxDecoration(
                color: AppTheme.primaryOrange.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.add_a_photo_rounded,
                    size: 13,
                    color: AppTheme.primaryOrange,
                  ),
                  SizedBox(width: 5),
                  Text(
                    'Make Poster',
                    style: TextStyle(
                      color: AppTheme.primaryOrange,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SavedPosterGridCard extends StatelessWidget {
  final TournamentPerformerPoster poster;
  final VoidCallback onTap;

  const _SavedPosterGridCard({
    required this.poster,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final provider = posterImageProviderFromUrl(poster.imageUrl);

    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: AppTheme.primaryOrange.withValues(alpha: 0.3),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.18),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(15),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (provider != null)
                Image(image: provider, fit: BoxFit.cover)
              else
                Container(
                  color: const Color(0xFF0F172A),
                  child: const Center(
                    child: Icon(Icons.broken_image, color: Colors.white54),
                  ),
                ),

              // AI / Studio pill
              Positioned(
                top: 8,
                right: 8,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.7),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: poster.isAiGenerated
                          ? const Color(0xFFFFD700)
                          : Colors.white54,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        poster.isAiGenerated
                            ? Icons.auto_awesome_rounded
                            : Icons.palette_rounded,
                        size: 10,
                        color: poster.isAiGenerated
                            ? const Color(0xFFFFD700)
                            : Colors.white,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        poster.isAiGenerated ? 'AI' : 'STUDIO',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 9,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Bottom scrim info
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(10, 22, 10, 10),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.transparent,
                        Colors.black.withValues(alpha: 0.88),
                      ],
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        poster.awardTitle.toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xFFFFD166),
                          fontSize: 9.5,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.6,
                        ),
                      ),
                      Text(
                        poster.playerName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      if (poster.statText.isNotEmpty)
                        Text(
                          poster.statText,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.78),
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PosterViewerDialog extends StatefulWidget {
  final TournamentModel tournament;
  final TournamentPerformerPoster poster;
  final bool canManage;

  const _PosterViewerDialog({
    required this.tournament,
    required this.poster,
    required this.canManage,
  });

  @override
  State<_PosterViewerDialog> createState() => _PosterViewerDialogState();
}

class _PosterViewerDialogState extends State<_PosterViewerDialog> {
  bool _busy = false;

  Future<Uint8List?> _loadPosterBytes() async {
    final url = widget.poster.imageUrl.trim();
    if (url.startsWith('data:image')) {
      final commaIdx = url.indexOf(',');
      if (commaIdx != -1) {
        return base64Decode(url.substring(commaIdx + 1).trim());
      }
    }
    if (url.startsWith('http://') || url.startsWith('https://')) {
      final res = await http.get(Uri.parse(url)).timeout(
            const Duration(seconds: 20),
          );
      if (res.statusCode == 200) return res.bodyBytes;
    }
    return null;
  }

  Future<void> _saveToGallery() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final bytes = await _loadPosterBytes();
      if (bytes == null) throw Exception('Poster image unavailable');
      await savePosterPngToGallery(
        bytes,
        fileNamePrefix: widget.poster.playerName,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Poster saved to phone gallery!'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not save poster: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _share() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final bytes = await _loadPosterBytes();
      if (bytes == null) throw Exception('Poster image unavailable');
      final statPart =
          widget.poster.statText.isNotEmpty ? ' (${widget.poster.statText})' : '';
      await sharePosterPng(
        bytes,
        fileNamePrefix: widget.poster.playerName,
        caption:
            '🏆 ${widget.poster.awardTitle}: ${widget.poster.playerName}$statPart\n${widget.tournament.name} • ScorePartner',
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not share poster: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove Poster?'),
        content: Text(
          'Remove ${widget.poster.playerName}\'s ${widget.poster.awardTitle} poster from ${widget.tournament.name}?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;

    setState(() => _busy = true);
    final ok = await FirebaseDataService.instance.deleteTournamentPerformerPoster(
      widget.tournament.id,
      widget.poster.id,
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) {
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Poster removed from tournament')),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not delete poster'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = posterImageProviderFromUrl(widget.poster.imageUrl);

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (widget.canManage)
                IconButton(
                  onPressed: _busy ? null : _delete,
                  icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                  tooltip: 'Delete Poster',
                ),
              IconButton(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close, color: Colors.white, size: 28),
              ),
            ],
          ),
          Flexible(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: AspectRatio(
                aspectRatio: 3 / 4,
                child: provider != null
                    ? Image(image: provider, fit: BoxFit.cover)
                    : Container(
                        color: const Color(0xFF0F172A),
                        child: const Center(
                          child: Icon(Icons.broken_image, color: Colors.white54),
                        ),
                      ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _busy ? null : _saveToGallery,
                  icon: const Icon(Icons.download_rounded),
                  label: const Text('Save'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Colors.white54),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: _busy ? null : _share,
                  icon: const Icon(Icons.share_rounded),
                  label: const Text('Share'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primaryOrange,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PerformerPosterCreatorSheet extends StatefulWidget {
  final TournamentModel tournament;
  final TournamentPerformerAward? initialAward;
  final List<_RosterQuickPick> quickPicks;
  final bool canManage;

  const _PerformerPosterCreatorSheet({
    required this.tournament,
    this.initialAward,
    required this.quickPicks,
    required this.canManage,
  });

  @override
  State<_PerformerPosterCreatorSheet> createState() =>
      _PerformerPosterCreatorSheetState();
}

class _PerformerPosterCreatorSheetState
    extends State<_PerformerPosterCreatorSheet> {
  static const List<Map<String, String>> _awardPresets = [
    {'key': 'mvp', 'title': 'Tournament MVP'},
    {'key': 'best_batsman', 'title': 'Orange Cap'},
    {'key': 'best_bowler', 'title': 'Purple Cap'},
    {'key': 'most_sixes', 'title': 'Sixer King'},
    {'key': 'most_fours', 'title': 'Boundary Boss'},
    {'key': 'best_economy', 'title': 'Economy Ace'},
    {'key': 'motm', 'title': 'Player of the Match'},
    {'key': 'champion', 'title': 'Champion Hero'},
  ];

  final GlobalKey _studioBoundaryKey = GlobalKey();
  final ImagePicker _picker = ImagePicker();

  late TextEditingController _playerNameCtrl;
  late TextEditingController _teamNameCtrl;
  late TextEditingController _statTextCtrl;

  late String _selectedAwardKey;
  late String _selectedAwardTitle;
  String _selectedPlayerId = '';
  String? _profilePhotoUrl;
  Uint8List? _addedPhotoBytes;
  String _addedPhotoMime = 'image/jpeg';

  PerformerPosterStyle _selectedStyle = PerformerPosterStyle.magazine;
  Uint8List? _aiGeneratedBytes;
  String? _aiModelUsed;
  String? _statusNotice;
  bool _isGeneratingAi = false;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final initAward = widget.initialAward;
    _selectedAwardKey = initAward?.key ?? 'mvp';
    _selectedAwardTitle = initAward?.title ?? 'Tournament MVP';
    _selectedPlayerId =
        (initAward?.isAssigned ?? false) ? initAward!.playerId : '';

    final initialName = (initAward != null &&
            initAward.isAssigned &&
            initAward.playerName != 'TBA')
        ? initAward.playerName
        : (widget.quickPicks.isNotEmpty
            ? widget.quickPicks.first.playerName
            : '');
    final initialTeam = (initAward != null && initAward.isAssigned)
        ? initAward.teamName
        : (widget.quickPicks.isNotEmpty
            ? widget.quickPicks.first.teamName
            : '');
    final initialStat = (initAward != null && initAward.isAssigned)
        ? initAward.statText
        : '';

    _playerNameCtrl = TextEditingController(text: initialName);
    _teamNameCtrl = TextEditingController(text: initialTeam);
    _statTextCtrl = TextEditingController(text: initialStat);

    if (_selectedPlayerId.isEmpty && widget.quickPicks.isNotEmpty) {
      _selectedPlayerId = widget.quickPicks.first.playerId;
    }
    if (_selectedPlayerId.isNotEmpty) {
      _loadProfilePhoto(_selectedPlayerId);
    }
  }

  @override
  void dispose() {
    _playerNameCtrl.dispose();
    _teamNameCtrl.dispose();
    _statTextCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadProfilePhoto(String playerId) async {
    if (playerId.isEmpty) return;
    try {
      final user = await FirebaseDataService.instance.findUserByAnyId(playerId);
      if (mounted && user != null && user.profileImageUrl.isNotEmpty) {
        setState(() {
          _profilePhotoUrl = user.profileImageUrl;
        });
      }
    } catch (_) {}
  }

  Future<void> _pickPhoto(ImageSource source) async {
    try {
      final picked = await _picker.pickImage(
        source: source,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 85,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      final lower = picked.name.toLowerCase();
      final mime = lower.endsWith('.png')
          ? 'image/png'
          : (lower.endsWith('.webp') ? 'image/webp' : 'image/jpeg');

      if (!mounted) return;
      setState(() {
        _addedPhotoBytes = bytes;
        _addedPhotoMime = mime;
        _aiGeneratedBytes = null;
        _statusNotice = null;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not load photo: $e')),
        );
      }
    }
  }

  Future<Uint8List?> _resolveInputPhotoBytes() async {
    if (_addedPhotoBytes != null && _addedPhotoBytes!.isNotEmpty) {
      return _addedPhotoBytes;
    }
    final url = _profilePhotoUrl?.trim() ?? '';
    if (url.isEmpty) return null;
    if (url.startsWith('data:image')) {
      final commaIdx = url.indexOf(',');
      if (commaIdx != -1) {
        try {
          return base64Decode(url.substring(commaIdx + 1).trim());
        } catch (_) {}
      }
    }
    if (url.startsWith('http://') || url.startsWith('https://')) {
      try {
        final res = await http
            .get(Uri.parse(url))
            .timeout(const Duration(seconds: 10));
        if (res.statusCode == 200) return res.bodyBytes;
      } catch (_) {}
    }
    return null;
  }

  Future<void> _generateAiPoster() async {
    final playerName = _playerNameCtrl.text.trim();
    if (playerName.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter player name first')),
      );
      return;
    }

    setState(() {
      _isGeneratingAi = true;
      _statusNotice = null;
    });

    try {
      final inputBytes = await _resolveInputPhotoBytes();
      final mime = _addedPhotoBytes != null ? _addedPhotoMime : 'image/png';
      final result = await ScorePartnerAIService.instance.generatePerformerPoster(
        playerName: playerName,
        teamName: _teamNameCtrl.text.trim(),
        tournamentName: widget.tournament.name,
        location: widget.tournament.location,
        awardTitle: _selectedAwardTitle,
        statText: _statTextCtrl.text.trim(),
        style: _selectedStyle.id,
        photoBytes: inputBytes,
        mimeType: mime,
      );

      if (!mounted) return;
      setState(() {
        _aiGeneratedBytes = result.imageBytes;
        _aiModelUsed = result.model;
        _isGeneratingAi = false;
        _statusNotice = 'AI poster generated in ChatGPT style!';
      });
    } catch (e) {
      // Seamless fallback to local studio render if AI image endpoint is
      // unconfigured, rate-limited, or offline.
      if (!mounted) return;
      setState(() {
        _aiGeneratedBytes = null;
        _aiModelUsed = null;
        _isGeneratingAi = false;
        _statusNotice =
            'AI image unavailable right now — Instant Studio Poster is ready below!';
      });
    }
  }

  Future<Uint8List?> _getActivePosterPng() async {
    if (_aiGeneratedBytes != null && _aiGeneratedBytes!.isNotEmpty) {
      return _aiGeneratedBytes;
    }
    return capturePosterBoundaryPng(_studioBoundaryKey, pixelRatio: 3.0);
  }

  Future<void> _saveToGallery() async {
    if (_isSaving) return;
    setState(() => _isSaving = true);
    try {
      final bytes = await _getActivePosterPng();
      if (bytes == null) throw Exception('Poster preview not ready yet');
      await savePosterPngToGallery(
        bytes,
        fileNamePrefix: _playerNameCtrl.text.trim(),
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Poster saved to phone gallery!'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not save to gallery: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _sharePoster() async {
    if (_isSaving) return;
    setState(() => _isSaving = true);
    try {
      final bytes = await _getActivePosterPng();
      if (bytes == null) throw Exception('Poster preview not ready yet');
      final stat = _statTextCtrl.text.trim();
      await sharePosterPng(
        bytes,
        fileNamePrefix: _playerNameCtrl.text.trim(),
        caption:
            '🏆 $_selectedAwardTitle: ${_playerNameCtrl.text.trim()}${stat.isNotEmpty ? ' ($stat)' : ''}\n${widget.tournament.name} • ScorePartner',
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not share poster: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _saveToTournament() async {
    final playerName = _playerNameCtrl.text.trim();
    if (playerName.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter player name first')),
      );
      return;
    }
    if (_isSaving) return;
    final uid =
        Provider.of<AuthProvider>(context, listen: false).user?.uid ?? '';
    setState(() => _isSaving = true);

    try {
      final bytes = await _getActivePosterPng();
      if (bytes == null) throw Exception('Could not render poster image');

      final poster = TournamentPerformerPoster(
        id: 'poster_${DateTime.now().millisecondsSinceEpoch}',
        playerId: _selectedPlayerId,
        playerName: playerName,
        teamName: _teamNameCtrl.text.trim(),
        awardKey: _selectedAwardKey,
        awardTitle: _selectedAwardTitle,
        statText: _statTextCtrl.text.trim(),
        style: _selectedStyle.id,
        imageUrl: '',
        isAiGenerated: _aiGeneratedBytes != null,
        createdBy: uid,
        createdAt: DateTime.now(),
      );

      await FirebaseDataService.instance.saveTournamentPerformerPoster(
        widget.tournament.id,
        poster,
        bytes,
      );

      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Poster saved to tournament Badges & Posters!'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not save poster: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final th = ThemeHelper.of(context);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final hasAnyPhoto = _addedPhotoBytes != null ||
        (_profilePhotoUrl != null && _profilePhotoUrl!.isNotEmpty);

    return Container(
      decoration: BoxDecoration(
        color: th.cardBg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Padding(
        padding: EdgeInsets.only(bottom: bottomInset),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Drag Handle & Header
              Center(
                child: Container(
                  width: 42,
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
                    Icons.auto_awesome_rounded,
                    color: AppTheme.primaryOrange,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Performer Poster Studio',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: th.textPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: Icon(Icons.close, color: th.textSecondary),
                  ),
                ],
              ),

              const SizedBox(height: 8),

              // 3:4 Live / AI Poster Preview
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 270),
                  child: Stack(
                    children: [
                      if (_aiGeneratedBytes != null)
                        ClipRRect(
                          borderRadius: BorderRadius.circular(16),
                          child: AspectRatio(
                            aspectRatio: 3 / 4,
                            child: Image.memory(
                              _aiGeneratedBytes!,
                              fit: BoxFit.cover,
                            ),
                          ),
                        )
                      else
                        RepaintBoundary(
                          key: _studioBoundaryKey,
                          child: PerformerPosterArtwork(
                            playerName: _playerNameCtrl.text,
                            teamName: _teamNameCtrl.text,
                            tournamentName: widget.tournament.name,
                            location: widget.tournament.location,
                            awardTitle: _selectedAwardTitle,
                            statText: _statTextCtrl.text,
                            style: _selectedStyle,
                            photoBytes: _addedPhotoBytes,
                            fallbackPhotoUrl: _profilePhotoUrl,
                            year: widget.tournament.startDate.year,
                          ),
                        ),

                      if (_aiGeneratedBytes != null)
                        Positioned(
                          top: 8,
                          right: 8,
                          child: GestureDetector(
                            onTap: () => setState(() {
                              _aiGeneratedBytes = null;
                              _aiModelUsed = null;
                            }),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black87,
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: const Color(0xFFFFD700)),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.auto_awesome,
                                    size: 12,
                                    color: Color(0xFFFFD700),
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    _aiModelUsed?.contains('flash') == true
                                        ? 'AI • Studio Switch'
                                        : 'AI • Studio',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),

                      if (_isGeneratingAi)
                        Positioned.fill(
                          child: Container(
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.72),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: const Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                CircularProgressIndicator(
                                  color: AppTheme.primaryOrange,
                                ),
                                SizedBox(height: 12),
                                Text(
                                  'Crafting ChatGPT-Style AI Poster...',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),

              if (_statusNotice != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.primaryOrange.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: AppTheme.primaryOrange.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Text(
                    _statusNotice!,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: th.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],

              const SizedBox(height: 14),

              // Add Photo Bar
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _pickPhoto(ImageSource.gallery),
                      icon: const Icon(Icons.photo_library_rounded, size: 18),
                      label: Text(
                        _addedPhotoBytes != null ? 'Change Photo' : 'Add Photo',
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.primaryOrange,
                        side: const BorderSide(color: AppTheme.primaryOrange),
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _pickPhoto(ImageSource.camera),
                      icon: const Icon(Icons.camera_alt_rounded, size: 18),
                      label: const Text('Camera'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: th.textPrimary,
                        side: BorderSide(color: th.borderColor),
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                  if (_addedPhotoBytes != null) ...[
                    const SizedBox(width: 6),
                    IconButton(
                      onPressed: () => setState(() {
                        _addedPhotoBytes = null;
                        _aiGeneratedBytes = null;
                      }),
                      icon: const Icon(Icons.delete_outline, color: Colors.red),
                      tooltip: 'Remove custom photo',
                    ),
                  ],
                ],
              ),

              if (!hasAnyPhoto)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    'Tip: Add a gallery/camera photo of the player for the best ChatGPT-style poster.',
                    style: TextStyle(fontSize: 11, color: th.textSecondary),
                  ),
                ),

              const SizedBox(height: 14),

              // Poster Theme Chips
              Text(
                'Poster Look',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: th.textSecondary,
                ),
              ),
              const SizedBox(height: 6),
              SizedBox(
                height: 38,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: PerformerPosterStyle.values.map((style) {
                    final selected = style == _selectedStyle;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(style.label),
                        selected: selected,
                        selectedColor:
                            style.accent.withValues(alpha: 0.22),
                        onSelected: (_) {
                          setState(() {
                            _selectedStyle = style;
                            _aiGeneratedBytes = null;
                          });
                        },
                      ),
                    );
                  }).toList(),
                ),
              ),

              const SizedBox(height: 12),

              // Award Badge Selector
              Text(
                'Award Badge',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: th.textSecondary,
                ),
              ),
              const SizedBox(height: 6),
              SizedBox(
                height: 36,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: _awardPresets.map((item) {
                    final selected = _selectedAwardKey == item['key'];
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(item['title']!),
                        selected: selected,
                        selectedColor:
                            AppTheme.primaryOrange.withValues(alpha: 0.22),
                        onSelected: (_) {
                          setState(() {
                            _selectedAwardKey = item['key']!;
                            _selectedAwardTitle = item['title']!;
                            _aiGeneratedBytes = null;
                          });
                        },
                      ),
                    );
                  }).toList(),
                ),
              ),

              if (widget.quickPicks.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  'Quick Pick Tournament Player',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: th.textSecondary,
                  ),
                ),
                const SizedBox(height: 6),
                SizedBox(
                  height: 36,
                  child: ListView.builder(
                    scrollDirection: Axis.horizontal,
                    itemCount: widget.quickPicks.length,
                    itemBuilder: (_, i) {
                      final pick = widget.quickPicks[i];
                      final isCur = _playerNameCtrl.text.trim().toLowerCase() ==
                          pick.playerName.toLowerCase();
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ActionChip(
                          label: Text(pick.playerName),
                          backgroundColor: isCur
                              ? AppTheme.primaryOrange.withValues(alpha: 0.2)
                              : null,
                          onPressed: () {
                            setState(() {
                              _selectedPlayerId = pick.playerId;
                              _playerNameCtrl.text = pick.playerName;
                              _teamNameCtrl.text = pick.teamName;
                              _profilePhotoUrl = null;
                              _aiGeneratedBytes = null;
                            });
                            if (pick.playerId.isNotEmpty) {
                              _loadProfilePhoto(pick.playerId);
                            }
                          },
                        ),
                      );
                    },
                  ),
                ),
              ],

              const SizedBox(height: 12),

              // Text Fields
              TextField(
                controller: _playerNameCtrl,
                onChanged: (_) => setState(() => _aiGeneratedBytes = null),
                decoration: InputDecoration(
                  labelText: 'Player Name',
                  filled: true,
                  fillColor: th.containerColor,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _teamNameCtrl,
                      onChanged: (_) => setState(() => _aiGeneratedBytes = null),
                      decoration: InputDecoration(
                        labelText: 'Team Name',
                        filled: true,
                        fillColor: th.containerColor,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _statTextCtrl,
                      onChanged: (_) => setState(() => _aiGeneratedBytes = null),
                      decoration: InputDecoration(
                        labelText: 'Highlight Stat',
                        hintText: 'e.g. 412 RUNS',
                        filled: true,
                        fillColor: th.containerColor,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 16),

              // Primary AI Generation Button
              ElevatedButton.icon(
                onPressed: _isGeneratingAi ? null : _generateAiPoster,
                icon: const Icon(Icons.auto_awesome_rounded),
                label: Text(
                  _aiGeneratedBytes == null
                      ? 'Generate AI Poster (ChatGPT Style)'
                      : 'Regenerate AI Poster',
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

              const SizedBox(height: 10),

              // Export / Publish Actions Row
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _isSaving ? null : _saveToGallery,
                      icon: const Icon(Icons.download_rounded, size: 18),
                      label: const Text('Gallery'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: th.textPrimary,
                        side: BorderSide(color: th.borderColor),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _isSaving ? null : _sharePoster,
                      icon: const Icon(Icons.share_rounded, size: 18),
                      label: const Text('Share'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: th.textPrimary,
                        side: BorderSide(color: th.borderColor),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                ],
              ),

              if (widget.canManage) ...[
                const SizedBox(height: 10),
                ElevatedButton.icon(
                  onPressed: _isSaving ? null : _saveToTournament,
                  icon: _isSaving
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.bookmark_added_rounded),
                  label: const Text(
                    'Save to Tournament',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0F766E),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
