const test = require('node:test');
const assert = require('node:assert/strict');
const {
  DEFAULT_STATS,
  extractMatchPlayerStats,
  applyPerfDeltaToStats,
  calculateMatchStars,
  getRankTitle,
  calculateEpicTitles,
  computeUserProgressionUpdate,
} = require('../services/match-stats-service');

test('extractMatchPlayerStats extracts fielding events, milestones, and winner accurately', () => {
  const match = {
    id: 'm-limited-1',
    matchFormat: 'T20',
    matchType: 'tennis_ball',
    team1Id: 't1',
    team2Id: 't2',
    team1Name: 'Alpha',
    team2Name: 'Beta',
    result: { winner: 'Alpha', manOfMatch: 'Rohit' },
    team1Score: {
      batters: [
        { playerId: 'u_rohit', playerName: 'Rohit', runs: 105, balls: 55, fours: 10, sixes: 6, isOut: true },
        { playerId: 'u_duck', playerName: 'DuckGuy', runs: 0, balls: 2, fours: 0, sixes: 0, isOut: true },
      ],
      bowlers: [
        { playerId: 'u_fifer', playerName: 'Fifer', overs: 4, balls: 0, wickets: 5, runs: 20 },
      ],
    },
    team2Score: {
      batters: [{ playerId: 'u_opp', playerName: 'Opp', runs: 52, balls: 30, fours: 4, sixes: 2, isOut: false }],
      bowlers: [],
    },
    ballByBall: [
      { wicket: { type: 'caught', fielderId: 'u_rohit' } },
      { wicket: { type: 'run-out', fielderId: 'u_rohit' } },
      { wicket: { type: 'stumped', fielderId: 'u_keeper' } },
      { isSystemEvent: true, wicket: { type: 'caught', fielderId: 'u_rohit' } },
    ],
  };

  const map = extractMatchPlayerStats(match);

  const rohit = map.get('u_rohit');
  assert.ok(rohit);
  assert.equal(rohit.batting.hundreds, 1);
  assert.equal(rohit.batting.fifties, 0);
  assert.equal(rohit.batting.bestInningsScore, 105);
  assert.equal(rohit.fielding.catches, 1);
  assert.equal(rohit.fielding.runOuts, 1);
  assert.equal(rohit.isMOM, true);
  assert.equal(rohit.isWinner, true);

  assert.equal(map.get('u_duck').batting.ducks, 1);
  assert.equal(map.get('u_fifer').bowling.fiveWickets, 1);
  assert.equal(map.get('u_keeper').fielding.stumpings, 1);

  const opp = map.get('u_opp');
  assert.equal(opp.batting.fifties, 1);
  assert.equal(opp.isWinner, false);
});

test('applyPerfDeltaToStats handles legacy totalBalls* fields, bestBowling tiebreaks, and rollback clamping', () => {
  const perf = {
    batting: { runs: 60, balls: 30, fours: 5, sixes: 3, fifties: 1, hundreds: 0, ducks: 0, bestInningsScore: 60 },
    bowling: { wickets: 3, runs: 15, balls: 18, fiveWickets: 0, bestWickets: 3, bestRuns: 15 },
    fielding: { catches: 2, runOuts: 1, stumpings: 0, directHits: 0 },
    isMOM: true,
    isWinner: true,
  };

  // Legacy existing record without canonical `balls` / `ballsBowled` / `runsConceded`
  const existingLegacy = {
    matches: 1,
    runs: 40,
    totalBallsBatted: 20,
    wickets: 3,
    totalRunsConceded: 24,
    totalBallsBowled: 24,
    bestScore: 40,
    bestBowling: '3/24',
    manOfMatches: 0,
  };

  const added = applyPerfDeltaToStats(existingLegacy, perf, 1);
  assert.equal(added.matches, 2);
  assert.equal(added.runs, 100);
  assert.equal(added.balls, 50);
  assert.equal(added.totalBallsBatted, 50);
  assert.equal(added.strikeRate, 200);
  assert.equal(added.wickets, 6);
  assert.equal(added.runsConceded, 39);
  assert.equal(added.ballsBowled, 42);
  assert.equal(added.bestScore, 60);
  // Same 3 wickets with fewer runs (15 < 24) beats 3/24
  assert.equal(added.bestBowling, '3/15');
  assert.equal(added.catches, 2);
  assert.equal(added.runOuts, 1);
  assert.equal(added.manOfMatches, 1);

  // Full rollback to 0 matches clears bestScore and bestBowling and never goes negative
  const afterSingleAdd = applyPerfDeltaToStats(DEFAULT_STATS, perf, 1);
  const rolledBack = applyPerfDeltaToStats(afterSingleAdd, perf, -1);
  assert.equal(rolledBack.matches, 0);
  assert.equal(rolledBack.runs, 0);
  assert.equal(rolledBack.balls, 0);
  assert.equal(rolledBack.catches, 0);
  assert.equal(rolledBack.bestScore, 0);
  assert.equal(rolledBack.bestBowling, '0/0');
});

test('calculateMatchStars, getRankTitle, and calculateEpicTitles compute progression accurately', () => {
  assert.equal(
    calculateMatchStars({
      runs: 55,
      wickets: 2,
      catches: 1,
      runOuts: 1,
      stumpings: 1,
      isMOM: true,
      isWinner: true,
    }),
    5 + 2 + 1 + 1 + 1 + 5 + 2
  );

  assert.equal(getRankTitle(0), 'Gully Player');
  assert.equal(getRankTitle(100), 'Net Warrior');
  assert.equal(getRankTitle(2500), 'Cricket Legend');

  const titles = calculateEpicTitles(
    { runs: 600, strikeRate: 185, sixes: 12, fours: 50, wickets: 55, catches: 30, runOuts: 15 },
    'Right-arm Fast'
  );
  assert.ok(titles.includes('Sixer King'));
  assert.ok(titles.includes('Boundary Machine'));
  assert.ok(titles.includes('Anchor Master'));
  assert.ok(titles.includes('Yorker King'));
  assert.ok(titles.includes('Wicket Machine'));
  assert.ok(titles.includes('Safe Hands'));
  assert.ok(titles.includes('Direct Hit King'));
});

test('computeUserProgressionUpdate removes match badges and downgrades rank on rollback', () => {
  const perf = {
    batting: { runs: 100, balls: 50, fours: 10, sixes: 6, fifties: 0, hundreds: 1, ducks: 0, bestInningsScore: 100 },
    bowling: { wickets: 2, runs: 20, balls: 24, fiveWickets: 0, bestWickets: 2, bestRuns: 20 },
    fielding: { catches: 1, runOuts: 0, stumpings: 0, directHits: 0 },
    isMOM: true,
    isWinner: true,
  };
  const userData = {
    stars: 110, // Net Warrior (>= 100) before rolling back 19 stars -> 91 stars (Gully Player)
    bowlingStyle: 'Fast',
    unlockedTitles: ['Gully Player', 'Net Warrior', 'Yorker King'],
    achievements: [
      { id: 'century_m1_u1', type: 'century', matchId: 'm1' },
      { id: 'century_m2_u1', type: 'century', matchId: 'm2' },
    ],
  };

  const { update } = computeUserProgressionUpdate(
    userData,
    'u1',
    { ...DEFAULT_STATS, matches: 1, runs: 50, wickets: 5 },
    perf,
    { id: 'm1' },
    { isRollback: true }
  );

  assert.equal(update.stars, 90);
  assert.equal(update.rankTitle, 'Gully Player');
  assert.deepEqual(update.unlockedTitles, ['Gully Player']);
  assert.equal(update.achievements.length, 1);
  assert.equal(update.achievements[0].matchId, 'm2');
});
