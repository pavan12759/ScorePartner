const test = require('node:test');
const assert = require('node:assert');

const { authorizeMatchSocket, canUserScoreMatch } = require('../server');
const usersRouter = require('../routes/users');
const authRouter = require('../routes/auth');
const notificationsRouter = require('../routes/notifications');
const { msg91Service } = require('../services/msg91-service');

test('authorizeMatchSocket safely rejects anonymous socket without null crash', async () => {
  const emitted = [];
  const fakeSocket = {
    user: null,
    emit: (ev, payload) => emitted.push({ ev, payload }),
  };

  const res = await authorizeMatchSocket(fakeSocket, 'match-123', 'Not authorized to score this match');
  assert.strictEqual(res, null);
  assert.strictEqual(emitted.length, 1);
  assert.strictEqual(emitted[0].ev, 'error');
  assert.match(emitted[0].payload.message, /not authorized/i);
  assert.strictEqual(canUserScoreMatch(null, { createdBy: 'u1' }), false);
});

test('sanitizePublicUser strips private PII (password, email, raw phoneNumber, fcmTokens)', () => {
  const { sanitizePublicUser } = usersRouter._helpers;
  const fakeDoc = {
    id: 'uid_abc',
    data: () => ({
      name: 'Virat Tester',
      email: 'secret@example.com',
      phoneNumber: '+919876543210',
      password: 'hashed_password',
      fcmTokens: ['tok1'],
      spPId: 'SPP12345678',
      stars: 42,
    }),
  };

  const publicProfile = sanitizePublicUser(fakeDoc);
  assert.strictEqual(publicProfile.uid, 'uid_abc');
  assert.strictEqual(publicProfile.name, 'Virat Tester');
  assert.strictEqual(publicProfile.email, undefined);
  assert.strictEqual(publicProfile.phoneNumber, undefined);
  assert.strictEqual(publicProfile.password, undefined);
  assert.strictEqual(publicProfile.fcmTokens, undefined);

  const maskedProfile = sanitizePublicUser(fakeDoc, { includeMaskedPhone: true });
  assert.strictEqual(maskedProfile.phoneNumber, '+91 ****** 3210');
  assert.strictEqual(maskedProfile.email, undefined);
});

test('Msg91Service fails closed in NODE_ENV=production when unconfigured', async () => {
  const prevEnv = process.env.NODE_ENV;
  const prevKey = process.env.MSG91_AUTH_KEY;
  process.env.NODE_ENV = 'production';
  delete process.env.MSG91_AUTH_KEY;
  msg91Service.authKey = '';

  try {
    await assert.rejects(() => msg91Service.sendOtp('9876543210'), /not configured/i);
    await assert.rejects(() => msg91Service.verifyOtp('9876543210', '123456'), /not configured/i);
    await assert.rejects(() => msg91Service.resendOtp('9876543210'), /not configured/i);
    await assert.rejects(() => msg91Service.verifyAccessToken('fake-token'), /not configured/i);
  } finally {
    process.env.NODE_ENV = prevEnv;
    if (prevKey !== undefined) process.env.MSG91_AUTH_KEY = prevKey;
    msg91Service.authKey = prevKey;
  }
});

test('auth and notification routes enforce account deletion & notification permissions', async () => {
  const hasDeleteProfile = authRouter.stack.some(
    (layer) => layer.route && layer.route.path === '/profile' && layer.route.methods.delete
  );
  assert.strictEqual(hasDeleteProfile, true);

  const { authorizeNotificationRequest } = notificationsRouter._helpers;
  assert.strictEqual(
    await authorizeNotificationRequest('u1', { type: 'follow', followerId: 'u1' }),
    true
  );
  assert.strictEqual(
    await authorizeNotificationRequest('u1', { type: 'follow', followerId: 'u2' }),
    false
  );
  assert.strictEqual(
    await authorizeNotificationRequest('u1', { type: 'custom_spam' }),
    false
  );

  // Verify mock match authorization and account deletion helper
  const deletedRefs = [];
  const deletedUids = [];
  const fakeDb = {
    collection: (name) => ({
      doc: (id) => ({
        path: `${name}/${id}`,
        get: async () => ({ exists: true, data: () => ({ createdBy: 'scorer1' }) }),
      }),
    }),
    recursiveDelete: async (ref) => deletedRefs.push(ref.path),
  };
  const fakeAuth = { deleteUser: async (uid) => deletedUids.push(uid) };

  assert.strictEqual(
    await authorizeNotificationRequest('scorer1', { type: 'achievement', matchId: 'm1' }, fakeDb),
    true
  );
  assert.strictEqual(
    await authorizeNotificationRequest('stranger', { type: 'achievement', matchId: 'm1' }, fakeDb),
    false
  );

  await authRouter._helpers.deleteUserAccountData('u_del', fakeDb, fakeAuth);
  assert.deepStrictEqual(deletedRefs, ['users/u_del']);
  assert.deepStrictEqual(deletedUids, ['u_del']);
});
