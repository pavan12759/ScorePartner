const test = require('node:test');
const assert = require('node:assert/strict');
const { KimiAIService } = require('../services/ai/kimiService');
const { getGeminiService } = require('../services/ai/geminiService');
const { routeRequest } = require('../services/ai/aiRouter');
const { checkUsageLimit } = require('../services/ai/usageLimit');

test('KimiAIService preserves reasoning_content and tool_calls across tool continuation', async () => {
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
              reasoning_content: 'Need to check cricket news first.',
              content: '',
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
            reasoning_content: 'Summarized the headlines.',
            content: 'Here is a quick IPL update.',
          },
        }],
      }),
    };
  };

  try {
    process.env.KIMI_API_KEY = 'sk-ms-test-key';
    process.env.KIMI_BASE_URL = 'https://api.moonshot.ai/v1';
    process.env.KIMI_MODEL = 'kimi-k3';
    process.env.KIMI_REASONING_EFFORT = 'low';
    process.env.AI_FREE_DAILY_LIMIT = '50';

    const service = new KimiAIService();
    const first = await service.chat(
      [{ role: 'user', content: 'Summarize recent IPL strategy trends' }],
      [{ name: 'getCricketNews', description: 'Get cricket news', parameters: { type: 'object', properties: {} } }],
      'You are ScorePartner AI.',
      'test_user_kimi_1'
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
      'test_user_kimi_1'
    );

    assert.equal(second.text, 'Here is a quick IPL update.');
    assert.equal(second.toolCalls.length, 0);

    // Verify 2nd payload preserved reasoning_content, tool_calls, and tool message
    assert.equal(sentPayloads[0].url, 'https://api.moonshot.ai/v1/chat/completions');
    assert.equal(sentPayloads[0].body.reasoning_effort, 'low');

    const followUpMessages = sentPayloads[1].body.messages;
    const assistantTurn = followUpMessages.find(m => m.role === 'assistant');
    const toolTurn = followUpMessages.find(m => m.role === 'tool');
    assert.equal(assistantTurn.reasoning_content, 'Need to check cricket news first.');
    assert.equal(assistantTurn.tool_calls[0].id, 'call_news_1');
    assert.equal(toolTurn.tool_call_id, 'call_news_1');
  } finally {
    global.fetch = originalFetch;
    process.env = originalEnv;
  }
});

test('aiRouter routes COMPLEX_AI to kimi when AI_PROVIDER=kimi', async () => {
  const originalEnv = { ...process.env };
  const originalFetch = global.fetch;

  global.fetch = async () => ({
    ok: true,
    status: 200,
    json: async () => ({
      choices: [{
        message: {
          role: 'assistant',
          reasoning_content: 'Explaining powerplay tactics.',
          content: 'Teams attack during powerplay overs to maximize runs.',
        },
      }],
    }),
  });

  try {
    process.env.AI_PROVIDER = 'kimi';
    process.env.KIMI_API_KEY = 'sk-ms-test-key';
    process.env.KIMI_MODEL = 'kimi-k3';
    process.env.AI_FREE_DAILY_LIMIT = '50';

    const res = await routeRequest('Explain powerplay batting tactics in T20', [], 'test_user_router_1');
    assert.equal(res.success, true);
    assert.equal(res.source, 'kimi');
    assert.equal(res.intent, 'COMPLEX_AI');
    assert.match(res.message, /powerplay/i);
  } finally {
    global.fetch = originalFetch;
    process.env = originalEnv;
  }
});

test('KimiAIService throws not configured when key missing and checkUsageLimit enforces limit', async () => {
  const originalEnv = { ...process.env };
  try {
    delete process.env.KIMI_API_KEY;
    const service = new KimiAIService();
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

test('aiRouter falls back to Gemini when Kimi fails upstream', async () => {
  const originalEnv = { ...process.env };
  const originalFetch = global.fetch;
  const gemini = getGeminiService();
  const originalGeminiChat = gemini.chat.bind(gemini);

  global.fetch = async () => ({
    ok: false,
    status: 429,
    statusText: 'Too Many Requests',
    json: async () => ({ error: { message: 'insufficient balance' } }),
  });
  gemini.chat = async () => ({ text: 'Fallback from Gemini works.', toolCalls: [], _rawModelParts: [] });

  try {
    process.env.AI_PROVIDER = 'kimi';
    process.env.KIMI_API_KEY = 'sk-ms-test-key';
    process.env.GEMINI_API_KEY = 'test-gemini-key';
    process.env.AI_FREE_DAILY_LIMIT = '50';

    const res = await routeRequest('Compare batting first vs chasing in T20', [], 'test_user_fallback');
    assert.equal(res.success, true);
    assert.equal(res.source, 'gemini');
    assert.equal(res.message, 'Fallback from Gemini works.');
  } finally {
    gemini.chat = originalGeminiChat;
    global.fetch = originalFetch;
    process.env = originalEnv;
  }
});
