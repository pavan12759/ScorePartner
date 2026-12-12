const test = require('node:test');
const assert = require('node:assert/strict');
const { getGroqService, getOpenRouterService } = require('../services/ai/openAICompatService');
const { getGeminiService, GeminiAIService } = require('../services/ai/geminiService');
const { routeRequest } = require('../services/ai/aiRouter');
const { checkUsageLimit } = require('../services/ai/usageLimit');

test('Groq service handles chat and tool continuation with tool_call_id preservation', async () => {
  const originalEnv = { ...process.env };
  const originalFetch = global.fetch;

  const sentPayloads = [];
  let callIndex = 0;

  global.fetch = async (url, options) => {
    sentPayloads.push({ url, body: JSON.parse(options.body), headers: options.headers });
    callIndex++;

    if (callIndex === 1) {
      return {
        ok: true,
        status: 200,
        json: async () => ({
          choices: [{
            message: {
              role: 'assistant',
              content: null,
              tool_calls: [{
                id: 'call_news_1',
                type: 'function',
                function: { name: 'getCricketNews', arguments: '{"query":"IPL","limit":2}' },
              }],
            },
          }],
        }),
      };
    }

    return {
      ok: true,
      status: 200,
      json: async () => ({
        choices: [{
          message: {
            role: 'assistant',
            content: 'Here is a quick IPL update.',
          },
        }],
      }),
    };
  };

  try {
    process.env.GROQ_API_KEY = 'gsk_test_key';
    process.env.GROQ_BASE_URL = 'https://api.groq.com/openai/v1';
    process.env.GROQ_MODEL = 'openai/gpt-oss-120b';
    process.env.AI_FREE_DAILY_LIMIT = '50';

    const service = getGroqService();
    const first = await service.chat(
      [{ role: 'user', content: 'Summarize recent IPL strategy trends' }],
      [{ name: 'getCricketNews', description: 'Get cricket news', parameters: { type: 'object', properties: {} } }],
      'You are ScorePartner AI.',
      'test_user_groq_1'
    );

    assert.equal(first.toolCalls.length, 1);
    assert.equal(first.toolCalls[0].id, 'call_news_1');
    assert.equal(first.toolCalls[0].name, 'getCricketNews');
    assert.deepEqual(first.toolCalls[0].arguments, { query: 'IPL', limit: 2 });

    const second = await service.continueWithToolResults(
      [{ role: 'user', content: 'Summarize recent IPL strategy trends' }],
      [{ name: 'getCricketNews', description: 'Get cricket news', parameters: { type: 'object', properties: {} } }],
      'You are ScorePartner AI.',
      [{ id: 'call_news_1', name: 'getCricketNews', args: { query: 'IPL', limit: 2 }, result: { found: 1 } }],
      first._rawModelParts,
      'test_user_groq_1'
    );

    assert.equal(second.text, 'Here is a quick IPL update.');
    assert.equal(second.toolCalls.length, 0);

    assert.equal(sentPayloads[0].url, 'https://api.groq.com/openai/v1/chat/completions');
    assert.equal(sentPayloads[0].body.model, 'openai/gpt-oss-120b');

    const followUpMessages = sentPayloads[1].body.messages;
    const assistantTurn = followUpMessages.find(m => m.role === 'assistant');
    const toolTurn = followUpMessages.find(m => m.role === 'tool');
    assert.equal(assistantTurn.tool_calls[0].id, 'call_news_1');
    assert.equal(toolTurn.tool_call_id, 'call_news_1');
  } finally {
    global.fetch = originalFetch;
    process.env = originalEnv;
  }
});

test('aiRouter routes to groq and falls back to openrouter when groq fails upstream', async () => {
  const originalEnv = { ...process.env };
  const originalFetch = global.fetch;

  global.fetch = async (url) => {
    if (String(url).includes('api.groq.com')) {
      return {
        ok: false,
        status: 429,
        statusText: 'Too Many Requests',
        json: async () => ({ error: { message: 'rate limit' } }),
      };
    }
    return {
      ok: true,
      status: 200,
      json: async () => ({
        choices: [{
          message: {
            role: 'assistant',
            content: 'Answered by OpenRouter fallback.',
          },
        }],
      }),
    };
  };

  try {
    process.env.AI_PROVIDER = 'groq';
    process.env.GROQ_API_KEY = 'gsk_test_key';
    process.env.OPENROUTER_API_KEY = 'sk-or-test-key';
    delete process.env.GEMINI_API_KEY;
    process.env.AI_FREE_DAILY_LIMIT = '50';

    const res = await routeRequest('Explain powerplay batting tactics in T20', [], 'test_user_router_or');
    assert.equal(res.success, true);
    assert.equal(res.source, 'openrouter');
    assert.equal(res.intent, 'COMPLEX_AI');
    assert.match(res.message, /OpenRouter fallback/i);
  } finally {
    global.fetch = originalFetch;
    process.env = originalEnv;
  }
});

test('OpenRouter service throws not configured when key missing and checkUsageLimit enforces limit', async () => {
  const originalEnv = { ...process.env };
  try {
    delete process.env.OPENROUTER_API_KEY;
    const service = getOpenRouterService();
    assert.equal(service.hasApiKey, false);
    await assert.rejects(
      () => service.chat([{ role: 'user', content: 'Hi' }], [], 'System', 'test_user_missing_key'),
      /not configured/i
    );

    process.env.AI_FREE_DAILY_LIMIT = '1';
    assert.equal(checkUsageLimit('limit_test_user'), true);
    assert.throws(() => checkUsageLimit('limit_test_user'), /limit reached/i);
  } finally {
    process.env = originalEnv;
  }
});

test('GET /api/ai/news route invokes getNews without ReferenceError', async () => {
  const aiRouter = require('../routes/ai');
  const newsLayer = aiRouter.stack.find(layer => layer.route?.path === '/news');
  assert.ok(newsLayer, '/news route is registered');

  const newsHandler = newsLayer.route.stack[newsLayer.route.stack.length - 1].handle;
  const originalKey = process.env.NEWS_API_KEY;
  delete process.env.NEWS_API_KEY;

  let statusCode = 200;
  let jsonBody = null;
  const req = { query: { q: 'ipl_test_fallback', limit: '2' } };
  const res = {
    status(code) { statusCode = code; return this; },
    json(payload) { jsonBody = payload; return this; },
  };

  try {
    await newsHandler(req, res);
    assert.equal(statusCode, 200);
    assert.ok(Array.isArray(jsonBody.articles));
    assert.equal(jsonBody.articles[0].title, 'Cricket News Unavailable');
  } finally {
    if (originalKey !== undefined) process.env.NEWS_API_KEY = originalKey;
  }
});

test('GeminiAIService falls back to gemini-3.5-flash-lite when configured model hits 429', async () => {
  const originalEnv = { ...process.env };
  const calledModels = [];

  try {
    process.env.GEMINI_API_KEY = 'test-gemini-key';
    process.env.GEMINI_MODEL = 'gemini-3.6-flash';
    process.env.AI_FREE_DAILY_LIMIT = '50';

    const gemini = new GeminiAIService();
    gemini.client = {
      models: {
        async generateContent({ model }) {
          calledModels.push(model);
          if (model === 'gemini-3.6-flash') {
            const err = new Error('429 RESOURCE_EXHAUSTED quota exceeded');
            err.status = 429;
            throw err;
          }
          return {
            candidates: [{ content: { parts: [{ text: 'Answered by lite fallback.' }] } }],
          };
        },
      },
    };

    const res = await gemini.chat(
      [{ role: 'user', content: 'Explain NRR briefly' }],
      [],
      'System',
      'test_gemini_model_fallback'
    );
    assert.equal(res.text, 'Answered by lite fallback.');
    assert.equal(res._model, 'gemini-3.5-flash-lite');
    assert.deepEqual(calledModels, ['gemini-3.6-flash', 'gemini-3.5-flash-lite']);
  } finally {
    process.env = originalEnv;
  }
});
