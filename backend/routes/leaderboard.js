const express = require('express');
const router = express.Router();
const { db } = require('../config/firebase');
const { _helpers: { sanitizePublicUser } } = require('./users');

const MIN_QUALIFIED_BALLS = 12;

function numVal(v) {
  const n = Number(v);
  return Number.isFinite(n) ? n : 0;
}

function combinePlayerStats(rawUser) {
  const t = rawUser?.tennisBallStats || {};
  const l = rawUser?.leatherBallStats || {};

  const matches = numVal(t.matches) + numVal(l.matches);
  const runs = numVal(t.runs) + numVal(l.runs);
  const wickets = numVal(t.wickets) + numVal(l.wickets);
  const balls = (numVal(t.balls) || numVal(t.totalBallsBatted)) + (numVal(l.balls) || numVal(l.totalBallsBatted));
  const ballsBowled = (numVal(t.ballsBowled) || numVal(t.totalBallsBowled)) + (numVal(l.ballsBowled) || numVal(l.totalBallsBowled));
  const runsConceded = (numVal(t.runsConceded) || numVal(t.totalRunsConceded)) + (numVal(l.runsConceded) || numVal(l.totalRunsConceded));

  const strikeRate = balls > 0
    ? (runs * 100) / balls
    : (numVal(l.matches) === 0
      ? numVal(t.strikeRate)
      : (numVal(t.matches) === 0 ? numVal(l.strikeRate) : (numVal(t.strikeRate) + numVal(l.strikeRate)) / 2));

  const economy = ballsBowled > 0
    ? (runsConceded * 6) / ballsBowled
    : (numVal(l.matches) === 0
      ? numVal(t.economy)
      : (numVal(t.matches) === 0 ? numVal(l.economy) : (numVal(t.economy) + numVal(l.economy)) / 2));

  return { matches, runs, wickets, balls, ballsBowled, runsConceded, strikeRate, economy };
}

function rankLeaderboardUsers(users, type = 'runs', limit = 10) {
  const enriched = users
    .filter(u => typeof u?.name === 'string' && u.name.trim().length > 0)
    .map(u => ({ user: u, stats: combinePlayerStats(u) }));

  let list;
  switch (type) {
    case 'wickets':
      list = enriched
        .filter(e => e.stats.wickets > 0)
        .sort((a, b) => (b.stats.wickets - a.stats.wickets) || (a.stats.economy - b.stats.economy));
      break;
    case 'strikeRate': {
      const withRuns = enriched.filter(e => e.stats.runs > 0 && e.stats.strikeRate > 0);
      const qualified = withRuns.filter(e => e.stats.balls >= MIN_QUALIFIED_BALLS);
      list = (qualified.length > 0 ? qualified : withRuns)
        .sort((a, b) => (b.stats.strikeRate - a.stats.strikeRate) || (b.stats.runs - a.stats.runs));
      break;
    }
    case 'economy': {
      const withOvers = enriched.filter(e => e.stats.ballsBowled > 0 || (e.stats.wickets > 0 && e.stats.economy >= 0));
      const qualified = withOvers.filter(e => e.stats.ballsBowled >= MIN_QUALIFIED_BALLS);
      list = (qualified.length > 0 ? qualified : withOvers)
        .sort((a, b) => (a.stats.economy - b.stats.economy) || (b.stats.wickets - a.stats.wickets));
      break;
    }
    case 'runs':
    default:
      list = enriched
        .filter(e => e.stats.runs > 0)
        .sort((a, b) => (b.stats.runs - a.stats.runs) || (a.stats.matches - b.stats.matches) || (b.stats.strikeRate - a.stats.strikeRate));
      break;
  }

  return list.slice(0, limit).map(({ user, stats }) => ({
    ...user,
    leaderboardStats: stats,
  }));
}

// Get global leaderboard (?type=runs|wickets|strikeRate|economy&limit=10)
router.get('/', async (req, res) => {
  try {
    const parsedLimit = parseInt(req.query.limit, 10);
    const safeLimit = Number.isFinite(parsedLimit)
      ? Math.min(Math.max(parsedLimit, 1), 100)
      : 10;
    const type = ['runs', 'wickets', 'strikeRate', 'economy'].includes(req.query.type)
      ? req.query.type
      : 'runs';

    const perQueryLimit = Math.max(safeLimit * 3, 50);
    const orderFields = [
      'tennisBallStats.runs',
      'leatherBallStats.runs',
      'tennisBallStats.wickets',
      'leatherBallStats.wickets',
    ];

    const snapshots = await Promise.all(
      orderFields.map(field =>
        db.collection('users').orderBy(field, 'desc').limit(perQueryLimit).get().catch(() => null)
      )
    );

    const byUid = new Map();
    for (const snap of snapshots) {
      if (!snap) continue;
      for (const doc of snap.docs) {
        if (!byUid.has(doc.id)) {
          byUid.set(doc.id, sanitizePublicUser(doc));
        }
      }
    }

    if (byUid.size === 0) {
      const fallback = await db.collection('users').limit(perQueryLimit).get();
      for (const doc of fallback.docs) {
        byUid.set(doc.id, sanitizePublicUser(doc));
      }
    }

    const leaderboard = rankLeaderboardUsers([...byUid.values()], type, safeLimit);
    res.json(leaderboard);
  } catch (error) {
    console.error('Error fetching leaderboard:', error);
    res.status(500).json({ error: 'Failed to fetch leaderboard' });
  }
});

router._helpers = {
  combinePlayerStats,
  rankLeaderboardUsers,
};

module.exports = router;
