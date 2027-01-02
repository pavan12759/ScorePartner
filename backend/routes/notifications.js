const express = require('express');
const router = express.Router();
const { db, messaging } = require('../config/firebase');
const { auth } = require('../middleware/auth');
const { rateLimit, ipKeyGenerator } = require('express-rate-limit');

const FCM_MULTICAST_BATCH_SIZE = 500;
const MAX_MATCH_START_PLAYERS = 60;
const MAX_MATCH_START_TOKENS = 25000;

function chunkArray(items, size) {
    const chunks = [];
    for (let i = 0; i < items.length; i += size) {
        chunks.push(items.slice(i, i + size));
    }
    return chunks;
}

async function sendMulticastInChunks(tokens, { title, body, data }, messagingClient = messaging) {
    const uniqueTokens = Array.from(
        new Set(
            (Array.isArray(tokens) ? tokens : []).filter(
                (t) => typeof t === 'string' && t.trim().length > 0
            )
        )
    );
    if (uniqueTokens.length === 0) {
        return { successCount: 0, failureCount: 0, responses: [] };
    }

    const tokenChunks = chunkArray(uniqueTokens, FCM_MULTICAST_BATCH_SIZE);
    let successCount = 0;
    let failureCount = 0;
    const responses = [];

    for (const group of chunkArray(tokenChunks, 5)) {
        const results = await Promise.all(
            group.map((chunk) =>
                messagingClient.sendEachForMulticast(
                    buildMulticastPayload({ title, body, data, tokens: chunk })
                )
            )
        );
        for (const res of results) {
            successCount += res.successCount || 0;
            failureCount += res.failureCount || 0;
            if (Array.isArray(res.responses)) {
                responses.push(...res.responses);
            }
        }
    }

    return { successCount, failureCount, responses };
}

// Key rate limiter by authenticated user ID (with IPv6-safe IP fallback)
const notificationLimiter = rateLimit({
    windowMs: 60 * 1000,
    max: 15,
    keyGenerator: (req) => req.user?.uid || ipKeyGenerator(req.ip || ''),
    message: { error: 'Too many notification requests, please slow down' },
    standardHeaders: true,
    legacyHeaders: false,
});

function isMatchAuthorized(uid, matchData) {
    if (!uid || !matchData) return false;
    if (matchData.createdBy === uid || matchData.scorerId === uid) return true;
    if (Array.isArray(matchData.adminIds) && matchData.adminIds.includes(uid)) return true;
    if (Array.isArray(matchData.scorerIds) && matchData.scorerIds.includes(uid)) return true;
    if (Array.isArray(matchData.scorers) && matchData.scorers.includes(uid)) return true;
    return false;
}

const NOTIFICATION_CHANNEL_ID = 'scorepartner_alerts';
const NOTIFICATION_SOUND = 'scorepartner_notification';

function buildMulticastPayload({ title, body, data, tokens }) {
    return {
        notification: {
            title: String(title || 'New Notification').slice(0, 120),
            body: String(body || 'You have a new update').slice(0, 240),
        },
        data: data || {},
        android: {
            priority: 'high',
            notification: {
                channelId: NOTIFICATION_CHANNEL_ID,
                sound: NOTIFICATION_SOUND,
            },
        },
        tokens,
    };
}

// Verify caller has permission for the requested notification action
async function authorizeNotificationRequest(uid, data, firestore = db) {
    const type = data?.type;
    if (type === 'follow') {
        return data.followerId === uid;
    }
    if (type === 'achievement' || type === 'matchStart') {
        if (!data.matchId || typeof data.matchId !== 'string') return false;
        const matchDoc = await firestore.collection('matches').doc(data.matchId).get();
        return matchDoc.exists && isMatchAuthorized(uid, matchDoc.data());
    }
    return false;
}

/**
 * Send a push notification to specific FCM tokens
 * POST /api/notifications/send
 */
router.post('/send', auth, notificationLimiter, async (req, res) => {
    try {
        const { tokens, title, body, data } = req.body;

        if (!tokens || !Array.isArray(tokens) || tokens.length === 0) {
            return res.status(400).json({ error: 'FCM tokens are required' });
        }

        const authorized = await authorizeNotificationRequest(req.user.uid, data);
        if (!authorized) {
            return res.status(403).json({ error: 'Not authorized to send this notification' });
        }

        const uniqueTokens = Array.from(
            new Set(tokens.filter((t) => typeof t === 'string' && t.trim().length > 0))
        ).slice(0, 500);
        if (uniqueTokens.length === 0) {
            return res.status(400).json({ error: 'No valid FCM tokens provided' });
        }

        const response = await sendMulticastInChunks(uniqueTokens, {
            title,
            body,
            data,
        });

        console.log(`Successfully sent ${response.successCount} messages`);
        if (response.failureCount > 0) {
            console.log(`Failed to send ${response.failureCount} messages`);
        }

        res.status(200).json({
            success: true,
            successCount: response.successCount,
            failureCount: response.failureCount
        });
    } catch (error) {
        console.error('Error sending push notification:', error);
        res.status(500).json({ error: 'Failed to send notification' });
    }
});

/**
 * Trigger match start notifications for all followers of all players in a match
 * POST /api/notifications/match-start
 */
router.post('/match-start', auth, notificationLimiter, async (req, res) => {
    try {
        const { matchId, playerIds, team1Name, team2Name } = req.body;

        if (!matchId || !playerIds || !Array.isArray(playerIds)) {
            return res.status(400).json({ error: 'matchId and playerIds array are required' });
        }

        const matchDoc = await db.collection('matches').doc(matchId).get();
        if (!matchDoc.exists) {
            return res.status(404).json({ error: 'Match not found' });
        }
        if (!isMatchAuthorized(req.user.uid, matchDoc.data())) {
            return res.status(403).json({ error: 'Not authorized to send notifications for this match' });
        }

        const uniquePlayerIds = Array.from(
            new Set(
                playerIds
                    .filter((id) => typeof id === 'string' && id.trim().length > 0)
                    .map((id) => id.trim())
            )
        ).slice(0, MAX_MATCH_START_PLAYERS);

        // Fetch followers in parallel batches and deduplicate follower IDs globally across the match
        const followerIds = new Set();
        for (const playerBatch of chunkArray(uniquePlayerIds, 10)) {
            const snaps = await Promise.all(
                playerBatch.map((playerId) =>
                    db.collection('users').doc(playerId).collection('followers').get()
                )
            );
            for (const snap of snaps) {
                for (const doc of snap.docs) {
                    followerIds.add(doc.id);
                }
            }
        }

        // Fetch each unique follower's FCM tokens once in parallel batches
        const tokens = new Set();
        for (const followerBatch of chunkArray(Array.from(followerIds), 25)) {
            if (tokens.size >= MAX_MATCH_START_TOKENS) break;
            const tokenSnaps = await Promise.all(
                followerBatch.map((followerId) =>
                    db.collection('users').doc(followerId).collection('fcmTokens').get()
                )
            );
            for (const snap of tokenSnaps) {
                for (const doc of snap.docs) {
                    const token = doc.data()?.token;
                    if (typeof token === 'string' && token.trim().length > 0) {
                        tokens.add(token.trim());
                    }
                }
            }
        }

        const tokensArray = Array.from(tokens).slice(0, MAX_MATCH_START_TOKENS);

        if (tokensArray.length === 0) {
            return res.status(200).json({ message: 'No followers to notify or no FCM tokens found', successCount: 0 });
        }

        const response = await sendMulticastInChunks(tokensArray, {
            title: 'Match Started! 🏏',
            body: `A player you follow is playing now: ${team1Name || 'Team 1'} vs ${team2Name || 'Team 2'}`,
            data: {
                type: 'matchStart',
                matchId: matchId,
            },
        });

        console.log(`Match start notifications sent. Success: ${response.successCount}, Failed: ${response.failureCount}`);

        res.status(200).json({
            success: true,
            successCount: response.successCount,
            failureCount: response.failureCount
        });

    } catch (error) {
        console.error('Error in match-start notifications:', error);
        res.status(500).json({ error: 'Failed to process match-start notifications' });
    }
});

router._helpers = { authorizeNotificationRequest, isMatchAuthorized, sendMulticastInChunks };

module.exports = router;
