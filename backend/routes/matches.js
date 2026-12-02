const express = require('express');
const { db } = require('../config/firebase');
const { auth, optionalAuth } = require('../middleware/auth');
const { body, validationResult } = require('express-validator');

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
        listIncludes(matchData.scorerIds, userId) ||
        listIncludes(matchData.scorers, userId);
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

        const snapshot = await query.limit(parseInt(limit)).get();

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
// @desc    Get live matches
// @access  Public
router.get('/live', async (req, res) => {
    try {
        const snapshot = await db.collection('matches')
            .where('status', '==', 'live')
            .get();

        const matches = snapshot.docs.map(doc => ({ id: doc.id, ...doc.data() }));
        res.json({ matches });
    } catch (error) {
        console.error('Get live matches error:', error);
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
            .get();

        const matches = snapshot.docs.map(doc => ({ id: doc.id, ...doc.data() }));
        res.json({ matches });
    } catch (error) {
        console.error('Get user matches error:', error);
        res.status(500).json({ error: 'Server error' });
    }
});

// @route   GET /api/matches/:id
// @desc    Get match by ID
// @access  Public
router.get('/:id', async (req, res) => {
    try {
        const matchDoc = await db.collection('matches').doc(req.params.id).get();

        if (!matchDoc.exists) {
            return res.status(404).json({ error: 'Match not found' });
        }

        res.json({ match: { id: matchDoc.id, ...matchDoc.data() } });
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

        const updatedDoc = await matchRef.get();
        const match = { id: updatedDoc.id, ...updatedDoc.data() };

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

    const updatedDoc = await matchRef.get();
    const match = { id: updatedDoc.id, ...updatedDoc.data() };

    const io = req.app.get('io');
    io.to(`match-${req.params.id}`).emit('ball-event', { match, ballEvent });

    console.log(`🏏 Ball event: ${matchData.team1Name} vs ${matchData.team2Name}`);

    res.json({ message: 'Ball event added', match, ballEvent });
  } catch (error) {
    console.error('Add ball event error:', error);
    res.status(500).json({ error: error.message });
  }
});

// @route   PUT /api/matches/:id/complete
// @desc    Complete a match
// @access  Private
router.put('/:id/complete', auth, async (req, res) => {
    try {
        const { winnerId, winnerName, resultText, manOfTheMatch } = req.body;

        const matchRef = db.collection('matches').doc(req.params.id);
        const matchDoc = await matchRef.get();

        if (!matchDoc.exists) {
            return res.status(404).json({ error: 'Match not found' });
        }

        const matchData = matchDoc.data();
        if (!canScoreMatch(req.user.uid, matchData)) {
            return res.status(403).json({ error: 'Not authorized' });
        }

        await matchRef.update({
            status: 'completed',
            result: { winnerId, winnerName, resultText, manOfTheMatch },
            updatedAt: new Date()
        });

        // Update player stats
        try {
            await updatePlayerStats({ ...matchData, id: req.params.id, result: { winnerId, winnerName, resultText, manOfTheMatch } });
        } catch (statsError) {
            console.error('Error updating player stats:', statsError);
            // Continue even if stats update fails, as the match is already marked completed
        }

        const updatedDoc = await matchRef.get();
        const match = { id: updatedDoc.id, ...updatedDoc.data() };

        // Emit real-time update
        const io = req.app.get('io');
        io.to(`match-${req.params.id}`).emit('match-completed', match);

        console.log(`🏆 Match completed: ${winnerName} won!`);

        res.json({ message: 'Match completed', match });
    } catch (error) {
        console.error('Complete match error:', error);
        res.status(500).json({ error: 'Server error' });
    }
});

/**
 * Extract per-player stats from a match, aggregating across all innings for Test matches.
 */
function extractMatchPlayerStats(match) {
    const playersToUpdate = new Map();
    const momName = match.result?.manOfTheMatch || match.result?.manOfMatch || '';

    const ensurePlayer = (playerId, playerName) => {
        if (!playersToUpdate.has(playerId)) {
            playersToUpdate.set(playerId, {
                batting: { runs: 0, balls: 0, bestInningsScore: 0 },
                bowling: { wickets: 0, runs: 0, balls: 0, bestWickets: 0, bestRuns: 0 },
                isMOM: Boolean(momName && momName === playerName)
            });
        }
        return playersToUpdate.get(playerId);
    };

    const allBatters = [];
    const allBowlers = [];

    if (match.matchFormat === 'Test' && Array.isArray(match.testInnings) && match.testInnings.length > 0) {
        match.testInnings.forEach(inn => {
            allBatters.push(...(inn?.score?.batters || []));
            allBowlers.push(...(inn?.bowlers || []));
        });
    } else if (match.matchFormat === 'Test') {
        allBatters.push(
            ...(match.team1FirstInningsScore?.batters || []),
            ...(match.team2FirstInningsScore?.batters || []),
            ...(match.team1Score?.batters || []),
            ...(match.team2Score?.batters || [])
        );
        allBowlers.push(
            ...(match.team1FirstInningsScore?.bowlers || []),
            ...(match.team2FirstInningsScore?.bowlers || []),
            ...(match.team1Score?.bowlers || []),
            ...(match.team2Score?.bowlers || [])
        );
    } else {
        allBatters.push(
            ...(match.team1Score?.batters || []),
            ...(match.team2Score?.batters || [])
        );
        allBowlers.push(
            ...(match.team1Score?.bowlers || []),
            ...(match.team2Score?.bowlers || [])
        );
    }

    allBatters.forEach(b => {
        if (!b.playerId || !b.playerName || b.playerId.startsWith('p_')) return;
        const stats = ensurePlayer(b.playerId, b.playerName);
        const innRuns = b.runs || 0;
        stats.batting.runs += innRuns;
        stats.batting.balls += b.balls || 0;
        stats.batting.bestInningsScore = Math.max(stats.batting.bestInningsScore, innRuns);
    });

    allBowlers.forEach(b => {
        if (!b.playerId || !b.playerName || b.playerId.startsWith('p_')) return;
        const stats = ensurePlayer(b.playerId, b.playerName);
        const innWkts = b.wickets || 0;
        const innRuns = b.runs || 0;
        stats.bowling.wickets += innWkts;
        stats.bowling.runs += innRuns;
        stats.bowling.balls += ((Number(b.overs) || 0) * 6) + (Number(b.balls) || 0);
        if (
            innWkts > stats.bowling.bestWickets ||
            (innWkts === stats.bowling.bestWickets && innRuns < stats.bowling.bestRuns && innWkts > 0)
        ) {
            stats.bowling.bestWickets = innWkts;
            stats.bowling.bestRuns = innRuns;
        }
    });

    return playersToUpdate;
}

/**
 * Helper to update player stats when match completes
 */
async function updatePlayerStats(match) {
    const ballType = match.matchType && match.matchType.toLowerCase().includes('tennis') ? 'tennis' : 'leather';
    const playersToUpdate = extractMatchPlayerStats(match);

    const updateField = ballType === 'tennis' ? 'tennisBallStats' : 'leatherBallStats';

    for (const [playerId, matchStats] of playersToUpdate.entries()) {
        try {
            const userRef = db.collection('users').doc(playerId);
            const userDoc = await userRef.get();
            if (!userDoc.exists) continue;

            const userData = userDoc.data();
            const currentStats = userData[updateField] || {
                matches: 0, runs: 0, wickets: 0, strikeRate: 0, economy: 0,
                bestScore: 0, bestBowling: '0/0', manOfMatches: 0, tournamentWins: 0
            };

            const newStats = {
                ...currentStats,
                matches: (currentStats.matches || 0) + 1,
                runs: (currentStats.runs || 0) + matchStats.batting.runs,
                wickets: (currentStats.wickets || 0) + matchStats.bowling.wickets,
                manOfMatches: (currentStats.manOfMatches || 0) + (matchStats.isMOM ? 1 : 0),
                bestScore: Math.max(currentStats.bestScore || 0, matchStats.batting.bestInningsScore),
            };

            const [bestW, bestR] = (currentStats.bestBowling || '0/0').split('/').map(num => parseInt(num) || 0);
            const matchBestW = matchStats.bowling.bestWickets;
            const matchBestR = matchStats.bowling.bestRuns;
            if (matchBestW > bestW || (matchBestW === bestW && matchBestR < bestR)) {
                newStats.bestBowling = `${matchBestW}/${matchBestR}`;
            }

            const totalBallsBatted = (currentStats.totalBallsBatted || 0) + matchStats.batting.balls;
            newStats.totalBallsBatted = totalBallsBatted;
            newStats.strikeRate = totalBallsBatted > 0 ? (newStats.runs / totalBallsBatted) * 100 : 0;

            const totalBallsBowled = (currentStats.totalBallsBowled || 0) + matchStats.bowling.balls;
            newStats.totalBallsBowled = totalBallsBowled;
            const totalOversBowled = totalBallsBowled / 6;
            newStats.totalRunsConceded = (currentStats.totalRunsConceded || 0) + matchStats.bowling.runs;
            newStats.economy = totalOversBowled > 0 ? newStats.totalRunsConceded / totalOversBowled : 0;

            await userRef.update({ [updateField]: newStats });
        } catch (err) {
            console.error(`Error updating user ${playerId} stats:`, err);
        }
    }
}

router.extractMatchPlayerStats = extractMatchPlayerStats;

// @route   DELETE /api/matches/:id
// @desc    Delete match
// @access  Private
router.delete('/:id', auth, async (req, res) => {
    try {
        const matchDoc = await db.collection('matches').doc(req.params.id).get();

        if (!matchDoc.exists) {
            return res.status(404).json({ error: 'Match not found' });
        }

        if (!canManageMatch(req.user.uid, matchDoc.data())) {
            return res.status(403).json({ error: 'Not authorized' });
        }

        await db.collection('matches').doc(req.params.id).delete();

        res.json({ message: 'Match deleted' });
    } catch (error) {
        console.error('Delete match error:', error);
        res.status(500).json({ error: 'Server error' });
    }
});

module.exports = router;
