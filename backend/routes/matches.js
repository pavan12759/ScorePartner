const express = require('express');
const NodeCache = require('node-cache');
const { db } = require('../config/firebase');
const { auth, optionalAuth } = require('../middleware/auth');
const { body, validationResult } = require('express-validator');

const matchReadCache = new NodeCache({ stdTTL: 10, checkperiod: 15, maxKeys: 300 });
const matchInFlightLoads = new Map();
let cacheGeneration = 0;

async function loadWithMatchCache(cacheKey, ttlSeconds, loader) {
    const cached = matchReadCache.get(cacheKey);
    if (cached !== undefined) {
        return cached;
    }

    const existing = matchInFlightLoads.get(cacheKey);
    if (existing) {
        return existing;
    }

    const startGen = cacheGeneration;
    const promise = Promise.resolve()
        .then(loader)
        .then((value) => {
            if (cacheGeneration === startGen && value !== null && value !== undefined) {
                matchReadCache.set(cacheKey, value, ttlSeconds);
            }
            return value;
        })
        .finally(() => {
            if (matchInFlightLoads.get(cacheKey) === promise) {
                matchInFlightLoads.delete(cacheKey);
            }
        });

    matchInFlightLoads.set(cacheKey, promise);
    return promise;
}

function serializeFirestoreValue(value) {
    if (value === null || value === undefined) return value;
    if (value instanceof Date) return value.toISOString();
    if (typeof value === 'object') {
        if (typeof value.toDate === 'function') {
            return value.toDate().toISOString();
        }
        const sec =
            typeof value._seconds === 'number'
                ? value._seconds
                : typeof value.seconds === 'number'
                    ? value.seconds
                    : null;
        const nano =
            typeof value._nanoseconds === 'number'
                ? value._nanoseconds
                : typeof value.nanoseconds === 'number'
                    ? value.nanoseconds
                    : null;
        if (sec !== null && nano !== null && Object.keys(value).length <= 2) {
            return new Date(sec * 1000 + Math.round(nano / 1e6)).toISOString();
        }
        if (Array.isArray(value)) {
            return value.map(serializeFirestoreValue);
        }
        const out = {};
        for (const [k, v] of Object.entries(value)) {
            if (v !== undefined) {
                out[k] = serializeFirestoreValue(v);
            }
        }
        return out;
    }
    return value;
}

function serializeMatchDoc(doc) {
    return serializeFirestoreValue({ id: doc.id, ...(doc.data() || {}) });
}

function sortMatchesByUpdatedAtDesc(matches) {
    return matches.sort((a, b) => {
        const ta = Date.parse(a?.updatedAt || a?.createdAt || '') || 0;
        const tb = Date.parse(b?.updatedAt || b?.createdAt || '') || 0;
        return tb - ta;
    });
}

function invalidateMatchCaches(matchId) {
    cacheGeneration += 1;
    matchReadCache.del(['live_matches', 'past_matches']);
    matchInFlightLoads.delete('live_matches');
    matchInFlightLoads.delete('past_matches');
    if (matchId) {
        const matchKey = `match_${matchId}`;
        matchReadCache.del(matchKey);
        matchInFlightLoads.delete(matchKey);
    }
}

function flushLeaderboardCacheSafe() {
    try {
        const lb = require('./leaderboard');
        lb._helpers?.leaderboardCache?.flushAll();
    } catch (_) {}
}

const {
    extractMatchPlayerStats,
    resolveEffectiveMomName,
    applyMatchStats,
    rollbackMatchStats,
    recalculateStatsForUser,
} = require('../services/match-stats-service');

const router = express.Router();

const validate = (req, res, next) => {
  const errors = validationResult(req);
  if (!errors.isEmpty()) return res.status(400).json({ errors: errors.array() });
  next();
};

function listIncludes(list, value) {
    return Array.isArray(list) && list.includes(value);
}

function canManageMatch(userId, matchData) {
    return matchData.createdBy === userId || listIncludes(matchData.adminIds, userId);
}

function canScoreMatch(userId, matchData) {
    return canManageMatch(userId, matchData) ||
        matchData.scorerId === userId ||
        listIncludes(matchData.scorerIds, userId) ||
        listIncludes(matchData.scorers, userId);
}

async function canDeleteOrRollbackMatch(userId, matchData) {
    if (canScoreMatch(userId, matchData)) return true;
    if (matchData.tournamentId) {
        const tDoc = await db.collection('tournaments').doc(matchData.tournamentId).get();
        if (tDoc.exists) {
            const t = tDoc.data() || {};
            if (t.organizerId === userId || listIncludes(t.adminIds, userId)) {
                return true;
            }
        }
    }
    return false;
}

// @route   GET /api/matches
// @desc    Get all matches (with filters)
// @access  Public
router.get('/', async (req, res) => {
    try {
        const { status, ballType, limit = 20 } = req.query;

        let query = db.collection('matches').orderBy('matchDate', 'desc');

        if (status) {
            query = db.collection('matches').where('status', '==', status).orderBy('matchDate', 'desc');
        }

        const parsedLimit = parseInt(limit, 10);
        const safeLimit = Number.isFinite(parsedLimit) ? Math.min(Math.max(parsedLimit, 1), 100) : 20;
        const snapshot = await query.limit(safeLimit).get();

        let matches = snapshot.docs.map(doc => ({ id: doc.id, ...doc.data() }));

        if (ballType) {
            matches = matches.filter(m => m.ballType === ballType);
        }

        res.json({ matches });
    } catch (error) {
        console.error('Get matches error:', error);
        res.status(500).json({ error: 'Server error' });
    }
});

// @route   GET /api/matches/live
// @desc    Get live matches (cached briefly so 1,000+ fans do not hammer Firestore)
// @access  Public
router.get('/live', async (req, res) => {
    try {
        const matches = await loadWithMatchCache('live_matches', 8, async () => {
            const snapshot = await db.collection('matches')
                .where('status', '==', 'live')
                .limit(50)
                .get();

            return sortMatchesByUpdatedAtDesc(
                snapshot.docs.map(serializeMatchDoc)
            ).slice(0, 20);
        });

        res.json({ matches });
    } catch (error) {
        console.error('Get live matches error:', error);
        res.status(500).json({ error: 'Server error' });
    }
});

// @route   GET /api/matches/past
// @desc    Get recent completed matches (cached briefly for Home feed)
// @access  Public
router.get('/past', async (req, res) => {
    try {
        const matches = await loadWithMatchCache('past_matches', 15, async () => {
            let snapshot;
            try {
                snapshot = await db.collection('matches')
                    .where('status', '==', 'completed')
                    .orderBy('updatedAt', 'desc')
                    .limit(20)
                    .get();
            } catch (_) {
                snapshot = await db.collection('matches')
                    .where('status', '==', 'completed')
                    .limit(60)
                    .get();
            }

            return sortMatchesByUpdatedAtDesc(
                snapshot.docs.map(serializeMatchDoc)
            ).slice(0, 20);
        });

        res.json({ matches });
    } catch (error) {
        console.error('Get past matches error:', error);
        res.status(500).json({ error: 'Server error' });
    }
});

// @route   GET /api/matches/upcoming
// @desc    Get upcoming matches
// @access  Public
router.get('/upcoming', async (req, res) => {
    try {
        const snapshot = await db.collection('matches')
            .where('status', '==', 'upcoming')
            .orderBy('matchDate', 'asc')
            .limit(20)
            .get();

        const matches = snapshot.docs.map(doc => ({ id: doc.id, ...doc.data() }));
        res.json({ matches });
    } catch (error) {
        console.error('Get upcoming matches error:', error);
        res.status(500).json({ error: 'Server error' });
    }
});

// @route   GET /api/matches/user/:userId
// @desc    Get matches for a user
// @access  Public
router.get('/user/:userId', async (req, res) => {
    try {
        const snapshot = await db.collection('matches')
            .where('createdBy', '==', req.params.userId)
            .orderBy('matchDate', 'desc')
            .limit(50)
            .get();

        const matches = snapshot.docs.map(doc => ({ id: doc.id, ...doc.data() }));
        res.json({ matches });
    } catch (error) {
        console.error('Get user matches error:', error);
        res.status(500).json({ error: 'Server error' });
    }
});

// @route   POST /api/matches/recalculate-my-stats
// @desc    Recalculate authenticated user's career stats from completed matches
// @access  Private
router.post('/recalculate-my-stats', auth, async (req, res) => {
    try {
        const processedMatches = await recalculateStatsForUser(req.user.uid);
        res.json({ message: 'Stats recalculated successfully', processedMatches });
    } catch (error) {
        console.error('Recalculate stats error:', error);
        res.status(500).json({ error: error.message || 'Server error' });
    }
});

// @route   GET /api/matches/:id/viewers
// @desc    Get live in-memory viewer counts for a match (0 Firestore reads)
// @access  Public
router.get('/:id/viewers', (req, res) => {
    const getter = req.app.get('getMatchViewerStats');
    if (typeof getter === 'function') {
        return res.json(getter(req.params.id));
    }
    return res.json({ liveViewers: 0, totalViews: 0, peakViewers: 0 });
});

// @route   GET /api/matches/:id
// @desc    Get match by ID (short cache to protect Firestore under heavy fan load)
// @access  Public
router.get('/:id', async (req, res) => {
    try {
        const cacheKey = `match_${req.params.id}`;
        const match = await loadWithMatchCache(cacheKey, 8, async () => {
            const matchDoc = await db.collection('matches').doc(req.params.id).get();
            if (!matchDoc.exists) {
                return null;
            }
            return serializeMatchDoc(matchDoc);
        });

        if (!match) {
            return res.status(404).json({ error: 'Match not found' });
        }

        res.json({ match });
    } catch (error) {
        console.error('Get match error:', error);
        res.status(500).json({ error: 'Server error' });
    }
});

// @route   POST /api/matches
// @desc    Create a new match
// @access  Private
router.post('/', auth, async (req, res) => {
    try {
        const requestAdminIds = Array.isArray(req.body.adminIds) ? req.body.adminIds : [];
        const requestScorerIds = Array.isArray(req.body.scorerIds) ? req.body.scorerIds : [];
        const requestScorers = Array.isArray(req.body.scorers) ? req.body.scorers : [];
        const matchData = {
            ...req.body,
            createdBy: req.user.uid,
            adminIds: Array.from(new Set([...requestAdminIds, req.user.uid])),
            scorerIds: requestScorerIds,
            scorers: Array.from(new Set([...requestScorers, req.user.uid])),
            createdAt: new Date(),
            updatedAt: new Date()
        };

        const docRef = await db.collection('matches').add(matchData);
        invalidateMatchCaches(docRef.id);

        console.log(`✅ Match created: ${matchData.team1Name} vs ${matchData.team2Name}`);

        res.status(201).json({
            message: 'Match created successfully',
            match: { id: docRef.id, ...matchData }
        });
    } catch (error) {
        console.error('Create match error:', error);
        res.status(500).json({ error: 'Server error' });
    }
});

// @route   PUT /api/matches/:id
// @desc    Update match
// @access  Private
router.put('/:id', auth, async (req, res) => {
    try {
        const matchRef = db.collection('matches').doc(req.params.id);
        const matchDoc = await matchRef.get();

        if (!matchDoc.exists) {
            return res.status(404).json({ error: 'Match not found' });
        }

        if (!canScoreMatch(req.user.uid, matchDoc.data())) {
            return res.status(403).json({ error: 'Not authorized' });
        }

        // Scorers can update match state but CANNOT modify ownership/admin fields
        const protectedFields = ['createdBy', 'adminIds', 'scorerIds'];
        const updates = { ...req.body, updatedAt: new Date() };
        protectedFields.forEach(field => {
            delete updates[field];
        });

        await matchRef.update(updates);
        invalidateMatchCaches(req.params.id);

        const updatedDoc = await matchRef.get();
        const match = serializeMatchDoc(updatedDoc);
        matchReadCache.set(`match_${req.params.id}`, match, 8);

        // Emit real-time update
        const io = req.app.get('io');
        io.to(`match-${req.params.id}`).emit('match-update', match);

        res.json({ message: 'Match updated', match });
    } catch (error) {
        console.error('Update match error:', error);
        res.status(500).json({ error: 'Server error' });
    }
});

// @route   POST /api/matches/:id/ball
// @desc    Add ball event (live scoring)
// @access  Private
const ballValidation = [
  body('runs').isInt({ min: 0, max: 7 }),
  body('extras').optional().isIn(['wide', 'no-ball', 'bye', 'leg-bye']),
  body('wicket.type').optional().isIn(['bowled', 'caught', 'lbw', 'run-out', 'stumped', 'hit-wicket']),
  body('wicket.playerId').optional().isString(),
  body('wicket.fielderId').optional().isString(),
  body('overNumber').isInt({ min: 0 }),
  body('ballNumber').isInt({ min: 1, max: 6 }),
  body('battingTeam').isIn(['team1', 'team2']),
  body('bowlerId').isString(),
  body('batsmanId').isString(),
  body('commentary').optional().isString(),
];

router.post('/:id/ball', auth, ballValidation, validate, async (req, res) => {
  try {
    const matchRef = db.collection('matches').doc(req.params.id);
    const ballEvent = { ...req.body, timestamp: new Date() };

    await db.runTransaction(async (t) => {
      const matchDoc = await t.get(matchRef);
      if (!matchDoc.exists) throw new Error('Match not found');

      const matchData = matchDoc.data();
      if (!canScoreMatch(req.user.uid, matchData)) throw new Error('Not authorized');

      const ballEvents = matchData.ballEvents || [];
      ballEvents.push(ballEvent);

      t.update(matchRef, {
        ballEvents,
        currentOver: ballEvent.overNumber,
        currentBall: ballEvent.ballNumber,
        updatedAt: new Date()
      });
    });

    invalidateMatchCaches(req.params.id);
    const updatedDoc = await matchRef.get();
    const match = serializeMatchDoc(updatedDoc);
    matchReadCache.set(`match_${req.params.id}`, match, 8);

    const io = req.app.get('io');
    io.to(`match-${req.params.id}`).emit('ball-event', { match, ballEvent });

    console.log(`🏏 Ball event: ${match.team1Name} vs ${match.team2Name}`);

    res.json({ message: 'Ball event added', match, ballEvent });
  } catch (error) {
    if (error.message === 'Match not found') {
      return res.status(404).json({ error: error.message });
    }
    if (error.message === 'Not authorized') {
      return res.status(403).json({ error: error.message });
    }
    console.error('Add ball event error:', error);
    res.status(500).json({ error: 'Failed to add ball event' });
  }
});

// @route   PUT /api/matches/:id/complete
// @desc    Complete a match and update player career stats/badges/stars
// @access  Private
router.put('/:id/complete', auth, async (req, res) => {
    try {
        const {
            winnerId,
            winnerName,
            margin,
            resultText,
            manOfMatch,
            manOfTheMatch,
            recalculate,
        } = req.body;

        const matchRef = db.collection('matches').doc(req.params.id);
        const matchDoc = await matchRef.get();

        if (!matchDoc.exists) {
            return res.status(404).json({ error: 'Match not found' });
        }

        const matchData = matchDoc.data();
        if (!(await canDeleteOrRollbackMatch(req.user.uid, matchData))) {
            return res.status(403).json({ error: 'Not authorized' });
        }

        const resolvedWinner = winnerName || matchData.result?.winner || matchData.winnerTeam || '';
        const resolvedMargin = margin || resultText || matchData.result?.margin || matchData.winningMargin || '';
        const resolvedMom = manOfMatch || manOfTheMatch || matchData.result?.manOfMatch || matchData.result?.manOfTheMatch || '';
        const resolvedWinnerId = winnerId !== undefined ? winnerId : (matchData.winnerTeamId ?? null);

        // Preserve full scores/ballByBall already saved by client scoring when status is already completed.
        if (matchData.status !== 'completed' || !matchData.result) {
            await matchRef.update({
                status: 'completed',
                playState: 'completed',
                result: {
                    winner: resolvedWinner,
                    margin: resolvedMargin,
                    manOfMatch: resolvedMom,
                },
                winnerTeam: resolvedWinner,
                winnerTeamId: resolvedWinnerId,
                winningMargin: resolvedMargin,
                winningMarginField: resolvedMargin,
                updatedAt: new Date(),
            });
        }

        const latestDoc = await matchRef.get();
        let latestData = latestDoc.data();

        const effectiveMom = resolveEffectiveMomName(
            { ...latestData, id: req.params.id },
            resolvedMom
        );
        if (
            effectiveMom &&
            effectiveMom !== (latestData.result?.manOfMatch || '') &&
            (Boolean(recalculate) || !latestData.result?.manOfMatch)
        ) {
            await matchRef.update({
                'result.manOfMatch': effectiveMom,
                updatedAt: new Date(),
            });
            latestData = {
                ...latestData,
                result: { ...(latestData.result || {}), manOfMatch: effectiveMom },
            };
        }

        // Update player stats atomically via Admin SDK (bypasses client Firestore lock on stats fields).
        const updatedPlayerIds = await applyMatchStats(
            { ...latestData, id: req.params.id },
            { recalculate: Boolean(recalculate) }
        );

        invalidateMatchCaches(req.params.id);
        flushLeaderboardCacheSafe();
        const updatedDoc = await matchRef.get();
        const match = serializeMatchDoc(updatedDoc);
        matchReadCache.set(`match_${req.params.id}`, match, 15);

        const io = req.app.get('io');
        if (io) {
            io.to(`match-${req.params.id}`).emit('match-completed', match);
        }

        console.log(`🏆 Match completed: ${resolvedWinner || req.params.id} (updated ${updatedPlayerIds.length} players)`);

        res.json({ message: 'Match completed', match, updatedPlayerIds });
    } catch (error) {
        console.error('Complete match error:', error);
        res.status(500).json({ error: 'Server error' });
    }
});

// @route   POST /api/matches/:id/rollback-stats
// @desc    Roll back processed player stats for a match (e.g. undo after completion)
// @access  Private
router.post('/:id/rollback-stats', auth, async (req, res) => {
    try {
        const matchRef = db.collection('matches').doc(req.params.id);
        const matchDoc = await matchRef.get();

        if (!matchDoc.exists) {
            return res.status(404).json({ error: 'Match not found' });
        }

        const matchData = matchDoc.data();
        if (!(await canDeleteOrRollbackMatch(req.user.uid, matchData))) {
            return res.status(403).json({ error: 'Not authorized' });
        }

        const rolledBackPlayerIds = await rollbackMatchStats(req.params.id, matchData);
        invalidateMatchCaches(req.params.id);
        flushLeaderboardCacheSafe();
        res.json({ message: 'Match stats rolled back', rolledBackPlayerIds });
    } catch (error) {
        console.error('Rollback stats error:', error);
        res.status(500).json({ error: 'Server error' });
    }
});

function upsertUmpireReviewList(existingReviews, review) {
    const list = Array.isArray(existingReviews) ? [...existingReviews] : [];
    const idx = list.findIndex(
        (r) =>
            r &&
            ((r.id && r.id === review.id) ||
                (r.umpireId === review.umpireId && r.reviewerId === review.reviewerId)),
    );
    if (idx !== -1) {
        list[idx] = review;
    } else {
        list.unshift(review);
    }
    return list;
}

router.extractMatchPlayerStats = extractMatchPlayerStats;
router.upsertUmpireReviewList = upsertUmpireReviewList;

// @route   POST /api/matches/:id/umpire-review
// @desc    Submit or update a player's 1-5 star review for a match umpire
// @access  Private
router.post(
    '/:id/umpire-review',
    auth,
    [
        body('umpireId').isString().trim().notEmpty(),
        body('rating').isInt({ min: 1, max: 5 }),
        body('comment').optional().isString().trim().isLength({ max: 300 }),
    ],
    validate,
    async (req, res) => {
        try {
            const matchRef = db.collection('matches').doc(req.params.id);
            const matchDoc = await matchRef.get();
            if (!matchDoc.exists) {
                return res.status(404).json({ error: 'Match not found' });
            }

            const matchData = matchDoc.data() || {};
            const umpires = Array.isArray(matchData.umpires) ? matchData.umpires : [];
            const umpireId = String(req.body.umpireId).trim();
            const matchedUmpire = umpires.find(
                (u) => u && (u.userId === umpireId || u.spPId === umpireId),
            );
            if (!matchedUmpire) {
                return res.status(404).json({ error: 'Umpire not assigned to this match' });
            }

            const targetUmpireId = matchedUmpire.userId || umpireId;
            if (targetUmpireId === req.user.uid) {
                return res.status(400).json({ error: 'Umpires cannot review themselves' });
            }

            let reviewerName = req.user.name || '';
            try {
                const userDoc = await db.collection('users').doc(req.user.uid).get();
                if (userDoc.exists && userDoc.data()?.name) {
                    reviewerName = userDoc.data().name;
                }
            } catch (_) {}

            const reviewId = `${targetUmpireId}__${req.user.uid}`;
            const review = {
                id: reviewId,
                umpireId: targetUmpireId,
                reviewerId: req.user.uid,
                reviewerName: reviewerName || 'Player',
                rating: Number(req.body.rating),
                comment: String(req.body.comment || '').trim(),
                createdAt: new Date().toISOString(),
            };

            const updatedReviews = upsertUmpireReviewList(matchData.umpireReviews, review);
            const batch = db.batch();
            batch.update(matchRef, {
                umpireReviews: updatedReviews,
                updatedAt: new Date(),
            });
            batch.set(
                matchRef.collection('umpireReviews').doc(reviewId),
                review,
            );
            await batch.commit();
            invalidateMatchCaches(req.params.id);

            res.json({
                message: 'Umpire review saved',
                review,
                umpireReviews: updatedReviews,
            });
        } catch (error) {
            console.error('Umpire review error:', error);
            res.status(500).json({ error: 'Failed to save umpire review' });
        }
    },
);

// @route   DELETE /api/matches/:id
// @desc    Delete match
// @access  Private
router.delete('/:id', auth, async (req, res) => {
    try {
        const matchRef = db.collection('matches').doc(req.params.id);
        const matchDoc = await matchRef.get();

        if (!matchDoc.exists) {
            return res.status(404).json({ error: 'Match not found' });
        }

        const matchData = matchDoc.data();
        if (!(await canDeleteOrRollbackMatch(req.user.uid, matchData))) {
            return res.status(403).json({ error: 'Not authorized' });
        }

        if (['completed', 'past', 'finished'].includes(String(matchData.status || '').toLowerCase())) {
            await rollbackMatchStats(req.params.id, matchData);
        }

        await matchRef.delete();
        invalidateMatchCaches(req.params.id);

        // Clean up viewers subcollection via Admin SDK (best-effort) so viewer security rules never block deletion.
        try {
            while (true) {
                const viewersSnap = await matchRef.collection('viewers').limit(400).get();
                if (viewersSnap.empty) break;
                const batch = db.batch();
                viewersSnap.docs.forEach((doc) => batch.delete(doc.ref));
                await batch.commit();
            invalidateMatchCaches(req.params.id);
            }
        } catch (cleanupErr) {
            console.warn('Match viewers subcollection cleanup warning:', cleanupErr.message);
        }

        res.json({ message: 'Match deleted', deleted: true });
    } catch (error) {
        console.error('Delete match error:', error);
        res.status(500).json({ error: 'Server error' });
    }
});

router._helpers = {
    serializeFirestoreValue,
    invalidateMatchCaches,
    loadWithMatchCache,
    matchReadCache,
};

module.exports = router;
