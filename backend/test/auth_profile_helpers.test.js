const assert = require('assert');
const authRouter = require('../routes/auth');

const {
  buildNewUserDocument,
  pickBestUserDoc,
  buildProfileUpdates,
} = authRouter._helpers;

function makeDoc(id, data) {
  return {
    id,
    data: () => data,
  };
}

// 1. New user doc includes full schema fields expected by Flutter & Firestore rules
{
  const doc = buildNewUserDocument({
    phoneNumber: '+919876543210',
    spPId: 'SPP12345678',
    isVerified: true,
  });
  assert.strictEqual(doc.isVerified, true);
  assert.strictEqual(doc.isProfileComplete, false);
  assert.strictEqual(doc.gender, 'Male');
  assert.deepStrictEqual(doc.achievements, []);
  assert.deepStrictEqual(doc.tournamentIds, []);
  assert.strictEqual(doc.stars, 0);
  assert.strictEqual(doc.rankTitle, 'Gully Player');
  assert.deepStrictEqual(doc.unlockedTitles, ['Gully Player']);
}

// 2. pickBestUserDoc prefers completed profile, then verified, then first
{
  const incomplete = makeDoc('u1', { isVerified: true, isProfileComplete: false });
  const complete = makeDoc('u2', { isVerified: true, isProfileComplete: true });
  const unverified = makeDoc('u3', { isVerified: false, isProfileComplete: false });

  assert.strictEqual(pickBestUserDoc([incomplete, complete]).id, 'u2');
  assert.strictEqual(pickBestUserDoc([unverified, incomplete]).id, 'u1');
  assert.strictEqual(pickBestUserDoc([unverified]).id, 'u3');
  assert.strictEqual(pickBestUserDoc([]), null);
}

// 3. buildProfileUpdates permits onboarding fields and blocks stats/rank/verification tampering
{
  const updates = buildProfileUpdates({
    name: 'Rohit Test',
    gender: 'Male',
    dob: '2001-04-30T00:00:00.000Z',
    bio: 'All-rounder',
    location: 'Mumbai',
    isProfileComplete: true,
    stars: 9999,
    rankTitle: 'Cheater',
    tennisBallStats: { runs: 10000 },
    isVerified: false,
  });

  assert.strictEqual(updates.name, 'Rohit Test');
  assert.strictEqual(updates.nameLowercase, 'rohit test');
  assert.strictEqual(updates.gender, 'Male');
  assert.strictEqual(updates.bio, 'All-rounder');
  assert.strictEqual(updates.location, 'Mumbai');
  assert.strictEqual(updates.isProfileComplete, true);
  assert(updates.dob instanceof Date);
  assert.strictEqual(updates.stars, undefined);
  assert.strictEqual(updates.rankTitle, undefined);
  assert.strictEqual(updates.tennisBallStats, undefined);
  assert.strictEqual(updates.isVerified, undefined);
}

console.log('✅ All auth_profile_helpers tests passed');
