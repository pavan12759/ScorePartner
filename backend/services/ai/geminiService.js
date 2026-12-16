/**
 * ScorePartner AI Service — Provider-agnostic AI abstraction
 * Supports Gemini (default) and OpenAI as backends.
 * All AI calls go through this service so provider can be swapped easily.
 */

const { GoogleGenAI } = require('@google/genai');
const { checkUsageLimit } = require('./usageLimit');

// ==================== Gemini AI Service ====================

const GEMINI_PLACEHOLDERS = new Set(['', 'your_gemini_api_key', 'your_gemini_api_key_here']);
const GEMINI_FALLBACK_MODELS = ['gemini-3.5-flash-lite', 'gemini-3.8-flash'];
const GEMINI_IMAGE_MODELS = [
  'gemini-2.5-flash-image',
  'gemini-3-pro-image-preview',
  'gemini-2.0-flash-preview-image-generation',
];

const POSTER_STYLE_PROMPTS = {
  magazine:
    'glossy ChatGPT-style viral sports magazine cover portrait, bold layered editorial backdrop typography, crisp rim lighting, clean depth-of-field stadium bokeh',
  collectible_3d:
    'stylized 3D sports collectible hero card look (like viral ChatGPT action poster art), glossy studio rim-glow, vibrant futuristic cricket arena sparks, metallic pedestal trim',
  floodlight_gold:
    'dramatic night cricket stadium under golden floodlights, floating golden embers, cinematic trophy aura, championship broadcast hero lighting',
  royal_trophy:
    'royal purple and antique championship gold sports award poster, gleaming golden laurel emblem framing, regal stadium glory aesthetic',
};

function buildPerformerPosterPrompt({
  playerName,
  teamName,
  tournamentName,
  location,
  awardTitle,
  statText,
  style,
  hasPhoto,
}) {
  const styleDesc = POSTER_STYLE_PROMPTS[style] || POSTER_STYLE_PROMPTS.magazine;
  const lines = [
    `Create a vertical 3:4 high-impact cricket tournament award poster with a ${styleDesc}.`,
    hasPhoto
      ? 'Use the attached photo as the hero subject: keep the person\'s real face, expression, skin tone, and likeness faithful while naturally integrating studio lighting and dramatic cricket stadium atmosphere around them.'
      : 'Feature an energetic heroic cricket athlete portrait with dramatic stadium rim lighting.',
    'Include bold, crisp, well-spaced English poster typography overlay:',
    `- Top badge ribbon: "${awardTitle || 'TOURNAMENT MVP'}"`,
    `- Tournament header: "${tournamentName || 'CRICKET CHAMPIONSHIP'}"${location ? ` • ${location}` : ''}`,
    `- Hero player name in large bold display lettering: "${playerName}"`,
    teamName ? `- Team subtitle: "${teamName}"` : null,
    statText ? `- Highlight achievement callout badge: "${statText}"` : null,
    'Include subtle cricket elements (golden trophy emblem, cricket ball sparkle, floodlight beams) without covering the player face. Keep typography clean and legible.',
  ].filter(Boolean);
  return lines.join('\n');
}

function stripBase64DataUrl(input) {
  if (typeof input !== 'string') return '';
  const trimmed = input.trim();
  const commaIdx = trimmed.indexOf(',');
  if (trimmed.startsWith('data:') && commaIdx !== -1) {
    return trimmed.slice(commaIdx + 1).trim();
  }
  return trimmed;
}

function getModelCandidates(preferredModel, defaultModel, fallbacks = GEMINI_FALLBACK_MODELS) {
  const first = (preferredModel || defaultModel || '').trim();
  return [...new Set([first, ...fallbacks].filter(Boolean))];
}

function isRetryableModelError(error) {
  const msg = String(error?.message || '');
  const status = error?.status || error?.code;
  return status === 429 || status === 404 ||
    msg.includes('429') || msg.includes('RESOURCE_EXHAUSTED') ||
    msg.includes('quota') || msg.includes('404') || msg.includes('not found');
}

class GeminiAIService {
  constructor() {
    this.apiKey = (process.env.GEMINI_API_KEY || '').trim();
    if (GEMINI_PLACEHOLDERS.has(this.apiKey)) {
      console.warn('⚠️ GEMINI_API_KEY not set — AI features will not work');
      this.client = null;
    } else {
      this.client = new GoogleGenAI({ apiKey: this.apiKey });
    }
    this.model = process.env.GEMINI_MODEL || 'gemini-3.5-flash-lite';
  }

  get hasApiKey() {
    const key = (process.env.GEMINI_API_KEY || this.apiKey || '').trim();
    return !GEMINI_PLACEHOLDERS.has(key);
  }

  async _generateWithFallback(contents, config, preferredModel = null, fallbackDefault = null, fallbackList = GEMINI_FALLBACK_MODELS) {
    const candidates = getModelCandidates(
      preferredModel,
      fallbackDefault || process.env.GEMINI_MODEL || this.model || 'gemini-3.5-flash-lite',
      fallbackList,
    );
    let lastError = null;
    for (const model of candidates) {
      try {
        const response = await this.client.models.generateContent({ model, contents, config });
        return { response, model };
      } catch (err) {
        lastError = err;
        if (!isRetryableModelError(err)) throw err;
        console.warn(`⚠️ [GEMINI SERVICE] Model ${model} failed (${err.message?.slice(0, 120)}); trying next fallback model`);
      }
    }
    throw lastError;
  }

  async chat(messages, tools, systemPrompt, userId = null) {
    const key = (process.env.GEMINI_API_KEY || '').trim();
    if (GEMINI_PLACEHOLDERS.has(key)) {
      throw new Error('AI service not configured. Set GEMINI_API_KEY in .env');
    }
    if (!this.client || this.apiKey !== key) {
      this.apiKey = key;
      this.client = new GoogleGenAI({ apiKey: key });
    }

    // Check usage limits
    checkUsageLimit(userId);

    const startTime = Date.now();
    try {
      // Build contents array for Gemini
      const contents = messages.map(msg => ({
        role: msg.role === 'assistant' ? 'model' : 'user',
        parts: [{ text: msg.content }],
      }));

      // Build tool declarations for Gemini function calling
      const functionDeclarations = tools.map(tool => ({
        name: tool.name,
        description: tool.description,
        parameters: tool.parameters,
      }));

      const config = {
        systemInstruction: systemPrompt,
      };

      if (functionDeclarations.length > 0) {
        config.tools = [{ functionDeclarations }];
      }

      const { response, model } = await this._generateWithFallback(contents, config);

      // Log success
      console.log(`[GEMINI SERVICE] User: ${userId || 'anon'}, Model: ${model}, Request: COMPLEX_AI, Time: ${Date.now() - startTime}ms, Status: SUCCESS`);

      // Check for function calls
      const candidate = response.candidates?.[0];
      const parts = candidate?.content?.parts || [];

      const toolCalls = [];
      let text = '';

      for (const part of parts) {
        if (part.functionCall) {
          toolCalls.push({
            name: part.functionCall.name,
            arguments: part.functionCall.args || {},
          });
        }
        if (part.text) {
          text += part.text;
        }
      }

      // Return raw parts and chosen model so continuation preserves thought_signature on the same model
      return { text, toolCalls, _rawModelParts: parts, _model: model };
    } catch (error) {
      console.error(`[GEMINI SERVICE] User: ${userId || 'anon'}, Request: COMPLEX_AI, Time: ${Date.now() - startTime}ms, Status: FAILED`);
      console.error('❌ Gemini AI error:', error.message);
      throw new Error('AI service temporarily unavailable');
    }
  }

  /**
   * Continue a conversation after tool results are provided.
   * Uses the raw model parts from the original response to preserve thought_signature.
   */
  async continueWithToolResults(messages, tools, systemPrompt, toolCallResults, rawModelParts, userId = null, preferredModel = null) {
    const key = (process.env.GEMINI_API_KEY || '').trim();
    if (GEMINI_PLACEHOLDERS.has(key)) {
      throw new Error('AI service not configured');
    }
    if (!this.client || this.apiKey !== key) {
      this.apiKey = key;
      this.client = new GoogleGenAI({ apiKey: key });
    }

    const startTime = Date.now();
    try {
      const contents = messages.map(msg => ({
        role: msg.role === 'assistant' ? 'model' : 'user',
        parts: [{ text: msg.content }],
      }));

      // Use the original raw model parts (with thought_signature) instead of reconstructing them
      if (rawModelParts && rawModelParts.length > 0) {
        contents.push({ role: 'model', parts: rawModelParts });
      } else {
        // Fallback: manually build function call parts (may fail with newer models)
        const functionCallParts = toolCallResults.map(r => ({
          functionCall: { name: r.name, args: r.args || {} },
        }));
        contents.push({ role: 'model', parts: functionCallParts });
      }

      // Add function responses as a user turn
      const functionResponseParts = toolCallResults.map(r => ({
        functionResponse: {
          name: r.name,
          response: { result: r.result },
        },
      }));
      contents.push({ role: 'user', parts: functionResponseParts });

      const functionDeclarations = tools.map(tool => ({
        name: tool.name,
        description: tool.description,
        parameters: tool.parameters,
      }));

      const config = {
        systemInstruction: systemPrompt,
      };

      if (functionDeclarations.length > 0) {
        config.tools = [{ functionDeclarations }];
      }

      const { response, model } = await this._generateWithFallback(contents, config, preferredModel);

      console.log(`[GEMINI SERVICE] User: ${userId || 'anon'}, Model: ${model}, Request: COMPLEX_AI (Continue), Time: ${Date.now() - startTime}ms, Status: SUCCESS`);

      const candidate = response.candidates?.[0];
      const parts = candidate?.content?.parts || [];

      let text = '';
      const newToolCalls = [];
      for (const part of parts) {
        if (part.text) text += part.text;
        if (part.functionCall) {
          newToolCalls.push({
            name: part.functionCall.name,
            arguments: part.functionCall.args || {},
          });
        }
      }

      // Return raw parts for potential further continuations
      return { text, toolCalls: newToolCalls, _rawModelParts: parts, _model: model };
    } catch (error) {
      console.error(`[GEMINI SERVICE] User: ${userId || 'anon'}, Request: COMPLEX_AI (Continue), Time: ${Date.now() - startTime}ms, Status: FAILED`);
      console.error('❌ Gemini continuation error:', error.message);
      throw new Error('AI service temporarily unavailable');
    }
  }

  /**
   * Generate a ChatGPT-style cricket performer award poster using Gemini image generation.
   */
  async generatePerformerPoster(params, userId = null) {
    const key = (process.env.GEMINI_API_KEY || '').trim();
    if (GEMINI_PLACEHOLDERS.has(key) && !this.client) {
      throw new Error('AI image service not configured. Set GEMINI_API_KEY in .env');
    }
    if (!this.client || (key && !GEMINI_PLACEHOLDERS.has(key) && this.apiKey !== key)) {
      this.apiKey = key;
      this.client = new GoogleGenAI({ apiKey: key });
    }

    checkUsageLimit(userId);

    const rawBase64 = stripBase64DataUrl(params.imageBase64 || '');
    const mimeType = params.mimeType || 'image/jpeg';
    const prompt = buildPerformerPosterPrompt({
      playerName: params.playerName,
      teamName: params.teamName,
      tournamentName: params.tournamentName,
      location: params.location,
      awardTitle: params.awardTitle,
      statText: params.statText,
      style: params.style,
      hasPhoto: Boolean(rawBase64),
    });

    const parts = [{ text: prompt }];
    if (rawBase64) {
      parts.push({
        inlineData: {
          mimeType,
          data: rawBase64,
        },
      });
    }

    const candidates = getModelCandidates(
      process.env.GEMINI_IMAGE_MODEL,
      GEMINI_IMAGE_MODELS[0],
      GEMINI_IMAGE_MODELS,
    );

    const startTime = Date.now();
    let lastError = null;
    for (const model of candidates) {
      try {
        const response = await this.client.models.generateContent({
          model,
          contents: [{ role: 'user', parts }],
          config: {
            responseModalities: ['TEXT', 'IMAGE'],
            imageConfig: { aspectRatio: '3:4' },
          },
        });

        const resParts = response.candidates?.[0]?.content?.parts || [];
        let caption = '';
        let generatedData = null;
        let generatedMime = 'image/png';

        for (const part of resParts) {
          if (part.text) caption += part.text;
          if (!generatedData && part.inlineData?.data) {
            generatedData = part.inlineData.data;
            generatedMime = part.inlineData.mimeType || 'image/png';
          }
        }

        if (generatedData) {
          console.log(`[GEMINI POSTER] User: ${userId || 'anon'}, Model: ${model}, Time: ${Date.now() - startTime}ms, Status: SUCCESS`);
          return {
            imageBase64: generatedData,
            mimeType: generatedMime,
            model,
            caption: caption.trim(),
          };
        }

        lastError = new Error('AI model did not return a poster image');
      } catch (err) {
        lastError = err;
        if (!isRetryableModelError(err)) {
          console.error(`❌ [GEMINI POSTER] Model ${model} error:`, err.message);
          throw err;
        }
        console.warn(`⚠️ [GEMINI POSTER] Model ${model} failed (${err.message?.slice(0, 120)}); trying next fallback model`);
      }
    }

    throw lastError || new Error('AI poster generation failed');
  }
}

// Singleton
let _instance = null;
function getGeminiService() {
  try {
    require('dotenv').config();
  } catch (_) {}
  if (!_instance) {
    _instance = new GeminiAIService();
  }
  return _instance;
}

module.exports = {
  GeminiAIService,
  getGeminiService,
  buildPerformerPosterPrompt,
  stripBase64DataUrl,
};

