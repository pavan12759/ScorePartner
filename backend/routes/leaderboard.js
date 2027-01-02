const express = require('express');
const NodeCache = require('node-cache');
const router = express.Router();
const { db } = require('../config/firebase');
const { _helpers: { sanitizePublicUser } } = require('./users');

const leaderboardCache = new NodeCache({ stdTTL: 45, checkperiod: 60, maxKeys: 250 });

const MIN_QUALIFIED_BALLS = 12;

const COUNTRY_ALIASES = {
  in: 'India',
  ind: 'India',
  india: 'India',
  bharat: 'India',
  ae: 'United Arab Emirates',
  uae: 'United Arab Emirates',
  'united arab emirates': 'United Arab Emirates',
  uk: 'United Kingdom',
  england: 'United Kingdom',
  'united kingdom': 'United Kingdom',
  us: 'United States',
  usa: 'United States',
  'united states': 'United States',
  au: 'Australia',
  aus: 'Australia',
  australia: 'Australia',
  pk: 'Pakistan',
  pak: 'Pakistan',
  pakistan: 'Pakistan',
  lk: 'Sri Lanka',
  sl: 'Sri Lanka',
  'sri lanka': 'Sri Lanka',
  bd: 'Bangladesh',
  bangladesh: 'Bangladesh',
  np: 'Nepal',
  nepal: 'Nepal',
};

const INDIAN_STATE_ALIASES = {
  ap: 'Andhra Pradesh',
  'andhra pradesh': 'Andhra Pradesh',
  ts: 'Telangana',
  tg: 'Telangana',
  telangana: 'Telangana',
  ka: 'Karnataka',
  karnataka: 'Karnataka',
  mh: 'Maharashtra',
  maharashtra: 'Maharashtra',
  tn: 'Tamil Nadu',
  'tamil nadu': 'Tamil Nadu',
  kl: 'Kerala',
  kerala: 'Kerala',
  dl: 'Delhi',
  delhi: 'Delhi',
  'nct of delhi': 'Delhi',
  up: 'Uttar Pradesh',
  'uttar pradesh': 'Uttar Pradesh',
  gj: 'Gujarat',
  gujarat: 'Gujarat',
  rj: 'Rajasthan',
  rajasthan: 'Rajasthan',
  wb: 'West Bengal',
  'west bengal': 'West Bengal',
  pb: 'Punjab',
  punjab: 'Punjab',
  hr: 'Haryana',
  haryana: 'Haryana',
  br: 'Bihar',
  bihar: 'Bihar',
  mp: 'Madhya Pradesh',
  'madhya pradesh': 'Madhya Pradesh',
  od: 'Odisha',
  or: 'Odisha',
  odisha: 'Odisha',
  jh: 'Jharkhand',
  jharkhand: 'Jharkhand',
  cg: 'Chhattisgarh',
  chhattisgarh: 'Chhattisgarh',
  as: 'Assam',
  assam: 'Assam',
  uk: 'Uttarakhand',
  uttarakhand: 'Uttarakhand',
  ga: 'Goa',
  goa: 'Goa',
  hp: 'Himachal Pradesh',
  'himachal pradesh': 'Himachal Pradesh',
  jk: 'Jammu and Kashmir',
  'jammu and kashmir': 'Jammu and Kashmir',
  ch: 'Chandigarh',
  chandigarh: 'Chandigarh',
  py: 'Puducherry',
  puducherry: 'Puducherry',
};

const INDIAN_CITY_LOOKUP = {
  hyderabad: { display: 'Hyderabad', state: 'Telangana' },
  secunderabad: { display: 'Hyderabad', state: 'Telangana' },
  mahabubnagar: { display: 'Mahabubnagar', state: 'Telangana' },
  warangal: { display: 'Warangal', state: 'Telangana' },
  karimnagar: { display: 'Karimnagar', state: 'Telangana' },
  nizamabad: { display: 'Nizamabad', state: 'Telangana' },
  khammam: { display: 'Khammam', state: 'Telangana' },
  nalgonda: { display: 'Nalgonda', state: 'Telangana' },
  vijayawada: { display: 'Vijayawada', state: 'Andhra Pradesh' },
  visakhapatnam: { display: 'Visakhapatnam', state: 'Andhra Pradesh' },
  vizag: { display: 'Visakhapatnam', state: 'Andhra Pradesh' },
  guntur: { display: 'Guntur', state: 'Andhra Pradesh' },
  tirupati: { display: 'Tirupati', state: 'Andhra Pradesh' },
  bengaluru: { display: 'Bengaluru', state: 'Karnataka' },
  bangalore: { display: 'Bengaluru', state: 'Karnataka' },
  mysuru: { display: 'Mysuru', state: 'Karnataka' },
  mumbai: { display: 'Mumbai', state: 'Maharashtra' },
  pune: { display: 'Pune', state: 'Maharashtra' },
  nagpur: { display: 'Nagpur', state: 'Maharashtra' },
  chennai: { display: 'Chennai', state: 'Tamil Nadu' },
  coimbatore: { display: 'Coimbatore', state: 'Tamil Nadu' },
  kochi: { display: 'Kochi', state: 'Kerala' },
  delhi: { display: 'New Delhi', state: 'Delhi' },
  'new delhi': { display: 'New Delhi', state: 'Delhi' },
  ahmedabad: { display: 'Ahmedabad', state: 'Gujarat' },
  surat: { display: 'Surat', state: 'Gujarat' },
  jaipur: { display: 'Jaipur', state: 'Rajasthan' },
  kolkata: { display: 'Kolkata', state: 'West Bengal' },
  lucknow: { display: 'Lucknow', state: 'Uttar Pradesh' },
  patna: { display: 'Patna', state: 'Bihar' },
  bhopal: { display: 'Bhopal', state: 'Madhya Pradesh' },
  indore: { display: 'Indore', state: 'Madhya Pradesh' },
  chandigarh: { display: 'Chandigarh', state: 'Chandigarh' },
};

function locKey(v) {
  return (v || '').toString().trim().toLowerCase().replace(/\s+/g, ' ');
}

function cleanDistrictName(raw) {
  let s = (raw || '').toString().trim().replace(/\s+(district|dist\.?|dt\.?)$/i, '').trim();
  const cityMatch = INDIAN_CITY_LOOKUP[locKey(s)];
  return cityMatch ? cityMatch.display : s;
}

function resolveLocationHierarchy(user) {
  let district = cleanDistrictName(user?.district || '');
  let state = (user?.state || '').toString().trim();
  if (state) state = INDIAN_STATE_ALIASES[locKey(state)] || state;
  let country = (user?.country || '').toString().trim();
  if (country) country = COUNTRY_ALIASES[locKey(country)] || country;

  if ((!district || !state || !country) && typeof user?.location === 'string' && user.location.trim()) {
    const parts = user.location
      .split(',')
      .map(p => p.trim())
      .filter(p => p && !/^\d{4,6}$/.test(p));

    let pCountry = '';
    let pState = '';
    let pDistrict = '';

    if (parts.length > 0 && COUNTRY_ALIASES[locKey(parts[parts.length - 1])]) {
      pCountry = COUNTRY_ALIASES[locKey(parts.pop())];
    }
    if (parts.length > 0 && INDIAN_STATE_ALIASES[locKey(parts[parts.length - 1])]) {
      pState = INDIAN_STATE_ALIASES[locKey(parts.pop())];
      if (!pCountry) pCountry = 'India';
    } else if (parts.length >= 2) {
      const cityLast = INDIAN_CITY_LOOKUP[locKey(parts[parts.length - 1])];
      if (cityLast) {
        pDistrict = cityLast.display;
        pState = cityLast.state;
        if (!pCountry) pCountry = 'India';
        parts.length = 0;
      } else {
        pState = parts.pop();
      }
    }

    if (!pDistrict && parts.length > 0) {
      const last = parts[parts.length - 1];
      const cityMatch = INDIAN_CITY_LOOKUP[locKey(last)];
      if (cityMatch) {
        pDistrict = cityMatch.display;
        if (!pState) pState = cityMatch.state;
        if (!pCountry) pCountry = 'India';
      } else {
        pDistrict = cleanDistrictName(last);
      }
    }

    if (!district) district = pDistrict;
    if (!state) state = pState;
    if (!country) country = pCountry;
  }

  if (!state && district && INDIAN_CITY_LOOKUP[locKey(district)]) {
    const match = INDIAN_CITY_LOOKUP[locKey(district)];
    district = match.display;
    state = match.state;
    if (!country) country = 'India';
  }
  if (!country && state && INDIAN_STATE_ALIASES[locKey(state)]) {
    country = 'India';
  }

  return { district, state, country };
}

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

function rankLeaderboardUsers(users, type = 'runs', limit = 10, { scope = 'global', region = '' } = {}) {
  const cleanScope = ['district', 'state', 'country', 'global'].includes(scope) ? scope : 'global';
  const cleanRegion = locKey(region);

  const enriched = users
    .filter(u => typeof u?.name === 'string' && u.name.trim().length > 0)
    .map(u => ({
      user: u,
      stats: combinePlayerStats(u),
      resolvedLocation: resolveLocationHierarchy(u),
    }))
    .filter(({ resolvedLocation }) => {
      if (cleanScope === 'global') return true;
      const val = locKey(resolvedLocation[cleanScope]);
      if (!val) return false;
      return !cleanRegion || val === cleanRegion;
    });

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

  return list.slice(0, limit).map(({ user, stats, resolvedLocation }) => ({
    ...user,
    leaderboardStats: stats,
    resolvedLocation,
  }));
}

// Get global/regional leaderboard (?type=runs|wickets|strikeRate|economy&scope=district|state|country|global&region=...&limit=10)
router.get('/', async (req, res) => {
  try {
    const parsedLimit = parseInt(req.query.limit, 10);
    const safeLimit = Number.isFinite(parsedLimit)
      ? Math.min(Math.max(parsedLimit, 1), 100)
      : 10;
    const type = ['runs', 'wickets', 'strikeRate', 'economy'].includes(req.query.type)
      ? req.query.type
      : 'runs';
    const scope = ['district', 'state', 'country', 'global'].includes(req.query.scope)
      ? req.query.scope
      : 'global';
    const region = (req.query.region || '').toString().trim();

    const cacheKey = `${type}|${scope}|${locKey(region)}|${safeLimit}`;
    const cached = leaderboardCache.get(cacheKey);
    if (cached) {
      return res.json(cached);
    }

    const perQueryLimit = Math.max(safeLimit * 3, 100);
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

    const leaderboard = rankLeaderboardUsers([...byUid.values()], type, safeLimit, { scope, region });
    leaderboardCache.set(cacheKey, leaderboard);
    res.json(leaderboard);
  } catch (error) {
    console.error('Error fetching leaderboard:', error);
    res.status(500).json({ error: 'Failed to fetch leaderboard' });
  }
});

router._helpers = {
  combinePlayerStats,
  rankLeaderboardUsers,
  resolveLocationHierarchy,
  leaderboardCache,
};

module.exports = router;
