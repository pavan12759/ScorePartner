const test = require('node:test');
const assert = require('node:assert/strict');
const matchesRouter = require('../routes/matches');

test('upsertUmpireReviewList inserts new review and updates existing (umpireId, reviewerId) pair without duplicating', () => {
  const r1 = {
    id: 'ump1__p1',
    umpireId: 'ump1',
    reviewerId: 'p1',
    reviewerName: 'Player One',
    rating: 4,
    comment: 'Good decisions',
    createdAt: '2026-12-16T10:00:00.000Z',
  };
  const r2 = {
    id: 'ump1__p2',
    umpireId: 'ump1',
    reviewerId: 'p2',
    reviewerName: 'Player Two',
    rating: 5,
    comment: 'Clear signals',
    createdAt: '2026-12-16T10:05:00.000Z',
  };

  let list = matchesRouter.upsertUmpireReviewList([], r1);
  list = matchesRouter.upsertUmpireReviewList(list, r2);
  assert.equal(list.length, 2);

  const r1Updated = {
    ...r1,
    rating: 5,
    comment: 'Updated: great control',
    createdAt: '2026-12-16T10:15:00.000Z',
  };
  list = matchesRouter.upsertUmpireReviewList(list, r1Updated);
  assert.equal(list.length, 2);
  const saved = list.find((r) => r.reviewerId === 'p1');
  assert.equal(saved.rating, 5);
  assert.equal(saved.comment, 'Updated: great control');
});

test('matches router exposes POST /:id/umpire-review route', () => {
  const reviewLayer = matchesRouter.stack.find(
    (layer) => layer.route?.path === '/:id/umpire-review' && layer.route.methods?.post,
  );
  assert.ok(reviewLayer, 'Expected POST /:id/umpire-review route to be registered');
});
