const test = require('node:test');
const assert = require('node:assert/strict');
const leaderboardRouter = require('../routes/leaderboard');

const { combinePlayerStats, rankLeaderboardUsers } = leaderboardRouter._helpers;

test('combinePlayerStats merges tennisBallStats and leatherBallStats accurately', () => {
  const combined = combinePlayerStats({
    name: 'Aarav',
    tennisBallStats: { matches: 3, runs: 120, balls: 80, wickets: 4, ballsBowled: 48, runsConceded: 44 },
    leatherBallStats: { matches: 2, runs: 80, balls: 100, wickets: 3, ballsBowled: 60, runsConceded: 55 },
  });

  assert.equal(combined.matches, 5);
  assert.equal(combined.runs, 200);
  assert.equal(combined.wickets, 7);
  assert.equal(combined.balls, 180);
  assert.equal(combined.ballsBowled, 108);
  assert.equal(combined.runsConceded, 99);
  assert.ok(Math.abs(combined.strikeRate - (200 * 100) / 180) < 0.01);
  assert.ok(Math.abs(combined.economy - (99 * 6) / 108) < 0.01);
});

test('rankLeaderboardUsers ranks runs, wickets, strikeRate, and economy with qualification filters', () => {
  const users = [
    {
      uid: 'u1',
      name: 'Rohit',
      tennisBallStats: { matches: 5, runs: 250, balls: 150, wickets: 2, ballsBowled: 24, runsConceded: 30 },
      leatherBallStats: {},
    },
    {
      uid: 'u2',
      name: 'Jasprit',
      tennisBallStats: { matches: 4, runs: 30, balls: 30, wickets: 11, ballsBowled: 96, runsConceded: 64 },
      leatherBallStats: {},
    },
    {
      uid: 'u3',
      name: 'Cameo',
      tennisBallStats: { matches: 1, runs: 24, balls: 4, wickets: 1, ballsBowled: 6, runsConceded: 2 },
      leatherBallStats: {},
    },
    {
      uid: 'u4',
      name: 'NoStats',
      tennisBallStats: { matches: 0, runs: 0, wickets: 0 },
      leatherBallStats: {},
    },
  ];

  const byRuns = rankLeaderboardUsers(users, 'runs', 10);
  assert.deepEqual(byRuns.map(u => u.uid), ['u1', 'u2', 'u3']);

  const byWickets = rankLeaderboardUsers(users, 'wickets', 10);
  assert.deepEqual(byWickets.map(u => u.uid), ['u2', 'u1', 'u3']);

  // Cameo (4 balls) is filtered out from Best SR when >=12-ball batters qualify
  const bySR = rankLeaderboardUsers(users, 'strikeRate', 10);
  assert.deepEqual(bySR.map(u => u.uid), ['u1', 'u2']);

  // Cameo (6 balls bowled) is filtered out from Best Eco when >=12-ball bowlers qualify
  const byEco = rankLeaderboardUsers(users, 'economy', 10);
  assert.deepEqual(byEco.map(u => u.uid), ['u2', 'u1']);
});
