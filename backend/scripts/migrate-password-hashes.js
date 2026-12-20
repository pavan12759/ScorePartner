/**
 * One-time migration: move bcrypt password hashes out of the publicly
 * readable users/{uid} documents into private user_credentials/{uid} docs.
 *
 * Run from backend/:  node scripts/migrate-password-hashes.js
 */
const { db } = require('../config/firebase');
const { FieldValue } = require('firebase-admin/firestore');

async function migrate() {
  const users = await db.collection('users').get();
  let migrated = 0;
  let skipped = 0;

  for (const doc of users.docs) {
    const data = doc.data();
    if (typeof data.password !== 'string' || !data.password) {
      skipped++;
      continue;
    }

    const credRef = db.collection('user_credentials').doc(doc.id);
    const existing = await credRef.get();
    if (!existing.exists) {
      await credRef.set({
        password: data.password,
        updatedAt: new Date(),
      });
    }
    await doc.ref.update({
      password: FieldValue.delete(),
    });
    migrated++;
    console.log(`Migrated password hash for user ${doc.id}`);
  }

  console.log(`Done. Migrated: ${migrated}, skipped: ${skipped}`);
}

migrate()
  .then(() => process.exit(0))
  .catch((err) => {
    console.error('Migration failed:', err);
    process.exit(1);
  });
