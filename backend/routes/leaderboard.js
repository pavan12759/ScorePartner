const express = require('express');
const router = express.Router();
const { db } = require('../config/firebase');
const { _helpers: { sanitizePublicUser } } = require('./users');

// Get leaderboard
router.get('/', async (req, res) => {
    try {
        const parsedLimit = parseInt(req.query.limit, 10);
        const safeLimit = Number.isFinite(parsedLimit)
            ? Math.min(Math.max(parsedLimit, 1), 100)
            : 10;

        // Note: orderBy('totalRuns') requires populating totalRuns on user docs (see audit report)
        const snapshot = await db.collection('users')
            .orderBy('totalRuns', 'desc')
            .limit(safeLimit)
            .get();

        const leaderboard = snapshot.docs.map(doc => sanitizePublicUser(doc));

        res.json(leaderboard);
    } catch (error) {
        console.error('Error fetching leaderboard:', error);
        res.status(500).json({ error: 'Failed to fetch leaderboard' });
    }
});

module.exports = router;
