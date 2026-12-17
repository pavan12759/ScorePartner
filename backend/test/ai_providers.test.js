const test = require('node:test');
const assert = require('node:assert/strict');
const { getGroqService, getOpenRouterService, getNvidiaService, getZhipuService } = require('../services/ai/openAICompatService');
const {
  getGeminiService,
  GeminiAIService,
  buildPerformerPosterPrompt,
  stripBase64DataUrl,
} = require('../services/ai/geminiService');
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
    delete process.env.NVIDIA_API_KEY;
    delete process.env.ZHIPU_API_KEY;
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

test('aiRouter disconnects Gemini from AI chat even when AI_PROVIDER=gemini', async () => {
  const originalEnv = { ...process.env };
  const originalFetch = global.fetch;

  const calledUrls = [];
  global.fetch = async (url) => {
    calledUrls.push(String(url));
    return {
      ok: true,
      status: 200,
      json: async () => ({
        choices: [{
          message: {
            role: 'assistant',
            content: 'Answered by Groq without Gemini.',
          },
        }],
      }),
    };
  };

  try {
    process.env.AI_PROVIDER = 'gemini';
    process.env.GEMINI_API_KEY = 'test-gemini-key';
    process.env.GROQ_API_KEY = 'gsk_test_key';
    delete process.env.NVIDIA_API_KEY;
    delete process.env.ZHIPU_API_KEY;
    process.env.AI_FREE_DAILY_LIMIT = '50';

    const res = await routeRequest('Analyze how spin bowlers adapt in dew conditions', [], 'test_user_no_gemini_chat');
    assert.equal(res.success, true);
    assert.equal(res.source, 'groq');
    assert.equal(res.intent, 'COMPLEX_AI');
    assert.match(res.message, /Groq without Gemini/i);
    assert.ok(calledUrls.some(u => u.includes('api.groq.com')));
  } finally {
    global.fetch = originalFetch;
    process.env = originalEnv;
  }
});

test('aiRouter routes to NVIDIA NIM and falls back to Groq on upstream error', async () => {
  const originalEnv = { ...process.env };
  const originalFetch = global.fetch;

  const calledUrls = [];
  global.fetch = async (url, options) => {
    const u = String(url);
    calledUrls.push(u);
    if (u.includes('integrate.api.nvidia.com')) {
      const body = JSON.parse(options.body);
      assert.equal(body.model, 'nvidia/nemotron-3.5-lightning-30b-a3b');
      if (calledUrls.length === 1) {
        return {
          ok: true,
          status: 200,
          json: async () => ({
            choices: [{ message: { role: 'assistant', content: 'Answered by NVIDIA NIM.' } }],
          }),
        };
      }
      return {
        ok: false,
        status: 503,
        statusText: 'Service Unavailable',
        json: async () => ({ error: { message: 'overloaded' } }),
      };
    }
    return {
      ok: true,
      status: 200,
      json: async () => ({
        choices: [{ message: { role: 'assistant', content: 'Recovered by Groq fallback.' } }],
      }),
    };
  };

  try {
    process.env.AI_PROVIDER = 'nvidia';
    process.env.NVIDIA_API_KEY = 'nvapi_test_key';
    process.env.NVIDIA_BASE_URL = 'https://integrate.api.nvidia.com/v1';
    process.env.NVIDIA_MODEL = 'nvidia/nemotron-3.5-lightning-30b-a3b';
    process.env.GROQ_API_KEY = 'gsk_test_key';
    process.env.AI_FREE_DAILY_LIMIT = '50';

    const nvidiaService = getNvidiaService();
    assert.equal(nvidiaService.hasApiKey, true);

    const first = await routeRequest('Suggest powerplay bowling plans', [], 'test_user_nvidia_1');
    assert.equal(first.success, true);
    assert.equal(first.source, 'nvidia');
    assert.match(first.message, /NVIDIA NIM/i);

    const fallback = await routeRequest('Suggest death overs field placements', [], 'test_user_nvidia_2');
    assert.equal(fallback.success, true);
    assert.equal(fallback.source, 'groq');
    assert.match(fallback.message, /Groq fallback/i);
  } finally {
    global.fetch = originalFetch;
    process.env = originalEnv;
  }
});

test('aiRouter routes to Zhipu when configured as AI_PROVIDER and includes current date in prompt', async () => {
  const originalEnv = { ...process.env };
  const originalFetch = global.fetch;

  let systemMessageContent = '';
  global.fetch = async (url, options) => {
    assert.match(String(url), /api\.z\.ai\/api\/paas\/v4\/chat\/completions/);
    const body = JSON.parse(options.body);
    assert.equal(body.model, 'glm-4.7-flash');
    systemMessageContent = body.messages.find(m => m.role === 'system')?.content || '';
    return {
      ok: true,
      status: 200,
      json: async () => ({
        choices: [{ message: { role: 'assistant', content: 'Answered by Zhipu GLM.' } }],
      }),
    };
  };

  try {
    process.env.AI_PROVIDER = 'zhipu';
    process.env.ZHIPU_API_KEY = 'zhipu_test_key';
    process.env.ZHIPU_BASE_URL = 'https://api.z.ai/api/paas/v4';
    process.env.ZHIPU_MODEL = 'glm-4.7-flash';
    process.env.AI_FREE_DAILY_LIMIT = '50';

    assert.equal(getZhipuService().hasApiKey, true);
    const res = await routeRequest('Suggest field setting for death bowling', [], 'test_user_zhipu_1');
    assert.equal(res.success, true);
    assert.equal(res.source, 'zhipu');
    assert.match(res.message, /Zhipu GLM/i);
    assert.match(systemMessageContent, /Today's date \(IST\):/i);
    assert.match(systemMessageContent, new RegExp(String(new Date().getFullYear())));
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

test('newsService filters [Removed] entries, cleans content, and falls back to cricket RSS on NewsAPI error', async () => {
  const { getNews } = require('../services/ai/newsService');
  const originalKey = process.env.NEWS_API_KEY;
  process.env.NEWS_API_KEY = 'test-news-key';

  try {
    const cleanArticles = await getNews('cricket', 2, {
      httpGetJson: async () => ({
        status: 'ok',
        articles: [
          {
            title: '[Removed]',
            description: '[Removed]',
            url: 'https://removed.com',
          },
          {
            title: 'Australia clinches thriller in Adelaide',
            description: 'Fast bowlers set up victory on day five.',
            content: 'Australia bowled out visitors in final session. [+1234 chars]',
            author: 'Cricket Desk',
            source: { name: 'ABC Sport' },
            url: 'https://example.com/aus-win',
            publishedAt: '2026-12-12T05:00:00Z',
            urlToImage: 'https://example.com/aus.jpg',
          },
        ],
      }),
    });

    assert.equal(cleanArticles.length, 1);
    assert.equal(cleanArticles[0].title, 'Australia clinches thriller in Adelaide');
    assert.equal(cleanArticles[0].content, 'Australia bowled out visitors in final session.');
    assert.equal(cleanArticles[0].author, 'Cricket Desk');
    assert.equal(cleanArticles[0].imageUrl, 'https://example.com/aus.jpg');

    const rssArticles = await getNews('cricket', 2, {
      httpGetJson: async () => ({ status: 'error', code: 'rateLimited', message: 'Too many requests' }),
      httpGetText: async (url) => {
        if (url.includes('espncricinfo')) {
          return `
            <rss><channel>
              <item>
                <title><![CDATA[England name Test squad for winter tour]]></title>
                <description><![CDATA[Selectors recall pace attack for overseas series.]]></description>
                <link>https://www.espncricinfo.com/story/england-squad</link>
                <pubDate>Sat, 12 Dec 2026 06:00:00 GMT</pubDate>
                <media:thumbnail url="https://img1.hscicdn.com/image/eng.jpg" />
              </item>
            </channel></rss>
          `;
        }
        return '<rss><channel></channel></rss>';
      },
    });

    assert.equal(rssArticles.length, 1);
    assert.equal(rssArticles[0].title, 'England name Test squad for winter tour');
    assert.equal(rssArticles[0].source, 'ESPNcricinfo');
    assert.equal(rssArticles[0].imageUrl, 'https://img1.hscicdn.com/image/eng.jpg');
  } finally {
    if (originalKey === undefined) {
      delete process.env.NEWS_API_KEY;
    } else {
      process.env.NEWS_API_KEY = originalKey;
    }
  }
});

test('GeminiAIService.generatePerformerPoster strips data URL, retries on 404/429, and returns generated image', async () => {
  const originalKey = process.env.GEMINI_API_KEY;
  const originalImageModel = process.env.GEMINI_IMAGE_MODEL;
  delete process.env.GEMINI_API_KEY;
  delete process.env.GEMINI_IMAGE_MODEL;

  try {
    assert.equal(stripBase64DataUrl('data:image/jpeg;base64,ABC123 '), 'ABC123');
    const prompt = buildPerformerPosterPrompt({
      playerName: 'Virat Kohli',
      teamName: 'Royal Challengers',
      tournamentName: 'Champions Cup',
      location: 'Bengaluru',
      awardTitle: 'ORANGE CAP',
      statText: '512 RUNS',
      style: 'collectible_3d',
      hasPhoto: true,
    });
    assert.match(prompt, /Virat Kohli/);
    assert.match(prompt, /ORANGE CAP/);
    assert.match(prompt, /512 RUNS/);

    const attemptedModels = [];
    let sentParts = null;
    const service = new GeminiAIService();
    service.client = {
      models: {
        generateContent: async ({ model, contents, config }) => {
          attemptedModels.push(model);
          sentParts = contents[0].parts;
          assert.deepEqual(config.responseModalities, ['TEXT', 'IMAGE']);
          if (model === 'gemini-2.5-flash-image') {
            const err = new Error('429 RESOURCE_EXHAUSTED quota');
            err.status = 429;
            throw err;
          }
          return {
            candidates: [{
              content: {
                parts: [
                  { text: 'Poster ready' },
                  { inlineData: { data: 'POSTER_PNG_BASE64', mimeType: 'image/png' } },
                ],
              },
            }],
          };
        },
      },
    };

    const result = await service.generatePerformerPoster({
      playerName: 'Virat Kohli',
      teamName: 'Royal Challengers',
      tournamentName: 'Champions Cup',
      awardTitle: 'ORANGE CAP',
      statText: '512 RUNS',
      style: 'collectible_3d',
      imageBase64: 'data:image/png;base64,RAW_PHOTO_B64',
      mimeType: 'image/png',
    }, 'poster_test_user');

    assert.deepEqual(attemptedModels, ['gemini-2.5-flash-image', 'gemini-3-pro-image-preview']);
    assert.equal(sentParts[1].inlineData.data, 'RAW_PHOTO_B64');
    assert.equal(result.imageBase64, 'POSTER_PNG_BASE64');
    assert.equal(result.mimeType, 'image/png');
    assert.equal(result.model, 'gemini-3-pro-image-preview');
  } finally {
    if (originalKey === undefined) delete process.env.GEMINI_API_KEY;
    else process.env.GEMINI_API_KEY = originalKey;
    if (originalImageModel === undefined) delete process.env.GEMINI_IMAGE_MODEL;
    else process.env.GEMINI_IMAGE_MODEL = originalImageModel;
  }
});

test('classifyIntent sends general non-cricket questions to COMPLEX_AI without DB/RAG hijacking', () => {
  const { classifyIntent } = require('../services/ai/intentClassifier');

  // General ChatGPT/Claude-style prompts must reach the full LLM
  assert.equal(classifyIntent('find the area of a circle'), 'COMPLEX_AI');
  assert.equal(classifyIntent('show me how binary search works in Python'), 'COMPLEX_AI');
  assert.equal(classifyIntent('how do i write a professional email'), 'COMPLEX_AI');
  assert.equal(classifyIntent('how to add two numbers in javascript'), 'COMPLEX_AI');
  assert.equal(classifyIntent('write a news headline for a science discovery'), 'COMPLEX_AI');
  assert.equal(classifyIntent('what is date of today'), 'COMPLEX_AI');

  // Explicit ScorePartner intents stay fast and accurate
  assert.equal(classifyIntent('show my tournaments'), 'APP_DATA_USER_TOURNAMENTS');
  assert.equal(classifyIntent('find player Virat'), 'APP_DATA_SEARCH_PLAYER');
  assert.equal(classifyIntent('how do i create a tournament?'), 'RAG_KNOWLEDGE');
  assert.equal(classifyIntent('latest cricket news'), 'NEWS');
});
