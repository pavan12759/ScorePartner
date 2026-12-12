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

function getModelCandidates(preferredModel, defaultModel) {
  const first = (preferredModel || process.env.GEMINI_MODEL || defaultModel || 'gemini-3.5-flash-lite').trim();
  return [...new Set([first, ...GEMINI_FALLBACK_MODELS])];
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

  async _generateWithFallback(contents, config, preferredModel = null) {
    const candidates = getModelCandidates(preferredModel, this.model);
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

module.exports = { GeminiAIService, getGeminiService };

