const express = require('express');
const rateLimit = require('express-rate-limit');
const { db } = require('../config/firebase');
const { FieldValue } = require('firebase-admin/firestore');
const { auth } = require('../middleware/auth');

const router = express.Router();

// Rate limiting for user lookups to prevent enumeration
const lookupLimiter = rateLimit({
    windowMs: 60 * 1000, // 1 minute
    max: 30, // 30 lookups per minute per IP
    message: { error: 'Too many search requests. Please try again after a minute.' },
    standardHeaders: true,
    legacyHeaders: false,
});

// Helper: Normalize Indian mobile numbers consistently
// Accepts 10 digits, or with +91, 91, 0, spaces, hyphens, parentheses
function normalizeIndianPhone(input) {
    if (!input) return null;
    let digits = input.toString().replace(/\D/g, '');
    if (digits.startsWith('0') && digits.length === 11) {
        digits = digits.substring(1);
    } else if (digits.startsWith('91') && digits.length === 12) {
        digits = digits.substring(2);
    } else if (digits.startsWith('091') && digits.length === 13) {
        digits = digits.substring(3);
    }
    if (digits.length !== 10) {
        return null;
    }
    return digits;
}

// Helper: Mask phone number to protect privacy (e.g. +91 ****** 1136)
function maskPhoneNumber(phone) {
    if (!phone) return '';
    const digits = phone.toString().replace(/\D/g, '');
    if (digits.length < 4) return '******';
    const last4 = digits.slice(-4);
    return `+91 ****** ${last4}`;
}

// Strip private credentials and sensitive PII before returning a user on public endpoints
function sanitizePublicUser(userDoc, { includeMaskedPhone = false } = {}) {
    const raw = typeof userDoc?.data === 'function' ? userDoc.data() : (userDoc || {});
    const uid = userDoc?.id || raw.uid || '';
    const {
        password,
        email,
        phoneNumber,
        fcmTokens,
        ...publicFields
    } = raw;

    const sanitized = { uid, ...publicFields };
    if (includeMaskedPhone && phoneNumber) {
        sanitized.phoneNumber = maskPhoneNumber(phoneNumber);
    }
    return sanitized;
}

// Helper: Build Firestore candidate formats for a 10-digit phone
function getPhoneCandidateFormats(tenDigits) {
    return [
        `+91${tenDigits}`,
        `91${tenDigits}`,
        tenDigits,
        `0${tenDigits}`,
    ];
}

// ============================================================
// IMPORTANT: Route ordering matters in Express!
// Specific routes (like /sppid/:sppId, /phone/:phoneNumber, /lookup)
// MUST come BEFORE generic parameter routes (like /:id) to prevent conflicts.
// ============================================================

// @route   GET /api/users/lookup
// @desc    Unified lookup by either SPP ID or mobile number
// @access  Public
router.get('/lookup', lookupLimiter, async (req, res) => {
    try {
        const query = (req.query.q || req.query.query || '').trim();
        if (!query) {
            return res.status(400).json({ error: 'Please enter an SPP ID or mobile number' });
        }

        const isSpp = query.toUpperCase().startsWith('SPP');
        if (isSpp) {
            const sppId = query.toUpperCase();
            console.log(`🔍 Unified lookup: searching by SPP ID ${sppId}`);
            const snapshot = await db.collection('users').where('spPId', '==', sppId).limit(1).get();
            if (snapshot.empty) {
                return res.status(404).json({ error: 'No registered player found' });
            }
            const userDoc = snapshot.docs[0];
            return res.json({
                user: sanitizePublicUser(userDoc, { includeMaskedPhone: true }),
                searchType: 'sppId',
            });
        }

        // Mobile number search
        const normalized = normalizeIndianPhone(query);
        if (!normalized) {
            return res.status(400).json({ error: 'Invalid search input. Enter a valid SPP ID or 10-digit mobile number' });
        }

        console.log(`🔍 Unified lookup: searching by normalized mobile ${normalized}`);
        const candidateFormats = getPhoneCandidateFormats(normalized);
        const snapshot = await db.collection('users')
            .where('phoneNumber', 'in', candidateFormats)
            .limit(5)
            .get();

        if (snapshot.empty) {
            return res.status(404).json({ error: 'No registered player found' });
        }

        // Only return registered, verified players (do not treat unverified phone as account proof)
        const verifiedDoc = snapshot.docs.find(doc => {
            const data = doc.data();
            return data.isVerified === true;
        }) || snapshot.docs[0];

        const userData = verifiedDoc.data();
        if (userData.isVerified === false) {
            return res.status(404).json({ error: 'No registered player found' });
        }

        const safeUser = sanitizePublicUser(verifiedDoc, { includeMaskedPhone: true });
        console.log(`✅ Found user by phone: ${safeUser.name} (SPP ID: ${safeUser.spPId})`);
        res.json({ user: safeUser, searchType: 'mobile' });
    } catch (error) {
        console.error('Unified lookup error:', error);
        res.status(500).json({ error: 'Server error' });
    }
});

// @route   GET /api/users/sppid/:sppId
// @desc    Get user by SPP ID
// @access  Public
router.get('/sppid/:sppId', lookupLimiter, async (req, res) => {
    try {
        const sppId = req.params.sppId.toUpperCase();
        console.log(`🔍 Looking up user by SPP ID: ${sppId}`);

        const snapshot = await db.collection('users').where('spPId', '==', sppId).limit(1).get();

        if (snapshot.empty) {
            console.log(`❌ No user found with SPP ID: ${sppId}`);
            return res.status(404).json({ error: 'No registered player found' });
        }

        const userDoc = snapshot.docs[0];
        const safeUser = sanitizePublicUser(userDoc, { includeMaskedPhone: true });

        console.log(`✅ Found user: ${safeUser.name} with SPP ID: ${sppId}`);
        res.json({ user: safeUser });
    } catch (error) {
        console.error('Get user by SPP ID error:', error);
        res.status(500).json({ error: 'Server error' });
    }
});

// @route   GET /api/users/phone/:phoneNumber
// @desc    Get user by verified mobile number
// @access  Public
router.get('/phone/:phoneNumber', lookupLimiter, async (req, res) => {
    try {
        const rawPhone = req.params.phoneNumber;
        const normalized = normalizeIndianPhone(rawPhone);

        if (!normalized) {
            return res.status(400).json({ error: 'Invalid mobile number format. Please provide a valid 10-digit Indian number' });
        }

        console.log(`🔍 Looking up user by phone: normalized ${normalized}`);
        const candidateFormats = getPhoneCandidateFormats(normalized);

        const snapshot = await db.collection('users')
            .where('phoneNumber', 'in', candidateFormats)
            .limit(5)
            .get();

        if (snapshot.empty) {
            console.log(`❌ No user found with phone: ${normalized}`);
            return res.status(404).json({ error: 'No registered player found' });
        }

        const verifiedDoc = snapshot.docs.find(doc => {
            const data = doc.data();
            return data.isVerified === true;
        }) || snapshot.docs[0];

        const userData = verifiedDoc.data();
        if (userData.isVerified === false) {
            return res.status(404).json({ error: 'No registered player found' });
        }

        const safeUser = sanitizePublicUser(verifiedDoc, { includeMaskedPhone: true });

        console.log(`✅ Found user: ${safeUser.name} with SPP ID: ${safeUser.spPId}`);
        res.json({ user: safeUser });
    } catch (error) {
        console.error('Get user by phone error:', error);
        res.status(500).json({ error: 'Server error' });
    }
});

// @route   GET /api/users/search/:query
// @desc    Search users by name
// @access  Public
router.get('/search/:query', async (req, res) => {
    try {
        const query = req.params.query.toLowerCase();

        // Firestore doesn't support LIKE queries, so we use range query on nameLowercase
        const snapshot = await db.collection('users')
            .orderBy('nameLowercase')
            .startAt(query)
            .endAt(query + '\uf8ff')
            .limit(20)
            .get();

        const users = snapshot.docs.map(doc => sanitizePublicUser(doc));

        res.json({ users });
    } catch (error) {
        console.error('Search users error:', error);
        res.status(500).json({ error: 'Server error' });
    }
});

// @route   POST /api/users/achievements
// @desc    Safely append achievements/highlights to a user profile via Admin SDK
// @access  Private
router.post('/achievements', auth, async (req, res) => {
    try {
        const targetUserId = req.body.targetUserId || req.user.uid;
        const matchId = req.body.matchId || null;
        const incoming = Array.isArray(req.body.achievements) ? req.body.achievements : [];

        if (!targetUserId || incoming.length === 0) {
            return res.status(400).json({ error: 'targetUserId and achievements are required' });
        }

        // Achievements must always be tied to a match the caller can manage.
        // This prevents clients from awarding arbitrary badges to themselves.
        if (!matchId) {
            return res.status(403).json({ error: 'matchId is required to award achievements' });
        }
        const matchDoc = await db.collection('matches').doc(matchId).get();
        if (!matchDoc.exists) {
            return res.status(404).json({ error: 'Match not found' });
        }
        const m = matchDoc.data() || {};
        const uid = req.user.uid;
        const allowed =
            m.createdBy === uid ||
            m.scorerId === uid ||
            (Array.isArray(m.adminIds) && m.adminIds.includes(uid)) ||
            (Array.isArray(m.scorerIds) && m.scorerIds.includes(uid)) ||
            (Array.isArray(m.scorers) && m.scorers.includes(uid));
        if (!allowed) {
            return res.status(403).json({ error: 'Not authorized for this match' });
        }

        const userRef = db.collection('users').doc(targetUserId);
        const userDoc = await userRef.get();
        if (!userDoc.exists) {
            return res.status(404).json({ error: 'User not found' });
        }

        const sanitized = incoming
            .slice(0, 20)
            .filter((a) => a && typeof a === 'object' && a.id && a.title)
            .map((a) => ({
                ...a,
                earnedAt: a.earnedAt || new Date().toISOString(),
            }));

        if (sanitized.length === 0) {
            return res.status(400).json({ error: 'No valid achievement objects provided' });
        }

        await userRef.update({
            achievements: FieldValue.arrayUnion(...sanitized),
            lastActiveAt: new Date(),
        });

        res.json({ message: 'Achievements updated', addedCount: sanitized.length });
    } catch (error) {
        console.error('Add achievements error:', error);
        res.status(500).json({ error: 'Server error' });
    }
});

// @route   GET /api/users/:id/stats
// @desc    Get user player stats
// @access  Public
router.get('/:id/stats', async (req, res) => {
    try {
        const userDoc = await db.collection('users').doc(req.params.id).get();

        if (!userDoc.exists) {
            return res.status(404).json({ error: 'User not found' });
        }

        const userData = userDoc.data();

        res.json({
            name: userData.name,
            tennisBallStats: userData.tennisBallStats,
            leatherBallStats: userData.leatherBallStats
        });
    } catch (error) {
        console.error('Get stats error:', error);
        res.status(500).json({ error: 'Server error' });
    }
});

// @route   GET /api/users/:id
// @desc    Get user by ID
// @access  Public
router.get('/:id', async (req, res) => {
    try {
        const userDoc = await db.collection('users').doc(req.params.id).get();

        if (!userDoc.exists) {
            return res.status(404).json({ error: 'User not found' });
        }

        res.json({ user: sanitizePublicUser(userDoc) });
    } catch (error) {
        console.error('Get user error:', error);
        res.status(500).json({ error: 'Server error' });
    }
});

// @route   PUT /api/users/:id/stats
// @desc    Direct client stat overwrites disabled; stats come from verified match scoring
// @access  Private
router.put('/:id/stats', auth, async (req, res) => {
    return res.status(403).json({
        error: 'Direct stat edits are disabled; stats update automatically from verified matches',
    });
});

router._helpers = { sanitizePublicUser, normalizeIndianPhone, maskPhoneNumber };

module.exports = router;
