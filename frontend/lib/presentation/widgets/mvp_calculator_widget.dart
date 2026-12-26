import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:scorepatner/core/theme/app_theme.dart';
import 'package:scorepatner/data/models/match_model.dart';
import 'package:scorepatner/data/services/test_match_engine.dart';

/// MVP (Most Valuable Player) data for a single player
class MvpEntry {
  final String playerId;
  final String playerName;
  final String teamName;
  final double mvpPoints;
  final int runs;
  final int balls;
  final bool isOut;
  final bool hasBatted;
  final int wickets;
  final int runsConceded;
  final int bowlingOvers;
  final int bowlingBalls;
  final bool hasBowled;
  final int catches;
  final int runOuts;
  final bool isManOfMatch;

  MvpEntry({
    required this.playerId,
    required this.playerName,
    required this.teamName,
    required this.mvpPoints,
    this.runs = 0,
    this.balls = 0,
    this.isOut = false,
    this.hasBatted = false,
    this.wickets = 0,
    this.runsConceded = 0,
    this.bowlingOvers = 0,
    this.bowlingBalls = 0,
    this.hasBowled = false,
    this.catches = 0,
    this.runOuts = 0,
    this.isManOfMatch = false,
  });

  String get battingSummary =>
      hasBatted ? '$runs${isOut ? '' : '*'} ($balls)' : '';

  String get battingCompactSummary =>
      hasBatted ? '$runs${isOut ? '' : '*'}($balls)' : '';

  String get bowlingSummary =>
      hasBowled ? '$wickets/$runsConceded ($bowlingOvers.$bowlingBalls ov)' : '';

  MvpEntry copyWith({bool? isManOfMatch}) {
    return MvpEntry(
      playerId: playerId,
      playerName: playerName,
      teamName: teamName,
      mvpPoints: mvpPoints,
      runs: runs,
      balls: balls,
      isOut: isOut,
      hasBatted: hasBatted,
      wickets: wickets,
      runsConceded: runsConceded,
      bowlingOvers: bowlingOvers,
      bowlingBalls: bowlingBalls,
      hasBowled: hasBowled,
      catches: catches,
      runOuts: runOuts,
      isManOfMatch: isManOfMatch ?? this.isManOfMatch,
    );
  }
}

String? _resolveWinningTeamName(MatchModel match, {String? winnerTeamId}) {
  final effId = (winnerTeamId != null && winnerTeamId.isNotEmpty)
      ? winnerTeamId
      : match.winnerTeamId;
  if (effId != null && effId.isNotEmpty) {
    if (effId == match.team1Id) return match.team1Name;
    if (effId == match.team2Id) return match.team2Name;
    if (effId == 'tied' ||
        effId == 'Match Tied' ||
        effId == 'drawn' ||
        effId == 'Match Drawn') {
      return null;
    }
  }
  final wt = (match.winnerTeam ?? '').trim();
  if (wt.isNotEmpty &&
      wt != 'Match Tied' &&
      wt != 'Match Drawn' &&
      wt != 'No Result' &&
      wt != 'Match Abandoned') {
    return wt;
  }
  if (match.matchFormat != 'Test') {
    final t1 = match.isSuperOver && match.mainMatchScores != null
        ? match.mainMatchScores!['team1']!
        : match.team1Score;
    final t2 = match.isSuperOver && match.mainMatchScores != null
        ? match.mainMatchScores!['team2']!
        : match.team2Score;
    if (t1.runs > t2.runs) return match.team1Name;
    if (t2.runs > t1.runs) return match.team2Name;
  }
  return null;
}

/// Normalizes player/team names for cross-section matching (bat/bowl/field).
String normalizeMvpPlayerName(String raw) => raw
    .trim()
    .toLowerCase()
    .replaceAll(RegExp(r'\s*\((?:c|vc|wk|sub)\)\s*$', caseSensitive: false), '')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

String _normMvpName(String raw) => normalizeMvpPlayerName(raw);

bool _isWeakMvpId(String id) =>
    id.isEmpty || id.startsWith('temp_') || id.startsWith('p_');

/// Single source of truth for Player of the Match across header, LiveTab,
/// MatchCard, posters, and ScoringProvider. Combines batting + bowling + fielding
/// per player per team so all-rounders are never evaluated separately.
MvpEntry? resolvePlayerOfTheMatch(
  MatchModel match, {
  String? winnerTeamId,
  bool ignoreDeclared = false,
}) {
  final winningTeamName =
      _resolveWinningTeamName(match, winnerTeamId: winnerTeamId);

  if (match.matchFormat == 'Test') {
    final declared = ignoreDeclared ? '' : (match.result?.manOfMatch ?? '').trim();
    final agg = declared.isNotEmpty
        ? TestMatchEngine.findPlayerAggregate(match, declared)
        : TestMatchEngine.calculateManOfMatch(
            match,
            winnerTeamId: winnerTeamId ?? match.winnerTeamId,
          );
    if (agg != null) {
      return MvpEntry(
        playerId: agg.playerId.isNotEmpty ? agg.playerId : agg.playerName,
        playerName: agg.playerName,
        teamName: agg.teamName,
        mvpPoints: agg.impactPoints,
        runs: agg.totalRuns,
        balls: agg.totalBalls,
        isOut: agg.allInningsOut,
        hasBatted: agg.battingInnings.isNotEmpty,
        wickets: agg.totalWickets,
        runsConceded: agg.totalRunsConceded,
        bowlingOvers: agg.totalOvers,
        bowlingBalls: agg.remainderBalls,
        hasBowled: agg.bowlingInnings.isNotEmpty,
        isManOfMatch: true,
      );
    }
    if (declared.isNotEmpty) {
      return MvpEntry(
        playerId: declared,
        playerName: declared,
        teamName: winningTeamName ?? '',
        mvpPoints: 0,
        isManOfMatch: true,
      );
    }
    return null;
  }

  final ratings = _computeSortedMvpEntries(match);
  return _pickLoiPomFromRatings(
    match,
    ratings,
    winningTeamName: winningTeamName,
    ignoreDeclared: ignoreDeclared,
  );
}

MvpEntry? _pickLoiPomFromRatings(
  MatchModel match,
  List<MvpEntry> ratings, {
  required String? winningTeamName,
  bool ignoreDeclared = false,
}) {
  final winningPool = (winningTeamName != null && winningTeamName.isNotEmpty)
      ? ratings.where((p) => p.teamName == winningTeamName).toList()
      : ratings;
  final candidatePool = winningPool.isNotEmpty ? winningPool : ratings;
  final MvpEntry? best =
      candidatePool.isNotEmpty && candidatePool.first.mvpPoints > 0
          ? candidatePool.first
          : null;

  final declared = ignoreDeclared ? '' : (match.result?.manOfMatch ?? '').trim();
  if (declared.isNotEmpty) {
    final q = _normMvpName(declared);
    MvpEntry? matchIn(List<MvpEntry> list) {
      for (final p in list) {
        if (_normMvpName(p.playerName) == q) return p;
      }
      for (final p in list) {
        final n = _normMvpName(p.playerName);
        if (n.isNotEmpty && (n.contains(q) || q.contains(n))) return p;
      }
      return null;
    }

    final found = matchIn(winningPool) ?? matchIn(ratings);
    // Upgrade stale/split legacy MoM records when a winning all-rounder strictly outscores them.
    if (best != null &&
        (found == null ||
            (winningTeamName != null &&
                winningTeamName.isNotEmpty &&
                found.teamName != winningTeamName) ||
            best.mvpPoints > found.mvpPoints)) {
      return best.copyWith(isManOfMatch: true);
    }
    if (found != null) {
      return found.copyWith(isManOfMatch: true);
    }
    return best?.copyWith(isManOfMatch: true) ??
        MvpEntry(
          playerId: declared,
          playerName: declared,
          teamName: winningTeamName ?? '',
          mvpPoints: 0,
          isManOfMatch: true,
        );
  }

  return best?.copyWith(isManOfMatch: true);
}

List<MvpEntry> calculateMvpRatings(MatchModel match) {
  final entries = _computeSortedMvpEntries(match);
  final shouldMarkMom = match.status == 'completed' ||
      match.status == 'past' ||
      (match.result?.manOfMatch.trim().isNotEmpty ?? false);
  if (!shouldMarkMom || entries.isEmpty) return entries;

  final MvpEntry? pom = match.matchFormat == 'Test'
      ? resolvePlayerOfTheMatch(match)
      : _pickLoiPomFromRatings(
          match,
          entries,
          winningTeamName: _resolveWinningTeamName(match),
        );
  if (pom == null) return entries;

  bool matchedOnce = false;
  return entries.map((e) {
    if (!matchedOnce &&
        _normMvpName(e.teamName) == _normMvpName(pom.teamName) &&
        ((e.playerId.isNotEmpty && e.playerId == pom.playerId) ||
            _normMvpName(e.playerName) == _normMvpName(pom.playerName))) {
      matchedOnce = true;
      return e.copyWith(isManOfMatch: true);
    }
    return e;
  }).toList();
}

List<MvpEntry> _computeSortedMvpEntries(MatchModel match) {
  final List<_MvpAccumulator> playerList = [];

  _MvpAccumulator ensurePlayer(String id, String name, String team) {
    final normTeam = _normMvpName(team);
    final normName = _normMvpName(name);

    // Merge bat, bowl, and field records for the same player within the same team,
    // even when temp/separate playerIds were assigned per role.
    for (final existing in playerList) {
      if (_normMvpName(existing.team) != normTeam) continue;
      final idMatch = id.isNotEmpty && existing.playerId == id;
      final nameMatch =
          normName.isNotEmpty && _normMvpName(existing.name) == normName;
      if (idMatch || nameMatch) {
        if (id.isNotEmpty && _isWeakMvpId(existing.playerId) && !_isWeakMvpId(id)) {
          existing.playerId = id;
        }
        if (existing.name.trim().isEmpty && name.trim().isNotEmpty) {
          existing.name = name;
        }
        return existing;
      }
    }

    final acc = _MvpAccumulator(playerId: id, name: name, team: team);
    playerList.add(acc);
    return acc;
  }

  if (match.matchFormat == 'Test') {
    for (final inn in TestMatchEngine.resolveInnings(match)) {
      for (final batter in inn.score.batters) {
        if (batter.playerId.isEmpty && batter.playerName.trim().isEmpty) continue;
        final p = ensurePlayer(batter.playerId, batter.playerName, inn.teamName);
        p.hasBatted = true;
        p.runs += batter.runs;
        p.balls += batter.balls;
        p.fours += batter.fours;
        p.sixes += batter.sixes;
        p.isOut = p.isOut || batter.isOut;
      }
      final bowlTeam = inn.teamKey == 'team1' ? match.team2Name : match.team1Name;
      for (final bowler in inn.bowlers) {
        if (bowler.playerId.isEmpty && bowler.playerName.trim().isEmpty) continue;
        final p = ensurePlayer(bowler.playerId, bowler.playerName, bowlTeam);
        p.hasBowled = true;
        p.wickets += bowler.wickets;
        p.runsConceded += bowler.runs;
        p.maidens += bowler.maidens;
        p.bowlingOvers += bowler.overs;
        p.bowlingBalls += bowler.balls;
        p.oversBowled += bowler.overs + (bowler.balls / 6);
        p.dotBalls += _countDotBalls(match, bowler.playerId, bowler.playerName, inn.teamName);
      }
    }
  } else {
    final team1ScoreToUse = match.isSuperOver && match.mainMatchScores != null
        ? match.mainMatchScores!['team1']!
        : match.team1Score;
    final team2ScoreToUse = match.isSuperOver && match.mainMatchScores != null
        ? match.mainMatchScores!['team2']!
        : match.team2Score;

    // --- Process batting stats ---
    for (var batter in team1ScoreToUse.batters) {
      if (batter.playerId.isEmpty && batter.playerName.trim().isEmpty) continue;
      final p = ensurePlayer(batter.playerId, batter.playerName, match.team1Name);
      p.hasBatted = p.hasBatted || batter.runs > 0 || batter.balls > 0 || batter.isOut;
      p.runs = batter.runs;
      p.balls = batter.balls;
      p.fours = batter.fours;
      p.sixes = batter.sixes;
      p.isOut = batter.isOut;
    }
    for (var batter in team2ScoreToUse.batters) {
      if (batter.playerId.isEmpty && batter.playerName.trim().isEmpty) continue;
      final p = ensurePlayer(batter.playerId, batter.playerName, match.team2Name);
      p.hasBatted = p.hasBatted || batter.runs > 0 || batter.balls > 0 || batter.isOut;
      p.runs = batter.runs;
      p.balls = batter.balls;
      p.fours = batter.fours;
      p.sixes = batter.sixes;
      p.isOut = batter.isOut;
    }

    // --- Process bowling stats (team1Score.bowlers belong to team1; team2Score.bowlers belong to team2) ---
    for (var bowler in team1ScoreToUse.bowlers) {
      if (bowler.playerId.isEmpty && bowler.playerName.trim().isEmpty) continue;
      final p = ensurePlayer(bowler.playerId, bowler.playerName, match.team1Name);
      p.hasBowled = p.hasBowled || bowler.wickets > 0 || bowler.balls > 0 || bowler.overs > 0;
      p.wickets = bowler.wickets;
      p.runsConceded = bowler.runs;
      p.maidens = bowler.maidens;
      p.bowlingOvers = bowler.overs;
      p.bowlingBalls = bowler.balls;
      p.oversBowled = bowler.overs + (bowler.balls / 6);
      p.dotBalls = _countDotBalls(match, bowler.playerId, bowler.playerName, match.team2Name);
    }
    for (var bowler in team2ScoreToUse.bowlers) {
      if (bowler.playerId.isEmpty && bowler.playerName.trim().isEmpty) continue;
      final p = ensurePlayer(bowler.playerId, bowler.playerName, match.team2Name);
      p.hasBowled = p.hasBowled || bowler.wickets > 0 || bowler.balls > 0 || bowler.overs > 0;
      p.wickets = bowler.wickets;
      p.runsConceded = bowler.runs;
      p.maidens = bowler.maidens;
      p.bowlingOvers = bowler.overs;
      p.bowlingBalls = bowler.balls;
      p.oversBowled = bowler.overs + (bowler.balls / 6);
      p.dotBalls = _countDotBalls(match, bowler.playerId, bowler.playerName, match.team1Name);
    }
  }

  // --- Process fielding from ball events ---
  for (var ball in match.ballByBall) {
    if (ball.isSystemEvent || ball.battingTeam == 'SYSTEM') continue;
    if (ball.wicket != null) {
      final w = ball.wicket!;
      final wType = normalizeWicketType(w.type);
      final fId = w.fielderId ?? '';
      final rawFName = (w.fielderName ?? '').trim();
      if (fId.isEmpty && rawFName.isEmpty) continue;

      final batKey = TestMatchEngine.teamKeyForIdOrKey(match, ball.battingTeam);
      final fieldingTeam = batKey == 'team1' ? match.team2Name : match.team1Name;
      final fName = rawFName.isNotEmpty ? rawFName : 'Fielder';

      // Catches
      if (wType == 'caught' || wType == 'caught behind' || wType == 'catch') {
        ensurePlayer(fId, fName, fieldingTeam).catches++;
      }
      // Run outs
      if (wType == 'run out') {
        ensurePlayer(fId, fName, fieldingTeam).runOuts++;
      }
      // Stumpings
      if (wType == 'stumped' || wType == 'stumping') {
        ensurePlayer(fId, fName, fieldingTeam).stumpings++;
      }
    }
  }

  // --- Calculate combined MVP score (bat + bowl + field) ---
  final entries = playerList.map((p) {
    double score = 0;

    // Batting points: 1 run = 1 point
    score += p.runs * 1.0;

    // Bowling points: 1 wicket = 20 points
    score += p.wickets * 20.0;

    // Fielding points: caught = 2 points, run out = 5 points
    score += p.catches * 2.0;
    score += p.runOuts * 5.0;

    return MvpEntry(
      playerId: p.playerId.isNotEmpty ? p.playerId : p.name,
      playerName: p.name,
      teamName: p.team,
      mvpPoints: score,
      runs: p.runs,
      balls: p.balls,
      isOut: p.isOut,
      hasBatted: p.hasBatted,
      wickets: p.wickets,
      runsConceded: p.runsConceded,
      bowlingOvers: p.bowlingOvers,
      bowlingBalls: p.bowlingBalls,
      hasBowled: p.hasBowled,
      catches: p.catches,
      runOuts: p.runOuts,
      isManOfMatch: false,
    );
  }).toList();

  // Sort descending by combined MVP points
  entries.sort((a, b) => b.mvpPoints.compareTo(a.mvpPoints));
  return entries;
}

int _countDotBalls(
  MatchModel match,
  String bowlerId,
  String bowlerName,
  String battingTeamName,
) {
  final normName = _normMvpName(bowlerName);
  return match.ballByBall.where((b) {
    if (b.isSystemEvent || b.battingTeam == 'SYSTEM') return false;
    if (b.totalRuns != 0 || b.wicket != null || !b.isLegalBall) return false;
    final idMatch = bowlerId.isNotEmpty && b.bowlerId == bowlerId;
    final nameMatch =
        normName.isNotEmpty && _normMvpName(b.bowlerName) == normName;
    if (!idMatch && !nameMatch) return false;
    if (b.battingTeam.isNotEmpty) {
      final batKey = TestMatchEngine.teamKeyForIdOrKey(match, b.battingTeam);
      final expectedBatKey =
          battingTeamName == match.team1Name ? 'team1' : 'team2';
      return batKey == expectedBatKey;
    }
    return true;
  }).length;
}

class _MvpAccumulator {
  String playerId;
  String name;
  String team;
  int runs = 0;
  int balls = 0;
  int fours = 0;
  int sixes = 0;
  bool isOut = false;
  bool hasBatted = false;
  int wickets = 0;
  int runsConceded = 0;
  int maidens = 0;
  int bowlingOvers = 0;
  int bowlingBalls = 0;
  double oversBowled = 0;
  bool hasBowled = false;
  int dotBalls = 0;
  int catches = 0;
  int runOuts = 0;
  int stumpings = 0;

  _MvpAccumulator({required this.playerId, required this.name, required this.team});
}

/// Widget that displays combined MVP ratings on the Stars tab.
class MvpRatingCard extends StatelessWidget {
  final MatchModel match;
  final int maxPlayers;

  const MvpRatingCard({
    super.key,
    required this.match,
    this.maxPlayers = 8,
  });

  @override
  Widget build(BuildContext context) {
    final th = ThemeHelper.of(context);
    final mvpList = calculateMvpRatings(match);
    if (mvpList.isEmpty) return const SizedBox.shrink();

    final displayList = mvpList.take(maxPlayers).toList();
    final topScore = displayList.isNotEmpty ? displayList.first.mvpPoints : 1;

    return Container(
      decoration: BoxDecoration(
        color: th.cardBg,
        borderRadius: BorderRadius.circular(18.r),
        border: Border.all(
          color: th.isDark
              ? th.borderColor
              : AppTheme.primaryOrange.withValues(alpha: 0.18),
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
          // Header banner
          Container(
            width: double.infinity,
            padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 14.h),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: th.isDark
                    ? const [Color(0xFF2B1D12), Color(0xFF1F1B18)]
                    : [AppTheme.primaryOrange, const Color(0xFFD84315)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(17.r),
                topRight: Radius.circular(17.r),
              ),
            ),
            child: Row(
              children: [
                Container(
                  padding: EdgeInsets.all(7.w),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.16),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.auto_awesome_rounded,
                    color: Colors.amber.shade200,
                    size: 18.sp,
                  ),
                ),
                SizedBox(width: 10.w),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'MVP STARS',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                          fontSize: 14.sp,
                          letterSpacing: 0.8,
                        ),
                      ),
                      Text(
                        'Combined Bat • Bowl • Field Impact',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.82),
                          fontSize: 10.sp,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(width: 8.w),
                Container(
                  padding: EdgeInsets.symmetric(horizontal: 9.w, vertical: 3.h),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(12.r),
                  ),
                  child: Text(
                    'TOP ${displayList.length}',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 10.sp,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
          ),

          Padding(
            padding: EdgeInsets.fromLTRB(12.w, 12.h, 12.w, 4.h),
            child: Column(
              children: displayList.asMap().entries.map((entry) {
                final index = entry.key;
                final mvp = entry.value;
                final barWidth =
                    topScore > 0 ? (mvp.mvpPoints / topScore) : 0.0;
                final isLeader = index == 0;
                final accent = isLeader
                    ? Colors.amber.shade700
                    : index == 1
                        ? AppTheme.primaryOrange
                        : Colors.blueGrey;

                return Container(
                  margin: EdgeInsets.only(bottom: 10.h),
                  padding: EdgeInsets.all(12.w),
                  decoration: BoxDecoration(
                    color: isLeader
                        ? (th.isDark
                            ? const Color(0xFF282114)
                            : const Color(0xFFFFFBF0))
                        : th.containerColor.withValues(alpha: th.isDark ? 0.45 : 0.5),
                    borderRadius: BorderRadius.circular(14.r),
                    border: Border.all(
                      color: isLeader
                          ? Colors.amber.withValues(alpha: th.isDark ? 0.45 : 0.5)
                          : th.borderColor.withValues(alpha: 0.6),
                      width: isLeader ? 1.3 : 1,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          // Rank badge
                          Container(
                            width: 32.w,
                            height: 32.w,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: isLeader
                                  ? LinearGradient(
                                      colors: [
                                        Colors.amber.shade500,
                                        Colors.orange.shade700,
                                      ],
                                    )
                                  : null,
                              color: isLeader
                                  ? null
                                  : index == 1
                                      ? Colors.blueGrey.shade400
                                      : index == 2
                                          ? Colors.brown.shade400
                                          : th.cardBg,
                              border: index >= 3
                                  ? Border.all(color: th.borderColor)
                                  : null,
                            ),
                            child: isLeader
                                ? Icon(
                                    Icons.emoji_events_rounded,
                                    color: Colors.white,
                                    size: 16.sp,
                                  )
                                : Text(
                                    '${index + 1}',
                                    style: TextStyle(
                                      color: index < 3
                                          ? Colors.white
                                          : th.textSecondary,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 12.sp,
                                    ),
                                  ),
                          ),
                          SizedBox(width: 10.w),

                          // Player name, team & MOM badge
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        mvp.playerName,
                                        style: TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 13.sp,
                                          color: isLeader
                                              ? (th.isDark
                                                  ? Colors.amber.shade300
                                                  : Colors.amber.shade900)
                                              : th.textPrimary,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    if (mvp.isManOfMatch) ...[
                                      SizedBox(width: 6.w),
                                      Container(
                                        padding: EdgeInsets.symmetric(
                                          horizontal: 6.w,
                                          vertical: 2.h,
                                        ),
                                        decoration: BoxDecoration(
                                          gradient: LinearGradient(
                                            colors: [
                                              Colors.amber.shade600,
                                              Colors.orange.shade600,
                                            ],
                                          ),
                                          borderRadius:
                                              BorderRadius.circular(8.r),
                                        ),
                                        child: Text(
                                          'MOM',
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontSize: 8.5.sp,
                                            fontWeight: FontWeight.w900,
                                            letterSpacing: 0.4,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                if (mvp.teamName.trim().isNotEmpty) ...[
                                  SizedBox(height: 2.h),
                                  Text(
                                    mvp.teamName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 10.sp,
                                      fontWeight: FontWeight.w600,
                                      color: th.textSecondary,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          SizedBox(width: 8.w),

                          // Points pill
                          Container(
                            padding: EdgeInsets.symmetric(
                              horizontal: 10.w,
                              vertical: 5.h,
                            ),
                            decoration: BoxDecoration(
                              color: isLeader
                                  ? Colors.amber.withValues(alpha: 0.2)
                                  : AppTheme.primaryOrange.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(12.r),
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  mvp.mvpPoints.toStringAsFixed(0),
                                  style: TextStyle(
                                    fontWeight: FontWeight.w900,
                                    fontSize: 14.sp,
                                    height: 1.0,
                                    color: isLeader
                                        ? (th.isDark
                                            ? Colors.amber.shade300
                                            : Colors.amber.shade900)
                                        : AppTheme.primaryOrange,
                                  ),
                                ),
                                SizedBox(height: 1.h),
                                Text(
                                  'PTS',
                                  style: TextStyle(
                                    fontSize: 8.sp,
                                    fontWeight: FontWeight.w700,
                                    color: th.textSecondary,
                                    height: 1.0,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),

                      // Combined Bat / Bowl / Field contribution chips
                      SizedBox(height: 8.h),
                      _buildContributionChips(th, mvp),

                      // Relative impact bar
                      SizedBox(height: 8.h),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4.r),
                        child: LinearProgressIndicator(
                          value: barWidth.clamp(0.0, 1.0),
                          minHeight: 5,
                          backgroundColor:
                              th.borderColor.withValues(alpha: 0.35),
                          valueColor: AlwaysStoppedAnimation(
                            accent.withValues(alpha: isLeader ? 1.0 : 0.78),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ),

          // Points formula footer
          Padding(
            padding: EdgeInsets.fromLTRB(16.w, 0, 16.w, 12.h),
            child: Text(
              'Scoring: 1 pt/run • 20 pts/wkt • 2 pts/catch • 5 pts/run out',
              style: TextStyle(
                fontSize: 9.5.sp,
                color: th.textSecondary,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildContributionChips(ThemeHelper th, MvpEntry mvp) {
    final chips = <Widget>[];
    if (mvp.hasBatted || mvp.runs > 0 || mvp.balls > 0) {
      chips.add(
        _statPill(
          th,
          icon: Icons.sports_cricket_rounded,
          label: mvp.battingCompactSummary.isNotEmpty
              ? mvp.battingCompactSummary
              : '${mvp.runs}(${mvp.balls})',
          color: AppTheme.primaryOrange,
        ),
      );
    }
    if (mvp.hasBowled &&
        (mvp.wickets > 0 || mvp.bowlingOvers > 0 || mvp.bowlingBalls > 0)) {
      chips.add(
        _statPill(
          th,
          icon: Icons.sports_baseball_rounded,
          label: mvp.wickets > 0
              ? '${mvp.wickets}/${mvp.runsConceded} (${mvp.bowlingOvers}.${mvp.bowlingBalls})'
              : '0/${mvp.runsConceded} (${mvp.bowlingOvers}.${mvp.bowlingBalls})',
          color: Colors.blue.shade600,
        ),
      );
    }
    if (mvp.catches > 0 || mvp.runOuts > 0) {
      final fParts = <String>[
        if (mvp.catches > 0) '${mvp.catches} ct',
        if (mvp.runOuts > 0) '${mvp.runOuts} ro',
      ];
      chips.add(
        _statPill(
          th,
          icon: Icons.sports_handball_rounded,
          label: fParts.join(' • '),
          color: Colors.teal.shade600,
        ),
      );
    }
    if (chips.isEmpty) return const SizedBox.shrink();

    return Wrap(
      spacing: 6.w,
      runSpacing: 6.h,
      children: chips,
    );
  }

  Widget _statPill(
    ThemeHelper th, {
    required IconData icon,
    required String label,
    required Color color,
  }) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 3.h),
      decoration: BoxDecoration(
        color: color.withValues(alpha: th.isDark ? 0.16 : 0.1),
        borderRadius: BorderRadius.circular(8.r),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11.sp, color: color),
          SizedBox(width: 4.w),
          Text(
            label,
            style: TextStyle(
              fontSize: 10.sp,
              fontWeight: FontWeight.w700,
              color: th.isDark ? Colors.white.withValues(alpha: 0.9) : color,
            ),
          ),
        ],
      ),
    );
  }
}

