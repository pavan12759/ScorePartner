const express = require('express');
const jwt = require('jsonwebtoken');
const bcrypt = require('bcryptjs');
const { db, auth: firebaseAuth } = require('../config/firebase');
const { FieldValue } = require('firebase-admin/firestore');
const { auth } = require('../middleware/auth');
const rateLimit = require('express-rate-limit');
const { msg91Service, formatPhoneE164 } = require('../services/msg91-service');

// Rate limiting for auth routes
const loginLimiter = rateLimit({
    windowMs: 60 * 60 * 1000, // 1 hour
    max: 10, // Limit each IP to 10 login requests per hour
    message: { error: 'Too many login attempts, please try again after an hour' },
    standardHeaders: true,
    legacyHeaders: false,
});

const registerLimiter = rateLimit({
    windowMs: 60 * 60 * 1000, // 1 hour
    max: 10, // Limit each IP to 10 registration requests per hour
    message: { error: 'Too many registration attempts, please try again after an hour' },
    standardHeaders: true,
    legacyHeaders: false,
});

const otpLimiter = rateLimit({
    windowMs: 10 * 60 * 1000, // 10 minutes
    max: 15, // Allow multiple people on shared mobile CGNAT/WiFi while per-phone limiter protects each number
    message: { error: 'Too many OTP attempts, please try again after a few minutes' },
    standardHeaders: true,
    legacyHeaders: false,
});

// Bounded per-phone OTP throttle (max 5 sends per phone per 10 min)
const phoneOtpTracker = new Map();
function checkPerPhoneOtpLimit(phoneNumber, limit = 5, windowMs = 10 * 60 * 1000) {
    const key = formatPhoneE164(phoneNumber) || String(phoneNumber || '').trim();
    if (!key) return true;
    const now = Date.now();
    if (phoneOtpTracker.size >= 2000) {
        for (const [k, entry] of phoneOtpTracker.entries()) {
            if (!entry || now > entry.resetAt) phoneOtpTracker.delete(k);
        }
        while (phoneOtpTracker.size >= 5000) {
            const oldest = phoneOtpTracker.keys().next().value;
            if (oldest === undefined) break;
            phoneOtpTracker.delete(oldest);
        }
    }
    const existing = phoneOtpTracker.get(key);
    if (!existing || now > existing.resetAt) {
        phoneOtpTracker.set(key, { count: 1, resetAt: now + windowMs });
        return true;
    }
    if (existing.count >= limit) {
        return false;
    }
    existing.count += 1;
    return true;
}

const router = express.Router();

// Helper to generate a random 8-digit ID
const generateRandomId = (prefix) => {
    const digits = Math.floor(10000000 + Math.random() * 90000000);
    return `${prefix}${digits}`;
};

// Helper to check and generate unique SPP ID
const generateUniqueSppId = async () => {
    let sppId;
    let exists = true;
    while (exists) {
        sppId = generateRandomId('SPP');
        const snapshot = await db.collection('users').where('spPId', '==', sppId).get();
        if (snapshot.empty) {
            exists = false;
        }
    }
    return sppId;
};

const DEFAULT_PLAYER_STATS = {
    matches: 0, runs: 0, wickets: 0, strikeRate: 0, economy: 0,
    bestScore: 0, bestBowling: '0/0', manOfMatches: 0, tournamentWins: 0
};

const buildNewUserDocument = ({
    email = '',
    password,
    name = '',
    phoneNumber = '',
    spPId,
    isVerified = false,
}) => {
    const now = new Date();
    const doc = {
        email,
        name,
        nameLowercase: name.toLowerCase(),
        spPId,
        phoneNumber,
        role: 'player',
        gender: 'Male',
        battingStyle: 'right-hand',
        bowlingStyle: 'medium',
        age: 0,
        location: '',
        profileImageUrl: '',
        instagramUrl: '',
        bio: '',
        isVerified,
        isProfileComplete: false,
        createdAt: now,
        lastActiveAt: now,
        tennisBallStats: { ...DEFAULT_PLAYER_STATS },
        leatherBallStats: { ...DEFAULT_PLAYER_STATS },
        achievements: [],
        tournamentIds: [],
        stars: 0,
        rankTitle: 'Gully Player',
        unlockedTitles: ['Gully Player'],
    };
    // Password hashes are stored only in the private user_credentials
    // collection (admin SDK only), never in the publicly readable user doc.
    return doc;
};

const CREDENTIALS_COLLECTION = 'user_credentials';

const savePasswordHash = async (uid, hashedPassword) => {
    await db.collection(CREDENTIALS_COLLECTION).doc(uid).set({
        password: hashedPassword,
        updatedAt: new Date(),
    }, { merge: true });
};

/// Returns the password hash for a user. Legacy hashes stored on the public
/// user document are moved to user_credentials on first successful lookup.
const getPasswordHash = async (uid, legacyUserData) => {
    const credDoc = await db.collection(CREDENTIALS_COLLECTION).doc(uid).get();
    if (credDoc.exists && typeof credDoc.data().password === 'string') {
        return credDoc.data().password;
    }
    const legacyHash = legacyUserData && typeof legacyUserData.password === 'string'
        ? legacyUserData.password
        : null;
    if (legacyHash) {
        await savePasswordHash(uid, legacyHash);
        await db.collection('users').doc(uid).update({
            password: FieldValue.delete(),
        });
        console.log(`🔐 Migrated password hash for user ${uid} to private storage`);
    }
    return legacyHash;
};

const pickBestUserDoc = (docs) => {
    if (!docs || docs.length === 0) return null;
    return (
        docs.find((doc) => doc.data().isVerified === true && doc.data().isProfileComplete === true) ||
        docs.find((doc) => doc.data().isVerified === true) ||
        docs.find((doc) => doc.data().isProfileComplete === true) ||
        docs[0]
    );
};

const PROFILE_ALLOWED_UPDATES = [
    'name', 'role', 'gender', 'dob', 'battingStyle', 'bowlingStyle',
    'age', 'location', 'profileImageUrl', 'instagramUrl', 'bio', 'isProfileComplete'
];

const buildProfileUpdates = (updates = {}) => {
    const filteredUpdates = {};
    Object.keys(updates).forEach((key) => {
        if (PROFILE_ALLOWED_UPDATES.includes(key)) {
            filteredUpdates[key] = updates[key];
        }
    });

    if (typeof filteredUpdates.name === 'string') {
        filteredUpdates.nameLowercase = filteredUpdates.name.toLowerCase();
    }

    if (Object.prototype.hasOwnProperty.call(filteredUpdates, 'dob')) {
        if (filteredUpdates.dob === null || filteredUpdates.dob === '') {
            filteredUpdates.dob = null;
        } else {
            const parsedDob = new Date(filteredUpdates.dob);
            if (!Number.isNaN(parsedDob.getTime())) {
                filteredUpdates.dob = parsedDob;
            } else {
                delete filteredUpdates.dob;
            }
        }
    }

    filteredUpdates.lastActiveAt = new Date();
    return filteredUpdates;
};

async function findOrCreatePhoneSession(e164Phone) {
    let firebaseUser = null;
    try {
        firebaseUser = await firebaseAuth.getUserByPhoneNumber(e164Phone);
    } catch (err) {
        if (err.code === 'auth/user-not-found') {
            try {
                firebaseUser = await firebaseAuth.createUser({
                    phoneNumber: e164Phone,
                });
                console.log(`✅ Created new Firebase Auth user for ${e164Phone}`);
            } catch (createErr) {
                console.warn('⚠️ Firebase createUser warning:', createErr.message);
            }
        } else {
            console.warn('⚠️ Firebase getUserByPhoneNumber warning:', err.message);
        }
    }

    let uid = firebaseUser ? firebaseUser.uid : null;
    const usersRef = db.collection('users');

    let userDoc = null;
    if (uid) {
        const directDoc = await usersRef.doc(uid).get();
        if (directDoc.exists) {
            userDoc = directDoc;
        }
    }

    if (!userDoc) {
        const querySnap = await usersRef.where('phoneNumber', '==', e164Phone).limit(10).get();
        const verifiedDocs = querySnap.docs.filter((doc) => doc.data().isVerified === true);
        if (verifiedDocs.length > 0) {
            userDoc = pickBestUserDoc(verifiedDocs);
            uid = userDoc.id;
        } else if (e164Phone.startsWith('+91') && e164Phone.length === 13) {
            const tenDigits = e164Phone.substring(3);
            const legacySnap = await usersRef
                .where('phoneNumber', 'in', [tenDigits, `91${tenDigits}`, `0${tenDigits}`])
                .limit(10)
                .get();
            const verifiedLegacyDocs = legacySnap.docs.filter((doc) => doc.data().isVerified === true);
            if (verifiedLegacyDocs.length > 0) {
                userDoc = pickBestUserDoc(verifiedLegacyDocs);
                uid = userDoc.id;
            }
        }
    }

    let userData;
    if (userDoc && userDoc.exists) {
        userData = userDoc.data();
        uid = userDoc.id;
        await usersRef.doc(uid).update({ lastActiveAt: new Date() });
    } else {
        const spPId = await generateUniqueSppId();
        userData = buildNewUserDocument({
            phoneNumber: e164Phone,
            spPId,
            isVerified: true,
        });

        if (uid) {
            await usersRef.doc(uid).set(userData);
        } else {
            const newDocRef = await usersRef.add(userData);
            uid = newDocRef.id;
        }
        console.log(`✅ Created Firestore user profile for ${e164Phone} (SPP: ${userData.spPId})`);
    }

    let customToken = null;
    if (uid) {
        try {
            customToken = await firebaseAuth.createCustomToken(uid);
        } catch (tokenErr) {
            console.warn('⚠️ Custom token creation skipped/failed:', tokenErr.message);
        }
    }

    const token = jwt.sign(
        { userId: uid, uid, phoneNumber: e164Phone },
        process.env.JWT_SECRET,
        { expiresIn: process.env.JWT_EXPIRES_IN || '7d' }
    );

    const safeUser = { uid, ...userData };
    delete safeUser.password;

    return { customToken, token, user: safeUser };
}

// @route   POST /api/auth/register
// @desc    Register a new user
// @access  Public
router.post('/register', registerLimiter, async (req, res) => {
    try {
        const { email, password, name, phoneNumber } = req.body;

        // Validate input
        if (!email || !password || !name) {
            return res.status(400).json({ error: 'Please provide email, password, and name' });
        }

        // Check if user exists
        const usersRef = db.collection('users');
        const existingUser = await usersRef.where('email', '==', email.toLowerCase()).get();

        if (!existingUser.empty) {
            return res.status(400).json({ error: 'User already exists with this email' });
        }

        // Hash password
        const salt = await bcrypt.genSalt(10);
        const hashedPassword = await bcrypt.hash(password, salt);

        // Generate SPP ID
        const spPId = await generateUniqueSppId();

        // Create user document
        const newUser = buildNewUserDocument({
            email: email.toLowerCase(),
            name,
            phoneNumber: phoneNumber || '',
            spPId,
            isVerified: false,
        });

        const docRef = await usersRef.add(newUser);
        await savePasswordHash(docRef.id, hashedPassword);

        // Generate token
        const token = jwt.sign(
            { userId: docRef.id },
            process.env.JWT_SECRET,
            { expiresIn: process.env.JWT_EXPIRES_IN || '7d' }
        );

        // Remove password from response
        delete newUser.password;

        console.log(`✅ New user registered: ${email}`);

        res.status(201).json({
            message: 'User registered successfully',
            token,
            user: { uid: docRef.id, ...newUser }
        });

    } catch (error) {
        console.error('Registration error:', error);
        res.status(500).json({ error: 'Server error during registration' });
    }
});

// @route   POST /api/auth/login
// @desc    Login user
// @access  Public
router.post('/login', loginLimiter, async (req, res) => {
    try {
        const { email, password } = req.body;

        // Validate input
        if (!email || !password) {
            return res.status(400).json({ error: 'Please provide email and password' });
        }

        // Find user
        const usersRef = db.collection('users');
        const snapshot = await usersRef.where('email', '==', email.toLowerCase()).get();

        if (snapshot.empty) {
            return res.status(401).json({ error: 'Invalid credentials' });
        }

        const userDoc = snapshot.docs[0];
        const userData = userDoc.data();

        // Check password from private credentials collection (migrates legacy hashes)
        const passwordHash = await getPasswordHash(userDoc.id, userData);
        if (!passwordHash) {
            return res.status(401).json({ error: 'Invalid credentials' });
        }
        const isMatch = await bcrypt.compare(password, passwordHash);
        if (!isMatch) {
            return res.status(401).json({ error: 'Invalid credentials' });
        }

        // Generate token
        const token = jwt.sign(
            { userId: userDoc.id },
            process.env.JWT_SECRET,
            { expiresIn: process.env.JWT_EXPIRES_IN || '7d' }
        );

        // Update last active
        await userDoc.ref.update({ lastActiveAt: new Date() });

        // Remove password from response
        delete userData.password;

        console.log(`✅ User logged in: ${email}`);

        res.json({
            message: 'Login successful',
            token,
            user: { uid: userDoc.id, ...userData }
        });

    } catch (error) {
        console.error('Login error:', error);
        res.status(500).json({ error: 'Server error during login' });
    }
});

// @route   GET /api/auth/profile
// @desc    Get current user profile
// @access  Private
router.get('/profile', auth, async (req, res) => {
    try {
        res.json({ user: req.user });
    } catch (error) {
        console.error('Profile error:', error);
        res.status(500).json({ error: 'Server error' });
    }
});

// @route   PUT /api/auth/profile
// @desc    Update current user profile
// @access  Private
router.put('/profile', auth, async (req, res) => {
    try {
        const filteredUpdates = buildProfileUpdates(req.body);

        await db.collection('users').doc(req.user.uid).set(filteredUpdates, { merge: true });

        const updatedDoc = await db.collection('users').doc(req.user.uid).get();
        const updatedUser = { uid: updatedDoc.id, ...updatedDoc.data() };
        delete updatedUser.password;

        console.log(`✅ Profile updated for: ${req.user.email || req.user.phoneNumber || req.user.uid}`);

        res.json({
            message: 'Profile updated successfully',
            user: updatedUser
        });

    } catch (error) {
        console.error('Profile update error:', error);
        res.status(500).json({ error: 'Server error during profile update' });
    }
});

// Delete user Firestore doc/subcollections and Firebase Auth account
async function deleteUserAccountData(uid, firestore = db, fbAuth = firebaseAuth) {
    if (!uid) throw new Error('User ID is required');
    const userRef = firestore.collection('users').doc(uid);

    if (typeof firestore.recursiveDelete === 'function') {
        await firestore.recursiveDelete(userRef);
    } else {
        await userRef.delete();
    }

    try {
        await fbAuth.deleteUser(uid);
    } catch (err) {
        if (err?.code !== 'auth/user-not-found') throw err;
    }
}

// @route   DELETE /api/auth/profile
// @desc    Permanently delete current user account and personal data (Play Store requirement)
// @access  Private
router.delete('/profile', auth, async (req, res) => {
    try {
        await deleteUserAccountData(req.user.uid);
        console.log(`🗑️ Account deleted for user: ${req.user.uid}`);
        res.json({ success: true, message: 'Account deleted permanently' });
    } catch (error) {
        console.error('Account deletion error:', error);
        res.status(500).json({ error: 'Failed to delete account' });
    }
});

// @route   POST /api/auth/otp/send
// @desc    Send OTP to mobile number via MSG91
// @access  Public
router.post('/otp/send', otpLimiter, async (req, res) => {
    try {
        const { phoneNumber } = req.body;
        if (!phoneNumber) {
            return res.status(400).json({ error: 'Please provide a valid phone number' });
        }
        if (!checkPerPhoneOtpLimit(phoneNumber)) {
            return res.status(429).json({ error: 'Too many OTP requests for this number. Please wait a few minutes.' });
        }

        const result = await msg91Service.sendOtp(phoneNumber);
        res.json({
            success: true,
            message: result.message,
            devMode: result.devMode || false,
        });
    } catch (error) {
        console.error('Send OTP error:', error.message);
        res.status(500).json({ error: error.message || 'Failed to send OTP' });
    }
});

// @route   POST /api/auth/otp/resend
// @desc    Resend OTP to mobile number via MSG91
// @access  Public
router.post('/otp/resend', otpLimiter, async (req, res) => {
    try {
        const { phoneNumber, retryType } = req.body;
        if (!phoneNumber) {
            return res.status(400).json({ error: 'Please provide a valid phone number' });
        }
        if (!checkPerPhoneOtpLimit(phoneNumber)) {
            return res.status(429).json({ error: 'Too many OTP resend requests for this number. Please wait a few minutes.' });
        }

        const result = await msg91Service.resendOtp(phoneNumber, retryType || 'text');
        res.json({
            success: true,
            message: result.message,
            devMode: result.devMode || false,
        });
    } catch (error) {
        console.error('Resend OTP error:', error.message);
        res.status(500).json({ error: error.message || 'Failed to resend OTP' });
    }
});

// @route   POST /api/auth/otp/verify
// @desc    Verify OTP and log in / register user
// @access  Public
router.post('/otp/verify', otpLimiter, async (req, res) => {
    try {
        const { phoneNumber, otp } = req.body;
        if (!phoneNumber || !otp) {
            return res.status(400).json({ error: 'Please provide phone number and OTP' });
        }

        // 1. Verify OTP with MSG91
        await msg91Service.verifyOtp(phoneNumber, otp);

        const e164Phone = formatPhoneE164(phoneNumber);
        const session = await findOrCreatePhoneSession(e164Phone);

        res.json({
            message: 'OTP verified successfully',
            ...session,
        });

    } catch (error) {
        console.error('Verify OTP error:', error.message);
        res.status(400).json({ error: error.message || 'OTP verification failed' });
    }
});

// @route   POST /api/auth/otp/verify-token
// @desc    Verify MSG91 Client SDK (sendotp_flutter_sdk) Access Token on server
// @access  Public
router.post('/otp/verify-token', otpLimiter, async (req, res) => {
    try {
        const { accessToken } = req.body;
        if (!accessToken) {
            return res.status(400).json({ error: 'Please provide access token' });
        }

        // 1. Verify access token with MSG91 server-side
        const { mobile } = await msg91Service.verifyAccessToken(accessToken);
        if (!mobile) {
            return res.status(400).json({ error: 'Could not verify access token' });
        }

        const e164Phone = formatPhoneE164(mobile);
        const session = await findOrCreatePhoneSession(e164Phone);

        res.json({
            message: 'Access token verified successfully',
            ...session,
        });

    } catch (error) {
        console.error('Verify access token error:', error.message);
        res.status(400).json({ error: error.message || 'Token verification failed' });
    }
});

router._helpers = {
    buildNewUserDocument,
    pickBestUserDoc,
    buildProfileUpdates,
    deleteUserAccountData,
};

module.exports = router;
