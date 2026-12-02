const test = require('node:test');
const assert = require('node:assert/strict');
const matchesRouter = require('../routes/matches');

test('extractMatchPlayerStats aggregates multi-innings Test batting & bowling accurately', () => {
  const testMatch = {
    id: 'test-m1',
    matchFormat: 'Test',
    matchType: 'leather_ball',
    result: { manOfMatch: 'Virat Kohli' },
    testInnings: [
      {
        inningsNumber: 1,
        teamKey: 'team1',
        score: {
          batters: [
            { playerId: 'uid_kohli', playerName: 'Virat Kohli', runs: 120, balls: 180 },
            { playerId: 'p_local', playerName: 'Guest Player', runs: 15, balls: 20 },
          ],
        },
        bowlers: [
          { playerId: 'uid_henry', playerName: 'Matt Henry', overs: 20, balls: 3, wickets: 5, runs: 68 },
        ],
      },
      {
        inningsNumber: 2,
        teamKey: 'team2',
        score: { batters: [] },
        bowlers: [
          { playerId: 'uid_bumrah', playerName: 'Jasprit Bumrah', overs: 15, balls: 0, wickets: 4, runs: 42 },
        ],
      },
      {
        inningsNumber: 3,
        teamKey: 'team1',
        score: {
          batters: [
            { playerId: 'uid_kohli', playerName: 'Virat Kohli', runs: 65, balls: 85 },
          ],
        },
        bowlers: [
          { playerId: 'uid_henry', playerName: 'Matt Henry', overs: 10, balls: 2, wickets: 2, runs: 31 },
        ],
      },
    ],
  };

  const statsMap = matchesRouter.extractMatchPlayerStats(testMatch);

  // Temporary prefix 'p_' player skipped
  assert.equal(statsMap.has('p_local'), false);

  // Kohli: total 185 runs, 265 balls, best single innings score 120 (not summed 185), MOM true
  const kohli = statsMap.get('uid_kohli');
  assert.ok(kohli);
  assert.equal(kohli.batting.runs, 185);
  assert.equal(kohli.batting.balls, 265);
  assert.equal(kohli.batting.bestInningsScore, 120);
  assert.equal(kohli.isMOM, true);

  // Henry: 7 wickets, 99 runs, 185 balls ((20*6+3) + (10*6+2)), best spell 5/68
  const henry = statsMap.get('uid_henry');
  assert.ok(henry);
  assert.equal(henry.bowling.wickets, 7);
  assert.equal(henry.bowling.runs, 99);
  assert.equal(henry.bowling.balls, 185);
  assert.equal(henry.bowling.bestWickets, 5);
  assert.equal(henry.bowling.bestRuns, 68);

  // Bumrah: 4/42 in 90 balls
  const bumrah = statsMap.get('uid_bumrah');
  assert.ok(bumrah);
  assert.equal(bumrah.bowling.wickets, 4);
  assert.equal(bumrah.bowling.runs, 42);
  assert.equal(bumrah.bowling.balls, 90);
  assert.equal(bumrah.bowling.bestWickets, 4);
  assert.equal(bumrah.bowling.bestRuns, 42);
});

test('extractMatchPlayerStats supports legacy Test docs without testInnings array', () => {
  const legacyMatch = {
    matchFormat: 'Test',
    team1FirstInningsScore: {
      batters: [{ playerId: 'uid_a', playerName: 'Player A', runs: 80, balls: 110 }],
      bowlers: [],
    },
    team2FirstInningsScore: { batters: [], bowlers: [] },
    team1Score: {
      batters: [{ playerId: 'uid_a', playerName: 'Player A', runs: 45, balls: 50 }],
      bowlers: [],
    },
    team2Score: { batters: [], bowlers: [] },
  };

  const statsMap = matchesRouter.extractMatchPlayerStats(legacyMatch);
  const playerA = statsMap.get('uid_a');
  assert.equal(playerA.batting.runs, 125);
  assert.equal(playerA.batting.balls, 160);
  assert.equal(playerA.batting.bestInningsScore, 80);
});
