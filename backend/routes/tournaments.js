const express = require('express');
const { db } = require('../config/firebase');
const { auth } = require('../middleware/auth');

const router = express.Router();

// @route   GET /api/tournaments
// @desc    Get all tournaments
// @access  Public
router.get('/', async (req, res) => {
    try {
        const { status, limit = 20 } = req.query;

        let query = db.collection('tournaments').orderBy('startDate', 'desc');

        if (status) {
            query = db.collection('tournaments').where('status', '==', status).orderBy('startDate', 'desc');
        }

        const snapshot = await query.limit(parseInt(limit)).get();
        const tournaments = snapshot.docs.map(doc => ({ id: doc.id, ...doc.data() }));

        res.json({ tournaments });
    } catch (error) {
        console.error('Get tournaments error:', error);
        res.status(500).json({ error: 'Server error' });
    }
});

// @route   GET /api/tournaments/upcoming
// @desc    Get upcoming tournaments
// @access  Public
router.get('/upcoming', async (req, res) => {
    try {
        const snapshot = await db.collection('tournaments')
            .where('status', '==', 'upcoming')
            .orderBy('startDate', 'asc')
            .limit(20)
            .get();

        const tournaments = snapshot.docs.map(doc => ({ id: doc.id, ...doc.data() }));
        res.json({ tournaments });
    } catch (error) {
        console.error('Get upcoming tournaments error:', error);
        res.status(500).json({ error: 'Server error' });
    }
});

// @route   GET /api/tournaments/:id
// @desc    Get tournament by ID
// @access  Public
router.get('/:id', async (req, res) => {
    try {
        const tournamentDoc = await db.collection('tournaments').doc(req.params.id).get();

        if (!tournamentDoc.exists) {
            return res.status(404).json({ error: 'Tournament not found' });
        }

        res.json({ tournament: { id: tournamentDoc.id, ...tournamentDoc.data() } });
    } catch (error) {
        console.error('Get tournament error:', error);
        res.status(500).json({ error: 'Server error' });
    }
});

// @route   POST /api/tournaments
// @desc    Create a new tournament
// @access  Private
router.post('/', auth, async (req, res) => {
    try {
        const tournamentData = {
            ...req.body,
            organizerId: req.user.uid,
            organizerName: req.user.name,
            registeredTeamIds: [],
            createdAt: new Date()
        };

        const docRef = await db.collection('tournaments').add(tournamentData);

        console.log(`✅ Tournament created: ${tournamentData.name}`);

        res.status(201).json({
            message: 'Tournament created successfully',
            tournament: { id: docRef.id, ...tournamentData }
        });
    } catch (error) {
        console.error('Create tournament error:', error);
        res.status(500).json({ error: 'Server error' });
    }
});

// @route   PUT /api/tournaments/:id
// @desc    Update tournament
// @access  Private
router.put('/:id', auth, async (req, res) => {
    try {
        const tournamentDoc = await db.collection('tournaments').doc(req.params.id).get();

        if (!tournamentDoc.exists) {
            return res.status(404).json({ error: 'Tournament not found' });
        }

        if (tournamentDoc.data().organizerId !== req.user.uid) {
            return res.status(403).json({ error: 'Not authorized' });
        }

        // ✅ Security: Only allow updating safe fields (prevents overwriting organizerId, createdAt)
        const allowedFields = [
            'name', 'description', 'matchType', 'format', 'oversPerMatch',
            'maxTeams', 'startDate', 'endDate', 'location', 'status',
            'teams', 'fixtures', 'pointsTable', 'prize', 'rules',
            'registeredTeamIds', 'logoUrl', 'bannerUrl', 'performerPosters', 'updatedAt'
        ];
        const filteredUpdates = {};
        Object.keys(req.body).forEach(key => {
            if (allowedFields.includes(key)) {
                filteredUpdates[key] = req.body[key];
            }
        });

        await db.collection('tournaments').doc(req.params.id).update(filteredUpdates);

        const updatedDoc = await db.collection('tournaments').doc(req.params.id).get();

        res.json({
            message: 'Tournament updated',
            tournament: { id: updatedDoc.id, ...updatedDoc.data() }
        });
    } catch (error) {
        console.error('Update tournament error:', error);
        res.status(500).json({ error: 'Server error' });
    }
});

// @route   POST /api/tournaments/:id/register
// @desc    Register team for tournament
// @access  Private
router.post('/:id/register', auth, async (req, res) => {
    try {
        const { teamId } = req.body;
        if (!teamId || typeof teamId !== 'string') {
            return res.status(400).json({ error: 'Valid teamId is required' });
        }

        const tournamentRef = db.collection('tournaments').doc(req.params.id);
        const teamRef = db.collection('teams').doc(teamId);

        let tournamentName = '';
        await db.runTransaction(async (t) => {
            const [tournamentDoc, teamDoc] = await Promise.all([
                t.get(tournamentRef),
                t.get(teamRef),
            ]);
            if (!tournamentDoc.exists) throw Object.assign(new Error('Tournament not found'), { status: 404 });
            if (!teamDoc.exists) throw Object.assign(new Error('Team not found'), { status: 404 });

            const data = tournamentDoc.data();
            const teamData = teamDoc.data();
            const uid = req.user.uid;
            const isTournamentAdmin =
                data.organizerId === uid ||
                (Array.isArray(data.adminIds) && data.adminIds.includes(uid));
            const isTeamManager =
                teamData.createdBy === uid ||
                teamData.creatorId === uid ||
                teamData.captainId === uid ||
                (Array.isArray(teamData.adminIds) && teamData.adminIds.includes(uid));
            if (!isTournamentAdmin && !isTeamManager) {
                throw Object.assign(new Error('Not authorized to register this team'), { status: 403 });
            }

            const registeredTeamIds = Array.isArray(data.registeredTeamIds) ? [...data.registeredTeamIds] : [];
            if (registeredTeamIds.includes(teamId)) {
                throw Object.assign(new Error('Team already registered'), { status: 400 });
            }
            if (data.maxTeams && registeredTeamIds.length >= data.maxTeams) {
                throw Object.assign(new Error('Tournament is full'), { status: 400 });
            }

            tournamentName = data.name || req.params.id;
            registeredTeamIds.push(teamId);
            t.update(tournamentRef, { registeredTeamIds });
        });

        const updatedDoc = await tournamentRef.get();
        console.log(`✅ Team registered for tournament: ${tournamentName}`);

        res.json({
            message: 'Team registered successfully',
            tournament: { id: updatedDoc.id, ...updatedDoc.data() }
        });
    } catch (error) {
        if (error.status) return res.status(error.status).json({ error: error.message });
        console.error('Register team error:', error);
        res.status(500).json({ error: 'Server error' });
    }
});

// @route   DELETE /api/tournaments/:id/register/:teamId
// @desc    Unregister team from tournament
// @access  Private
router.delete('/:id/register/:teamId', auth, async (req, res) => {
    try {
        const tournamentRef = db.collection('tournaments').doc(req.params.id);
        const teamRef = db.collection('teams').doc(req.params.teamId);

        await db.runTransaction(async (t) => {
            const [tournamentDoc, teamDoc] = await Promise.all([
                t.get(tournamentRef),
                t.get(teamRef),
            ]);
            if (!tournamentDoc.exists) throw Object.assign(new Error('Tournament not found'), { status: 404 });

            const data = tournamentDoc.data();
            const teamData = teamDoc.exists ? teamDoc.data() : {};
            const uid = req.user.uid;
            const isTournamentAdmin =
                data.organizerId === uid ||
                (Array.isArray(data.adminIds) && data.adminIds.includes(uid));
            const isTeamManager =
                teamData.createdBy === uid ||
                teamData.creatorId === uid ||
                teamData.captainId === uid ||
                (Array.isArray(teamData.adminIds) && teamData.adminIds.includes(uid));
            if (!isTournamentAdmin && !isTeamManager) {
                throw Object.assign(new Error('Not authorized to unregister this team'), { status: 403 });
            }

            const registeredTeamIds = (Array.isArray(data.registeredTeamIds) ? data.registeredTeamIds : []).filter(
                id => id !== req.params.teamId
            );
            t.update(tournamentRef, { registeredTeamIds });
        });

        const updatedDoc = await tournamentRef.get();

        res.json({
            message: 'Team unregistered',
            tournament: { id: updatedDoc.id, ...updatedDoc.data() }
        });
    } catch (error) {
        if (error.status) return res.status(error.status).json({ error: error.message });
        console.error('Unregister team error:', error);
        res.status(500).json({ error: 'Server error' });
    }
});

// @route   DELETE /api/tournaments/:id
// @desc    Delete tournament
// @access  Private
router.delete('/:id', auth, async (req, res) => {
    try {
        const tournamentDoc = await db.collection('tournaments').doc(req.params.id).get();

        if (!tournamentDoc.exists) {
            return res.status(404).json({ error: 'Tournament not found' });
        }

        if (tournamentDoc.data().organizerId !== req.user.uid) {
            return res.status(403).json({ error: 'Not authorized' });
        }

        await db.collection('tournaments').doc(req.params.id).delete();

        res.json({ message: 'Tournament deleted' });
    } catch (error) {
        console.error('Delete tournament error:', error);
        res.status(500).json({ error: 'Server error' });
    }
});

module.exports = router;
