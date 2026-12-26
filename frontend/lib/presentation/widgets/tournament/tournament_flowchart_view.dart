import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/theme/app_theme.dart';
import '../../../data/models/match_model.dart';
import '../../../data/models/team_model.dart';
import '../../../data/services/tournament_fixture_engine.dart';

/// Interactive pan-and-zoom Tournament Match Flowchart tree supporting Knockout
/// brackets (with explicit BYE nodes), Group -> Knockout wings, League ->
/// Playoffs trees, live scores, advancing winners, Champion node, and PNG share.
class TournamentFlowchartView extends StatefulWidget {
  final String tournamentName;
  final String format;
  final int teamsCount;
  final List<TournamentFixture> fixtures;
  final Map<String, MatchModel> matchesById;
  final List<TeamPoints> pointsTable;
  final bool canManage;
  final void Function(TournamentFixture fixture, MatchModel? match)?
      onFixtureTap;
  final VoidCallback? onRegenerateTap;

  const TournamentFlowchartView({
    super.key,
    required this.tournamentName,
    required this.format,
    required this.teamsCount,
    required this.fixtures,
    this.matchesById = const {},
    this.pointsTable = const [],
    this.canManage = false,
    this.onFixtureTap,
    this.onRegenerateTap,
  });

  @override
  State<TournamentFlowchartView> createState() =>
      _TournamentFlowchartViewState();
}

class _TournamentFlowchartViewState extends State<TournamentFlowchartView> {
  final GlobalKey _boundaryKey = GlobalKey();
  final TransformationController _transformController =
      TransformationController();
  bool _isSharing = false;
  String? _lastFitKey;
  Size _lastViewportSize = Size.zero;
  Size _lastCanvasSize = Size.zero;

  static const double _nodeWidth = 216.0;
  static const double _nodeHeight = 102.0;
  static const double _byeWidth = 172.0;
  static const double _byeHeight = 52.0;
  static const double _champWidth = 176.0;
  static const double _champHeight = 96.0;
  static const double _columnGap = 62.0;
  static const double _rowStep = 120.0;
  static const double _groupWingGap = 28.0;
  static const double _headerHeight = 42.0;
  static const double _canvasPad = 24.0;

  @override
  void dispose() {
    _transformController.dispose();
    super.dispose();
  }

  void _fitToViewport(Size viewport, Size canvas) {
    if (viewport.width <= 0 ||
        viewport.height <= 0 ||
        canvas.width <= 0 ||
        canvas.height <= 0) {
      return;
    }
    final scaleX = (viewport.width - 16) / canvas.width;
    final scaleY = (viewport.height - 16) / canvas.height;
    final fitScale = math.min(scaleX, scaleY).clamp(0.22, 0.96);
    final dx = math.max(8.0, (viewport.width - canvas.width * fitScale) / 2);
    final dy = math.max(8.0, (viewport.height - canvas.height * fitScale) / 2);

    _transformController.value = Matrix4.diagonal3Values(fitScale, fitScale, 1.0)
      ..setTranslationRaw(dx, dy, 0.0);
  }

  Future<void> _shareFlowchartImage() async {
    if (_isSharing) return;
    setState(() => _isSharing = true);
    try {
      final boundary = _boundaryKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Flowchart preview is still loading')),
          );
        }
        return;
      }

      final image = await boundary.toImage(pixelRatio: 2.5);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (byteData == null) return;

      final bytes = byteData.buffer.asUint8List();
      final text = '🏏 ${widget.tournamentName} — Match Flowchart';

      if (kIsWeb) {
        await SharePlus.instance.share(
          ShareParams(
            files: [
              XFile.fromData(
                bytes,
                name: 'tournament_flowchart.png',
                mimeType: 'image/png',
              ),
            ],
            text: text,
          ),
        );
      } else {
        final dir = await getTemporaryDirectory();
        final file = File(
          '${dir.path}/flowchart_${DateTime.now().millisecondsSinceEpoch}.png',
        );
        await file.writeAsBytes(bytes);
        await SharePlus.instance.share(
          ShareParams(
            files: [XFile(file.path)],
            text: text,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not export flowchart: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final th = ThemeHelper.of(context);
    final displayTree = TournamentFixtureEngine.ensureDisplayTree(
      widget.fixtures,
      widget.format,
    );
    final resolvedFixtures =
        TournamentFixtureEngine.resolveKnockoutProgression(
      displayTree,
      liveMatchesById: widget.matchesById,
      pointsTable: widget.pointsTable,
    );

    if (resolvedFixtures.isEmpty) {
      return Center(
        child: Text(
          'No matches to display in flowchart',
          style: TextStyle(color: th.textSecondary, fontSize: 13),
        ),
      );
    }

    final layout = _buildFlowchartLayout(resolvedFixtures, widget.format);
    final realCount =
        resolvedFixtures.where((f) => !f.id.startsWith('__preview_')).length;

    return Column(
      children: [
        // Top compact bar: format info + fit-screen + shuffle/share controls
        Container(
          margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: th.cardBg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: th.isDark
                  ? Colors.white.withValues(alpha: 0.08)
                  : Colors.black.withValues(alpha: 0.07),
            ),
          ),
          child: Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: AppTheme.primaryOrange.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.account_tree_rounded,
                      size: 14,
                      color: AppTheme.primaryOrange,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      widget.format.toUpperCase(),
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.primaryOrange,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${widget.teamsCount > 0 ? "${widget.teamsCount} Teams • " : ""}$realCount Matches • Pinch to Zoom',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: th.textSecondary,
                  ),
                ),
              ),
              IconButton(
                onPressed: () =>
                    _fitToViewport(_lastViewportSize, _lastCanvasSize),
                tooltip: 'Fit tree to screen',
                visualDensity: VisualDensity.compact,
                icon: Icon(Icons.fit_screen_rounded,
                    size: 18, color: th.textSecondary),
              ),
              if (widget.canManage && widget.onRegenerateTap != null)
                IconButton(
                  onPressed: widget.onRegenerateTap,
                  tooltip: 'Regenerate / Shuffle',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(
                    Icons.shuffle_rounded,
                    size: 18,
                    color: AppTheme.primaryOrange,
                  ),
                ),
              IconButton(
                onPressed: _isSharing ? null : _shareFlowchartImage,
                tooltip: 'Share Flowchart',
                visualDensity: VisualDensity.compact,
                icon: _isSharing
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppTheme.primaryOrange,
                        ),
                      )
                    : Icon(Icons.ios_share_rounded,
                        size: 18, color: th.textPrimary),
              ),
            ],
          ),
        ),

        // Interactive pan & zoom canvas auto-fitted to full tree on open
        Expanded(
          child: Container(
            margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            decoration: BoxDecoration(
              color: th.isDark
                  ? const Color(0xFF0E141B)
                  : const Color(0xFFF6F8FA),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: th.isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : Colors.black.withValues(alpha: 0.07),
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final vp = constraints.biggest;
                  final canvasSz =
                      Size(layout.canvasWidth, layout.canvasHeight);
                  _lastViewportSize = vp;
                  _lastCanvasSize = canvasSz;
                  final fitKey =
                      '${vp.width.toStringAsFixed(0)}x${vp.height.toStringAsFixed(0)}'
                      '_${canvasSz.width.toStringAsFixed(0)}x${canvasSz.height.toStringAsFixed(0)}'
                      '_${resolvedFixtures.length}';
                  if (_lastFitKey != fitKey) {
                    _lastFitKey = fitKey;
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (mounted) _fitToViewport(vp, canvasSz);
                    });
                  }

                  return InteractiveViewer(
                    transformationController: _transformController,
                    constrained: false,
                    boundaryMargin: const EdgeInsets.all(220),
                    minScale: 0.2,
                    maxScale: 2.5,
                    child: RepaintBoundary(
                      key: _boundaryKey,
                      child: Container(
                        width: layout.canvasWidth,
                        height: layout.canvasHeight,
                        color: th.isDark
                            ? const Color(0xFF0E141B)
                            : const Color(0xFFF6F8FA),
                        child: Stack(
                          children: [
                            Positioned.fill(
                              child: CustomPaint(
                                painter: _FlowchartConnectorPainter(
                                  edges: layout.edges,
                                  isDark: th.isDark,
                                  gridWidth: layout.canvasWidth,
                                  gridHeight: layout.canvasHeight,
                                ),
                              ),
                            ),

                            // Column / Stage header badges
                            for (final header in layout.headers)
                              Positioned(
                                left: header.x,
                                top: _canvasPad,
                                width: header.width,
                                height: _headerHeight - 8,
                                child: Center(
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 12, vertical: 5),
                                    decoration: BoxDecoration(
                                      color: header.isFinal
                                          ? const Color(0xFFF59E0B)
                                              .withValues(alpha: 0.16)
                                          : AppTheme.primaryOrange
                                              .withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(20),
                                      border: Border.all(
                                        color: header.isFinal
                                            ? const Color(0xFFF59E0B)
                                                .withValues(alpha: 0.45)
                                            : AppTheme.primaryOrange
                                                .withValues(alpha: 0.28),
                                      ),
                                    ),
                                    child: Text(
                                      header.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 0.3,
                                        color: header.isFinal
                                            ? const Color(0xFFD97706)
                                            : AppTheme.primaryOrange,
                                      ),
                                    ),
                                  ),
                                ),
                              ),

                            // Optional BYE seed leaves for non-power-of-2 knockout brackets
                            for (final bye in layout.byeNodes)
                              Positioned(
                                left: bye.rect.left,
                                top: bye.rect.top,
                                width: bye.rect.width,
                                height: bye.rect.height,
                                child: _ByeSeedNode(
                                  teamName: bye.teamName,
                                  targetRound: bye.targetRound,
                                  isDark: th.isDark,
                                  cardBg: th.cardBg,
                                  textPrimary: th.textPrimary,
                                  textSecondary: th.textSecondary,
                                ),
                              ),

                            // Match nodes
                            for (final node in layout.nodes)
                              Positioned(
                                left: node.rect.left,
                                top: node.rect.top,
                                width: node.rect.width,
                                height: node.rect.height,
                                child: _FlowchartMatchNode(
                                  fixture: node.fixture,
                                  match: _lookupMatch(node.fixture),
                                  isFinal: node.isFinal,
                                  isDark: th.isDark,
                                  cardBg: th.cardBg,
                                  textPrimary: th.textPrimary,
                                  textSecondary: th.textSecondary,
                                  onTap: widget.onFixtureTap == null
                                      ? null
                                      : () => widget.onFixtureTap!(
                                            node.fixture,
                                            _lookupMatch(node.fixture),
                                          ),
                                ),
                              ),

                            // Final Champion Trophy leaf node
                            if (layout.championNode != null)
                              Positioned(
                                left: layout.championNode!.rect.left,
                                top: layout.championNode!.rect.top,
                                width: layout.championNode!.rect.width,
                                height: layout.championNode!.rect.height,
                                child: _ChampionTrophyNode(
                                  championName: layout.championNode!.championName,
                                  isDark: th.isDark,
                                  cardBg: th.cardBg,
                                  textPrimary: th.textPrimary,
                                  textSecondary: th.textSecondary,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ],
    );
  }

  MatchModel? _lookupMatch(TournamentFixture f) {
    if (f.matchId != null && f.matchId!.isNotEmpty) {
      final direct = widget.matchesById[f.matchId!];
      if (direct != null) return direct;
    }
    if (f.team1Id != 'TBD' && f.team2Id != 'TBD') {
      for (final m in widget.matchesById.values) {
        final directPair = m.team1Id == f.team1Id && m.team2Id == f.team2Id;
        final swappedPair = m.team1Id == f.team2Id && m.team2Id == f.team1Id;
        if (directPair || swappedPair) return m;
      }
    }
    return null;
  }

  String? _resolvedChampionName(TournamentFixture? finalFixture) {
    if (finalFixture == null) return null;
    final match = _lookupMatch(finalFixture);
    final status = (match?.status ?? finalFixture.status).toLowerCase();
    if (status != 'completed' && status != 'finished') return null;

    final wId = finalFixture.winnerId?.isNotEmpty == true
        ? finalFixture.winnerId
        : match?.winnerTeamId;
    if (wId != null && wId.isNotEmpty) {
      if (wId == finalFixture.team1Id) return finalFixture.team1Name;
      if (wId == finalFixture.team2Id) return finalFixture.team2Name;
    }
    final rWinner = match?.result?.winner.trim() ?? '';
    return rWinner.isNotEmpty ? rWinner : null;
  }

  _FlowchartLayout _buildFlowchartLayout(
    List<TournamentFixture> fixtures,
    String format,
  ) {
    final columns = _groupIntoColumns(fixtures);
    final colCount = columns.length;
    final hasGroups =
        columns.any((c) => c.fixtures.any((f) => f.groupName != null));
    final isKnockoutTree = !hasGroups &&
        (format.toLowerCase() == 'knockout' || _isPureKnockoutTree(columns));

    final nodePositions = <String, Rect>{};
    final nodes = <_FlowchartNodeLayout>[];
    final byeNodes = <_ByeNodeLayout>[];
    final edges = <_FlowchartEdge>[];
    final colX = <double>[];

    if (isKnockoutTree) {
      // Detect BYE teams entering directly at Round 2 (`col 1`) alongside a
      // feeder match in `col 0` so every team sits visually at the left leaf!
      final byePairs = <({
        TournamentFixture target,
        String teamName,
        bool isTopSlot,
      })>[];

      if (colCount >= 2) {
        for (final r2 in columns[1].fixtures) {
          final hasF1 = columns[0].fixtures.any(
                (r1) => r2.team1Name.toLowerCase() == 'winner ${r1.round.toLowerCase()}',
              );
          final hasF2 = columns[0].fixtures.any(
                (r1) => r2.team2Name.toLowerCase() == 'winner ${r1.round.toLowerCase()}',
              );
          if (r2.team1Id != 'TBD' && !hasF1) {
            byePairs.add((target: r2, teamName: r2.team1Name, isTopSlot: true));
          }
          if (r2.team2Id != 'TBD' && !hasF2) {
            byePairs.add((target: r2, teamName: r2.team2Name, isTopSlot: false));
          }
        }
      }

      final feedersById = <String, List<TournamentFixture>>{};
      for (int c = 0; c < colCount - 1; c++) {
        final leftList = columns[c].fixtures;
        final rightList = columns[c + 1].fixtures;
        for (int ri = 0; ri < rightList.length; ri++) {
          final parent = rightList[ri];
          final matched = <TournamentFixture>[];
          for (int li = 0; li < leftList.length; li++) {
            if (TournamentFixtureEngine.isFeederMatch(
              leftList[li],
              parent,
              candidateRoundPos: li,
            )) {
              matched.add(leftList[li]);
            }
          }
          if (matched.isEmpty && leftList.length == rightList.length * 2) {
            matched.add(leftList[ri * 2]);
            matched.add(leftList[ri * 2 + 1]);
          }
          feedersById[parent.id] = matched;
        }
      }

      // Compute balanced tree vertical slots including explicit BYE leaves
      double nextSlotY = 0;
      final centerSlotById = <String, double>{};
      final byeSlotY = <int, double>{};

      double placeSubtree(TournamentFixture f) {
        if (centerSlotById.containsKey(f.id)) return centerSlotById[f.id]!;
        final feeders = feedersById[f.id] ?? const [];
        final matchingByes = <int>[
          for (int b = 0; b < byePairs.length; b++)
            if (byePairs[b].target.id == f.id) b,
        ];

        if (feeders.isEmpty && matchingByes.isEmpty) {
          final y = nextSlotY;
          nextSlotY += 1.0;
          centerSlotById[f.id] = y;
          return y;
        }

        final childYs = <double>[];
        if (matchingByes.isNotEmpty) {
          for (final bIdx in matchingByes) {
            if (byePairs[bIdx].isTopSlot) {
              final by = nextSlotY;
              nextSlotY += 0.72;
              byeSlotY[bIdx] = by;
              childYs.add(by);
            }
          }
          for (final child in feeders) {
            childYs.add(placeSubtree(child));
          }
          for (final bIdx in matchingByes) {
            if (!byePairs[bIdx].isTopSlot) {
              final by = nextSlotY;
              nextSlotY += 0.72;
              byeSlotY[bIdx] = by;
              childYs.add(by);
            }
          }
        } else {
          for (final child in feeders) {
            childYs.add(placeSubtree(child));
          }
        }

        final mid = (childYs.first + childYs.last) / 2.0;
        centerSlotById[f.id] = mid;
        return mid;
      }

      for (final root in columns.last.fixtures) {
        placeSubtree(root);
      }
      for (final col in columns) {
        for (final f in col.fixtures) {
          placeSubtree(f);
        }
      }

      final topStart = _canvasPad + _headerHeight;
      for (int c = 0; c < colCount; c++) {
        final colFixtures = columns[c].fixtures;
        final x = _canvasPad + c * (_nodeWidth + _columnGap);
        colX.add(x);
        double minAllowedTop = topStart;

        for (int i = 0; i < colFixtures.length; i++) {
          final f = colFixtures[i];
          final slot = centerSlotById[f.id] ?? i.toDouble();
          double top = topStart + slot * _rowStep;
          if (top < minAllowedTop) top = minAllowedTop;
          minAllowedTop = top + _rowStep;

          final rect = Rect.fromLTWH(x, top, _nodeWidth, _nodeHeight);
          nodePositions[f.id] = rect;
          nodes.add(_FlowchartNodeLayout(
            fixture: f,
            rect: rect,
            isFinal: c == colCount - 1 && colFixtures.length == 1,
          ));
        }
      }

      // Position BYE seed pills inside Column 0 avoiding overlap with col0 matches
      final col0Bottom = columns[0]
          .fixtures
          .fold<double>(topStart, (p, f) => math.max(p, nodePositions[f.id]!.bottom));
      double minByeTop = topStart;
      for (int b = 0; b < byePairs.length; b++) {
        final pair = byePairs[b];
        final targetRect = nodePositions[pair.target.id]!;
        final slotY = byeSlotY[b] ?? 0;
        double top = topStart + slotY * _rowStep + (_nodeHeight - _byeHeight) / 2;
        if (top < col0Bottom + 10 &&
            columns[0].fixtures.any((r1) =>
                (Rect.fromLTWH(_canvasPad, top, _byeWidth, _byeHeight))
                    .overlaps(nodePositions[r1.id]!))) {
          top = math.max(top, col0Bottom + 14);
        }
        if (top < minByeTop) top = minByeTop;
        minByeTop = top + _byeHeight + 12;

        final byeRect = Rect.fromLTWH(
          _canvasPad + (_nodeWidth - _byeWidth),
          top,
          _byeWidth,
          _byeHeight,
        );
        byeNodes.add(_ByeNodeLayout(
          teamName: pair.teamName,
          targetRound: pair.target.round,
          rect: byeRect,
        ));
        edges.add(_FlowchartEdge(
          start: Offset(byeRect.right, byeRect.center.dy),
          end: Offset(targetRect.left, targetRect.center.dy),
          color: AppTheme.primaryOrange.withValues(alpha: 0.55),
          isDashed: true,
        ));
      }

      // Connect real match feeder edges
      for (int c = 0; c < colCount - 1; c++) {
        for (final target in columns[c + 1].fixtures) {
          final targetRect = nodePositions[target.id];
          if (targetRect == null) continue;
          for (final src in (feedersById[target.id] ?? const <TournamentFixture>[])) {
            final srcRect = nodePositions[src.id];
            if (srcRect == null) continue;
            edges.add(_makeEdge(src, srcRect, targetRect, isDashed: false));
          }
        }
      }
    } else {
      // Unified Tree Layout for Group Stage (A/B wings -> SF -> Final) & League (Rounds -> Playoffs -> Final)
      final topStart = _canvasPad + _headerHeight;

      // Compute Group wing spacing if col 0 has Group A & Group B
      double col0Height = 0;
      if (colCount > 0 && hasGroups) {
        final c0 = columns[0].fixtures;
        final x0 = _canvasPad;
        colX.add(x0);
        double curY = topStart;
        String? prevGroup;
        for (final f in c0) {
          final g = f.groupName ?? '';
          if (prevGroup != null && g != prevGroup) {
            curY += _groupWingGap;
          }
          prevGroup = g;
          final rect = Rect.fromLTWH(x0, curY, _nodeWidth, _nodeHeight);
          nodePositions[f.id] = rect;
          nodes.add(_FlowchartNodeLayout(fixture: f, rect: rect, isFinal: false));
          curY += _rowStep;
        }
        col0Height = math.max(0.0, curY - (_rowStep - _nodeHeight) - topStart);
      }

      final maxRows = columns.fold<int>(
        1,
        (prev, col) => math.max(prev, col.fixtures.length),
      );
      final totalBodyHeight = math.max(
        col0Height,
        maxRows * _rowStep - (_rowStep - _nodeHeight),
      );

      for (int c = hasGroups ? 1 : 0; c < colCount; c++) {
        final col = columns[c];
        final x = _canvasPad + c * (_nodeWidth + _columnGap);
        colX.add(x);

        // If this is a 2-Semi-Final column right after Group Stage, align each SF with Group A / Group B wing
        if (hasGroups && c == 1 && col.fixtures.length == 2) {
          final groupAFixtures = columns[0]
              .fixtures
              .where((f) => (f.groupName ?? '').toLowerCase() == 'group a')
              .toList();
          final groupBFixtures = columns[0]
              .fixtures
              .where((f) => (f.groupName ?? '').toLowerCase() == 'group b')
              .toList();

          if (groupAFixtures.isNotEmpty && groupBFixtures.isNotEmpty) {
            final aMid = (nodePositions[groupAFixtures.first.id]!.center.dy +
                    nodePositions[groupAFixtures.last.id]!.center.dy) /
                2.0;
            final bMid = (nodePositions[groupBFixtures.first.id]!.center.dy +
                    nodePositions[groupBFixtures.last.id]!.center.dy) /
                2.0;

            final r0 = Rect.fromLTWH(
                x, aMid - _nodeHeight / 2, _nodeWidth, _nodeHeight);
            final r1Top = math.max(
              r0.bottom + 18.0,
              bMid - _nodeHeight / 2,
            );
            final r1 = Rect.fromLTWH(x, r1Top, _nodeWidth, _nodeHeight);

            nodePositions[col.fixtures[0].id] = r0;
            nodePositions[col.fixtures[1].id] = r1;
            nodes.add(_FlowchartNodeLayout(
                fixture: col.fixtures[0], rect: r0, isFinal: false));
            nodes.add(_FlowchartNodeLayout(
                fixture: col.fixtures[1], rect: r1, isFinal: false));
            continue;
          }
        }

        // If Final/Knockout round fed directly by a 2-match Semi-Final column, align at exact midpoint!
        if (c > 0 &&
            col.fixtures.length == 1 &&
            columns[c - 1].fixtures.length == 2) {
          final fPrev0 = nodePositions[columns[c - 1].fixtures[0].id]!;
          final fPrev1 = nodePositions[columns[c - 1].fixtures[1].id]!;
          final mid = (fPrev0.center.dy + fPrev1.center.dy) / 2.0;
          final rect = Rect.fromLTWH(
              x, mid - _nodeHeight / 2, _nodeWidth, _nodeHeight);
          nodePositions[col.fixtures[0].id] = rect;
          nodes.add(_FlowchartNodeLayout(
            fixture: col.fixtures[0],
            rect: rect,
            isFinal: col.isFinalColumn,
          ));
          continue;
        }

        final colBodyHeight =
            col.fixtures.length * _rowStep - (_rowStep - _nodeHeight);
        final extraOffset = col.fixtures.length < maxRows
            ? (totalBodyHeight - colBodyHeight) / 2
            : 0.0;

        for (int r = 0; r < col.fixtures.length; r++) {
          final f = col.fixtures[r];
          final top = topStart + extraOffset + r * _rowStep;
          final rect = Rect.fromLTWH(x, top, _nodeWidth, _nodeHeight);
          nodePositions[f.id] = rect;
          nodes.add(_FlowchartNodeLayout(
            fixture: f,
            rect: rect,
            isFinal: col.isFinalColumn && col.fixtures.length == 1,
          ));
        }
      }

      // Draw crisp stage tree collectors & binary bracket elbows across all columns
      for (int c = 0; c < colCount - 1; c++) {
        final leftList = columns[c].fixtures;
        final rightList = columns[c + 1].fixtures;

        if (hasGroups && c == 0) {
          // Connect Group A wing spine -> SF1/SF2, and Group B wing spine -> SF2/SF1
          final byGroup = <String, List<Rect>>{};
          for (final lf in leftList) {
            final g = lf.groupName ?? 'Group';
            byGroup.putIfAbsent(g, () => []).add(nodePositions[lf.id]!);
          }
          for (final gEntry in byGroup.entries) {
            final gLower = gEntry.key.toLowerCase();
            final rects = gEntry.value;
            final xOut = rects.first.right + 18.0;
            final midY = (rects.first.center.dy + rects.last.center.dy) / 2.0;
            for (final r in rects) {
              edges.add(_FlowchartEdge(
                start: Offset(r.right, r.center.dy),
                end: Offset(xOut, midY),
                color: const Color(0xFF0EA5E9).withValues(alpha: 0.55),
                elbowX: xOut,
                showEndDot: false,
              ));
            }
            for (int tc = 1; tc < colCount; tc++) {
              for (final target in columns[tc].fixtures) {
                final tName =
                    '${target.team1Name} ${target.team2Name}'.toLowerCase();
                final isPrimary = tName.contains('winner $gLower');
                final isCrossover = tName.contains(gLower) ||
                    (tc == 1 && tName.contains('best runner-up'));
                if (!isPrimary && !isCrossover) continue;
                final tRect = nodePositions[target.id]!;
                edges.add(_FlowchartEdge(
                  start: Offset(xOut, midY),
                  end: Offset(tRect.left, tRect.center.dy),
                  color: isPrimary
                      ? AppTheme.primaryOrange.withValues(alpha: 0.72)
                      : Colors.blueGrey.withValues(alpha: 0.45),
                  isDashed: !isPrimary,
                  elbowX: isPrimary ? (xOut + tRect.left) / 2.0 : xOut + 14.0,
                ));
              }
            }
          }
          continue;
        }

        // Direct knockout feeder pairing (e.g. SF1 & SF2 -> Final)
        bool anyDirect = false;
        for (final target in rightList) {
          final targetRect = nodePositions[target.id]!;
          for (int li = 0; li < leftList.length; li++) {
            final src = leftList[li];
            final rLower = target.round.toLowerCase();
            final sLower = src.round.toLowerCase();
            final isExplicitKnockout = rLower.contains('final') &&
                !target.team1Name.toLowerCase().startsWith('rank #') &&
                TournamentFixtureEngine.isFeederMatch(
                  src,
                  target,
                  candidateRoundPos: li,
                );
            final directRatio = leftList.length == rightList.length * 2 &&
                sLower.contains('semi-final');
            if (isExplicitKnockout || directRatio) {
              if (directRatio && !isExplicitKnockout) {
                final targetIdx = rightList.indexOf(target);
                if (li ~/ 2 != targetIdx) continue;
              }
              edges.add(_makeEdge(
                src,
                nodePositions[src.id]!,
                targetRect,
                isDashed: false,
              ));
              anyDirect = true;
            }
          }
        }

        // For League Round columns (`Round 1 -> Round 2 -> Semi-Finals`):
        // Draw crisp orthogonal stage-collector gate (`]──[`) linking ALL cards!
        if (!anyDirect && leftList.isNotEmpty && rightList.isNotEmpty) {
          final leftRects = [for (final lf in leftList) nodePositions[lf.id]!];
          final rightRects = [
            for (final rf in rightList) nodePositions[rf.id]!
          ];
          final xOut = leftRects.first.right + 16.0;
          final xIn = rightRects.first.left - 16.0;
          final trunkX = (xOut + xIn) / 2.0;
          final leftMidY =
              (leftRects.first.center.dy + leftRects.last.center.dy) / 2.0;
          final rightMidY =
              (rightRects.first.center.dy + rightRects.last.center.dy) / 2.0;
          final allLeftDone = leftList.every((lf) {
            final st = (_lookupMatch(lf)?.status ?? lf.status).toLowerCase();
            return st == 'completed' || st == 'finished';
          });
          final stageColor = allLeftDone
              ? const Color(0xFF10B981)
              : AppTheme.primaryOrange.withValues(alpha: 0.65);

          for (final lr in leftRects) {
            edges.add(_FlowchartEdge(
              start: Offset(lr.right, lr.center.dy),
              end: Offset(xOut, leftMidY),
              color: stageColor,
              elbowX: xOut,
              showEndDot: false,
            ));
          }
          edges.add(_FlowchartEdge(
            start: Offset(xOut, leftMidY),
            end: Offset(xIn, rightMidY),
            color: stageColor,
            elbowX: trunkX,
            showStartDot: false,
            showEndDot: false,
          ));
          for (final rr in rightRects) {
            edges.add(_FlowchartEdge(
              start: Offset(xIn, rightMidY),
              end: Offset(rr.left, rr.center.dy),
              color: stageColor,
              elbowX: xIn,
              showStartDot: false,
            ));
          }
        }
      }
    }

    // Attach 🏆 CHAMPION node connected from the Final card
    final finalNodes = nodes.where((n) => n.isFinal).toList();
    _ChampionNodeLayout? championNode;
    final headers = <_FlowchartHeaderLayout>[
      for (int c = 0; c < colCount; c++)
        _FlowchartHeaderLayout(
          title: columns[c].title,
          x: colX[c],
          width: _nodeWidth,
          isFinal: columns[c].isFinalColumn,
        ),
    ];

    if (finalNodes.isNotEmpty) {
      final finalNode = finalNodes.first;
      final champX = finalNode.rect.right + _columnGap;
      final champY = finalNode.rect.center.dy - _champHeight / 2.0;
      final champRect = Rect.fromLTWH(champX, champY, _champWidth, _champHeight);
      final champName = _resolvedChampionName(finalNode.fixture);

      championNode = _ChampionNodeLayout(
        championName: champName,
        rect: champRect,
      );
      edges.add(_FlowchartEdge(
        start: Offset(finalNode.rect.right, finalNode.rect.center.dy),
        end: Offset(champRect.left, champRect.center.dy),
        color: champName != null
            ? const Color(0xFFF59E0B)
            : const Color(0xFFF59E0B).withValues(alpha: 0.5),
        isDashed: champName == null,
      ));
      headers.add(_FlowchartHeaderLayout(
        title: 'Champion',
        x: champX,
        width: _champWidth,
        isFinal: true,
      ));
    }

    double maxRight = 320.0;
    double maxBottom = 320.0;
    for (final n in nodes) {
      maxRight = math.max(maxRight, n.rect.right);
      maxBottom = math.max(maxBottom, n.rect.bottom);
    }
    for (final b in byeNodes) {
      maxRight = math.max(maxRight, b.rect.right);
      maxBottom = math.max(maxBottom, b.rect.bottom);
    }
    if (championNode != null) {
      maxRight = math.max(maxRight, championNode.rect.right);
      maxBottom = math.max(maxBottom, championNode.rect.bottom);
    }

    return _FlowchartLayout(
      canvasWidth: maxRight + _canvasPad,
      canvasHeight: maxBottom + _canvasPad,
      headers: headers,
      nodes: nodes,
      byeNodes: byeNodes,
      championNode: championNode,
      edges: edges,
    );
  }

  _FlowchartEdge _makeEdge(
    TournamentFixture src,
    Rect srcRect,
    Rect targetRect, {
    required bool isDashed,
  }) {
    final m = _lookupMatch(src);
    final st = (m?.status ?? src.status).toLowerCase();
    final Color color;
    if (st == 'completed' || st == 'finished') {
      color = const Color(0xFF10B981);
    } else if (st == 'live') {
      color = AppTheme.primaryOrange;
    } else {
      color = Colors.blueGrey.withValues(alpha: 0.45);
    }

    return _FlowchartEdge(
      start: Offset(srcRect.right, srcRect.center.dy),
      end: Offset(targetRect.left, targetRect.center.dy),
      color: color,
      isDashed: isDashed,
    );
  }

  List<_FlowchartColumn> _groupIntoColumns(List<TournamentFixture> fixtures) {
    final byGroupOrRound = <String, List<TournamentFixture>>{};
    final keyOrder = <String>[];

    // Check if legacy round-robin fixtures share roundNumber == 1 and unique labels
    final allSingleRound = fixtures.every((f) => f.roundNumber == 1) &&
        fixtures.every((f) => f.groupName == null);
    final uniqueRoundNames = fixtures.map((f) => f.round).toSet().length;

    if (allSingleRound && uniqueRoundNames > 4 && fixtures.length > 4) {
      const batchSize = 3;
      for (int i = 0; i < fixtures.length; i += batchSize) {
        final batchNum = (i ~/ batchSize) + 1;
        final key = 'Stage $batchNum';
        keyOrder.add(key);
        byGroupOrRound[key] = fixtures.sublist(
          i,
          math.min(i + batchSize, fixtures.length),
        );
      }
    } else {
      final sorted = List<TournamentFixture>.from(fixtures)
        ..sort((a, b) => a.roundNumber.compareTo(b.roundNumber));

      for (final f in sorted) {
        final String key;
        if (f.groupName != null && f.groupName!.trim().isNotEmpty) {
          key = 'Group Stage';
        } else if (f.round.startsWith('Semi-Final')) {
          key = 'Semi-Final';
        } else if (f.round.startsWith('Quarter-Final')) {
          key = 'Quarter-Final';
        } else if (f.round.startsWith('Round of ')) {
          final parts = f.round.split(' ');
          key = parts.length >= 3 ? parts.take(3).join(' ') : f.round;
        } else {
          key = 'r${f.roundNumber}_${_stripMatchNumber(f.round)}';
        }

        if (!byGroupOrRound.containsKey(key)) {
          keyOrder.add(key);
          byGroupOrRound[key] = [];
        }
        byGroupOrRound[key]!.add(f);
      }
    }

    return [
      for (int i = 0; i < keyOrder.length; i++)
        _FlowchartColumn(
          title: _prettyColumnTitle(keyOrder[i], byGroupOrRound[keyOrder[i]]!),
          fixtures: byGroupOrRound[keyOrder[i]]!,
          isFinalColumn: byGroupOrRound[keyOrder[i]]!
              .any((f) => f.round.toLowerCase().trim() == 'final'),
        ),
    ];
  }

  static String _stripMatchNumber(String round) {
    final trimmed = round.trim();
    if (RegExp(r'^Round\s+\d+$', caseSensitive: false).hasMatch(trimmed)) {
      return trimmed;
    }
    return trimmed.replaceFirst(RegExp(r'\s+\d+$'), '');
  }

  static String _prettyColumnTitle(String key, List<TournamentFixture> list) {
    if (key == 'Group Stage' ||
        key.startsWith('Group ') ||
        key.startsWith('Stage ') ||
        key == 'Semi-Final' ||
        key == 'Quarter-Final' ||
        key.startsWith('Round of ')) {
      return key;
    }
    final clean = _stripMatchNumber(list.first.round);
    return clean.isEmpty ? 'Round ${list.first.roundNumber}' : clean;
  }

  static bool _isPureKnockoutTree(List<_FlowchartColumn> columns) {
    if (columns.length < 2) return false;
    // League stage tournaments also have Semi-Final / Final downstream, with `Rank #`
    // placeholders; detect pure knockout by checking there are no Round 1..R round-robin columns.
    final hasLeagueRounds = columns.any((c) => c.fixtures.any((f) =>
        f.team1Name.toLowerCase().startsWith('rank #') ||
        f.team2Name.toLowerCase().startsWith('rank #') ||
        f.round.toLowerCase().startsWith('round ')));
    if (hasLeagueRounds) return false;
    return columns.any(
      (c) => c.fixtures.any(
        (f) =>
            f.round.toLowerCase().contains('final') ||
            f.team1Name.toLowerCase().startsWith('winner ') ||
            f.team2Name.toLowerCase().startsWith('winner '),
      ),
    );
  }
}

class _FlowchartColumn {
  final String title;
  final List<TournamentFixture> fixtures;
  final bool isFinalColumn;

  const _FlowchartColumn({
    required this.title,
    required this.fixtures,
    required this.isFinalColumn,
  });
}

class _FlowchartHeaderLayout {
  final String title;
  final double x;
  final double width;
  final bool isFinal;

  const _FlowchartHeaderLayout({
    required this.title,
    required this.x,
    required this.width,
    required this.isFinal,
  });
}

class _FlowchartNodeLayout {
  final TournamentFixture fixture;
  final Rect rect;
  final bool isFinal;

  const _FlowchartNodeLayout({
    required this.fixture,
    required this.rect,
    required this.isFinal,
  });
}

class _ByeNodeLayout {
  final String teamName;
  final String targetRound;
  final Rect rect;

  const _ByeNodeLayout({
    required this.teamName,
    required this.targetRound,
    required this.rect,
  });
}

class _ChampionNodeLayout {
  final String? championName;
  final Rect rect;

  const _ChampionNodeLayout({
    required this.championName,
    required this.rect,
  });
}

class _FlowchartEdge {
  final Offset start;
  final Offset end;
  final Color color;
  final bool isDashed;
  final double? elbowX;
  final bool showStartDot;
  final bool showEndDot;

  const _FlowchartEdge({
    required this.start,
    required this.end,
    required this.color,
    this.isDashed = false,
    this.elbowX,
    this.showStartDot = true,
    this.showEndDot = true,
  });
}

class _FlowchartLayout {
  final double canvasWidth;
  final double canvasHeight;
  final List<_FlowchartHeaderLayout> headers;
  final List<_FlowchartNodeLayout> nodes;
  final List<_ByeNodeLayout> byeNodes;
  final _ChampionNodeLayout? championNode;
  final List<_FlowchartEdge> edges;

  const _FlowchartLayout({
    required this.canvasWidth,
    required this.canvasHeight,
    required this.headers,
    required this.nodes,
    required this.byeNodes,
    required this.championNode,
    required this.edges,
  });
}

class _FlowchartConnectorPainter extends CustomPainter {
  final List<_FlowchartEdge> edges;
  final bool isDark;
  final double gridWidth;
  final double gridHeight;

  const _FlowchartConnectorPainter({
    required this.edges,
    required this.isDark,
    required this.gridWidth,
    required this.gridHeight,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final dotPaint = Paint()
      ..color = isDark
          ? Colors.white.withValues(alpha: 0.045)
          : Colors.black.withValues(alpha: 0.05);
    const step = 28.0;
    for (double x = 14; x < gridWidth; x += step) {
      for (double y = 14; y < gridHeight; y += step) {
        canvas.drawCircle(Offset(x, y), 1.1, dotPaint);
      }
    }

    for (final edge in edges) {
      final paint = Paint()
        ..color = edge.color
        ..strokeWidth = 2.0
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;

      final midX = edge.elbowX ?? (edge.start.dx + edge.end.dx) / 2.0;
      final path = Path()
        ..moveTo(edge.start.dx, edge.start.dy)
        ..lineTo(midX, edge.start.dy)
        ..lineTo(midX, edge.end.dy)
        ..lineTo(edge.end.dx, edge.end.dy);

      if (edge.isDashed) {
        _drawDashedPath(canvas, path, paint);
      } else {
        canvas.drawPath(path, paint);
      }

      final dotFill = Paint()..color = edge.color;
      if (edge.showEndDot) {
        canvas.drawCircle(edge.end, 3.2, dotFill);
      }
      if (edge.showStartDot) {
        canvas.drawCircle(edge.start, 2.5, dotFill);
      }
    }
  }

  void _drawDashedPath(Canvas canvas, Path source, Paint paint) {
    const dashLen = 6.0;
    const gapLen = 4.0;
    for (final metric in source.computeMetrics()) {
      double distance = 0;
      while (distance < metric.length) {
        final end = math.min(distance + dashLen, metric.length);
        canvas.drawPath(metric.extractPath(distance, end), paint);
        distance += dashLen + gapLen;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _FlowchartConnectorPainter old) {
    return old.isDark != isDark ||
        old.edges.length != edges.length ||
        old.gridWidth != gridWidth ||
        old.gridHeight != gridHeight;
  }
}

class _ByeSeedNode extends StatelessWidget {
  final String teamName;
  final String targetRound;
  final bool isDark;
  final Color cardBg;
  final Color textPrimary;
  final Color textSecondary;

  const _ByeSeedNode({
    required this.teamName,
    required this.targetRound,
    required this.isDark,
    required this.cardBg,
    required this.textPrimary,
    required this.textSecondary,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: AppTheme.primaryOrange.withValues(alpha: 0.35),
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
            decoration: BoxDecoration(
              color: AppTheme.primaryOrange.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(5),
            ),
            child: const Text(
              'BYE',
              style: TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.w800,
                color: AppTheme.primaryOrange,
              ),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  teamName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: textPrimary,
                  ),
                ),
                Text(
                  '→ $targetRound',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w600,
                    color: textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ChampionTrophyNode extends StatelessWidget {
  final String? championName;
  final bool isDark;
  final Color cardBg;
  final Color textPrimary;
  final Color textSecondary;

  const _ChampionTrophyNode({
    required this.championName,
    required this.isDark,
    required this.cardBg,
    required this.textPrimary,
    required this.textSecondary,
  });

  @override
  Widget build(BuildContext context) {
    final hasWinner = championName != null && championName!.trim().isNotEmpty;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: hasWinner
            ? (isDark ? const Color(0xFF1E1B12) : const Color(0xFFFFFBEB))
            : cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: const Color(0xFFF59E0B)
              .withValues(alpha: hasWinner ? 0.9 : 0.45),
          width: hasWinner ? 1.8 : 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFF59E0B).withValues(alpha: 0.12),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: const Color(0xFFF59E0B).withValues(alpha: 0.16),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.emoji_events_rounded,
              color: Color(0xFFD97706),
              size: 20,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            hasWinner ? championName! : 'Winner of Final',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              fontStyle: hasWinner ? FontStyle.normal : FontStyle.italic,
              color: hasWinner ? textPrimary : textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _FlowchartMatchNode extends StatelessWidget {
  final TournamentFixture fixture;
  final MatchModel? match;
  final bool isFinal;
  final bool isDark;
  final Color cardBg;
  final Color textPrimary;
  final Color textSecondary;
  final VoidCallback? onTap;

  const _FlowchartMatchNode({
    required this.fixture,
    required this.match,
    required this.isFinal,
    required this.isDark,
    required this.cardBg,
    required this.textPrimary,
    required this.textSecondary,
    this.onTap,
  });

  static String _headerLabel(
    TournamentFixture f, {
    required bool isLive,
    required bool isCompleted,
  }) {
    final base = f.groupName?.isNotEmpty == true
        ? '${f.groupName} • ${f.round == f.groupName ? "League" : f.round}'
        : f.round;
    if (!isLive && !isCompleted && f.scheduledDate != null) {
      const months = [
        'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
        'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
      ];
      final d = f.scheduledDate!;
      return '$base • ${d.day} ${months[d.month - 1]}';
    }
    return base;
  }

  @override
  Widget build(BuildContext context) {
    final isPreview = fixture.id.startsWith('__preview_');
    final status = (match?.status ?? fixture.status).toLowerCase();
    final isLive = status == 'live';
    final isCompleted = status == 'completed' || status == 'finished';

    final winnerId = fixture.winnerId?.isNotEmpty == true
        ? fixture.winnerId
        : match?.winnerTeamId;
    final winnerName = match?.result?.winner.trim().toLowerCase();
    final isTeam1Win = isCompleted &&
        ((winnerId != null && winnerId == fixture.team1Id) ||
            (winnerName != null &&
                winnerName.isNotEmpty &&
                winnerName == fixture.team1Name.toLowerCase()));
    final isTeam2Win = isCompleted &&
        !isTeam1Win &&
        ((winnerId != null && winnerId == fixture.team2Id) ||
            (winnerName != null &&
                winnerName.isNotEmpty &&
                winnerName == fixture.team2Name.toLowerCase()));

    final score1 = match != null && (isLive || isCompleted)
        ? '${match!.team1Score.runs}/${match!.team1Score.wickets}'
        : fixture.team1Score;
    final score2 = match != null && (isLive || isCompleted)
        ? '${match!.team2Score.runs}/${match!.team2Score.wickets}'
        : fixture.team2Score;

    final Color borderColor;
    if (isLive) {
      borderColor = const Color(0xFF22C55E);
    } else if (isFinal) {
      borderColor = const Color(0xFFF59E0B).withValues(alpha: 0.75);
    } else if (isCompleted) {
      borderColor = const Color(0xFF10B981).withValues(alpha: 0.45);
    } else if (isPreview) {
      borderColor = Colors.blueGrey.withValues(alpha: 0.35);
    } else {
      borderColor = isDark
          ? Colors.white.withValues(alpha: 0.12)
          : Colors.black.withValues(alpha: 0.09);
    }

    final statusLabel = isPreview
        ? 'NEXT ROUND'
        : isLive
            ? 'LIVE'
            : isCompleted
                ? 'DONE'
                : (fixture.team1Id == 'TBD' || fixture.team2Id == 'TBD')
                    ? 'TBD'
                    : 'NEXT';
    final statusColor = isPreview
        ? Colors.blueGrey
        : isLive
            ? const Color(0xFF16A34A)
            : isCompleted
                ? const Color(0xFF059669)
                : (fixture.team1Id == 'TBD' || fixture.team2Id == 'TBD')
                    ? textSecondary
                    : AppTheme.primaryOrange;

    return Opacity(
      opacity: isPreview ? 0.85 : 1.0,
      child: Material(
        color: cardBg,
        borderRadius: BorderRadius.circular(14),
        elevation: isLive ? 4 : 2,
        shadowColor: Colors.black.withValues(alpha: isDark ? 0.45 : 0.12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            padding: const EdgeInsets.fromLTRB(10, 7, 10, 7),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: borderColor,
                width: isLive || isFinal ? 1.5 : 1.0,
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    if (isFinal)
                      const Padding(
                        padding: EdgeInsets.only(right: 4),
                        child: Icon(Icons.emoji_events_rounded,
                            size: 13, color: Color(0xFFF59E0B)),
                      ),
                    Expanded(
                      child: Text(
                        _headerLabel(fixture, isLive: isLive, isCompleted: isCompleted),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: textSecondary,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        statusLabel,
                        style: TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                          color: statusColor,
                        ),
                      ),
                    ),
                  ],
                ),
                _TeamRowLine(
                  teamName: fixture.team1Name,
                  teamId: fixture.team1Id,
                  score: score1,
                  isWinner: isTeam1Win,
                  isDark: isDark,
                  textPrimary: textPrimary,
                  textSecondary: textSecondary,
                ),
                Divider(
                  height: 1,
                  thickness: 0.7,
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.08)
                      : Colors.black.withValues(alpha: 0.06),
                ),
                _TeamRowLine(
                  teamName: fixture.team2Name,
                  teamId: fixture.team2Id,
                  score: score2,
                  isWinner: isTeam2Win,
                  isDark: isDark,
                  textPrimary: textPrimary,
                  textSecondary: textSecondary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TeamRowLine extends StatelessWidget {
  final String teamName;
  final String teamId;
  final String? score;
  final bool isWinner;
  final bool isDark;
  final Color textPrimary;
  final Color textSecondary;

  const _TeamRowLine({
    required this.teamName,
    required this.teamId,
    required this.score,
    required this.isWinner,
    required this.isDark,
    required this.textPrimary,
    required this.textSecondary,
  });

  @override
  Widget build(BuildContext context) {
    final isTbd = teamId == 'TBD';
    final initial =
        teamName.trim().isNotEmpty ? teamName.trim()[0].toUpperCase() : '?';

    return Row(
      children: [
        Container(
          width: 20,
          height: 20,
          decoration: BoxDecoration(
            color: isWinner
                ? const Color(0xFF10B981).withValues(alpha: 0.18)
                : (isTbd
                    ? Colors.grey.withValues(alpha: 0.15)
                    : AppTheme.primaryOrange.withValues(alpha: 0.14)),
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: isWinner
              ? const Icon(Icons.check_rounded,
                  size: 13, color: Color(0xFF10B981))
              : Text(
                  isTbd ? '?' : initial,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: isTbd ? textSecondary : AppTheme.primaryOrange,
                  ),
                ),
        ),
        const SizedBox(width: 7),
        Expanded(
          child: Text(
            teamName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: isWinner ? FontWeight.w800 : FontWeight.w600,
              fontStyle: isTbd ? FontStyle.italic : FontStyle.normal,
              color: isWinner
                  ? (isDark
                      ? const Color(0xFF34D399)
                      : const Color(0xFF047857))
                  : (isTbd ? textSecondary : textPrimary),
            ),
          ),
        ),
        if (score != null && score!.isNotEmpty) ...[
          const SizedBox(width: 6),
          Text(
            score!,
            style: TextStyle(
              fontSize: 11,
              fontWeight: isWinner ? FontWeight.w800 : FontWeight.w600,
              color: isWinner
                  ? (isDark
                      ? const Color(0xFF34D399)
                      : const Color(0xFF047857))
                  : textPrimary,
            ),
          ),
        ],
      ],
    );
  }
}
