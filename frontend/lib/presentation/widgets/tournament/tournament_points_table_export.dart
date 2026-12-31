import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/models/team_model.dart';
import 'performer_poster_widget.dart';

/// Opens a preview sheet where users can download or share the latest
/// official (non-simulated) tournament points table as a ScorePartner PNG card.
Future<void> showTournamentPointsTableExportSheet(
  BuildContext context, {
  required List<TeamPoints> pointsData,
  required Map<String, TeamModel> teamsMap,
  required String tournamentName,
  String tournamentLocation = '',
  String tournamentId = '',
  String groupLabel = 'All',
  int qualificationCutoff = 2,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _PointsTableExportSheet(
      pointsData: pointsData,
      teamsMap: teamsMap,
      tournamentName: tournamentName,
      tournamentLocation: tournamentLocation,
      tournamentId: tournamentId,
      groupLabel: groupLabel,
      qualificationCutoff: qualificationCutoff,
    ),
  );
}

String _buildPointsTableCaption({
  required List<TeamPoints> pointsData,
  required Map<String, TeamModel> teamsMap,
  required String tournamentName,
  required String groupLabel,
  required String tournamentId,
}) {
  final title = groupLabel != 'All' && groupLabel.isNotEmpty
      ? '$tournamentName — $groupLabel Points Table'
      : '$tournamentName — Points Table';
  final lines = <String>['$title (ScorePartner)', ''];
  for (int i = 0; i < pointsData.length; i++) {
    final p = pointsData[i];
    final name =
        p.teamName.isNotEmpty ? p.teamName : (teamsMap[p.teamId]?.name ?? 'Team');
    lines.add(
      '${i + 1}. $name — P:${p.played} W:${p.won} L:${p.lost} PTS:${p.points} NRR:${p.nrrDisplay}',
    );
  }
  if (tournamentId.isNotEmpty) {
    lines.add('');
    lines.add('Live standings: ${AppConstants.tournamentUrl(tournamentId)}');
  }
  return lines.join('\n');
}

class _PointsTableExportSheet extends StatefulWidget {
  final List<TeamPoints> pointsData;
  final Map<String, TeamModel> teamsMap;
  final String tournamentName;
  final String tournamentLocation;
  final String tournamentId;
  final String groupLabel;
  final int qualificationCutoff;

  const _PointsTableExportSheet({
    required this.pointsData,
    required this.teamsMap,
    required this.tournamentName,
    required this.tournamentLocation,
    required this.tournamentId,
    required this.groupLabel,
    required this.qualificationCutoff,
  });

  @override
  State<_PointsTableExportSheet> createState() =>
      _PointsTableExportSheetState();
}

class _PointsTableExportSheetState extends State<_PointsTableExportSheet> {
  final GlobalKey _boundaryKey = GlobalKey();
  bool _isBusy = false;

  Future<void> _handleDownload() async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    try {
      final png = await capturePosterBoundaryPng(_boundaryKey, pixelRatio: 3.0);
      if (png == null) throw Exception('Failed to render points table image');
      await savePosterPngToGallery(
        png,
        fileNamePrefix: '${widget.tournamentName}_points_table',
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Points table saved!'),
          backgroundColor: Color(0xFF10B981),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not download points table: $e'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _handleShare() async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    try {
      final png = await capturePosterBoundaryPng(_boundaryKey, pixelRatio: 3.0);
      if (png == null) throw Exception('Failed to render points table image');
      final caption = _buildPointsTableCaption(
        pointsData: widget.pointsData,
        teamsMap: widget.teamsMap,
        tournamentName: widget.tournamentName,
        groupLabel: widget.groupLabel,
        tournamentId: widget.tournamentId,
      );
      await sharePosterPng(
        png,
        fileNamePrefix: '${widget.tournamentName}_points_table',
        caption: caption,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not share points table: $e'),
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
        maxHeight: MediaQuery.of(context).size.height * 0.92,
      ),
      decoration: BoxDecoration(
        color: th.scaffoldBg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 12, 8),
            child: Row(
              children: [
                const Icon(
                  Icons.table_chart_rounded,
                  color: AppTheme.primaryOrange,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Points Table Sheet',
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
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: RepaintBoundary(
                    key: _boundaryKey,
                    child: TournamentPointsTableExportCard(
                      pointsData: widget.pointsData,
                      teamsMap: widget.teamsMap,
                      tournamentName: widget.tournamentName,
                      tournamentLocation: widget.tournamentLocation,
                      groupLabel: widget.groupLabel,
                      qualificationCutoff: widget.qualificationCutoff,
                    ),
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _isBusy ? null : _handleDownload,
                      icon: const Icon(Icons.download_rounded, size: 18),
                      label: const Text('Download'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.primaryOrange,
                        side: const BorderSide(color: AppTheme.primaryOrange),
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: _isBusy ? null : _handleShare,
                      icon: _isBusy
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.share_rounded, size: 18),
                      label: const Text('Share'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primaryOrange,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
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

/// Fixed-width print-ready ScorePartner Points Table graphic for PNG export.
class TournamentPointsTableExportCard extends StatelessWidget {
  final List<TeamPoints> pointsData;
  final Map<String, TeamModel> teamsMap;
  final String tournamentName;
  final String tournamentLocation;
  final String groupLabel;
  final int qualificationCutoff;

  const TournamentPointsTableExportCard({
    super.key,
    required this.pointsData,
    required this.teamsMap,
    required this.tournamentName,
    this.tournamentLocation = '',
    this.groupLabel = 'All',
    this.qualificationCutoff = 2,
  });

  @override
  Widget build(BuildContext context) {
    final updatedAt = DateFormat('d MMM yyyy • h:mm a').format(DateTime.now());
    final isGrouped = groupLabel != 'All' && groupLabel.trim().isNotEmpty;

    return Container(
      width: 440,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.12),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ScorePartner Header Banner
            Container(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0xFF0F172A), Color(0xFF1E293B)],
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
                          horizontal: 8,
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
                            fontSize: 9,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 1.2,
                          ),
                        ),
                      ),
                      const Spacer(),
                      Text(
                        isGrouped ? groupLabel.toUpperCase() : 'OFFICIAL STANDINGS',
                        style: const TextStyle(
                          color: Color(0xFFFBBF24),
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.9,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    tournamentName.trim().isEmpty
                        ? 'Tournament Points Table'
                        : tournamentName.trim(),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 19,
                      fontWeight: FontWeight.w900,
                      height: 1.2,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    [
                      if (tournamentLocation.trim().isNotEmpty)
                        tournamentLocation.trim(),
                      'Updated $updatedAt',
                    ].join(' • '),
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.72),
                      fontSize: 10.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),

            // Column Header Strip
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0xFFFF7A1A), Color(0xFFFF4D00)],
                ),
              ),
              child: const Row(
                children: [
                  SizedBox(width: 24, child: _HeaderCell('#')),
                  SizedBox(width: 6),
                  Expanded(child: _HeaderCell('TEAM', align: TextAlign.left)),
                  SizedBox(width: 26, child: _HeaderCell('P')),
                  SizedBox(width: 26, child: _HeaderCell('W')),
                  SizedBox(width: 26, child: _HeaderCell('L')),
                  SizedBox(width: 28, child: _HeaderCell('NR')),
                  SizedBox(width: 54, child: _HeaderCell('NRR')),
                  SizedBox(width: 34, child: _HeaderCell('PTS')),
                ],
              ),
            ),

            // Table Rows
            if (pointsData.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'No standings data available yet',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Color(0xFF64748B), fontSize: 12),
                ),
              )
            else
              ...pointsData.asMap().entries.map((entry) {
                final idx = entry.key;
                final p = entry.value;
                final isQualified = idx < qualificationCutoff;
                final name = p.teamName.isNotEmpty
                    ? p.teamName
                    : (teamsMap[p.teamId]?.name ?? 'Team');
                final nrrColor = p.nrr > 0
                    ? const Color(0xFF059669)
                    : (p.nrr < 0
                        ? const Color(0xFFDC2626)
                        : const Color(0xFF475569));
                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: isQualified
                        ? const Color(0xFFECFDF5)
                        : (idx.isOdd ? const Color(0xFFF8FAFC) : Colors.white),
                    border: Border(
                      left: BorderSide(
                        color: isQualified
                            ? const Color(0xFF10B981)
                            : Colors.transparent,
                        width: 4,
                      ),
                      bottom: const BorderSide(
                        color: Color(0xFFE2E8F0),
                        width: 0.7,
                      ),
                    ),
                  ),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 24,
                        child: Text(
                          '${idx + 1}',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF334155),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                name,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF0F172A),
                                ),
                              ),
                            ),
                            if (isQualified) ...[
                              const SizedBox(width: 4),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 1,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF10B981)
                                      .withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: const Text(
                                  'Q',
                                  style: TextStyle(
                                    fontSize: 8.5,
                                    fontWeight: FontWeight.w900,
                                    color: Color(0xFF047857),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      _ValueCell('${p.played}', width: 26),
                      _ValueCell(
                        '${p.won}',
                        width: 26,
                        bold: p.won > 0,
                      ),
                      _ValueCell('${p.lost}', width: 26),
                      _ValueCell('${p.noResult + p.tied}', width: 28),
                      _ValueCell(
                        p.nrrDisplay,
                        width: 54,
                        color: nrrColor,
                        bold: p.nrr != 0,
                      ),
                      SizedBox(
                        width: 34,
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 3),
                          decoration: BoxDecoration(
                            color: isQualified
                                ? AppTheme.primaryOrange.withValues(alpha: 0.16)
                                : const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            '${p.points}',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w900,
                              color: isQualified
                                  ? const Color(0xFFEA580C)
                                  : const Color(0xFF0F172A),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }),

            // Footer Legend
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              color: const Color(0xFFF8FAFC),
              child: const Row(
                children: [
                  Expanded(
                    child: Text(
                      'P: Played • W: Won • L: Lost • NR: Tie/No Result • Q: Qualified',
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF64748B),
                      ),
                    ),
                  ),
                  SizedBox(width: 8),
                  Text(
                    'Win 2 • NR 1',
                    style: TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFFFF5722),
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

class _HeaderCell extends StatelessWidget {
  final String text;
  final TextAlign align;

  const _HeaderCell(this.text, {this.align = TextAlign.center});

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      textAlign: align,
      style: const TextStyle(
        color: Colors.white,
        fontSize: 10,
        fontWeight: FontWeight.w900,
        letterSpacing: 0.4,
      ),
    );
  }
}

class _ValueCell extends StatelessWidget {
  final String text;
  final double width;
  final bool bold;
  final Color? color;

  const _ValueCell(
    this.text, {
    required this.width,
    this.bold = false,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 11,
          fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
          color: color ?? const Color(0xFF1E293B),
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}
