import '../models/match_model.dart';

/// Generates punchy, match-aware cricket commentary for both written feeds
/// and low-latency TTS playback with zero network delay.
class LiveCommentaryEngine {
  LiveCommentaryEngine._();

  static String _pickName(String? primary, String? secondary, String fallback) {
    final p = (primary ?? '').trim();
    if (p.isNotEmpty) return p;
    final s = (secondary ?? '').trim();
    if (s.isNotEmpty) return s;
    return fallback;
  }

  static List<BallEvent> _priorInningsBalls(
    List<BallEvent>? balls, {
    int? inningsNumber,
    BallEvent? upToEvent,
  }) {
    if (balls == null || balls.isEmpty) return const [];
    final out = <BallEvent>[];
    for (final b in balls) {
      if (upToEvent != null && identical(b, upToEvent)) break;
      if (b.isSystemEvent || b.battingTeam == 'SYSTEM') continue;
      if (inningsNumber != null &&
          b.inningsNumber != null &&
          b.inningsNumber != inningsNumber) {
        continue;
      }
      out.add(b);
    }
    return out;
  }

  static bool _isBoundary(BallEvent b) =>
      b.wicket == null && b.extraType != 'wide' && (b.runs == 4 || b.runs == 6);

  static bool _isDotBall(BallEvent b) =>
      b.wicket == null &&
      b.extraType == null &&
      b.runs == 0 &&
      b.extraRuns == 0;

  static bool _isBowlerWicket(BallEvent b) =>
      b.wicket != null &&
      !normalizeWicketType(b.wicket!.type).contains('run out') &&
      !normalizeWicketType(b.wicket!.type).contains('retired') &&
      !normalizeWicketType(b.wicket!.type).contains('obstruct');

  static _BallContext _analyzeContext({
    required MatchModel? match,
    required List<BallEvent> priorBalls,
    required int overNumber,
    required int ballNumber,
    required String bowlerId,
    required String bowlerName,
    required int runs,
    required String? extraType,
    required int extraRuns,
    required bool isWicket,
    required String? wicketType,
    required bool isMaidenOver,
  }) {
    int priorBoundaryStreak = 0;
    for (int i = priorBalls.length - 1; i >= 0; i--) {
      if (_isBoundary(priorBalls[i])) {
        priorBoundaryStreak++;
      } else {
        break;
      }
    }

    int priorDotStreak = 0;
    for (int i = priorBalls.length - 1; i >= 0; i--) {
      if (_isDotBall(priorBalls[i])) {
        priorDotStreak++;
      } else {
        break;
      }
    }

    int bowlerWicketStreak = 0;
    for (int i = priorBalls.length - 1; i >= 0; i--) {
      final b = priorBalls[i];
      if (!b.isLegalBall) continue;
      final sameBowler =
          (bowlerId.isNotEmpty && b.bowlerId == bowlerId) ||
              (bowlerName.isNotEmpty &&
                  b.bowlerName.toLowerCase() == bowlerName.toLowerCase());
      if (!sameBowler) continue;
      if (_isBowlerWicket(b)) {
        bowlerWicketStreak++;
      } else {
        break;
      }
    }

    final currentIsBowlerWicket =
        isWicket &&
        !normalizeWicketType(wicketType).contains('run out') &&
        !normalizeWicketType(wicketType).contains('retired') &&
        !normalizeWicketType(wicketType).contains('obstruct');

    final isHatTrick = currentIsBowlerWicket && bowlerWicketStreak >= 2;
    final isTwoInTwo = currentIsBowlerWicket && bowlerWicketStreak == 1;
    final survivingHatTrick = !isWicket && bowlerWicketStreak >= 2;

    final currentIsBoundary =
        !isWicket && extraType != 'wide' && (runs == 4 || runs == 6);
    final boundaryStreak = currentIsBoundary ? priorBoundaryStreak + 1 : 0;

    final currentIsDot =
        !isWicket && extraType == null && runs == 0 && extraRuns == 0;
    final dotStreak = currentIsDot ? priorDotStreak + 1 : 0;
    final brokeShackles =
        !currentIsDot && !isWicket && priorDotStreak >= 3 && runs >= 2;

    final isTest = match?.matchFormat == 'Test';
    final oversLimit = match?.oversPerSide ?? 0;
    final isPowerplay = match != null && !isTest && match.currentPowerplay != null;
    final isDeathOver =
        !isTest && oversLimit >= 5 && overNumber >= oversLimit - 2;

    String? chaseHook;
    if (match != null && match.target != null) {
      final isChaseInnings =
          isTest ? match.currentInnings == 4 : match.currentInnings >= 2;
      if (isChaseInnings) {
        final needed = match.runsRequired;
        final left = match.ballsRemaining;
        if (needed == 0 && match.status != 'completed') {
          chaseHook = 'Scores level — just a whisker away!';
        } else if (needed == 0 && match.status == 'completed') {
          chaseHook = 'And that seals the chase in style!';
        } else if (!isTest && left > 0 && left <= 18 && needed <= 36) {
          chaseHook =
              '$needed needed off $left ${left == 1 ? 'ball' : 'balls'}!';
        } else if (!isTest && currentIsBoundary && needed <= 24 && left > 0) {
          chaseHook = 'Down to $needed off $left!';
        }
      }
    }

    return _BallContext(
      boundaryStreak: boundaryStreak,
      dotStreak: dotStreak,
      brokeShackles: brokeShackles,
      isHatTrick: isHatTrick,
      isTwoInTwo: isTwoInTwo,
      survivingHatTrick: survivingHatTrick,
      isMaidenOver: isMaidenOver,
      isPowerplay: isPowerplay,
      isDeathOver: isDeathOver,
      isTest: isTest,
      chaseHook: chaseHook,
      recentCommentaries: priorBalls
          .skip(priorBalls.length > 5 ? priorBalls.length - 5 : 0)
          .map((e) => _normalizeWords(e.commentary))
          .toList(),
    );
  }

  /// Avoids back-to-back repeats using prior ball commentaries + deterministic offset.
  static String _pickVaried(
    List<String> options,
    int seed,
    List<String> recentCommentaries,
  ) {
    if (options.length == 1) return options.first;
    final start = seed.abs() % options.length;
    for (int offset = 0; offset < options.length; offset++) {
      final candidate = options[(start + offset) % options.length];
      final key = _dedupStem(candidate);
      final usedRecently = recentCommentaries.any((c) => c.contains(key));
      if (!usedRecently) return candidate;
    }
    return options[start];
  }

  static String _normalizeWords(String text) => text
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9 ]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  static String _dedupStem(String line) {
    final normalized = _normalizeWords(line);
    final words = normalized.split(' ').where((w) => w.length > 3).toList();
    if (words.length >= 3) return words.take(3).join(' ');
    return normalized;
  }

  /// Written feed commentary generated during live scoring.
  static String buildWrittenCommentary({
    required int overNumber,
    required int ballNumber,
    required String bowlerName,
    required String batsmanName,
    required int runs,
    String? extraType,
    int extraRuns = 0,
    bool isWicket = false,
    String? wicketType,
    String? fielderName,
    MatchModel? match,
    List<BallEvent>? recentBalls,
    List<BatterStats>? updatedBatters,
    List<BowlerStats>? updatedBowlers,
    bool bowlerGetsWicket = false,
    String? strikerId,
    String bowlerId = '',
    int? inningsNumber,
    bool isMaidenOver = false,
  }) {
    final bowler = _pickName(bowlerName, null, 'Bowler');
    final batter = _pickName(batsmanName, null, 'Batter');
    final prior = _priorInningsBalls(
      recentBalls ?? match?.ballByBall,
      inningsNumber: inningsNumber ?? match?.currentInnings,
    );
    final ctx = _analyzeContext(
      match: match,
      priorBalls: prior,
      overNumber: overNumber,
      ballNumber: ballNumber,
      bowlerId: bowlerId,
      bowlerName: bowler,
      runs: runs,
      extraType: extraType,
      extraRuns: extraRuns,
      isWicket: isWicket,
      wicketType: wicketType,
      isMaidenOver: isMaidenOver,
    );

    final seed = overNumber * 13 + ballNumber * 5 + prior.length * 2 + runs;
    final core = _buildActionLine(
      bowler: bowler,
      batter: batter,
      runs: runs,
      extraType: extraType,
      extraRuns: extraRuns,
      isWicket: isWicket,
      wicketType: wicketType,
      fielderName: fielderName,
      ctx: ctx,
      seed: seed,
      spokenStyle: false,
    );

    final prefix = '$overNumber.$ballNumber $bowler to $batter, ';
    final hook = _buildContextTag(bowler: bowler, batter: batter, ctx: ctx);
    final battingMilestone =
        (updatedBatters != null && strikerId != null && !isWicket)
            ? buildMilestonesText(updatedBatters, strikerId, runs)
            : '';
    final bowlingMilestone = (isWicket &&
            (bowlerGetsWicket || _isBowlerCreditedWicket(wicketType)))
        ? _buildBowlingMilestoneFromState(
            updatedBowlers: updatedBowlers,
            prior: prior,
            bowlerId: bowlerId,
            bowlerName: bowler,
            spokenStyle: false,
          )
        : '';

    return '$prefix$core$hook$battingMilestone$bowlingMilestone';
  }

  /// Punchy, natural spoken commentary (no "0.1" decimals or emojis), including
  /// IPL-style calls for 50, 100, 3-wicket hauls, and match-winning moments.
  static String buildSpokenCommentary(
    BallEvent event, {
    MatchModel? match,
    String? batsmanName,
    String? bowlerName,
  }) {
    if (event.isSystemEvent) return '';

    final batter = _pickName(event.batsmanName, batsmanName, 'the batter');
    final bowler = _pickName(event.bowlerName, bowlerName, 'the bowler');
    final prior = _priorInningsBalls(
      match?.ballByBall,
      inningsNumber: event.inningsNumber ?? match?.currentInnings,
      upToEvent: event,
    );

    final isMaidenOver =
        event.isLegalBall &&
        event.ballNumber == 6 &&
        event.runs == 0 &&
        event.extraRuns == 0 &&
        prior.length >= 5 &&
        prior
            .skip(prior.length - 5)
            .every((b) =>
                b.overNumber == event.overNumber &&
                b.runs == 0 &&
                (b.extraType == 'bye' ||
                    b.extraType == 'leg-bye' ||
                    b.extraRuns == 0));

    final ctx = _analyzeContext(
      match: match,
      priorBalls: prior,
      overNumber: event.overNumber,
      ballNumber: event.ballNumber,
      bowlerId: event.bowlerId,
      bowlerName: bowler,
      runs: event.runs,
      extraType: event.extraType,
      extraRuns: event.extraRuns,
      isWicket: event.wicket != null,
      wicketType: event.wicket?.type,
      isMaidenOver: isMaidenOver,
    );

    final seed =
        event.overNumber * 13 +
        event.ballNumber * 5 +
        prior.length * 2 +
        event.runs;

    final core = _buildActionLine(
      bowler: bowler,
      batter: batter,
      runs: event.runs,
      extraType: event.extraType,
      extraRuns: event.extraRuns,
      isWicket: event.wicket != null,
      wicketType: event.wicket?.type,
      fielderName: event.wicket?.fielderName,
      ctx: ctx,
      seed: seed,
      spokenStyle: true,
    );

    final hook = _buildContextTag(bowler: bowler, batter: batter, ctx: ctx);
    final batterMilestone = event.wicket == null && event.runs > 0
        ? _buildSpokenBatterMilestone(event, batter: batter, prior: prior, match: match)
        : '';
    final bowlerMilestone = _isBowlerWicket(event)
        ? _buildBowlingMilestoneFromState(
            updatedBowlers: _isLatestEvent(match, event) ? _bowlingScore(match)?.bowlers : null,
            prior: prior,
            bowlerId: event.bowlerId,
            bowlerName: bowler,
            spokenStyle: true,
            countFromPriorOnWicket: true,
          )
        : '';
    final winCall = (match != null &&
            match.status == 'completed' &&
            match.result != null &&
            _isLastRealBallInMatch(match, event))
        ? ' ${buildMatchResultCommentary(
            winnerTeamName: match.result!.winner,
            margin: match.result!.margin,
            manOfMatch: match.result!.manOfMatch,
            spokenStyle: true,
          )}'
        : '';

    return '$core$hook$batterMilestone$bowlerMilestone$winCall'.trim();
  }

  static bool _isBowlerCreditedWicket(String? wicketType) {
    final type = normalizeWicketType(wicketType);
    return !type.contains('run out') &&
        !type.contains('retired') &&
        !type.contains('obstruct');
  }

  static TeamScore? _battingScore(MatchModel? match) {
    if (match == null) return null;
    return match.currentBattingTeam == 'team1' ? match.team1Score : match.team2Score;
  }

  static TeamScore? _bowlingScore(MatchModel? match) {
    if (match == null) return null;
    return match.currentBattingTeam == 'team1' ? match.team2Score : match.team1Score;
  }

  static bool _isLatestEvent(MatchModel? match, BallEvent event) {
    if (match == null || match.ballByBall.isEmpty) return false;
    return identical(match.ballByBall.last, event);
  }

  static bool _isLastRealBallInMatch(MatchModel match, BallEvent event) {
    for (int i = match.ballByBall.length - 1; i >= 0; i--) {
      final b = match.ballByBall[i];
      if (!b.isSystemEvent && b.battingTeam != 'SYSTEM') {
        return identical(b, event);
      }
    }
    return false;
  }

  static String _buildSpokenBatterMilestone(
    BallEvent event, {
    required String batter,
    required List<BallEvent> prior,
    required MatchModel? match,
  }) {
    int prevRuns = 0;
    int ballsFaced = event.extraType != 'wide' ? 1 : 0;
    bool hasPriorForBatter = false;

    for (final b in prior) {
      final sameBatter =
          (event.batsmanId.isNotEmpty && b.batsmanId == event.batsmanId) ||
              (b.batsmanName.isNotEmpty &&
                  b.batsmanName.toLowerCase() == batter.toLowerCase());
      if (!sameBatter) continue;
      hasPriorForBatter = true;
      prevRuns += b.runs;
      if (b.extraType != 'wide') ballsFaced++;
    }

    int newRuns = prevRuns + event.runs;

    if (!hasPriorForBatter && _isLatestEvent(match, event)) {
      final batters = _battingScore(match)?.batters ?? const <BatterStats>[];
      final stat = batters.cast<BatterStats?>().firstWhere(
        (b) =>
            (event.batsmanId.isNotEmpty && b!.playerId == event.batsmanId) ||
            b!.playerName.toLowerCase() == batter.toLowerCase(),
        orElse: () => null,
      );
      if (stat != null && stat.runs >= event.runs) {
        newRuns = stat.runs;
        prevRuns = stat.runs - event.runs;
        ballsFaced = stat.balls > 0 ? stat.balls : ballsFaced;
      }
    }

    return _formatBatterMilestone(
      displayName: batter,
      prevRuns: prevRuns,
      newRuns: newRuns,
      balls: ballsFaced,
      spokenStyle: true,
    );
  }

  static String _buildBowlingMilestoneFromState({
    required List<BowlerStats>? updatedBowlers,
    required List<BallEvent> prior,
    required String bowlerId,
    required String bowlerName,
    required bool spokenStyle,
    bool countFromPriorOnWicket = false,
  }) {
    int wickets = 0;
    int bowlerRuns = 0;
    if (updatedBowlers != null) {
      final stat = updatedBowlers.cast<BowlerStats?>().firstWhere(
        (b) =>
            (bowlerId.isNotEmpty && b!.playerId == bowlerId) ||
            b!.playerName.toLowerCase() == bowlerName.toLowerCase(),
        orElse: () => null,
      );
      if (stat != null) {
        wickets = stat.wickets;
        bowlerRuns = stat.runs;
      }
    }
    if (wickets == 0 && (countFromPriorOnWicket || updatedBowlers == null)) {
      wickets = 1;
      for (final b in prior) {
        final sameBowler =
            (bowlerId.isNotEmpty && b.bowlerId == bowlerId) ||
                (b.bowlerName.isNotEmpty &&
                    b.bowlerName.toLowerCase() == bowlerName.toLowerCase());
        if (!sameBowler) continue;
        if (_isBowlerWicket(b)) wickets++;
        if (b.extraType != 'bye' && b.extraType != 'leg-bye') {
          bowlerRuns += b.runs + b.extraRuns;
        }
      }
    }

    if (wickets == 5) {
      return spokenStyle
          ? ' Five-wicket haul for $bowlerName! Unbelievable match-winning spell!'
          : '\n\n🏆 FIVE-WICKET HAUL! Unbelievable spell by ${bowlerName.toUpperCase()} — 5 wickets tonight!';
    }
    if (wickets == 3) {
      final figures = bowlerRuns > 0 ? ' ($wickets for $bowlerRuns)' : '';
      return spokenStyle
          ? ' Three wickets for $bowlerName! Sensational IPL-style spell tonight, tearing right through the batting lineup!'
          : '\n\n💥 THREE-WICKET HAUL! ${bowlerName.toUpperCase()} is breathing fire$figures — big spell tonight!';
    }
    return '';
  }

  /// IPL-style victory celebration for winning team (used in feed & spoken finish).
  static String buildMatchResultCommentary({
    required String winnerTeamName,
    required String margin,
    String? manOfMatch,
    bool spokenStyle = false,
  }) {
    final mom = (manOfMatch ?? '').trim();
    if (winnerTeamName == 'Match Tied') {
      return spokenStyle
          ? 'What a thriller! Scores are level, nothing separates these two sides at the finish!'
          : '🔥 WHAT A THRILLER! Match Tied — nothing separates these two sides after an unforgettable battle!';
    }
    if (winnerTeamName == 'Match Drawn' || winnerTeamName == 'No Result') {
      return 'Match concluded: $winnerTeamName.';
    }
    if (spokenStyle) {
      final momLine = mom.isNotEmpty ? ' Star of the match is $mom.' : '';
      return 'Victory for $winnerTeamName! What an incredible finish under pressure, they win by $margin!$momLine';
    }
    final momLine = mom.isNotEmpty ? ' Player of the Match: $mom.' : '';
    return '🏆 VICTORY FOR ${winnerTeamName.toUpperCase()}! Scenes of celebration — $winnerTeamName seal an electrifying win by $margin!$momLine';
  }

  /// Instant welcome commentary spoken when the user toggles audio ON.
  static String buildMatchIntro(MatchModel match) {
    final isTeam1 = match.currentBattingTeam == 'team1';
    final battingTeam = isTeam1 ? match.team1Name : match.team2Name;
    final score = isTeam1 ? match.team1Score : match.team2Score;
    final wicketsWord = score.wickets == 1 ? 'wicket' : 'wickets';

    final base =
        'Live commentary on. $battingTeam are ${score.runs} for ${score.wickets} $wicketsWord after ${score.overs.toStringAsFixed(1)} overs';
    if (match.target != null &&
        match.runsRequired > 0 &&
        match.ballsRemaining > 0) {
      return '$base, needing ${match.runsRequired} runs off ${match.ballsRemaining} balls.';
    }
    if (match.target != null && match.runsRequired > 0) {
      return '$base, needing ${match.runsRequired} runs to win.';
    }
    return '$base.';
  }

  static String _buildActionLine({
    required String bowler,
    required String batter,
    required int runs,
    required String? extraType,
    required int extraRuns,
    required bool isWicket,
    required String? wicketType,
    required String? fielderName,
    required _BallContext ctx,
    required int seed,
    required bool spokenStyle,
  }) {
    if (isWicket) {
      final wicketCall = _buildWicketLine(
        type: wicketType,
        fielderName: fielderName,
        bowler: bowler,
        batter: batter,
        ctx: ctx,
        seed: seed,
      );
      if (extraType != null) {
        return '$wicketCall Plus a ${_extraLabel(extraType, extraRuns)}.';
      }
      return wicketCall;
    }

    if (extraType != null) {
      return _buildExtraLine(
        extraType: extraType,
        extraRuns: extraRuns,
        runs: runs,
        bowler: bowler,
        batter: batter,
        ctx: ctx,
        seed: seed,
      );
    }

    if (runs == 6) {
      final options = spokenStyle
          ? [
              'Sixer! $batter sends $bowler sailing deep into the stands!',
              'What a shot! Clean strike by $batter, high and handsome for six!',
              'Boom! $batter picks the length early and hammers it over long-on for six!',
              'Into the crowd! Brilliant power hitting by $batter!',
              'Maximum! Right out of the middle of the bat, cleared the ropes easily!',
              'Six more! $batter takes on $bowler and sends it straight down the ground!',
            ]
          : [
              'SIX! Launches it into orbit! Massive strike over long-on.',
              'SIX! Clean hit, sails way back over the ropes!',
              'SIX! Pickup shot over square leg, what a sweet sound off the bat!',
              'SIX! Straight down the ground, right into the sightscreen!',
              'SIX! Picks the length early and dispatches it with pure muscle!',
              'SIX! Crowd goes wild as $batter sends it sailing!',
            ];
      return _pickVaried(options, seed, ctx.recentCommentaries);
    }

    if (runs == 4) {
      final options = spokenStyle
          ? [
              'Shot! Gorgeous cover drive by $batter, races away for four!',
              'Boundary! $batter finds the gap cleanly, no chance for the fielder!',
              'Four runs! Short from $bowler, and $batter pulls it hard to the fence!',
              'Superb timing by $batter! Pierces the gap like an arrow for four!',
              'Four more! Slashed away past point, punished the width!',
              'Whipped off the pads! Lovely wristwork by $batter, four runs through mid-wicket!',
            ]
          : [
              'FOUR! Glorious cover drive, pure timing through the gap!',
              'FOUR! Smashed back past $bowler, mid-off had no chance!',
              'FOUR! Rocks back and pulls it disdainfully through mid-wicket!',
              'FOUR! Slashed fiercely past point, races across the turf!',
              'FOUR! Elegant flick off the pads through square leg!',
              'FOUR! Short and wide, punished clinically to the fence!',
            ];
      return _pickVaried(options, seed, ctx.recentCommentaries);
    }

    if (runs == 0) {
      final options = spokenStyle
          ? [
              'Dot ball. Tight line from $bowler, solid defense by $batter.',
              'Beaten! Lovely delivery from $bowler, zips right past the outside edge!',
              'Well bowled! $bowler keeps it tight, no room to free the arms.',
              'Driven straight to cover, no way through the inner ring.',
              'Big shout for LBW from $bowler, turned down! Sharp delivery.',
              'Left alone outside off. Good contest in the middle!',
            ]
          : [
              'No run, tight line and length, solid defensive push.',
              'No run, beaten! Zips past the outside edge off the seam.',
              'No run, punched crisply but straight to cover.',
              'No run, cramped for space and forced to block.',
              'No run, huge shout for LBW turned down! Keeps the batter honest.',
              'No run, swings late outside off, left alone watchfully.',
            ];
      return _pickVaried(options, seed, ctx.recentCommentaries);
    }

    if (runs == 1) {
      final options = spokenStyle
          ? [
              'Quick single! Smart cricket by $batter, rotating the strike.',
              'Guided softly to third man by $batter, easy single.',
              'Clipped off the pads by $batter into the leg side for one.',
              'Soft hands into the gap, good running for a single.',
              'Punched down the ground off $bowler for a brisk single.',
              'Finds the gap nicely, they take one comfortably.',
            ]
          : [
              '1 run, tapped into the gap for a quick single.',
              '1 run, glided softly to third man to rotate strike.',
              '1 run, clipped off the pads to deep square leg.',
              '1 run, punched down the ground, smart cricket.',
              '1 run, hurried push to mid-on, good running between the wickets.',
              '1 run, thick edge rolls safely into the gap.',
            ];
      return _pickVaried(options, seed, ctx.recentCommentaries);
    }

    if (runs == 2) {
      final options = spokenStyle
          ? [
              'Superb hustle! $batter pockets two runs into deep space.',
              'Two runs! $batter places it nicely wide of the sweeper.',
              'Driven into the covers by $batter, easy couple!',
              'Clever placement off $bowler, turns one into two.',
            ]
          : [
              '2 runs, placed nicely into the deep, brisk sprint for the second!',
              '2 runs, driven smoothly through cover, well chased in the deep.',
              '2 runs, tucked off the hips into open space, easy couple.',
              '2 runs, over-pitched from $bowler, tucked away for a brace.',
            ];
      return _pickVaried(options, seed, ctx.recentCommentaries);
    }

    if (runs == 3) {
      final options = spokenStyle
          ? [
              'Three runs! Terrific chase near the boundary saves one!',
              'Sweetly timed by $batter, they push hard and run three!',
              'Brilliant running between the wickets, three runs taken!',
            ]
          : [
              '3 runs, glorious timing, stopped right on the boundary cushion!',
              '3 runs, long chase for the fielder and great hustle by the batters.',
              '3 runs, pierces the infield cleanly, turns two into three!',
            ];
      return _pickVaried(options, seed, ctx.recentCommentaries);
    }

    return '$runs runs to $batter off $bowler.';
  }

  static String _buildExtraLine({
    required String extraType,
    required int extraRuns,
    required int runs,
    required String bowler,
    required String batter,
    required _BallContext ctx,
    required int seed,
  }) {
    if (extraType == 'wide') {
      if (extraRuns >= 5) {
        return 'Way down leg, races away for five wides!';
      }
      if (extraRuns > 1) {
        final extraRan = extraRuns - 1;
        return 'Wide ball and they steal $extraRan extra ${extraRan == 1 ? 'run' : 'runs'}!';
      }
      final options = [
        'Wide! Strays outside off stump from $bowler.',
        'Wide down the leg side, extra run to the batting side.',
        'Wide call! Pressure showing slightly on $bowler.',
      ];
      return _pickVaried(options, seed, ctx.recentCommentaries);
    }

    if (extraType == 'no-ball') {
      final freeHit = ctx.isTest ? '' : ' Free Hit coming up!';
      if (runs == 6) {
        return 'NO BALL AND A SIX! Double blow on $bowler, $batter clubs it!$freeHit';
      }
      if (runs == 4) {
        return 'NO BALL AND FOUR! Costly overstep by $bowler, punished by $batter!$freeHit';
      }
      if (runs > 0) {
        return 'No ball! Overstepped by $bowler, plus $runs off the bat.$freeHit';
      }
      return 'No ball! $bowler oversteps the crease, bonus run.$freeHit';
    }

    if (extraType == 'bye') {
      final totalByes = extraRuns + runs;
      if (totalByes >= 4) {
        return '$totalByes byes! Beats keeper and batter alike, races to the rope!';
      }
      return '$totalByes ${totalByes == 1 ? 'bye' : 'byes'}, sneaky running past the keeper.';
    }

    if (extraType == 'leg-bye') {
      final totalLb = extraRuns + runs;
      if (totalLb >= 4) {
        return '$totalLb leg byes! Clips the pad and speeds down to fine leg!';
      }
      return '$totalLb leg ${totalLb == 1 ? 'bye' : 'byes'}, off the pad into space.';
    }

    return '$extraRuns extra${extraRuns == 1 ? '' : 's'}.';
  }

  static String _buildWicketLine({
    required String? type,
    required String? fielderName,
    required String bowler,
    required String batter,
    required _BallContext ctx,
    required int seed,
  }) {
    final wType = normalizeWicketType(type);
    final fielder = (fielderName ?? '').trim();

    if (wType.contains('caught and bowled') ||
        (wType.contains('caught') &&
            fielder.isNotEmpty &&
            fielder.toLowerCase() == bowler.toLowerCase())) {
      return 'CAUGHT AND BOWLED! Lightning grab by $bowler, $batter is out!';
    }

    if (wType == 'bowled' || wType == 'b') {
      final options = [
        'TIMBER! Clean bowled! $bowler shatters the stumps, $batter has to go!',
        'KNOCKED HIM OVER! $bowler bursts right through $batter!',
        'CLEAN BOWLED! Ripper from $bowler sends the bails flying!',
      ];
      return _pickVaried(options, seed, ctx.recentCommentaries);
    }

    if (wType.contains('caught') || wType == 'c' || wType == 'catch') {
      if (fielder.isNotEmpty) {
        final options = [
          'OUT! Caught! $batter hits it high and $fielder takes a safe catch!',
          'EDGED AND TAKEN! Sharp catch by $fielder off $bowler!',
          'GONE! Straight into the hands of $fielder, big breakthrough!',
        ];
        return _pickVaried(options, seed, ctx.recentCommentaries);
      }
      final options = [
        'OUT! Caught! $batter holes out and $bowler gets the breakthrough!',
        'EDGED AND GONE! Taken cleanly, $batter walks back!',
      ];
      return _pickVaried(options, seed, ctx.recentCommentaries);
    }

    if (wType.contains('lbw')) {
      final options = [
        'PLUMB IN FRONT! LBW! Huge appeal and the finger goes up, $batter is gone!',
        'TRAPPED IN FRONT! Dead straight from $bowler, LBW!',
      ];
      return _pickVaried(options, seed, ctx.recentCommentaries);
    }

    if (wType.contains('run out') || wType == 'ro') {
      if (fielder.isNotEmpty) {
        return 'RUN OUT! Razor-sharp work from $fielder catches $batter short of the crease!';
      }
      return 'RUN OUT! Terrible mix-up in the middle and $batter has to walk!';
    }

    if (wType.contains('stumped') || wType == 'st') {
      final keeper = fielder.isNotEmpty ? fielder : 'the keeper';
      return 'STUMPED! Beaten in flight by $bowler and $keeper whips the bails off in a flash!';
    }

    if (wType.contains('hit wicket')) {
      return 'HIT WICKET! Unlucky for $batter, clips his own stumps and has to depart!';
    }

    if (wType.contains('retired')) {
      return '$batter walks off — retired.';
    }

    return 'OUT! Huge breakthrough for $bowler — $batter has to walk back!';
  }

  static String _buildContextTag({
    required String bowler,
    required String batter,
    required _BallContext ctx,
  }) {
    final tags = <String>[];

    if (ctx.isHatTrick) {
      tags.add('HAT-TRICK FOR ${bowler.toUpperCase()}! Unbelievable scenes!');
    } else if (ctx.isTwoInTwo) {
      tags.add('Two in two — $bowler is on a hat-trick next ball!');
    } else if (ctx.survivingHatTrick) {
      tags.add('Hat-trick ball safely negotiated!');
    }

    if (ctx.boundaryStreak >= 3) {
      tags.add('Hat-trick of boundaries — $batter is on fire!');
    } else if (ctx.boundaryStreak == 2) {
      tags.add('Back-to-back boundaries!');
    } else if (ctx.brokeShackles) {
      tags.add('Breaks the shackles nicely.');
    }

    if (ctx.isMaidenOver) {
      tags.add('A ruthless maiden over from $bowler!');
    } else if (ctx.dotStreak >= 3 && ctx.boundaryStreak == 0) {
      tags.add('${ctx.dotStreak} dots in a row — pressure mounting!');
    }

    if (ctx.chaseHook != null) {
      tags.add(ctx.chaseHook!);
    } else if (ctx.isPowerplay && ctx.boundaryStreak >= 1) {
      tags.add('Making full use of the powerplay!');
    } else if (ctx.isDeathOver && ctx.dotStreak >= 1) {
      tags.add('Gold-dust dot at the death!');
    }

    if (tags.isEmpty) return '';
    return ' ${tags.take(2).join(' ')}';
  }

  static String _extraLabel(String extraType, int extraRuns) {
    switch (extraType) {
      case 'wide':
        return extraRuns > 1 ? '$extraRuns wides' : 'wide';
      case 'no-ball':
        return 'no ball';
      case 'bye':
        return '$extraRuns bye${extraRuns == 1 ? '' : 's'}';
      case 'leg-bye':
        return '$extraRuns leg bye${extraRuns == 1 ? '' : 's'}';
      default:
        return 'extra';
    }
  }

  /// Appends crisp IPL-style milestone celebrations when crossing 50 / 100 / 150 / 200.
  static String buildMilestonesText(
    List<BatterStats> batters,
    String strikerId,
    int runsScored,
  ) {
    if (runsScored <= 0) return '';
    final batter = batters.firstWhere(
      (b) => b.playerId == strikerId,
      orElse: () => BatterStats(playerId: '', playerName: ''),
    );
    if (batter.playerId.isEmpty) return '';

    final prevRuns = batter.runs - runsScored;
    return _formatBatterMilestone(
      displayName: batter.playerName,
      prevRuns: prevRuns,
      newRuns: batter.runs,
      balls: batter.balls,
      spokenStyle: false,
    );
  }

  static String _formatBatterMilestone({
    required String displayName,
    required int prevRuns,
    required int newRuns,
    required int balls,
    required bool spokenStyle,
  }) {
    final nameUpper = displayName.toUpperCase();
    final ballsNote = balls > 0 ? ' off $balls balls' : '';

    if (prevRuns < 200 && newRuns >= 200) {
      return spokenStyle
          ? ' Double century for $displayName$ballsNote! Unbelievable knock, history made!'
          : '\n\n🔥 DOUBLE CENTURY! 200 up for $nameUpper$ballsNote — unforgettable knock!';
    }
    if (prevRuns < 150 && newRuns >= 150) {
      return spokenStyle
          ? ' Monumental 150 for $displayName$ballsNote! Pure domination tonight!'
          : '\n\n💥 MONUMENTAL 150 for $nameUpper$ballsNote — tearing the attack apart!';
    }
    if (prevRuns < 100 && newRuns >= 100) {
      return spokenStyle
          ? ' Sensational century for $displayName$ballsNote! Take a bow, the whole stadium is on its feet!'
          : '\n\n🙌 SENSATIONAL CENTURY! 100 up for $nameUpper$ballsNote — take a bow, the stadium erupts!';
    }
    if (prevRuns < 50 && newRuns >= 50 && newRuns < 100) {
      return spokenStyle
          ? ' Fifty up for $displayName$ballsNote! Raises the bat to a roaring crowd, what a knock!'
          : '\n\n🎉 BRILLIANT FIFTY for $nameUpper$ballsNote! Raises the bat in style — IPL class tonight!';
    }
    return '';
  }
}

class _BallContext {
  final int boundaryStreak;
  final int dotStreak;
  final bool brokeShackles;
  final bool isHatTrick;
  final bool isTwoInTwo;
  final bool survivingHatTrick;
  final bool isMaidenOver;
  final bool isPowerplay;
  final bool isDeathOver;
  final bool isTest;
  final String? chaseHook;
  final List<String> recentCommentaries;

  const _BallContext({
    required this.boundaryStreak,
    required this.dotStreak,
    required this.brokeShackles,
    required this.isHatTrick,
    required this.isTwoInTwo,
    required this.survivingHatTrick,
    required this.isMaidenOver,
    required this.isPowerplay,
    required this.isDeathOver,
    required this.isTest,
    required this.chaseHook,
    required this.recentCommentaries,
  });
}
