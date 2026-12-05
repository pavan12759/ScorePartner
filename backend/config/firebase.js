const { initializeApp, cert } = require('firebase-admin/app');
const { getFirestore } = require('firebase-admin/firestore');
const { getAuth } = require('firebase-admin/auth');
const { getMessaging } = require('firebase-admin/messaging');

// Initialize Firebase Admin SDK securely using environment variables
const projectId = process.env.FIREBASE_PROJECT_ID || 'scorepatner-3f634';
const clientEmail = process.env.FIREBASE_CLIENT_EMAIL;
let privateKey = process.env.FIREBASE_PRIVATE_KEY;

let app;
if (privateKey) {
  // Handle surrounding quotes and escaped newline characters from .env / hosting dashboards
  privateKey = privateKey.trim().replace(/^["']|["']$/g, '').replace(/\\n/g, '\n');
  
  app = initializeApp({
    credential: cert({
      projectId,
      clientEmail,
      privateKey,
    })
  });
  console.log('✅ Firebase Admin SDK initialized with secure credentials');
} else {
  // Fallback for local development if credentials aren't provided yet
  app = initializeApp({
    projectId
  });
  console.log('⚠️ Firebase Admin SDK initialized without private key (using default/fallback)');
}

const db = getFirestore(app);
const auth = getAuth(app);
const messaging = getMessaging(app);

module.exports = { app, db, auth, messaging };
