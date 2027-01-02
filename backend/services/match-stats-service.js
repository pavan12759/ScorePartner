const { db, FieldValue } = (() => {
  const fb = require('../config/firebase');
  const { FieldValue: FV } = require('firebase-admin/firestore');
  return { db: fb.db, FieldValue: FV };
})();

const RANKS = [
  { minStars: 0, title: 'Gully Player' },
  { minStars: 100, title: 'Net Warrior' },
  { minStars: 250, title: 'District Star' },
  { minStars: 450, title: "Captain's Pick" },
  { minStars: 700, title: 'Match Winner' },
  { minStars: 1000, title: 'All-Star Player' },
  { minStars: 1400, title: 'Tournament MVP' },
  { minStars: 1800, title: 'Cricket Icon' },
  { minStars: 2500, title: 'Cricket Legend' },
];

const DEFAULT_STATS = {
  matches: 0,
  runs: 0,
  balls: 0,
  wickets: 0,
  runsConceded: 0,
  ballsBowled: 0,
  strikeRate: 0.0,
  economy: 0.0,
  bestScore: 0,
  bestBowling: '0/0',
  manOfMatches: 0,
  tournamentWins: 0,
  fours: 0,
  sixes: 0,
  fifties: 0,
  hundreds: 0,
  ducks: 0,
  fiveWickets: 0,
  catches: 0,
  runOuts: 0,
  stumpings: 0,
  directHits: 0,
};

function isTemporaryPlayerId(playerId) {
  if (!playerId || typeof playerId !== 'string') return true;
  return (
    playerId.startsWith('p_') ||
    playerId.startsWith('temp_') ||
    playerId.startsWith('manual_') ||
    playerId.startsWith('player_')
  );
}

function getRankTitle(totalStars) {
  let title = RANKS[0].title;
  for (const rank of RANKS) {
    if (totalStars >= rank.minStars) {
      title = rank.title;
    } else {
      break;
    }
  }
  return title;
}

function calculateMatchStars({
  runs = 0,
  wickets = 0,
  catches = 0,
  runOuts = 0,
  stumpings = 0,
  directHits = 0,
  isMOM = false,
  isWinner = false,
}) {
  let stars = Math.floor(runs / 10);
  stars += wickets + catches + runOuts + stumpings + directHits;
  if (isMOM) stars += 5;
  if (isWinner) stars += 2;
  return stars;
}

function calculateEpicTitles(stats, bowlingStyle = '') {
  const titles = [];
  const runs = Number(stats.runs) || 0;
  const wickets = Number(stats.wickets) || 0;
  const sixes = Number(stats.sixes) || 0;
  const fours = Number(stats.fours) || 0;
  const sr = Number(stats.strikeRate) || 0;
  const catches = Number(stats.catches) || 0;
  const runOuts = Number(stats.runOuts) || 0;
  const stumpings = Number(stats.stumpings) || 0;
  const directHits = Number(stats.directHits) || 0;
  const style = (bowlingStyle || '').toLowerCase();

  if (sr > 180 && sixes >= 10) titles.push('Sixer King');
  if (sr > 140 && fours >= 50) titles.push('Boundary Machine');
  if (runs >= 500 && sr > 120) titles.push('Anchor Master');
  if (wickets >= 10) {
    if (style.includes('fast') || style.includes('pace')) titles.push('Yorker King');
    else if (style.includes('spin')) titles.push('Spin Wizard');
  }
  if (wickets >= 50) titles.push('Wicket Machine');
  if (catches >= 30) titles.push('Safe Hands');
  if (runOuts + stumpings + directHits >= 15) titles.push('Direct Hit King');

  return titles;
}

function evaluateCareerBadges(userId, stats, existingTypes) {
  const badges = [];
  const addIfMissing = (type, title, description, badgeIcon, badgeStats) => {
    if (existingTypes.has(type)) return;
    existingTypes.add(type);
    badges.push({
      id: `${type}_${userId}`,
      type,
      title,
      description,
      earnedAt: new Date().toISOString(),
      stats: badgeStats,
      badgeIcon,
    });
  };

  const { runs, sixes, fours, matches, strikeRate, wickets, economy, manOfMatches } = stats;
  const totalOvers = (stats.ballsBowled || 0) / 6;

  if (runs >= 100) addIfMissing('badge_first_blood', '🧢 First Blood', 'Rookie achievement: Reached 100 career runs.', '🧢', { runs });
  if (runs >= 500) addIfMissing('badge_run_machine', '🔥 Run Machine', 'Respect level unlocked: Reached 500 career runs.', '🔥', { runs });
  if (runs >= 1000) addIfMissing('badge_certified_batsman', '💎 Certified Batsman', 'Serious player status: Reached 1000 career runs.', '💎', { runs });
  if (runs >= 2500) addIfMissing('badge_local_legend', '👑 Local Legend', 'Gully hero: Reached 2500 career runs.', '👑', { runs });
  if (runs >= 5000) addIfMissing('badge_goat_batter', '🐐 GOAT Batter', 'Elite, untouchable: Reached 5000 career runs.', '🐐', { runs });
  if (sixes >= 50) addIfMissing('badge_six_hunter', '🧨 Six Hunter', 'Power hitting: Smashed 50+ career sixes.', '🧨', { sixes });
  if (fours >= 200) addIfMissing('badge_boundary_boss', '🎯 Boundary Boss', 'Finding the gaps: Hit 200+ career fours.', '🎯', { fours });
  if (matches >= 10 && strikeRate > 150) addIfMissing('badge_quick_fire', '🔥 Quick Fire', 'Devastating intent: Career strike rate above 150.', '🔥', { strikeRate });

  if (wickets >= 10) addIfMissing('badge_breakthrough', '🎯 Breakthrough', 'First blood with the ball: 10 career wickets.', '🎯', { wickets });
  if (wickets >= 50) addIfMissing('badge_wicket_dealer', '⚡ Wicket Dealer', 'Consistent threat: 50 career wickets.', '⚡', { wickets });
  if (wickets >= 100) addIfMissing('badge_bowling_brain', '🧠 Bowling Brain', 'Outsmarting batters: 100 career wickets.', '🧠', { wickets });
  if (wickets >= 250) addIfMissing('badge_nightmare', '🐍 Nightmare', 'Feared by everyone: 250 career wickets.', '🐍', { wickets });
  if (wickets >= 500) addIfMissing('badge_death_bringer', '💀 Death Bringer', 'Absolute destruction: 500 career wickets.', '💀', { wickets });
  if (totalOvers >= 10 && economy > 0 && economy < 6) addIfMissing('badge_economy_freak', '❄ Economy Freak', 'Nothing gets past: Total economy under 6.0.', '❄', { economy });

  if (manOfMatches >= 5) addIfMissing('badge_man_of_moments', '🏆 Man of Moments', 'Game changer: 5+ Man of the Match awards.', '🏆', { momAwards: manOfMatches });
  if (matches >= 100) addIfMissing('badge_veteran', '🧢 Veteran', 'True dedication: 100+ matches played.', '🧢', { matches });

  return badges;
}

function evaluateMatchBadges(match, perf, existingAchievements) {
  const matchId = match.id || '';
  const matchName = `${match.team1Name || 'Team 1'} vs ${match.team2Name || 'Team 2'}`;
  const alreadyAwarded = new Set(
    existingAchievements
      .filter((a) => a && a.matchId === matchId)
      .map((a) => a.type)
  );
  const badges = [];
  const add = (type, title, description, badgeIcon, stats) => {
    if (alreadyAwarded.has(type)) return;
    badges.push({
      id: `${type}_${matchId}_${perf.playerId}`,
      type,
      title,
      description,
      matchId,
      matchName,
      earnedAt: new Date().toISOString(),
      stats,
      badgeIcon,
    });
  };

  if (perf.batting.bestInningsScore >= 100) {
    add('century', `💯 Century - ${perf.batting.bestInningsScore} runs`, `Scored ${perf.batting.bestInningsScore} runs in ${matchName}`, '💯', { runs: perf.batting.bestInningsScore });
  } else if (perf.batting.bestInningsScore >= 50) {
    add('half_century', `5️⃣0️⃣ Half Century - ${perf.batting.bestInningsScore} runs`, `Scored ${perf.batting.bestInningsScore} runs in ${matchName}`, '5️⃣0️⃣', { runs: perf.batting.bestInningsScore });
  }

  if (perf.bowling.bestWickets >= 5) {
    add('five_wickets', `🔥 ${perf.bowling.bestWickets} Wickets`, `Took ${perf.bowling.bestWickets} wickets in ${matchName}`, '🔥', { wickets: perf.bowling.bestWickets });
  } else if (perf.bowling.wickets >= 3) {
    add('wicket', 'STRIKE BOWLER', `Took ${perf.bowling.wickets} wickets in ${matchName}`, '🔥', { wickets: perf.bowling.wickets });
  }

  if (perf.batting.sixes >= 3) {
    add('sixes', 'MAXIMUMS KING', `Smashed ${perf.batting.sixes} massive sixes in ${matchName}!`, '💥', { sixes: perf.batting.sixes });
  }

  if (perf.isMOM) {
    add('man_of_match', '⭐ Man of the Match', `Player of the match in ${matchName}`, '⭐', { runs: perf.batting.runs, wickets: perf.bowling.wickets });
  }

  return badges;
}

function normalizeStatsPlayerName(name) {
  return String(name || '')
    .trim()
    .toLowerCase()
    .replace(/\s*\((?:c|vc|wk|sub)\)\s*$/i, '')
    .replace(/\s+/g, ' ')
    .trim();
}

function isWeakOrTempId(id) {
  return !id || isTemporaryPlayerId(id);
}

function resolveWinnerTeamKey(match) {
  const winnerName = (match.result?.winner || match.result?.winnerName || match.winnerTeam || '').trim();
  if (
    winnerName === 'Match Tied' ||
    winnerName === 'Match Drawn' ||
    winnerName === 'No Result' ||
    winnerName === 'Match Abandoned'
  ) {
    return null;
  }
  const wId = match.winnerTeamId;
  if (wId && wId !== 'tied' && wId !== 'drawn') {
    if (match.team1Id && wId === match.team1Id) return 'team1';
    if (match.team2Id && wId === match.team2Id) return 'team2';
  }
  if (winnerName && match.team1Name && winnerName === match.team1Name) return 'team1';
  if (winnerName && match.team2Name && winnerName === match.team2Name) return 'team2';
  if (match.matchFormat !== 'Test') {
    const t1 = Number(match.team1Score?.runs) || 0;
    const t2 = Number(match.team2Score?.runs) || 0;
    if (t1 > t2) return 'team1';
    if (t2 > t1) return 'team2';
  }
  return null;
}

function resolveWinnerTeamId(match) {
  const key = resolveWinnerTeamKey(match);
  if (key === 'team1') return match.team1Id || null;
  if (key === 'team2') return match.team2Id || null;
  if (match.winnerTeamId && match.winnerTeamId !== 'tied' && match.winnerTeamId !== 'drawn') {
    return match.winnerTeamId;
  }
  return null;
}

function computePerfMvpPoints(perf) {
  return (
    (Number(perf?.batting?.runs) || 0) * 1 +
    (Number(perf?.bowling?.wickets) || 0) * 20 +
    (Number(perf?.fielding?.catches) || 0) * 2 +
    (Number(perf?.fielding?.runOuts) || 0) * 5
  );
}

function mergePerfRecords(base, extra) {
  if (!base) return extra;
  if (!extra) return base;
  const bestRuns = Math.max(
    Number(base.batting?.bestInningsScore) || 0,
    Number(extra.batting?.bestInningsScore) || 0
  );
  let bestW = Number(base.bowling?.bestWickets) || 0;
  let bestR = Number(base.bowling?.bestRuns) || 0;
  const exW = Number(extra.bowling?.bestWickets) || 0;
  const exR = Number(extra.bowling?.bestRuns) || 0;
  if (exW > bestW || (exW === bestW && exW > 0 && exR < bestR)) {
    bestW = exW;
    bestR = exR;
  }
  const resolvedName =
    base.playerName && base.playerName !== 'Fielder'
      ? base.playerName
      : extra.playerName || base.playerName;
  const resolvedId = !isWeakOrTempId(base.playerId)
    ? base.playerId
    : (!isWeakOrTempId(extra.playerId) ? extra.playerId : (base.playerId || extra.playerId));

  return {
    playerId: resolvedId,
    playerName: resolvedName,
    batting: {
      runs: (Number(base.batting?.runs) || 0) + (Number(extra.batting?.runs) || 0),
      balls: (Number(base.batting?.balls) || 0) + (Number(extra.batting?.balls) || 0),
      fours: (Number(base.batting?.fours) || 0) + (Number(extra.batting?.fours) || 0),
      sixes: (Number(base.batting?.sixes) || 0) + (Number(extra.batting?.sixes) || 0),
      isOut: Boolean(base.batting?.isOut || extra.batting?.isOut),
      fifties: (Number(base.batting?.fifties) || 0) + (Number(extra.batting?.fifties) || 0),
      hundreds: (Number(base.batting?.hundreds) || 0) + (Number(extra.batting?.hundreds) || 0),
      ducks: (Number(base.batting?.ducks) || 0) + (Number(extra.batting?.ducks) || 0),
      bestInningsScore: bestRuns,
    },
    bowling: {
      wickets: (Number(base.bowling?.wickets) || 0) + (Number(extra.bowling?.wickets) || 0),
      runs: (Number(base.bowling?.runs) || 0) + (Number(extra.bowling?.runs) || 0),
      balls: (Number(base.bowling?.balls) || 0) + (Number(extra.bowling?.balls) || 0),
      fiveWickets: (Number(base.bowling?.fiveWickets) || 0) + (Number(extra.bowling?.fiveWickets) || 0),
      bestWickets: bestW,
      bestRuns: bestR,
    },
    fielding: {
      catches: (Number(base.fielding?.catches) || 0) + (Number(extra.fielding?.catches) || 0),
      runOuts: (Number(base.fielding?.runOuts) || 0) + (Number(extra.fielding?.runOuts) || 0),
      stumpings: (Number(base.fielding?.stumpings) || 0) + (Number(extra.fielding?.stumpings) || 0),
      directHits: (Number(base.fielding?.directHits) || 0) + (Number(extra.fielding?.directHits) || 0),
    },
    isMOM: Boolean(base.isMOM || extra.isMOM),
    isWinner: Boolean(base.isWinner || extra.isWinner),
  };
}

/**
 * Extract per-player stats from a match, merging bat/bowl/field within each team
 * even when role rows carry mismatched temp/UID playerIds, and resolving MoM.
 */
function extractMatchPlayerStats(match, { includeTempIds = false } = {}) {
  const entries = [];
  const declaredMomRaw = (
    match.result?.manOfTheMatch ||
    match.result?.manOfMatch ||
    ''
  ).trim();
  const winnerTeamKey = resolveWinnerTeamKey(match);
  const shouldInclude = (id) => Boolean(id) && (includeTempIds || !isTemporaryPlayerId(id));

  const ensureEntry = (playerId, playerName, teamKey) => {
    const normName = normalizeStatsPlayerName(playerName);
    const normTeam = teamKey || '';
    for (const existing of entries) {
      if (normTeam && existing._teamKey && existing._teamKey !== normTeam) continue;
      const idMatch = playerId && existing.playerId === playerId;
      const nameMatch = normName && normalizeStatsPlayerName(existing.playerName) === normName;
      if (idMatch || nameMatch) {
        if (playerId && isWeakOrTempId(existing.playerId) && !isWeakOrTempId(playerId)) {
          existing.playerId = playerId;
        }
        if ((!existing.playerName || existing.playerName === 'Fielder') && playerName && playerName !== 'Fielder') {
          existing.playerName = playerName;
        }
        if (!existing._teamKey && normTeam) {
          existing._teamKey = normTeam;
          existing.isWinner = Boolean(winnerTeamKey && normTeam === winnerTeamKey);
        }
        return existing;
      }
    }

    const created = {
      _teamKey: normTeam,
      playerId,
      playerName: playerName || '',
      batting: {
        runs: 0,
        balls: 0,
        fours: 0,
        sixes: 0,
        isOut: false,
        fifties: 0,
        hundreds: 0,
        ducks: 0,
        bestInningsScore: 0,
      },
      bowling: {
        wickets: 0,
        runs: 0,
        balls: 0,
        fiveWickets: 0,
        bestWickets: 0,
        bestRuns: 0,
      },
      fielding: {
        catches: 0,
        runOuts: 0,
        stumpings: 0,
        directHits: 0,
      },
      isMOM: false,
      isWinner: Boolean(winnerTeamKey && normTeam && normTeam === winnerTeamKey),
    };
    entries.push(created);
    return created;
  };

  const addBatter = (b, teamKey) => {
    if (!b || !b.playerName || !shouldInclude(b.playerId)) return;
    const stats = ensureEntry(b.playerId, b.playerName, teamKey);
    const innRuns = Number(b.runs) || 0;
    const isOut = Boolean(b.isOut);
    stats.batting.runs += innRuns;
    stats.batting.balls += Number(b.balls) || 0;
    stats.batting.fours += Number(b.fours) || 0;
    stats.batting.sixes += Number(b.sixes) || 0;
    stats.batting.isOut = stats.batting.isOut || isOut;
    if (innRuns >= 100) stats.batting.hundreds += 1;
    else if (innRuns >= 50) stats.batting.fifties += 1;
    if (isOut && innRuns === 0) stats.batting.ducks += 1;
    stats.batting.bestInningsScore = Math.max(stats.batting.bestInningsScore, innRuns);
  };

  const addBowler = (b, teamKey) => {
    if (!b || !b.playerName || !shouldInclude(b.playerId)) return;
    const stats = ensureEntry(b.playerId, b.playerName, teamKey);
    const innWkts = Number(b.wickets) || 0;
    const innRuns = Number(b.runs) || 0;
    stats.bowling.wickets += innWkts;
    stats.bowling.runs += innRuns;
    stats.bowling.balls += ((Number(b.overs) || 0) * 6) + (Number(b.balls) || 0);
    if (innWkts >= 5) stats.bowling.fiveWickets += 1;
    if (
      innWkts > stats.bowling.bestWickets ||
      (innWkts === stats.bowling.bestWickets && innWkts > 0 && innRuns < stats.bowling.bestRuns)
    ) {
      stats.bowling.bestWickets = innWkts;
      stats.bowling.bestRuns = innRuns;
    }
  };

  if (match.matchFormat === 'Test' && Array.isArray(match.testInnings) && match.testInnings.length > 0) {
    match.testInnings.forEach((inn) => {
      const batTeamKey = inn?.teamKey === 'team2' ? 'team2' : (inn?.teamKey === 'team1' ? 'team1' : '');
      const bowlTeamKey = batTeamKey === 'team1' ? 'team2' : (batTeamKey === 'team2' ? 'team1' : '');
      (inn?.score?.batters || []).forEach((b) => addBatter(b, batTeamKey));
      (inn?.bowlers || []).forEach((bw) => addBowler(bw, bowlTeamKey));
    });
  } else if (match.matchFormat === 'Test') {
    (match.team1FirstInningsScore?.batters || []).forEach((b) => addBatter(b, 'team1'));
    (match.team1FirstInningsScore?.bowlers || []).forEach((bw) => addBowler(bw, 'team1'));
    (match.team2FirstInningsScore?.batters || []).forEach((b) => addBatter(b, 'team2'));
    (match.team2FirstInningsScore?.bowlers || []).forEach((bw) => addBowler(bw, 'team2'));
    (match.team1Score?.batters || []).forEach((b) => addBatter(b, 'team1'));
    (match.team1Score?.bowlers || []).forEach((bw) => addBowler(bw, 'team1'));
    (match.team2Score?.batters || []).forEach((b) => addBatter(b, 'team2'));
    (match.team2Score?.bowlers || []).forEach((bw) => addBowler(bw, 'team2'));
  } else {
    (match.team1Score?.batters || []).forEach((b) => addBatter(b, 'team1'));
    (match.team1Score?.bowlers || []).forEach((bw) => addBowler(bw, 'team1'));
    (match.team2Score?.batters || []).forEach((b) => addBatter(b, 'team2'));
    (match.team2Score?.bowlers || []).forEach((bw) => addBowler(bw, 'team2'));
  }

  for (const ball of match.ballByBall || []) {
    if (!ball || ball.isSystemEvent || ball.battingTeam === 'SYSTEM') continue;
    if (ball.eventType && ball.eventType !== 'ball') continue;
    const fielderId = ball.wicket?.fielderId;
    const fielderName = (ball.wicket?.fielderName || '').trim();
    const wicketType = (ball.wicket?.type || '').toLowerCase();
    if (!fielderId || !shouldInclude(fielderId)) continue;

    let fieldingTeamKey = '';
    if (ball.battingTeam) {
      if (ball.battingTeam === 'team1' || (match.team1Id && ball.battingTeam === match.team1Id)) {
        fieldingTeamKey = 'team2';
      } else if (ball.battingTeam === 'team2' || (match.team2Id && ball.battingTeam === match.team2Id)) {
        fieldingTeamKey = 'team1';
      }
    }

    const stats = ensureEntry(fielderId, fielderName || 'Fielder', fieldingTeamKey);
    if (wicketType === 'caught' || wicketType === 'caught-behind' || wicketType === 'catch') {
      stats.fielding.catches += 1;
    } else if (wicketType === 'run-out' || wicketType === 'run out') {
      stats.fielding.runOuts += 1;
    } else if (wicketType === 'stumped' || wicketType === 'stumping') {
      stats.fielding.stumpings += 1;
    }
  }

  // Resolve MoM cleanly (winning-team scoped, combined bat+bowl+field for LOI).
  let momTarget = null;
  if (match.matchFormat === 'Test') {
    const q = normalizeStatsPlayerName(declaredMomRaw);
    if (q) {
      momTarget =
        entries.find((e) => e.isWinner && normalizeStatsPlayerName(e.playerName) === q) ||
        entries.find((e) => normalizeStatsPlayerName(e.playerName) === q) ||
        null;
    }
  } else {
    const winningPool = winnerTeamKey
      ? entries.filter((e) => e._teamKey === winnerTeamKey)
      : entries;
    const candidatePool = (winningPool.length > 0 ? winningPool : entries)
      .slice()
      .sort((a, b) => computePerfMvpPoints(b) - computePerfMvpPoints(a));
    const best = candidatePool.length > 0 && computePerfMvpPoints(candidatePool[0]) > 0
      ? candidatePool[0]
      : null;

    const q = normalizeStatsPlayerName(declaredMomRaw);
    if (q) {
      const findByQ = (list) =>
        list.find((e) => normalizeStatsPlayerName(e.playerName) === q) ||
        list.find((e) => {
          const n = normalizeStatsPlayerName(e.playerName);
          return n && (n.includes(q) || q.includes(n));
        }) ||
        null;
      const declaredEntry = findByQ(winningPool) || findByQ(entries);
      if (
        best &&
        (!declaredEntry ||
          (winnerTeamKey && declaredEntry._teamKey && declaredEntry._teamKey !== winnerTeamKey) ||
          computePerfMvpPoints(best) > computePerfMvpPoints(declaredEntry))
      ) {
        momTarget = best;
      } else {
        momTarget = declaredEntry || best;
      }
    } else {
      momTarget = best;
    }
  }

  if (momTarget) {
    momTarget.isMOM = true;
  }

  const playersToUpdate = new Map();
  for (const e of entries) {
    const { _teamKey, ...cleanPerf } = e;
    const mapKey = !playersToUpdate.has(e.playerId)
      ? e.playerId
      : `${_teamKey || 'x'}::${e.playerId}`;
    playersToUpdate.set(mapKey, cleanPerf);
  }
  return playersToUpdate;
}

function resolveEffectiveMomName(match, fallbackMom = '') {
  const extracted = extractMatchPlayerStats(
    {
      ...match,
      result: { ...(match.result || {}), manOfMatch: fallbackMom || match.result?.manOfMatch || '' },
    },
    { includeTempIds: true }
  );
  for (const perf of extracted.values()) {
    if (perf.isMOM && perf.playerName) return perf.playerName;
  }
  return (fallbackMom || match.result?.manOfMatch || match.result?.manOfTheMatch || '').trim();
}

/**
 * Pure calculation for applying or rolling back a single match's stats on a user document.
 */
function applyPerfDeltaToStats(existingRaw, perf, direction = 1) {
  const raw = existingRaw || {};
  const existing = { ...DEFAULT_STATS, ...raw };
  // Legacy backend writes left canonical `balls`/`ballsBowled`/`runsConceded` at 0 while updating `totalBalls*`.
  const pickCount = (primary, legacy) => {
    const p = Number(primary);
    if (Number.isFinite(p) && p > 0) return p;
    const l = Number(legacy);
    return Number.isFinite(l) && l > 0 ? l : (Number.isFinite(p) ? p : 0);
  };
  const prevBalls = pickCount(raw.balls, raw.totalBallsBatted);
  const prevBallsBowled = pickCount(raw.ballsBowled, raw.totalBallsBowled);
  const prevRunsConceded = pickCount(raw.runsConceded, raw.totalRunsConceded);

  const clamp0 = (n) => (n < 0 ? 0 : n);
  const d = direction >= 0 ? 1 : -1;

  const matches = clamp0((Number(existing.matches) || 0) + d);
  const runs = clamp0((Number(existing.runs) || 0) + d * (perf.batting.runs || 0));
  const balls = clamp0(prevBalls + d * (perf.batting.balls || 0));
  const wickets = clamp0((Number(existing.wickets) || 0) + d * (perf.bowling.wickets || 0));
  const runsConceded = clamp0(prevRunsConceded + d * (perf.bowling.runs || 0));
  const ballsBowled = clamp0(prevBallsBowled + d * (perf.bowling.balls || 0));
  const fours = clamp0((Number(existing.fours) || 0) + d * (perf.batting.fours || 0));
  const sixes = clamp0((Number(existing.sixes) || 0) + d * (perf.batting.sixes || 0));
  const fifties = clamp0((Number(existing.fifties) || 0) + d * (perf.batting.fifties || 0));
  const hundreds = clamp0((Number(existing.hundreds) || 0) + d * (perf.batting.hundreds || 0));
  const ducks = clamp0((Number(existing.ducks) || 0) + d * (perf.batting.ducks || 0));
  const fiveWickets = clamp0((Number(existing.fiveWickets) || 0) + d * (perf.bowling.fiveWickets || 0));
  const catches = clamp0((Number(existing.catches) || 0) + d * (perf.fielding.catches || 0));
  const runOuts = clamp0((Number(existing.runOuts) || 0) + d * (perf.fielding.runOuts || 0));
  const stumpings = clamp0((Number(existing.stumpings) || 0) + d * (perf.fielding.stumpings || 0));
  const directHits = clamp0((Number(existing.directHits) || 0) + d * (perf.fielding.directHits || 0));
  const manOfMatches = clamp0((Number(existing.manOfMatches) || 0) + d * (perf.isMOM ? 1 : 0));

  let bestScore = Number(existing.bestScore) || 0;
  let bestBowling = existing.bestBowling || '0/0';

  if (d > 0) {
    bestScore = Math.max(bestScore, perf.batting.bestInningsScore || 0);
    const [bestW, bestR] = String(bestBowling).split('/').map((n) => parseInt(n, 10) || 0);
    const mW = perf.bowling.bestWickets || 0;
    const mR = perf.bowling.bestRuns || 0;
    if (mW > bestW || (mW === bestW && mW > 0 && mR < bestR)) {
      bestBowling = `${mW}/${mR}`;
    }
  } else if (matches === 0) {
    bestScore = 0;
    bestBowling = '0/0';
  }

  const strikeRate = balls > 0 ? Number(((runs / balls) * 100).toFixed(2)) : 0.0;
  const totalOvers = ballsBowled / 6;
  const economy = totalOvers > 0 ? Number((runsConceded / totalOvers).toFixed(2)) : 0.0;

  return {
    ...existing,
    matches,
    runs,
    balls,
    wickets,
    runsConceded,
    ballsBowled,
    strikeRate,
    economy,
    bestScore,
    bestBowling,
    manOfMatches,
    fours,
    sixes,
    fifties,
    hundreds,
    ducks,
    fiveWickets,
    catches,
    runOuts,
    stumpings,
    directHits,
    // Keep legacy fields synchronized too so any older readers stay consistent.
    totalBallsBatted: balls,
    totalBallsBowled: ballsBowled,
    totalRunsConceded: runsConceded,
  };
}

async function buildTeamPlayerMap(match) {
  const byName = new Map();
  const teamIds = [match?.team1Id, match?.team2Id].filter(
    (id) => typeof id === 'string' && id.trim().length > 0 && id !== 't1' && id !== 't2'
  );
  for (const teamId of teamIds) {
    try {
      const teamDoc = await db.collection('teams').doc(teamId).get();
      if (!teamDoc.exists) continue;
      const players = Array.isArray(teamDoc.data()?.players) ? teamDoc.data().players : [];
      for (const p of players) {
        const clean = (p?.name || '').trim().toLowerCase();
        const candidateId = p?.userId || p?.uid || p?.spPId || '';
        if (clean && candidateId && !byName.has(clean)) {
          byName.set(clean, candidateId);
        }
      }
    } catch (_) {}
  }
  return byName;
}

async function resolvePlayerUid(playerId, playerName, teamPlayerMap = null) {
  if (!playerId) return null;
  const usersRef = db.collection('users');

  if (!isTemporaryPlayerId(playerId) && !playerId.toUpperCase().startsWith('SPP')) {
    const directDoc = await usersRef.doc(playerId).get();
    if (directDoc.exists) return directDoc.id;
  }

  if (playerId.toUpperCase().startsWith('SPP') && playerId.length > 5) {
    const sppSnap = await usersRef.where('spPId', '==', playerId.toUpperCase()).limit(1).get();
    if (!sppSnap.empty) return sppSnap.docs[0].id;
  }

  let cleanName = (playerName || '').trim();
  if (!cleanName && isTemporaryPlayerId(playerId)) {
    cleanName = playerId.replace(/^(p_|manual_|player_)/i, '');
  }
  cleanName = cleanName.replace(/_/g, ' ').trim();
  if (!cleanName || cleanName === 'Batsman' || cleanName === 'Bowler' || cleanName === 'Fielder') {
    return null;
  }

  if (teamPlayerMap && teamPlayerMap.has(cleanName.toLowerCase())) {
    const mappedId = teamPlayerMap.get(cleanName.toLowerCase());
    if (mappedId && mappedId !== playerId) {
      const fromTeam = await resolvePlayerUid(mappedId, cleanName, null);
      if (fromTeam) return fromTeam;
    }
  }

  if (cleanName.toUpperCase().startsWith('SPP') && cleanName.length > 5) {
    const sppSnap = await usersRef.where('spPId', '==', cleanName.toUpperCase()).limit(1).get();
    if (!sppSnap.empty) return sppSnap.docs[0].id;
  }

  const lowerSnap = await usersRef.where('nameLowercase', '==', cleanName.toLowerCase()).limit(1).get();
  if (!lowerSnap.empty) return lowerSnap.docs[0].id;

  const exactSnap = await usersRef.where('name', '==', cleanName).limit(1).get();
  if (!exactSnap.empty) return exactSnap.docs[0].id;

  return null;
}

function getBallType(match) {
  const mt = (match.matchType || match.ballType || '').toLowerCase();
  return mt.includes('leather') ? 'leather' : 'tennis';
}

function stripUndefinedDeep(value) {
  if (Array.isArray(value)) {
    return value.map(stripUndefinedDeep).filter((v) => v !== undefined);
  }
  if (value && typeof value === 'object' && !(value instanceof Date)) {
    const out = {};
    for (const [k, v] of Object.entries(value)) {
      if (v !== undefined) {
        out[k] = stripUndefinedDeep(v);
      }
    }
    return out;
  }
  return value;
}

function computeUserProgressionUpdate(userData, userId, newStats, perf, match, { isRollback = false } = {}) {
  const oldStars = Number(userData.stars) || 0;
  const deltaStars = calculateMatchStars({
    runs: perf.batting?.runs || 0,
    wickets: perf.bowling?.wickets || 0,
    catches: perf.fielding?.catches || 0,
    runOuts: perf.fielding?.runOuts || 0,
    stumpings: perf.fielding?.stumpings || 0,
    directHits: perf.fielding?.directHits || 0,
    isMOM: Boolean(perf.isMOM),
    isWinner: Boolean(perf.isWinner),
  });

  const newStars = Math.max(0, oldStars + (isRollback ? -deltaStars : deltaStars));
  const newRankTitle = getRankTitle(newStars);
  let unlockedTitles = Array.isArray(userData.unlockedTitles)
    ? [...userData.unlockedTitles]
    : ['Gully Player'];

  if (!isRollback) {
    if (!unlockedTitles.includes(newRankTitle)) unlockedTitles.push(newRankTitle);
    for (const epic of calculateEpicTitles(newStats, userData.bowlingStyle)) {
      if (!unlockedTitles.includes(epic)) unlockedTitles.push(epic);
    }
  } else {
    const validRankTitles = new Set(
      RANKS.filter((r) => newStars >= r.minStars).map((r) => r.title)
    );
    const rankTitleSet = new Set(RANKS.map((r) => r.title));
    const currentEpicTitles = new Set(calculateEpicTitles(newStats, userData.bowlingStyle));
    unlockedTitles = unlockedTitles.filter((t) => {
      if (rankTitleSet.has(t)) return validRankTitles.has(t);
      if (t === 'Bal Yoddha') return false;
      return currentEpicTitles.has(t);
    });
    if (!unlockedTitles.includes(newRankTitle)) unlockedTitles.push(newRankTitle);
  }

  const update = {
    stars: newStars,
    rankTitle: newRankTitle,
    unlockedTitles,
    lastActiveAt: new Date(),
  };

  let earnedAchievements = [];
  if (!isRollback) {
    const existingAchievements = Array.isArray(userData.achievements) ? userData.achievements : [];
    const existingTypes = new Set(existingAchievements.map((a) => a && a.type).filter(Boolean));
    const careerBadges = evaluateCareerBadges(userId, newStats, existingTypes);
    const matchBadges = evaluateMatchBadges(match, perf, existingAchievements);
    earnedAchievements = [...careerBadges, ...matchBadges];
    if (earnedAchievements.length > 0) {
      update.achievements = FieldValue.arrayUnion(...earnedAchievements);
    }
  } else if (match?.id && Array.isArray(userData.achievements)) {
    const filteredAchievements = userData.achievements.filter(
      (a) => a && a.matchId !== match.id
    );
    if (filteredAchievements.length !== userData.achievements.length) {
      update.achievements = filteredAchievements;
    }
  }

  return { update, earnedAchievements };
}

async function groupMatchPerfsByUid(match, { teamPlayerMap = null } = {}) {
  const extracted = extractMatchPlayerStats(match, { includeTempIds: true });
  const map = teamPlayerMap || (await buildTeamPlayerMap(match));
  const perfsByUid = new Map();

  for (const [rawId, perf] of extracted.entries()) {
    const cleanRawId = String(rawId).includes('::') ? String(rawId).split('::').pop() : rawId;
    const uid = await resolvePlayerUid(cleanRawId, perf.playerName, map);
    if (!uid) continue;

    const normalized = { ...perf, playerId: uid };
    if (perfsByUid.has(uid)) {
      perfsByUid.set(uid, mergePerfRecords(perfsByUid.get(uid), normalized));
    } else {
      perfsByUid.set(uid, normalized);
    }
  }
  return perfsByUid;
}

async function applyMatchStats(match, { recalculate = false } = {}) {
  const perfsByUid = await groupMatchPerfsByUid(match);
  const ballType = getBallType(match);
  const statsField = ballType === 'tennis' ? 'tennisBallStats' : 'leatherBallStats';
  const resolvedPlayerIds = [];

  for (const [uid, mergedPerf] of perfsByUid.entries()) {
    try {
      resolvedPlayerIds.push(uid);
      const userRef = db.collection('users').doc(uid);
      const trackerRef = userRef.collection('processed_matches').doc(match.id);
      const perfSnapshot = stripUndefinedDeep({ ...mergedPerf, playerId: uid });
      let newlyEarnedBadges = [];

      await db.runTransaction(async (t) => {
        const trackerSnap = await t.get(trackerRef);
        const userSnap = await t.get(userRef);
        if (!userSnap.exists) return;

        const userData = userSnap.data();
        let baseStats = userData[statsField];
        let baseStars = Number(userData.stars) || 0;

        if (trackerSnap.exists) {
          if (!recalculate) return;
          const prevPerf = trackerSnap.data()?.perfSnapshot;
          if (!prevPerf) return;
          baseStats = applyPerfDeltaToStats(baseStats, prevPerf, -1);
          const prevStars = calculateMatchStars({
            runs: prevPerf.batting?.runs || 0,
            wickets: prevPerf.bowling?.wickets || 0,
            catches: prevPerf.fielding?.catches || 0,
            runOuts: prevPerf.fielding?.runOuts || 0,
            stumpings: prevPerf.fielding?.stumpings || 0,
            directHits: prevPerf.fielding?.directHits || 0,
            isMOM: Boolean(prevPerf.isMOM),
            isWinner: Boolean(prevPerf.isWinner),
          });
          baseStars = Math.max(0, baseStars - prevStars);
        }

        const updatedStats = stripUndefinedDeep(applyPerfDeltaToStats(baseStats, perfSnapshot, 1));
        const { update: progression, earnedAchievements } = computeUserProgressionUpdate(
          { ...userData, stars: baseStars },
          uid,
          updatedStats,
          perfSnapshot,
          match
        );
        newlyEarnedBadges = earnedAchievements;

        t.update(userRef, {
          [statsField]: updatedStats,
          ...progression,
        });
        t.set(trackerRef, {
          processedAt: new Date(),
          matchId: match.id,
          ballType,
          perfSnapshot,
        });
      });

      if (newlyEarnedBadges.length > 0 && !recalculate) {
        const firstBadge = newlyEarnedBadges[0];
        await userRef.collection('notifications').add({
          userId: uid,
          type: 'achievement',
          title: 'New Badge Earned! 🏆',
          body: `You earned the badge: ${firstBadge.title}! Check your profile.`,
          data: { matchId: match.id, playerId: uid, highlightId: firstBadge.id },
          isRead: false,
          createdAt: new Date(),
        });
      }
    } catch (err) {
      console.error(`Error updating user ${uid} stats for match ${match.id}:`, err);
    }
  }

  if (match.id) {
    const matchUpdate = { statsProcessed: true };
    if (resolvedPlayerIds.length > 0) {
      matchUpdate.playerIds = FieldValue.arrayUnion(...Array.from(new Set(resolvedPlayerIds)));
    }
    await db.collection('matches').doc(match.id).update(matchUpdate)
      .catch((err) => console.warn('playerIds sync warning:', err.message));
  }

  return resolvedPlayerIds;
}

async function rollbackMatchStats(matchId, matchData) {
  const extracted = extractMatchPlayerStats({ ...matchData, id: matchId }, { includeTempIds: true });
  const teamPlayerMap = await buildTeamPlayerMap(matchData);
  const candidateIds = new Set(extracted.keys());
  if (Array.isArray(matchData.playerIds)) {
    matchData.playerIds.forEach((id) => id && candidateIds.add(id));
  }

  const ballType = getBallType(matchData);
  const statsField = ballType === 'tennis' ? 'tennisBallStats' : 'leatherBallStats';
  const rolledBackPlayerIds = [];

  for (const rawId of candidateIds) {
    try {
      const extractedPerf = extracted.get(rawId);
      const uid = await resolvePlayerUid(rawId, extractedPerf?.playerName || '', teamPlayerMap);
      if (!uid) continue;

      const userRef = db.collection('users').doc(uid);
      const trackerRef = userRef.collection('processed_matches').doc(matchId);

      await db.runTransaction(async (t) => {
        const trackerSnap = await t.get(trackerRef);
        if (!trackerSnap.exists) return;

        const userSnap = await t.get(userRef);
        if (!userSnap.exists) return;

        const userData = userSnap.data();
        const trackerData = trackerSnap.data() || {};
        const perfToRollback = trackerData.perfSnapshot || extractedPerf;
        if (!perfToRollback) return;

        const targetField =
          trackerData.ballType === 'leather'
            ? 'leatherBallStats'
            : trackerData.ballType === 'tennis'
              ? 'tennisBallStats'
              : statsField;

        const rolledBackStats = stripUndefinedDeep(
          applyPerfDeltaToStats(userData[targetField], perfToRollback, -1)
        );
        const { update: progression } = computeUserProgressionUpdate(
          userData,
          uid,
          rolledBackStats,
          perfToRollback,
          { ...matchData, id: matchId },
          { isRollback: true }
        );

        t.update(userRef, {
          [targetField]: rolledBackStats,
          ...progression,
        });
        t.delete(trackerRef);
        rolledBackPlayerIds.push(uid);
      });
    } catch (err) {
      console.error(`Error rolling back stats for ${rawId} on match ${matchId}:`, err);
    }
  }

  return Array.from(new Set(rolledBackPlayerIds));
}

const recalcLocks = new Map();

async function recalculateStatsForUser(uid) {
  if (recalcLocks.has(uid)) {
    return recalcLocks.get(uid);
  }
  const job = _runRecalculateStatsForUser(uid).finally(() => {
    recalcLocks.delete(uid);
  });
  recalcLocks.set(uid, job);
  return job;
}

async function _runRecalculateStatsForUser(uid) {
  const userRef = db.collection('users').doc(uid);
  const userSnap = await userRef.get();
  if (!userSnap.exists) {
    throw new Error('User not found');
  }

  const existingData = userSnap.data() || {};
  const existingTennisWins = Number(existingData.tennisBallStats?.tournamentWins) || 0;
  const existingLeatherWins = Number(existingData.leatherBallStats?.tournamentWins) || 0;

  // Clear processed_matches and reset match-derived stats while preserving tournament wins.
  await userRef.update({
    tennisBallStats: { ...DEFAULT_STATS, tournamentWins: existingTennisWins },
    leatherBallStats: { ...DEFAULT_STATS, tournamentWins: existingLeatherWins },
    stars: 0,
    rankTitle: 'Gully Player',
    unlockedTitles: ['Gully Player'],
    lastActiveAt: new Date(),
  });

  while (true) {
    const processedSnap = await userRef.collection('processed_matches').limit(400).get();
    if (processedSnap.empty) break;
    const deleteBatch = db.batch();
    for (const doc of processedSnap.docs) {
      deleteBatch.delete(doc.ref);
    }
    await deleteBatch.commit();
  }

  const completedSnap = await db.collection('matches').where('status', '==', 'completed').get();
  let processedMatches = 0;

  for (const matchDoc of completedSnap.docs) {
    const match = { id: matchDoc.id, ...matchDoc.data() };
    const extracted = extractMatchPlayerStats(match, { includeTempIds: true });
    let matchingPerf = null;
    let teamPlayerMap = null;
    for (const [rawId, perf] of extracted.entries()) {
      const cleanRawId = String(rawId).includes('::') ? String(rawId).split('::').pop() : rawId;
      let resolvedUid = cleanRawId === uid ? uid : null;
      if (!resolvedUid) {
        teamPlayerMap = teamPlayerMap || (await buildTeamPlayerMap(match));
        resolvedUid = await resolvePlayerUid(cleanRawId, perf.playerName, teamPlayerMap);
      }
      if (resolvedUid === uid) {
        const normalized = { ...perf, playerId: uid };
        matchingPerf = matchingPerf ? mergePerfRecords(matchingPerf, normalized) : normalized;
      }
    }
    if (!matchingPerf) continue;

    matchingPerf = stripUndefinedDeep({ ...matchingPerf, playerId: uid });
    const ballType = getBallType(match);
    const statsField = ballType === 'tennis' ? 'tennisBallStats' : 'leatherBallStats';
    const trackerRef = userRef.collection('processed_matches').doc(match.id);

    await db.runTransaction(async (t) => {
      const freshSnap = await t.get(userRef);
      if (!freshSnap.exists) return;
      const freshData = freshSnap.data();
      const updatedStats = stripUndefinedDeep(applyPerfDeltaToStats(freshData[statsField], matchingPerf, 1));
      const { update: progression } = computeUserProgressionUpdate(freshData, uid, updatedStats, matchingPerf, match);
      t.update(userRef, { [statsField]: updatedStats, ...progression });
      t.set(trackerRef, {
        processedAt: new Date(),
        matchId: match.id,
        ballType,
        perfSnapshot: matchingPerf,
      });
    });

    processedMatches += 1;
  }

  return processedMatches;
}

module.exports = {
  DEFAULT_STATS,
  normalizeStatsPlayerName,
  extractMatchPlayerStats,
  resolveEffectiveMomName,
  mergePerfRecords,
  applyPerfDeltaToStats,
  calculateMatchStars,
  getRankTitle,
  calculateEpicTitles,
  computeUserProgressionUpdate,
  applyMatchStats,
  rollbackMatchStats,
  recalculateStatsForUser,
};
