/**
 * Unified OpenAI-Compatible AI Service — powers Groq and OpenRouter via native fetch.
 */

try {
  require('dotenv').config();
} catch (_) {}

const { checkUsageLimit } = require('./usageLimit');

function buildOpenAIMessages(messages, systemPrompt) {
  const result = [];
  if (systemPrompt) {
    result.push({ role: 'system', content: systemPrompt });
  }
  for (const msg of messages) {
    result.push({
      role: msg.role === 'assistant' ? 'assistant' : 'user',
      content: msg.content,
    });
  }
  return result;
}

function buildOpenAITools(tools) {
  if (!Array.isArray(tools) || tools.length === 0) return [];
  return tools.map(tool => ({
    type: 'function',
    function: {
      name: tool.name,
      description: tool.description,
      parameters: tool.parameters,
    },
  }));
}

function parseAssistantMessage(assistantMessage) {
  const text = typeof assistantMessage?.content === 'string' ? assistantMessage.content : '';
  const rawToolCalls = Array.isArray(assistantMessage?.tool_calls) ? assistantMessage.tool_calls : [];

  const toolCalls = rawToolCalls.map(tc => {
    let parsedArgs = {};
    const rawArgs = tc.function?.arguments;
    if (typeof rawArgs === 'string' && rawArgs.trim()) {
      try {
        parsedArgs = JSON.parse(rawArgs);
      } catch (_) {
        parsedArgs = {};
      }
    } else if (rawArgs && typeof rawArgs === 'object') {
      parsedArgs = rawArgs;
    }

    return {
      id: tc.id,
      name: tc.function?.name || '',
      arguments: parsedArgs,
    };
  });

  const preservedMessage = {
    role: 'assistant',
    content: assistantMessage?.content ?? null,
  };
  if (rawToolCalls.length > 0) {
    preservedMessage.tool_calls = rawToolCalls;
  }

  return { text, toolCalls, preservedMessage };
}

class OpenAICompatService {
  constructor(options) {
    this.providerName = options.name;
    this.apiKeyEnv = options.apiKeyEnv;
    this.baseUrlEnv = options.baseUrlEnv;
    this.modelEnv = options.modelEnv;
    this.defaultBaseUrl = options.defaultBaseUrl;
    this.defaultModel = options.defaultModel;
    this.extraHeaders = options.extraHeaders || {};
    this.placeholders = new Set(['', ...(options.placeholders || [])]);
  }

  _getConfig() {
    const apiKey = (process.env[this.apiKeyEnv] || '').trim();
    const baseUrl = (process.env[this.baseUrlEnv] || this.defaultBaseUrl).trim().replace(/\/+$/, '');
    const model = (process.env[this.modelEnv] || this.defaultModel).trim();
    const timeoutMs = parseInt(process.env.AI_TIMEOUT_MS, 10) || 24000;
    return { apiKey, baseUrl, model, timeoutMs };
  }

  get hasApiKey() {
    const { apiKey } = this._getConfig();
    return Boolean(apiKey && !this.placeholders.has(apiKey));
  }

  async _sendRequest(conversationMessages, tools, { apiKey, baseUrl, model, timeoutMs }) {
    const payload = {
      model,
      messages: conversationMessages,
    };

    const openAITools = buildOpenAITools(tools);
    if (openAITools.length > 0) {
      payload.tools = openAITools;
    }

    const response = await fetch(`${baseUrl}/chat/completions`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${apiKey}`,
        ...this.extraHeaders,
      },
      body: JSON.stringify(payload),
      signal: AbortSignal.timeout(timeoutMs),
    });

    const data = await response.json().catch(() => ({}));
    if (!response.ok) {
      const apiMsg = data?.error?.message || response.statusText || `HTTP ${response.status}`;
      throw new Error(`${this.providerName} API error (${response.status}): ${apiMsg}`);
    }

    const assistantMessage = data.choices?.[0]?.message;
    if (!assistantMessage) {
      throw new Error(`${this.providerName} API returned no assistant choice`);
    }

    return parseAssistantMessage(assistantMessage);
  }

  async chat(messages, tools, systemPrompt, userId = null) {
    const config = this._getConfig();
    if (!config.apiKey || this.placeholders.has(config.apiKey)) {
      throw new Error(`AI service not configured. Set ${this.apiKeyEnv} in .env`);
    }

    checkUsageLimit(userId);

    const startTime = Date.now();
    const tag = this.providerName.toUpperCase();
    try {
      const conversationMessages = buildOpenAIMessages(messages, systemPrompt);
      const { text, toolCalls, preservedMessage } = await this._sendRequest(
        conversationMessages, tools, config
      );

      console.log(`[${tag} SERVICE] User: ${userId || 'anon'}, Model: ${config.model}, Time: ${Date.now() - startTime}ms, Status: SUCCESS`);
      return {
        text,
        toolCalls,
        _rawModelParts: [...conversationMessages, preservedMessage],
      };
    } catch (error) {
      console.error(`[${tag} SERVICE] User: ${userId || 'anon'}, Model: ${config.model}, Time: ${Date.now() - startTime}ms, Status: FAILED`);
      console.error(`❌ ${this.providerName} error:`, error.message);
      throw new Error('AI service temporarily unavailable');
    }
  }

  async continueWithToolResults(messages, tools, systemPrompt, toolCallResults, rawModelParts, userId = null) {
    const config = this._getConfig();
    if (!config.apiKey || this.placeholders.has(config.apiKey)) {
      throw new Error(`AI service not configured. Set ${this.apiKeyEnv} in .env`);
    }

    const startTime = Date.now();
    const tag = this.providerName.toUpperCase();
    try {
      const conversationMessages = Array.isArray(rawModelParts) && rawModelParts.length > 0
        ? [...rawModelParts]
        : buildOpenAIMessages(messages, systemPrompt);

      const lastAssistantMsg = [...conversationMessages].reverse().find(m => m.role === 'assistant');
      const lastToolCalls = Array.isArray(lastAssistantMsg?.tool_calls) ? lastAssistantMsg.tool_calls : [];

      toolCallResults.forEach((r, idx) => {
        const toolCallId = r.id || lastToolCalls[idx]?.id || `call_${idx}`;
        conversationMessages.push({
          role: 'tool',
          tool_call_id: toolCallId,
          content: JSON.stringify(r.result),
        });
      });

      const { text, toolCalls, preservedMessage } = await this._sendRequest(
        conversationMessages, tools, config
      );

      console.log(`[${tag} SERVICE] User: ${userId || 'anon'}, Model: ${config.model} (Continue), Time: ${Date.now() - startTime}ms, Status: SUCCESS`);
      return {
        text,
        toolCalls,
        _rawModelParts: [...conversationMessages, preservedMessage],
      };
    } catch (error) {
      console.error(`[${tag} SERVICE] User: ${userId || 'anon'}, Model: ${config.model} (Continue), Time: ${Date.now() - startTime}ms, Status: FAILED`);
      console.error(`❌ ${this.providerName} continuation error:`, error.message);
      throw new Error('AI service temporarily unavailable');
    }
  }
}

const GROQ_CONFIG = {
  name: 'Groq',
  apiKeyEnv: 'GROQ_API_KEY',
  baseUrlEnv: 'GROQ_BASE_URL',
  modelEnv: 'GROQ_MODEL',
  defaultBaseUrl: 'https://api.groq.com/openai/v1',
  defaultModel: 'openai/gpt-oss-120b',
  placeholders: ['your_groq_api_key', 'your_groq_api_key_here'],
};

const OPENROUTER_CONFIG = {
  name: 'OpenRouter',
  apiKeyEnv: 'OPENROUTER_API_KEY',
  baseUrlEnv: 'OPENROUTER_BASE_URL',
  modelEnv: 'OPENROUTER_MODEL',
  defaultBaseUrl: 'https://openrouter.ai/api/v1',
  defaultModel: 'openrouter/free',
  placeholders: ['your_openrouter_api_key', 'your_openrouter_api_key_here'],
  extraHeaders: {
    'HTTP-Referer': 'https://scorepartner.in',
    'X-Title': 'ScorePartner AI',
  },
};

const NVIDIA_CONFIG = {
  name: 'NVIDIA',
  apiKeyEnv: 'NVIDIA_API_KEY',
  baseUrlEnv: 'NVIDIA_BASE_URL',
  modelEnv: 'NVIDIA_MODEL',
  defaultBaseUrl: 'https://integrate.api.nvidia.com/v1',
  defaultModel: 'nvidia/nemotron-3.5-lightning-30b-a3b',
  placeholders: ['your_nvidia_api_key', 'your_nvidia_api_key_here'],
};

const ZHIPU_CONFIG = {
  name: 'Zhipu',
  apiKeyEnv: 'ZHIPU_API_KEY',
  baseUrlEnv: 'ZHIPU_BASE_URL',
  modelEnv: 'ZHIPU_MODEL',
  defaultBaseUrl: 'https://api.z.ai/api/paas/v4',
  defaultModel: 'glm-4.7-flash',
  placeholders: ['your_zhipu_api_key', 'your_zhipu_api_key_here'],
};

const _instances = {};
function _getServiceInstance(key, config) {
  if (!_instances[key]) {
    _instances[key] = new OpenAICompatService(config);
  }
  return _instances[key];
}

const getGroqService = () => _getServiceInstance('groq', GROQ_CONFIG);
const getOpenRouterService = () => _getServiceInstance('openrouter', OPENROUTER_CONFIG);
const getNvidiaService = () => _getServiceInstance('nvidia', NVIDIA_CONFIG);
const getZhipuService = () => _getServiceInstance('zhipu', ZHIPU_CONFIG);

module.exports = {
  OpenAICompatService,
  getGroqService,
  getOpenRouterService,
  getNvidiaService,
  getZhipuService,
};
