const express = require('express');
const cors = require('cors');
const http = require('http');
const https = require('https');
const { Server } = require('socket.io');
require('dotenv').config();

// Initialize Firebase
const { db, auth } = require('./config/firebase');
const jwt = require('jsonwebtoken');

// Initialize Express
const app = express();
// Respect X-Forwarded-For behind Railway/Render/Cloud Run proxies for express-rate-limit
app.set('trust proxy', 1);
const server = http.createServer(app);

const DEFAULT_PROD_ORIGINS = [
  'https://scorepartner.vercel.app',
  'https://scorepartner.onrender.com',
  'https://scorepartner.in',
  'https://www.scorepartner.in',
];

function normalizeOrigin(value) {
  return value.trim().replace(/\/+$/, '');
}

function createOriginValidator(envValue) {
  const configured = envValue
    ? envValue.split(',').map(normalizeOrigin).filter(Boolean)
    : [];
  const allowedSet = new Set([...DEFAULT_PROD_ORIGINS, ...configured]);

  return function (origin, callback) {
    // Allow requests with no origin (mobile apps, curl, Postman)
    if (!origin) return callback(null, true);
    const normalized = normalizeOrigin(origin);
    if (allowedSet.has(normalized)) return callback(null, true);
    if (process.env.NODE_ENV !== 'production') {
      if (normalized.match(/^https?:\/\/(localhost|127\.0\.0\.1|10\.0\.2\.2)(:\d+)?$/)) {
        return callback(null, true);
      }
      if (normalized.match(/^https?:\/\/(192\.168\.\d+\.\d+|10\.\d+\.\d+\.\d+)(:\d+)?$/)) {
        return callback(null, true);
      }
    }
    return callback(new Error('Not allowed by CORS'));
  };
}

// Initialize Socket.io
const io = new Server(server, {
  cors: {
    origin: createOriginValidator(process.env.SOCKET_CORS_ORIGINS),
    methods: ['GET', 'POST', 'PUT', 'DELETE']
  }
});

// Middleware
const helmet = require('helmet');
const rateLimit = require('express-rate-limit');
app.use(helmet({
  crossOriginResourcePolicy: { policy: 'cross-origin' },
  crossOriginOpenerPolicy: false,
}));

// CORS - allow frontend origins (Flutter web runs on various ports)
app.use(cors({
  origin: createOriginValidator(process.env.FRONTEND_URL),
  credentials: true
}));

// Rate limiting (tuned for shared stadium WiFi / mobile carrier CGNAT)
app.use(rateLimit({ windowMs: 15 * 60 * 1000, max: 600 })); // Global: 600 req/15min per IP

// Stricter limits on sensitive endpoints
const strictLimiter = rateLimit({ windowMs: 60 * 1000, max: 30 });
app.use('/api/auth', strictLimiter);
app.use('/api/matches/:id/ball', strictLimiter);


// Limit request size to 1MB to prevent payload attacks
app.use(express.json({ limit: '1mb' }));
app.use(express.urlencoded({ extended: true, limit: '1mb' }));

// Make io and db accessible to routes
app.set('io', io);
app.set('db', db);

// Routes
app.use('/api/auth', require('./routes/auth'));
app.use('/api/users', require('./routes/users'));
app.use('/api/matches', require('./routes/matches'));
app.use('/api/teams', require('./routes/teams'));
app.use('/api/tournaments', require('./routes/tournaments'));
app.use('/api/leaderboard', require('./routes/leaderboard'));
app.use('/api/notifications', require('./routes/notifications'));
app.use('/api/ai', require('./routes/ai'));

// Health check
app.get('/api/health', (req, res) => {
  res.json({ status: 'ok', message: 'ScorePartner API is running with Firebase' });
});

// Simple local proxy to bypass CORS for external APIs
// Only allows whitelisted API domains to prevent SSRF attacks
const ALLOWED_PROXY_HOSTS = [
  'geocode.arcgis.com',
  'nominatim.openstreetmap.org',
  'photon.komoot.io',
  'geocoding-api.open-meteo.com',
  'api.openweathermap.org',
];

app.get('/api/proxy', (req, res) => {
  const targetUrl = req.query.url;
  if (!targetUrl) return res.status(400).json({ error: 'Missing url parameter' });

  let parsedUrl;
  try {
    parsedUrl = new URL(targetUrl);
  } catch (e) {
    return res.status(400).json({ error: 'Invalid URL' });
  }

  const hostname = parsedUrl.hostname;
  if (!hostname || !ALLOWED_PROXY_HOSTS.includes(hostname)) {
    return res.status(403).json({ error: 'URL host not allowed' });
  }

  if (parsedUrl.protocol !== 'https:' || (parsedUrl.port && parsedUrl.port !== '443') || parsedUrl.username || parsedUrl.password) {
    return res.status(403).json({ error: 'Only standard HTTPS URLs are allowed' });
  }

  const options = {
    timeout: 8000,
    headers: {
      'Accept': 'application/json',
      ...(hostname === 'nominatim.openstreetmap.org'
        ? { 'User-Agent': 'ScorePartner/1.0 (https://scorepartner.in)' }
        : {}),
    },
  };

  const proxyReq = https.get(parsedUrl.href, options, (apiRes) => {
    if (apiRes.statusCode >= 300 && apiRes.statusCode < 400) {
      apiRes.resume();
      return res.status(403).json({ error: 'Proxy redirects are not allowed' });
    }
    res.status(apiRes.statusCode);
    apiRes.pipe(res);
  });
  proxyReq.on('timeout', () => {
    proxyReq.destroy(new Error('Upstream timeout'));
  });
  proxyReq.on('error', () => {
    if (!res.headersSent) res.status(502).json({ error: 'Upstream proxy error' });
  });
});

// ==================== Socket.io Authentication ====================

// Helper: verify a token string (Firebase ID token or JWT)
async function verifySocketToken(token) {
  if (!token) throw new Error('No token provided');

  try {
    // Try Firebase ID token first
    const decodedToken = await auth.verifyIdToken(token);
    return { uid: decodedToken.uid, email: decodedToken.email || '' };
  } catch (firebaseError) {
    // Fallback to custom JWT
    if (!process.env.JWT_SECRET) throw firebaseError;
    const decoded = jwt.verify(token, process.env.JWT_SECRET);
    const uid = decoded.uid || decoded.userId;
    if (!uid) throw new Error('Token missing user id');
    return { uid, email: decoded.email || '' };
  }
}

// Helper: check if a user can score a given match
function canUserScoreMatch(userId, matchData) {
  if (!matchData || !userId) return false;
  if (matchData.createdBy === userId || matchData.scorerId === userId) return true;
  if (Array.isArray(matchData.adminIds) && matchData.adminIds.includes(userId)) return true;
  if (Array.isArray(matchData.scorerIds) && matchData.scorerIds.includes(userId)) return true;
  if (Array.isArray(matchData.scorers) && matchData.scorers.includes(userId)) return true;
  return false;
}

// Helper: verify socket authentication and scorer permissions before touching match state
async function authorizeMatchSocket(socket, matchId, unauthorizedMsg = 'Not authorized') {
  if (!socket.user || !socket.user.uid) {
    socket.emit('error', { message: unauthorizedMsg });
    return null;
  }

  const matchRef = db.collection('matches').doc(matchId);
  const matchDoc = await matchRef.get();
  if (!matchDoc.exists) {
    socket.emit('error', { message: 'Match not found' });
    return null;
  }

  const matchData = matchDoc.data();
  if (!canUserScoreMatch(socket.user.uid, matchData)) {
    socket.emit('error', { message: unauthorizedMsg });
    return null;
  }

  return { matchRef, matchData };
}
// Socket.io authentication middleware — runs on every new connection
io.use(async (socket, next) => {
  try {
    const token = socket.handshake.auth?.token || socket.handshake.query?.token;
    if (!token) {
      // Allow anonymous read-only connections
      socket.user = null;
      return next();
    }
    socket.user = await verifySocketToken(token);
    console.log(`🔐 Socket authenticated: ${socket.user.uid}`);
    next();
  } catch (error) {
    console.error('❌ Socket auth failed (falling back to anonymous):', error.message);
    socket.user = null; // Still allow connection, but without privileges
    next();
  }
});

// Socket.io connection handling (authenticated, or anonymous read-only)
io.on('connection', (socket) => {
  console.log(`🔌 Client connected: ${socket.id} (user: ${socket.user ? socket.user.uid : 'anonymous'})`);

  // Join a match room for live updates
  socket.on('join-match', (matchId) => {
    if (!matchId || typeof matchId !== 'string') return;
    socket.join(`match-${matchId}`);
    console.log(`📺 Client ${socket.id} joined match-${matchId}`);
  });

  // Leave a match room
  socket.on('leave-match', (matchId) => {
    if (!matchId || typeof matchId !== 'string') return;
    socket.leave(`match-${matchId}`);
    console.log(`👋 Client ${socket.id} left match-${matchId}`);
  });

  // Handle ball scoring event from scorer app
  socket.on('score-ball', async (data) => {
    const { matchId, ballEvent } = data || {};
    if (!matchId || !ballEvent) {
      return socket.emit('error', { message: 'Invalid ball event data' });
    }

    try {
      const authMatch = await authorizeMatchSocket(socket, matchId, 'Not authorized to score this match');
      if (!authMatch) return;

      console.log(`🏏 Ball scored in match-${matchId} by user ${socket.user.uid}`);

      // Broadcast to all clients watching this match
      io.to(`match-${matchId}`).emit('ball-event', {
        matchId,
        ballEvent,
        match: { id: matchId, ...authMatch.matchData }
      });

      console.log(`✅ Ball event broadcasted to match-${matchId}`);
    } catch (error) {
      console.error('Error processing ball event:', error);
      socket.emit('error', { message: 'Failed to process ball event' });
    }
  });

  // Handle innings change
  socket.on('change-innings', async (data) => {
    const { matchId, newInnings, target, nextBattingTeam, nextBowlingTeam } = data || {};
    if (!matchId) {
      return socket.emit('error', { message: 'matchId is required' });
    }

    try {
      const authMatch = await authorizeMatchSocket(socket, matchId, 'Not authorized to change innings');
      if (!authMatch) return;
      const { matchRef, matchData } = authMatch;

      console.log(`🔄 Innings change for match-${matchId} by user ${socket.user.uid}`);

      // Respect explicit nextBattingTeam/follow-on if provided; avoid blindly flipping on Test follow-ons
      const resolvedBattingTeam = nextBattingTeam || (matchData.currentBattingTeam === 'team1' ? 'team2' : 'team1');
      const resolvedBowlingTeam = nextBowlingTeam || (resolvedBattingTeam === 'team1' ? 'team2' : 'team1');

      await matchRef.update({
        currentInnings: newInnings,
        currentBattingTeam: resolvedBattingTeam,
        bowlingTeam: resolvedBowlingTeam,
        target: target ?? null,
        currentOver: 0,
        currentBall: 0,
        updatedAt: new Date()
      });

      const updatedDoc = await matchRef.get();
      const updatedMatch = { id: matchId, ...updatedDoc.data() };

      // Broadcast innings change
      io.to(`match-${matchId}`).emit('innings-change', updatedMatch);

      console.log(`✅ Innings change broadcasted for match-${matchId}`);
    } catch (error) {
      console.error('Error processing innings change:', error);
      socket.emit('error', { message: 'Failed to process innings change' });
    }
  });

  // Handle match completion
  socket.on('complete-match', async (data) => {
    const { matchId, result } = data || {};
    if (!matchId) {
      return socket.emit('error', { message: 'matchId is required' });
    }

    try {
      const authMatch = await authorizeMatchSocket(socket, matchId, 'Not authorized to complete this match');
      if (!authMatch) return;

      console.log(`🏆 Match completed: ${matchId} by user ${socket.user.uid}`);

      await authMatch.matchRef.update({
        status: 'completed',
        result: result,
        updatedAt: new Date()
      });

      const updatedDoc = await authMatch.matchRef.get();
      const updatedMatch = { id: matchId, ...updatedDoc.data() };

      // Broadcast match completion
      io.to(`match-${matchId}`).emit('match-completed', updatedMatch);

      console.log(`✅ Match completion broadcasted for match-${matchId}`);
    } catch (error) {
      console.error('Error completing match:', error);
      socket.emit('error', { message: 'Failed to complete match' });
    }
  });

  // Handle player updates (striker, non-striker, bowler changes)
  socket.on('update-players', async (data) => {
    const { matchId, strikerId, nonStrikerId, bowlerId } = data || {};
    if (!matchId) return;

    try {
      const authMatch = await authorizeMatchSocket(socket, matchId, 'Not authorized');
      if (!authMatch) return;

      console.log(`👥 Player update for match-${matchId} by user ${socket.user.uid}`);

      const updates = { updatedAt: new Date() };
      if (strikerId) updates.currentStrikerId = strikerId;
      if (nonStrikerId) updates.currentNonStrikerId = nonStrikerId;
      if (bowlerId) updates.currentBowlerId = bowlerId;

      await authMatch.matchRef.update(updates);

      const updatedDoc = await authMatch.matchRef.get();
      const updatedMatch = { id: matchId, ...updatedDoc.data() };

      // Broadcast player update
      io.to(`match-${matchId}`).emit('match-update', updatedMatch);
    } catch (error) {
      console.error('Error updating players:', error);
    }
  });

  socket.on('disconnect', () => {
    console.log(`🔌 Client disconnected: ${socket.id} (user: ${socket.user ? socket.user.uid : 'anonymous'})`);
  });
});

// Global Express JSON error handler
app.use((err, req, res, next) => {
  if (err && err.message === 'Not allowed by CORS') {
    return res.status(403).json({ error: 'Not allowed by CORS' });
  }
  console.error('Unhandled API error:', err?.message || err);
  if (res.headersSent) return next(err);
  res.status(err?.status || 500).json({ error: 'Internal server error' });
});

process.on('unhandledRejection', (reason) => {
  console.error('Unhandled Rejection:', reason);
});

// Start server (skip auto-listening when imported by unit tests)
const PORT = process.env.PORT || 5000;
if (require.main === module) {
  server.listen(PORT, '0.0.0.0', () => {
    console.log(`🚀 Server running on port ${PORT} (0.0.0.0)`);
    console.log(`📡 API available at http://localhost:${PORT}/api`);
    console.log(`🔥 Connected to Firebase Firestore`);
  });
}

module.exports = { app, server, io, authorizeMatchSocket, canUserScoreMatch };
