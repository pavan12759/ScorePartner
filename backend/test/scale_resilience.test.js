const test = require('node:test');
const assert = require('node:assert');

const notificationsRouter = require('../routes/notifications');
const matchesRouter = require('../routes/matches');
const leaderboardRouter = require('../routes/leaderboard');
const { isPublicCachedReadRequest } = require('../server');
const { checkUsageLimit } = require('../services/ai/usageLimit');

test('sendMulticastInChunks splits >500 FCM tokens into <=500 batches and deduplicates', async () => {
  const { sendMulticastInChunks } = notificationsRouter._helpers;
  const calls = [];
  const fakeMessaging = {
    sendEachForMulticast: async (payload) => {
      calls.push(payload.tokens.length);
      assert.ok(payload.tokens.length <= 500, 'batch must not exceed 500 FCM limit');
      return {
        successCount: payload.tokens.length,
        failureCount: 0,
        responses: payload.tokens.map(() => ({ success: true })),
      };
    },
  };

  // 1,250 tokens + 100 duplicates + invalid blanks
  const tokens = [
    ...Array.from({ length: 1250 }, (_, i) => `fcm_token_${i}`),
    ...Array.from({ length: 100 }, (_, i) => `fcm_token_${i}`),
    '',
    '   ',
    null,
  ];

  const res = await sendMulticastInChunks(
    tokens,
    { title: 'Match Live', body: 'Team A vs Team B', data: { type: 'matchStart', matchId: 'm1' } },
    fakeMessaging
  );

  assert.deepStrictEqual(calls, [500, 500, 250]);
  assert.strictEqual(res.successCount, 1250);
  assert.strictEqual(res.failureCount, 0);
});

test('checkUsageLimit tracks per-user daily calls and enforces configured limit', () => {
  const prevLimit = process.env.AI_FREE_DAILY_LIMIT;
  process.env.AI_FREE_DAILY_LIMIT = '3';
  try {
    const uid = `scale_test_${Date.now()}`;
    assert.strictEqual(checkUsageLimit(uid), true);
    assert.strictEqual(checkUsageLimit(uid), true);
    assert.strictEqual(checkUsageLimit(uid), true);
    assert.throws(() => checkUsageLimit(uid), /limit reached/i);
  } finally {
    if (prevLimit === undefined) delete process.env.AI_FREE_DAILY_LIMIT;
    else process.env.AI_FREE_DAILY_LIMIT = prevLimit;
  }
});

test('serializeFirestoreValue converts Timestamps, raw _seconds maps, Dates, and nested values to ISO strings', () => {
  const { serializeFirestoreValue } = matchesRouter._helpers;
  const input = {
    id: 'm_1',
    createdAt: { toDate: () => new Date('2027-01-01T10:00:00.000Z') },
    updatedAt: { _seconds: 1798800000, _nanoseconds: 500000000 },
    nested: [
      { time: new Date('2027-01-01T12:00:00.000Z') },
      { raw: { seconds: 1798800001, nanoseconds: 0 } },
    ],
    runs: 42,
  };

  const out = serializeFirestoreValue(input);
  assert.strictEqual(out.id, 'm_1');
  assert.strictEqual(out.createdAt, '2027-01-01T10:00:00.000Z');
  assert.strictEqual(
    out.updatedAt,
    new Date(1798800000 * 1000 + 500).toISOString()
  );
  assert.strictEqual(out.nested[0].time, '2027-01-01T12:00:00.000Z');
  assert.strictEqual(out.nested[1].raw, new Date(1798800001 * 1000).toISOString());
  assert.strictEqual(out.runs, 42);
});

test('invalidateMatchCaches clears live/past feeds and target match while preserving other matches', () => {
  const { invalidateMatchCaches, matchReadCache } = matchesRouter._helpers;
  const { leaderboardCache } = leaderboardRouter._helpers;

  matchReadCache.flushAll();
  matchReadCache.set('live_matches', { matches: [{ id: 'm1' }] });
  matchReadCache.set('past_matches', { matches: [] });
  matchReadCache.set('match_m1', { match: { id: 'm1' } });
  matchReadCache.set('match_m2', { match: { id: 'm2' } });

  invalidateMatchCaches('m1');

  assert.strictEqual(matchReadCache.get('live_matches'), undefined);
  assert.strictEqual(matchReadCache.get('past_matches'), undefined);
  assert.strictEqual(matchReadCache.get('match_m1'), undefined);
  assert.deepStrictEqual(matchReadCache.get('match_m2'), { match: { id: 'm2' } });

  leaderboardCache.set('global:all', { players: [] });
  leaderboardCache.flushAll();
  assert.strictEqual(leaderboardCache.get('global:all'), undefined);
  matchReadCache.flushAll();
});

test('loadWithMatchCache coalesces stampedes and avoids caching stale writes across invalidation', async () => {
  const { loadWithMatchCache, invalidateMatchCaches, matchReadCache } = matchesRouter._helpers;
  matchReadCache.flushAll();

  let calls = 0;
  const loader = async () => {
    calls += 1;
    await new Promise((r) => setTimeout(r, 15));
    return { matches: [{ id: 'live_1' }] };
  };

  // 50 concurrent cache-miss callers must coalesce into 1 upstream load
  const results = await Promise.all(
    Array.from({ length: 50 }, () => loadWithMatchCache('live_matches', 8, loader))
  );
  assert.strictEqual(calls, 1);
  assert.strictEqual(results.length, 50);
  assert.deepStrictEqual(matchReadCache.get('live_matches'), { matches: [{ id: 'live_1' }] });

  // Subsequent call hits cache directly
  await loadWithMatchCache('live_matches', 8, loader);
  assert.strictEqual(calls, 1);

  // Generation guard: invalidation while an in-flight read runs must prevent writing stale data back into cache
  matchReadCache.flushAll();
  let releaseLoader;
  const slowPromise = loadWithMatchCache(
    'match_race_1',
    8,
    () =>
      new Promise((resolve) => {
        releaseLoader = () => resolve({ id: 'race_1', score: 'old' });
      })
  );
  await new Promise((r) => setTimeout(r, 5));
  invalidateMatchCaches('race_1');
  releaseLoader();
  const resolved = await slowPromise;
  assert.deepStrictEqual(resolved, { id: 'race_1', score: 'old' });
  assert.strictEqual(matchReadCache.get('match_race_1'), undefined);

  matchReadCache.flushAll();
});

test('isPublicCachedReadRequest matches public cached GET endpoints only', () => {
  assert.strictEqual(isPublicCachedReadRequest({ method: 'GET', path: '/api/matches/live' }), true);
  assert.strictEqual(isPublicCachedReadRequest({ method: 'GET', path: '/api/matches/past/' }), true);
  assert.strictEqual(isPublicCachedReadRequest({ method: 'GET', path: '/api/matches/m123' }), true);
  assert.strictEqual(isPublicCachedReadRequest({ method: 'GET', path: '/api/matches/m123/viewers' }), true);
  assert.strictEqual(isPublicCachedReadRequest({ method: 'GET', path: '/api/leaderboard' }), true);
  assert.strictEqual(isPublicCachedReadRequest({ method: 'GET', path: '/api/health' }), true);

  assert.strictEqual(isPublicCachedReadRequest({ method: 'POST', path: '/api/matches/m123/ball' }), false);
  assert.strictEqual(isPublicCachedReadRequest({ method: 'PUT', path: '/api/matches/m123' }), false);
  assert.strictEqual(isPublicCachedReadRequest({ method: 'GET', path: '/api/matches/upcoming' }), false);
  assert.strictEqual(isPublicCachedReadRequest({ method: 'GET', path: '/api/matches/user/u1' }), false);
  assert.strictEqual(isPublicCachedReadRequest({ method: 'POST', path: '/api/auth/login' }), false);
});
