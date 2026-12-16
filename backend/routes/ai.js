/**
 * ScorePartner AI Routes
 * POST /api/ai/chat  — Main AI chat endpoint
 * GET  /api/ai/news  — Cricket news endpoint
 */

const express = require('express');
const { auth, optionalAuth } = require('../middleware/auth');
const { routeRequest } = require('../services/ai/aiRouter');
const { getNews } = require('../services/ai/newsService');
const { getGeminiService } = require('../services/ai/geminiService');
const rateLimit = require('express-rate-limit');

const router = express.Router();

// Rate limiting for AI endpoints
const aiChatLimiter = rateLimit({
  windowMs: 60 * 1000, // 1 minute
  max: 30,
  message: { error: 'Too many AI requests. Please wait a moment and try again.' },
  standardHeaders: true,
  legacyHeaders: false,
});

const aiNewsLimiter = rateLimit({
  windowMs: 60 * 1000,
  max: 10,
  message: { error: 'Too many news requests. Please try again shortly.' },
});

const aiPosterLimiter = rateLimit({
  windowMs: 60 * 1000,
  max: 10,
  message: { error: 'Too many poster requests. Please wait a moment and try again.' },
  standardHeaders: true,
  legacyHeaders: false,
});

const ALLOWED_POSTER_STYLES = new Set([
  'magazine',
  'collectible_3d',
  'floodlight_gold',
  'royal_trophy',
]);
const ALLOWED_IMAGE_MIMES = new Set(['image/jpeg', 'image/png', 'image/webp']);

// ==================== POST /api/ai/chat ====================

router.post('/chat', auth, aiChatLimiter, async (req, res) => {
  try {
    const { message, conversationHistory } = req.body;

    if (!message || typeof message !== 'string') {
      return res.status(400).json({ error: 'Message is required' });
    }

    // Limit message length
    if (message.length > 2000) {
      return res.status(400).json({ error: 'Message too long (max 2000 characters)' });
    }

    const userId = req.user?.uid || null;

    // Route the request through the Smart AI Router
    const response = await routeRequest(message, conversationHistory, userId);

    res.json(response);

  } catch (error) {
    console.error('❌ AI chat error:', error.message);

    if (error.message.includes('not configured')) {
      return res.status(503).json({ error: 'AI service is not configured. Please contact support.' });
    }
    if (error.message.includes('limit reached')) {
      return res.status(429).json({ error: error.message });
    }

    res.status(500).json({ error: 'Something went wrong with ScorePartner AI. Please try again.' });
  }
});

// ==================== GET /api/ai/news ====================

router.get('/news', optionalAuth, aiNewsLimiter, async (req, res) => {
  try {
    const query = req.query.q || 'cricket';
    const limit = Math.min(Math.max(parseInt(req.query.limit, 10) || 5, 1), 20);

    const articles = await getNews(query, limit);

    res.json({ articles });
  } catch (error) {
    console.error('❌ News fetch error:', error.message);
    res.status(500).json({ error: 'Failed to fetch cricket news' });
  }
});

// ==================== POST /api/ai/generate-poster ====================

router.post('/generate-poster', auth, aiPosterLimiter, async (req, res) => {
  try {
    const {
      playerName,
      teamName = '',
      tournamentName = '',
      location = '',
      awardTitle = 'TOURNAMENT MVP',
      statText = '',
      style = 'magazine',
      imageBase64 = '',
      mimeType = 'image/jpeg',
    } = req.body || {};

    if (!playerName || typeof playerName !== 'string' || !playerName.trim()) {
      return res.status(400).json({ error: 'Player name is required' });
    }
    if (playerName.length > 80 || teamName.length > 80 || awardTitle.length > 80 ||
        tournamentName.length > 120 || location.length > 120 || statText.length > 80) {
      return res.status(400).json({ error: 'Poster text fields exceed allowed length' });
    }
    if (imageBase64 && (typeof imageBase64 !== 'string' || imageBase64.length > 900000)) {
      return res.status(400).json({ error: 'Uploaded photo is too large' });
    }

    const safeStyle = ALLOWED_POSTER_STYLES.has(style) ? style : 'magazine';
    const safeMime = ALLOWED_IMAGE_MIMES.has(mimeType) ? mimeType : 'image/jpeg';

    const result = await getGeminiService().generatePerformerPoster(
      {
        playerName: playerName.trim(),
        teamName: String(teamName || '').trim(),
        tournamentName: String(tournamentName || '').trim(),
        location: String(location || '').trim(),
        awardTitle: String(awardTitle || '').trim(),
        statText: String(statText || '').trim(),
        style: safeStyle,
        imageBase64: imageBase64 || '',
        mimeType: safeMime,
      },
      req.user?.uid || null,
    );

    res.json(result);
  } catch (error) {
    const msg = String(error?.message || '');
    console.error('❌ AI poster error:', msg);

    if (msg.includes('not configured')) {
      return res.status(503).json({ error: 'AI poster service is not configured.' });
    }
    if (msg.includes('limit reached')) {
      return res.status(429).json({ error: msg });
    }
    if (msg.includes('did not return')) {
      return res.status(422).json({ error: msg });
    }

    res.status(500).json({ error: 'Failed to generate AI performer poster.' });
  }
});

module.exports = router;
