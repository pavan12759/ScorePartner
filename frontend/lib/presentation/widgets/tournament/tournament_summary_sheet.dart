import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/pdf_export_utils.dart';
import '../../../data/models/match_model.dart';
import '../../../data/models/team_model.dart';
import '../../../data/services/firebase_data_service.dart';
import '../../../data/services/tournament_summary_engine.dart';
import 'performer_poster_widget.dart';

/// Opens the owner/admin Tournament Summary Sheet modal with PNG & PDF export.
Future<void> showTournamentSummarySheet(
  BuildContext context, {
  required TournamentModel tournament,
  required Map<String, TeamModel> teamsMap,
  List<MatchModel>? initialMatches,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _TournamentSummaryModal(
      tournament: tournament,
      teamsMap: teamsMap,
      initialMatches: initialMatches,
    ),
  );
}

class _TournamentSummaryModal extends StatefulWidget {
  final TournamentModel tournament;
  final Map<String, TeamModel> teamsMap;
  final List<MatchModel>? initialMatches;

  const _TournamentSummaryModal({
    required this.tournament,
    required this.teamsMap,
    this.initialMatches,
  });

  @override
  State<_TournamentSummaryModal> createState() =>
      _TournamentSummaryModalState();
}

class _TournamentSummaryModalState extends State<_TournamentSummaryModal> {
  final GlobalKey _boundaryKey = GlobalKey();
  late final Future<TournamentSummaryData> _summaryFuture;
  bool _isBusy = false;

  @override
  void initState() {
    super.initState();
    _summaryFuture = _loadSummary();
  }

  Future<TournamentSummaryData> _loadSummary() async {
    final matchesById = <String, MatchModel>{
      for (final m in widget.initialMatches ?? const <MatchModel>[]) m.id: m,
    };

    // Fetch live matches linked by tournamentId.
    if (widget.tournament.id.isNotEmpty) {
      try {
        final streamed = await FirebaseDataService.instance
            .streamTournamentMatches(widget.tournament.id)
            .first;
        for (final m in streamed) {
          matchesById[m.id] = m;
        }
      } catch (e) {
        debugPrint('⚠️ Failed to fetch tournament matches by query: $e');
      }
    }

    // Backfill any legacy fixture matchIds not returned by tournamentId query.
    final missingIds = widget.tournament.fixtures
        .map((f) => f.matchId)
        .whereType<String>()
        .where((id) => id.isNotEmpty && !matchesById.containsKey(id))
        .toSet();
    if (missingIds.isNotEmpty) {
      final fetched = await Future.wait(
        missingIds.map((id) => FirebaseDataService.instance.getMatchById(id)),
      );
      for (final m in fetched) {
        if (m != null) matchesById[m.id] = m;
      }
    }

    return TournamentSummaryEngine.compute(
      tournament: widget.tournament,
      matches: matchesById.values.toList(),
      teamsMap: widget.teamsMap,
    );
  }

  String _buildCaption(TournamentSummaryData summary) {
    final lines = <String>[
      '${summary.tournamentName} — Tournament Summary (ScorePartner)',
    ];
    if (summary.championTeamName != null) {
      lines.add('Champion: ${summary.championTeamName}');
    }
    if (summary.mvps.isNotEmpty) {
      final mvpText = summary.mvps
          .map((p) => '${p.playerName} (${p.teamName})')
          .join(', ');
      lines.add(
        '${summary.mvps.length > 1 ? 'Co-MVPs (Tie)' : 'MVP'}: $mvpText',
      );
    }
    if (summary.tournamentId.isNotEmpty) {
      lines.add(AppConstants.tournamentUrl(summary.tournamentId));
    }
    return lines.join('\n');
  }

  Future<void> _export({
    required TournamentSummaryData summary,
    required bool asPdf,
    required bool share,
  }) async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    try {
      final Uint8List? png =
          await capturePosterBoundaryPng(_boundaryKey, pixelRatio: 3.0);
      if (png == null) throw Exception('Could not render summary sheet');
      final prefix = '${summary.tournamentName}_summary';
      final caption = _buildCaption(summary);

      if (asPdf) {
        final pdfBytes = await buildSinglePagePdfFromPng(png);
        if (share) {
          await sharePdfBytes(pdfBytes, fileNamePrefix: prefix, caption: caption);
        } else {
          await savePdfBytes(pdfBytes, fileNamePrefix: prefix, caption: caption);
        }
      } else {
        if (share) {
          await sharePosterPng(png, fileNamePrefix: prefix, caption: caption);
        } else {
          await savePosterPngToGallery(png, fileNamePrefix: prefix);
        }
      }

      if (!mounted) return;
      if (!share) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(asPdf ? 'Summary PDF ready!' : 'Summary image saved!'),
            backgroundColor: const Color(0xFF10B981),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Export failed: $e'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final th = ThemeHelper.of(context);
    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.94,
      ),
      decoration: BoxDecoration(
        color: th.scaffoldBg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 12, 8),
            child: Row(
              children: [
                const Icon(
                  Icons.summarize_rounded,
                  color: AppTheme.primaryOrange,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Tournament Summary Sheet',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: th.textPrimary,
                    ),
                  ),
                ),
                IconButton(
                  icon: Icon(Icons.close_rounded, color: th.textSecondary),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          Expanded(
            child: FutureBuilder<TournamentSummaryData>(
              future: _summaryFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(
                    child: CircularProgressIndicator(
                      color: AppTheme.primaryOrange,
                    ),
                  );
                }
                if (snapshot.hasError) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        'Could not load tournament stats: ${snapshot.error}',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: th.textSecondary),
                      ),
                    ),
                  );
                }
                final summary = snapshot.data;
                if (summary == null || !summary.hasAnyStats) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        'No completed match player statistics found yet.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: th.textSecondary),
                      ),
                    ),
                  );
                }

                return Column(
                  children: [
                    Expanded(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        child: Center(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: RepaintBoundary(
                              key: _boundaryKey,
                              child: TournamentSummarySheetCard(summary: summary),
                            ),
                          ),
                        ),
                      ),
                    ),
                    SafeArea(
                      top: false,
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
                        decoration: BoxDecoration(
                          color: th.cardBg,
                          border: Border(top: BorderSide(color: th.borderColor)),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton.icon(
                                    onPressed: _isBusy
                                        ? null
                                        : () => _export(
                                              summary: summary,
                                              asPdf: false,
                                              share: false,
                                            ),
                                    icon: const Icon(Icons.image_outlined, size: 17),
                                    label: const Text('Save PNG'),
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: AppTheme.primaryOrange,
                                      side: const BorderSide(
                                        color: AppTheme.primaryOrange,
                                      ),
                                      padding: const EdgeInsets.symmetric(vertical: 11),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: OutlinedButton.icon(
                                    onPressed: _isBusy
                                        ? null
                                        : () => _export(
                                              summary: summary,
                                              asPdf: true,
                                              share: false,
                                            ),
                                    icon: const Icon(
                                      Icons.picture_as_pdf_outlined,
                                      size: 17,
                                    ),
                                    label: const Text('Save PDF'),
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: const Color(0xFF0F172A),
                                      backgroundColor: th.isDark
                                          ? Colors.white.withValues(alpha: 0.9)
                                          : null,
                                      side: BorderSide(
                                        color: th.isDark
                                            ? Colors.white70
                                            : const Color(0xFF334155),
                                      ),
                                      padding: const EdgeInsets.symmetric(vertical: 11),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: ElevatedButton.icon(
                                    onPressed: _isBusy
                                        ? null
                                        : () => _export(
                                              summary: summary,
                                              asPdf: false,
                                              share: true,
                                            ),
                                    icon: _isBusy
                                        ? const SizedBox(
                                            width: 15,
                                            height: 15,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: Colors.white,
                                            ),
                                          )
                                        : const Icon(Icons.share_rounded, size: 17),
                                    label: const Text('Share Image'),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: AppTheme.primaryOrange,
                                      foregroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(vertical: 11),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: ElevatedButton.icon(
                                    onPressed: _isBusy
                                        ? null
                                        : () => _export(
                                              summary: summary,
                                              asPdf: true,
                                              share: true,
                                            ),
                                    icon: const Icon(
                                      Icons.picture_as_pdf_rounded,
                                      size: 17,
                                    ),
                                    label: const Text('Share PDF'),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFF0F172A),
                                      foregroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(vertical: 11),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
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
  }
}

/// Fixed-width printable ScorePartner Tournament Summary graphic for PNG & PDF export.
class TournamentSummarySheetCard extends StatelessWidget {
  final TournamentSummaryData summary;

  const TournamentSummarySheetCard({super.key, required this.summary});

  @override
  Widget build(BuildContext context) {
    final generatedAt = DateFormat('d MMM yyyy').format(DateTime.now());
    final srLabel = summary.minBallsForStrikeRate > 1
        ? 'Min ${summary.minBallsForStrikeRate} balls'
        : 'All batters';
    final econLabel = summary.minBallsForEconomy >= 6
        ? 'Min ${summary.minBallsForEconomy ~/ 6} ov'
        : 'All bowlers';

    return Container(
      width: 460,
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.14),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header Banner
            Container(
              padding: const EdgeInsets.fromLTRB(22, 20, 22, 18),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0xFF0F172A), Color(0xFF1E293B), Color(0xFF334155)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFFFF7A1A), Color(0xFFFF4D00)],
                          ),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Text(
                          'SCOREPARTNER',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 9.5,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 1.2,
                          ),
                        ),
                      ),
                      const Spacer(),
                      const Text(
                        'OFFICIAL SUMMARY SHEET',
                        style: TextStyle(
                          color: Color(0xFFFBBF24),
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.9,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    summary.tournamentName,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 21,
                      fontWeight: FontWeight.w900,
                      height: 1.18,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    [
                      if (summary.location.trim().isNotEmpty)
                        summary.location.trim(),
                      '${summary.completedMatchCount} Matches',
                      generatedAt,
                    ].join(' • '),
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.72),
                      fontSize: 10.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  if (summary.championTeamName != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: const Color(0xFFFBBF24).withValues(alpha: 0.45),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.emoji_events_rounded,
                            color: Color(0xFFFBBF24),
                            size: 16,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              summary.runnerUpTeamName != null
                                  ? 'Champion: ${summary.championTeamName}  •  Runner-up: ${summary.runnerUpTeamName}'
                                  : 'Champion: ${summary.championTeamName}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),

            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 1. MVP Hero Section
                  if (summary.mvps.isNotEmpty) _buildMvpHero(summary.mvps),
                  const SizedBox(height: 12),

                  // 2. Highlight Awards Grid (Best Strike Rate, Most Sixes, Most Fours)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: _HighlightAwardCard(
                          title: 'BEST STRIKE RATE',
                          subtitle: srLabel,
                          accent: const Color(0xFF0EA5E9),
                          leaders: summary.bestStrikeRateLeaders,
                          statFormatter: (p) =>
                              '${p.strikeRate.toStringAsFixed(1)} (${p.runs}/${p.ballsFaced})',
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _HighlightAwardCard(
                          title: 'MOST SIXES',
                          subtitle: 'Tournament Max',
                          accent: const Color(0xFF8B5CF6),
                          leaders: summary.mostSixesLeaders,
                          statFormatter: (p) => '${p.sixes} Sixes',
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _HighlightAwardCard(
                          title: 'MOST FOURS',
                          subtitle: 'Tournament Max',
                          accent: const Color(0xFFF59E0B),
                          leaders: summary.mostFoursLeaders,
                          statFormatter: (p) => '${p.fours} Fours',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // 3. Top 5 Batsmen (Runs)
                  _RankedTableCard(
                    title: 'TOP 5 BATSMEN • RUNS',
                    headerColor: const Color(0xFFEA580C),
                    entries: summary.topBatsmen,
                    primaryHeader: 'RUNS',
                    secondaryHeader: 'SR',
                    primaryValue: (p) => '${p.runs}',
                    secondaryValue: (p) =>
                        p.ballsFaced > 0 ? p.strikeRate.toStringAsFixed(1) : '-',
                    detailText: (p) => '${p.ballsFaced}b • ${p.fours}x4 • ${p.sixes}x6',
                  ),
                  const SizedBox(height: 12),

                  // 4. Top 5 Bowlers (Wickets)
                  _RankedTableCard(
                    title: 'TOP 5 BOWLERS • WICKETS',
                    headerColor: const Color(0xFF7C3AED),
                    entries: summary.topBowlers,
                    primaryHeader: 'WKTS',
                    secondaryHeader: 'ECON',
                    primaryValue: (p) => '${p.wickets}',
                    secondaryValue: (p) =>
                        p.ballsBowled > 0 ? p.economyRate.toStringAsFixed(2) : '-',
                    detailText: (p) => '${p.oversBowledDisplay} ov • ${p.runsConceded} runs',
                  ),
                  const SizedBox(height: 12),

                  // 5. Top 5 Bowlers (Economy Rate)
                  _RankedTableCard(
                    title: 'TOP 5 BOWLERS • ECONOMY ($econLabel)',
                    headerColor: const Color(0xFF059669),
                    entries: summary.topEconomyBowlers,
                    primaryHeader: 'ECON',
                    secondaryHeader: 'WKTS',
                    primaryValue: (p) => p.economyRate.toStringAsFixed(2),
                    secondaryValue: (p) => '${p.wickets}',
                    detailText: (p) => '${p.oversBowledDisplay} ov • ${p.runsConceded} runs',
                  ),
                ],
              ),
            ),

            // Footer
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
              color: const Color(0xFF0F172A),
              child: const Row(
                children: [
                  Expanded(
                    child: Text(
                      'MVP = Runs + (Wkts × 25) + (6s × 6) + (4s × 4)',
                      style: TextStyle(
                        color: Color(0xFF94A3B8),
                        fontSize: 9,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Text(
                    'Generated with ScorePartner',
                    style: TextStyle(
                      color: Color(0xFFFF8D48),
                      fontSize: 9.5,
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

  Widget _buildMvpHero(List<TournamentPlayerAggregate> mvps) {
    final isTie = mvps.length > 1;
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF1E293B), Color(0xFF0F172A)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: const Color(0xFFFBBF24),
          width: 1.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFFFBBF24), Color(0xFFF59E0B)],
                  ),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.workspace_premium_rounded,
                      color: Color(0xFF0F172A),
                      size: 13,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      isTie ? 'TOURNAMENT CO-MVP (TIE)' : 'TOURNAMENT MVP',
                      style: const TextStyle(
                        color: Color(0xFF0F172A),
                        fontSize: 9.5,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.7,
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              Text(
                '${mvps.first.mvpPoints} PTS',
                style: const TextStyle(
                  color: Color(0xFFFBBF24),
                  fontSize: 13,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ...mvps.map(
            (p) => Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          p.playerName,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 17,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        Text(
                          p.teamName,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.76),
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    '${p.runs}r • ${p.wickets}w • ${p.sixes}x6 • ${p.fours}x4',
                    style: const TextStyle(
                      color: Color(0xFFE2E8F0),
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HighlightAwardCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final Color accent;
  final List<TournamentPlayerAggregate> leaders;
  final String Function(TournamentPlayerAggregate) statFormatter;

  const _HighlightAwardCard({
    required this.title,
    required this.subtitle,
    required this.accent,
    required this.leaders,
    required this.statFormatter,
  });

  @override
  Widget build(BuildContext context) {
    final isTie = leaders.length > 1;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            isTie ? '$title (TIE)' : title,
            maxLines: 2,
            style: TextStyle(
              fontSize: 8.5,
              fontWeight: FontWeight.w900,
              color: accent,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 1),
          Text(
            subtitle,
            style: const TextStyle(
              fontSize: 8,
              fontWeight: FontWeight.w600,
              color: Color(0xFF94A3B8),
            ),
          ),
          const SizedBox(height: 6),
          if (leaders.isEmpty)
            const Text(
              '—',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: Color(0xFF94A3B8),
              ),
            )
          else ...[
            Text(
              statFormatter(leaders.first),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w900,
                color: Color(0xFF0F172A),
              ),
            ),
            const SizedBox(height: 3),
            ...leaders.take(3).map(
                  (p) => Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Text(
                      '${p.playerName} (${p.teamName})',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF475569),
                        height: 1.2,
                      ),
                    ),
                  ),
                ),
            if (leaders.length > 3)
              Text(
                '+${leaders.length - 3} more tied',
                style: const TextStyle(
                  fontSize: 8.5,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF64748B),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _RankedTableCard extends StatelessWidget {
  final String title;
  final Color headerColor;
  final List<RankedPlayerEntry> entries;
  final String primaryHeader;
  final String secondaryHeader;
  final String Function(TournamentPlayerAggregate) primaryValue;
  final String Function(TournamentPlayerAggregate) secondaryValue;
  final String Function(TournamentPlayerAggregate) detailText;

  const _RankedTableCard({
    required this.title,
    required this.headerColor,
    required this.entries,
    required this.primaryHeader,
    required this.secondaryHeader,
    required this.primaryValue,
    required this.secondaryValue,
    required this.detailText,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              color: headerColor,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 48,
                    child: Text(
                      primaryHeader,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 9,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 46,
                    child: Text(
                      secondaryHeader,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 9,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (entries.isEmpty)
              const Padding(
                padding: EdgeInsets.all(14),
                child: Text(
                  'No qualifying data yet',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
                ),
              )
            else
              ...entries.asMap().entries.map((mapEntry) {
                final idx = mapEntry.key;
                final r = mapEntry.value;
                final p = r.player;
                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: idx.isOdd ? const Color(0xFFF8FAFC) : Colors.white,
                    border: const Border(
                      bottom: BorderSide(
                        color: Color(0xFFF1F5F9),
                        width: 0.8,
                      ),
                    ),
                  ),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 26,
                        child: Text(
                          r.rankLabel,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w900,
                            color: r.rank == 1
                                ? headerColor
                                : const Color(0xFF64748B),
                          ),
                        ),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              p.playerName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF0F172A),
                              ),
                            ),
                            Text(
                              '${p.teamName} • ${detailText(p)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 9.2,
                                fontWeight: FontWeight.w500,
                                color: Color(0xFF64748B),
                              ),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(
                        width: 48,
                        child: Text(
                          primaryValue(p),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w900,
                            color: Color(0xFF0F172A),
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      SizedBox(
                        width: 46,
                        child: Text(
                          secondaryValue(p),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF475569),
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }
}
