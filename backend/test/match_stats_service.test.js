const test = require('node:test');
const assert = require('node:assert/strict');
const {
  DEFAULT_STATS,
  extractMatchPlayerStats,
  resolveEffectiveMomName,
  mergePerfRecords,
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

test('extractMatchPlayerStats merges mismatched role IDs per team, resolves combined LOI MoM, and prevents cross-team MoM duplication', () => {
  const match = {
    id: 'm-combined-mom',
    matchFormat: 'T20',
    matchType: 'tennis_ball',
    team1Id: 'rcb',
    team2Id: 'sr',
    team1Name: 'Royal Challengers Bangalore',
    team2Name: 'srirangapur',
    winnerTeamId: 'sr',
    // Simulate stale legacy stored MoM before combined bat+bowl+field resolution
    result: { winner: 'srirangapur', margin: '10 wickets', manOfMatch: 'Dasari Vinay' },
    team1Score: {
      runs: 207,
      batters: [
        { playerId: 'uid_rcb_vinay', playerName: 'Dasari Vinay', runs: 43, balls: 28, isOut: true },
      ],
      bowlers: [
        { playerId: 'uid_rcb_vinay', playerName: 'Dasari Vinay', overs: 4, balls: 5, wickets: 0, runs: 57 },
      ],
    },
    team2Score: {
      runs: 212,
      batters: [
        { playerId: 'uid_sr_vinay', playerName: 'Dasari Vinay', runs: 111, balls: 59, fours: 2, sixes: 5, isOut: false },
        { playerId: 'uid_tharun', playerName: 'Tharun kumar', runs: 92, balls: 60, fours: 6, sixes: 4, isOut: false },
      ],
      bowlers: [
        // Real non-temp different ID with (C) tag as might occur across scoring roles
        { playerId: 'alt_tharun_bowl', playerName: 'Tharun kumar (C)', overs: 4, balls: 0, wickets: 3, runs: 66 },
      ],
    },
    ballByBall: [
      { battingTeam: 'rcb', wicket: { type: 'caught', fielderId: 'uid_tharun', fielderName: 'Tharun kumar' } },
      { battingTeam: 'rcb', wicket: { type: 'caught', fielderId: 'uid_tharun', fielderName: 'Tharun kumar' } },
      { battingTeam: 'rcb', wicket: { type: 'run-out', fielderId: 'uid_tharun', fielderName: 'Tharun kumar' } },
    ],
  };

  const map = extractMatchPlayerStats(match, { includeTempIds: true });
  const tharun = map.get('uid_tharun');
  assert.ok(tharun);
  assert.equal(tharun.batting.runs, 92);
  assert.equal(tharun.bowling.wickets, 3);
  assert.equal(tharun.fielding.catches, 2);
  assert.equal(tharun.fielding.runOuts, 1);
  assert.equal(tharun.isWinner, true);
  assert.equal(tharun.isMOM, true);

  // Separate role record wasn't emitted as a duplicate row
  assert.equal(map.has('alt_tharun_bowl'), false);

  // Neither Dasari Vinay row gets false MoM (and both teams stay separate)
  assert.equal(map.get('uid_sr_vinay').isMOM, false);
  assert.equal(map.get('uid_sr_vinay').isWinner, true);
  assert.equal(map.get('uid_rcb_vinay').isMOM, false);
  assert.equal(map.get('uid_rcb_vinay').isWinner, false);
  assert.equal(map.get('uid_rcb_vinay').batting.runs, 43);
  assert.equal(map.get('uid_rcb_vinay').bowling.runs, 57);

  assert.equal(resolveEffectiveMomName(match), 'Tharun kumar');

  // mergePerfRecords safely merges any residual split entries resolved to same uid
  const merged = mergePerfRecords(
    { playerId: 'temp_1', playerName: 'Tharun kumar', batting: { runs: 92, balls: 60, fours: 6, sixes: 4, fifties: 1, hundreds: 0, ducks: 0, bestInningsScore: 92 }, bowling: { wickets: 0, runs: 0, balls: 0, fiveWickets: 0, bestWickets: 0, bestRuns: 0 }, fielding: { catches: 0, runOuts: 0, stumpings: 0, directHits: 0 }, isMOM: false, isWinner: true },
    { playerId: 'uid_real', playerName: 'Tharun kumar', batting: { runs: 0, balls: 0, fours: 0, sixes: 0, fifties: 0, hundreds: 0, ducks: 0, bestInningsScore: 0 }, bowling: { wickets: 3, runs: 66, balls: 24, fiveWickets: 0, bestWickets: 3, bestRuns: 66 }, fielding: { catches: 2, runOuts: 1, stumpings: 0, directHits: 0 }, isMOM: true, isWinner: true }
  );
  assert.equal(merged.playerId, 'uid_real');
  assert.equal(merged.batting.runs, 92);
  assert.equal(merged.bowling.wickets, 3);
  assert.equal(merged.fielding.catches, 2);
  assert.equal(merged.isMOM, true);
});
