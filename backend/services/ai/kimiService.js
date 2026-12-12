/**
 * Kimi (Moonshot AI) Service — OpenAI-compatible chat & tool-calling wrapper.
 * Preserves assistant reasoning_content across tool-call turns as required by Kimi K3 models.
 */

const { checkUsageLimit } = require('./usageLimit');

const DEFAULT_BASE_URL = 'https://api.moonshot.ai/v1';
const DEFAULT_MODEL = 'kimi-k3';
const DEFAULT_REASONING_EFFORT = 'low';
const PLACEHOLDER_KEYS = new Set(['', 'your_kimi_api_key', 'your_kimi_api_key_here']);

function getConfig() {
  const apiKey = (process.env.KIMI_API_KEY || '').trim();
  const baseUrl = (process.env.KIMI_BASE_URL || DEFAULT_BASE_URL).trim().replace(/\/+$/, '');
  const model = (process.env.KIMI_MODEL || DEFAULT_MODEL).trim();
  const reasoningEffort = (process.env.KIMI_REASONING_EFFORT || DEFAULT_REASONING_EFFORT).trim();
  const timeoutMs = parseInt(process.env.KIMI_TIMEOUT_MS, 10) || 24000;
  return { apiKey, baseUrl, model, reasoningEffort, timeoutMs };
}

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

  // Preserve reasoning_content and tool_calls verbatim for subsequent tool-result turns
  const preservedMessage = {
    role: 'assistant',
    content: assistantMessage?.content ?? null,
  };
  if (assistantMessage?.reasoning_content !== undefined) {
    preservedMessage.reasoning_content = assistantMessage.reasoning_content;
  }
  if (rawToolCalls.length > 0) {
    preservedMessage.tool_calls = rawToolCalls;
  }

  return { text, toolCalls, preservedMessage };
}

class KimiAIService {
  get hasApiKey() {
    const { apiKey } = getConfig();
    return Boolean(apiKey && !PLACEHOLDER_KEYS.has(apiKey));
  }

  async _sendRequest(conversationMessages, tools, { apiKey, baseUrl, model, reasoningEffort, timeoutMs }) {
    const payload = {
      model,
      messages: conversationMessages,
    };

    if (reasoningEffort) {
      payload.reasoning_effort = reasoningEffort;
    }

    const openAITools = buildOpenAITools(tools);
    if (openAITools.length > 0) {
      payload.tools = openAITools;
    }

    const response = await fetch(`${baseUrl}/chat/completions`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${apiKey}`,
      },
      body: JSON.stringify(payload),
      signal: AbortSignal.timeout(timeoutMs),
    });

    const data = await response.json().catch(() => ({}));
    if (!response.ok) {
      const apiMsg = data?.error?.message || response.statusText || `HTTP ${response.status}`;
      throw new Error(`Kimi API error (${response.status}): ${apiMsg}`);
    }

    const assistantMessage = data.choices?.[0]?.message;
    if (!assistantMessage) {
      throw new Error('Kimi API returned no assistant choice');
    }

    return parseAssistantMessage(assistantMessage);
  }

  async chat(messages, tools, systemPrompt, userId = null) {
    const config = getConfig();
    if (!config.apiKey || PLACEHOLDER_KEYS.has(config.apiKey)) {
      throw new Error('AI service not configured. Set KIMI_API_KEY in .env');
    }

    checkUsageLimit(userId);

    const startTime = Date.now();
    try {
      const conversationMessages = buildOpenAIMessages(messages, systemPrompt);
      const { text, toolCalls, preservedMessage } = await this._sendRequest(
        conversationMessages, tools, config
      );

      console.log(`[KIMI SERVICE] User: ${userId || 'anon'}, Model: ${config.model}, Time: ${Date.now() - startTime}ms, Status: SUCCESS`);
      return {
        text,
        toolCalls,
        _rawModelParts: [...conversationMessages, preservedMessage],
      };
    } catch (error) {
      console.error(`[KIMI SERVICE] User: ${userId || 'anon'}, Model: ${config.model}, Time: ${Date.now() - startTime}ms, Status: FAILED`);
      console.error('❌ Kimi AI error:', error.message);
      throw new Error('AI service temporarily unavailable');
    }
  }

  async continueWithToolResults(messages, tools, systemPrompt, toolCallResults, rawModelParts, userId = null) {
    const config = getConfig();
    if (!config.apiKey || PLACEHOLDER_KEYS.has(config.apiKey)) {
      throw new Error('AI service not configured. Set KIMI_API_KEY in .env');
    }

    const startTime = Date.now();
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

      console.log(`[KIMI SERVICE] User: ${userId || 'anon'}, Model: ${config.model} (Continue), Time: ${Date.now() - startTime}ms, Status: SUCCESS`);
      return {
        text,
        toolCalls,
        _rawModelParts: [...conversationMessages, preservedMessage],
      };
    } catch (error) {
      console.error(`[KIMI SERVICE] User: ${userId || 'anon'}, Model: ${config.model} (Continue), Time: ${Date.now() - startTime}ms, Status: FAILED`);
      console.error('❌ Kimi continuation error:', error.message);
      throw new Error('AI service temporarily unavailable');
    }
  }
}

let _instance = null;
function getKimiService() {
  try {
    require('dotenv').config();
  } catch (_) {}
  if (!_instance) {
    _instance = new KimiAIService();
  }
  return _instance;
}

module.exports = { KimiAIService, getKimiService };
