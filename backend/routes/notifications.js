const express = require('express');
const router = express.Router();
const { db, messaging } = require('../config/firebase');
const { auth } = require('../middleware/auth');
const { rateLimit, ipKeyGenerator } = require('express-rate-limit');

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
        ).slice(0, 200);
        if (uniqueTokens.length === 0) {
            return res.status(400).json({ error: 'No valid FCM tokens provided' });
        }

        const payload = buildMulticastPayload({
            title,
            body,
            data,
            tokens: uniqueTokens,
        });

        const response = await messaging.sendEachForMulticast(payload);

        console.log(`Successfully sent ${response.successCount} messages`);
        if (response.failureCount > 0) {
            console.log(`Failed to send ${response.failureCount} messages`);
            response.responses.forEach((resp, idx) => {
                if (!resp.success) {
                    console.error(`Token [${uniqueTokens[idx]}] failed:`, resp.error);
                }
            });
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

        const tokens = new Set(); // Use Set to avoid duplicate notifications to same device

        // For each player, find their followers
        for (const playerId of playerIds) {
            // 1. Get follower IDs for this player
            const followersSnapshot = await db.collection('users').doc(playerId).collection('followers').get();
            const followerIds = followersSnapshot.docs.map(doc => doc.id);

            // 2. For each follower, get their FCM tokens
            for (const followerId of followerIds) {
                const tokenSnapshot = await db.collection('users').doc(followerId).collection('fcmTokens').get();
                tokenSnapshot.docs.forEach(doc => {
                    if (doc.data().token) {
                        tokens.add(doc.data().token);
                    }
                });
            }
        }

        // Convert Set to Array
        const tokensArray = Array.from(tokens);

        if (tokensArray.length === 0) {
            return res.status(200).json({ message: 'No followers to notify or no FCM tokens found', successCount: 0 });
        }

        // Send the push notification
        const payload = buildMulticastPayload({
            title: 'Match Started! 🏏',
            body: `A player you follow is playing now: ${team1Name} vs ${team2Name}`,
            data: {
                type: 'matchStart',
                matchId: matchId,
            },
            tokens: tokensArray,
        });

        const response = await messaging.sendEachForMulticast(payload);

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

router._helpers = { authorizeNotificationRequest, isMatchAuthorized };

module.exports = router;
