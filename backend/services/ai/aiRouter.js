/**
 * Smart AI Router for ScorePartner.
 * Intercepts AI requests, classifies intent, and routes to local, DB, RAG, or Gemini endpoints.
 */

const { classifyIntent } = require('./intentClassifier');
const { retrieveAnswer } = require('./ragService');
const { getNews } = require('./newsService');
const { buildResponse, buildErrorResponse } = require('./responseBuilder');
const { executeTool, toolDefinitions } = require('./aiTools');
const { getGroqService, getOpenRouterService, getNvidiaService, getZhipuService } = require('./openAICompatService');

const PROVIDER_ORDER = ['nvidia', 'groq', 'zhipu', 'openrouter'];

function getServiceForProvider(name) {
  switch (name) {
    case 'nvidia': return getNvidiaService();
    case 'zhipu': return getZhipuService();
    case 'openrouter': return getOpenRouterService();
    case 'groq':
    default: return getGroqService();
  }
}

function getProviderCandidates() {
  const preferred = (process.env.AI_PROVIDER || 'nvidia').toLowerCase().trim();
  const primaryName = PROVIDER_ORDER.includes(preferred) ? preferred : 'nvidia';
  const orderedNames = [primaryName, ...PROVIDER_ORDER.filter(p => p !== primaryName)];

  const entries = orderedNames.map(name => ({
    provider: name,
    service: getServiceForProvider(name),
  }));

  const configured = entries.filter(e => e.service.hasApiKey);
  return configured.length > 0 ? configured : [entries[0]];
}

async function runComplexAIWithProvider(provider, service, messages, userId) {
  const systemPrompt = buildSystemPrompt();
  let result = await service.chat(messages, toolDefinitions, systemPrompt, userId);

  let maxToolRounds = 3;
  while (result.toolCalls && result.toolCalls.length > 0 && maxToolRounds > 0) {
    maxToolRounds--;

    const toolResults = [];
    for (const toolCall of result.toolCalls) {
      console.log(`🔧 AI tool call: ${toolCall.name}(${JSON.stringify(toolCall.arguments)})`);

      try {
        const toolResult = await executeTool(toolCall.name, toolCall.arguments, userId);
        toolResults.push({
          id: toolCall.id,
          name: toolCall.name,
          args: toolCall.arguments,
          result: toolResult,
        });
        console.log(`✅ Tool ${toolCall.name} returned ${JSON.stringify(toolResult).length} bytes`);
      } catch (toolError) {
        console.error(`❌ Tool ${toolCall.name} error:`, toolError.message);
        toolResults.push({
          id: toolCall.id,
          name: toolCall.name,
          args: toolCall.arguments,
          result: { error: 'Failed to execute search. Please try again.' },
        });
      }
    }

    const rawModelParts = result._rawModelParts;
    const preferredModel = result._model || null;
    result = await service.continueWithToolResults(
      messages, toolDefinitions, systemPrompt, toolResults, rawModelParts, userId, preferredModel
    );
  }

  return { provider, result };
}

const SYSTEM_PROMPT = `You are ScorePartner AI — a full-capability general-purpose AI assistant (like ChatGPT and Claude) built into the ScorePartner app.

## Your Identity & Scope
- You can answer ANY question the user asks on ANY topic: general knowledge, science, math, coding & debugging, writing, summarizing, translation, study help, productivity, everyday questions, history, business, and cricket.
- NEVER refuse a question because it is not about cricket or ScorePartner. Be helpful, smart, direct, and conversational on every topic.

## Tool & ScorePartner Data Rules
1. **Only call ScorePartner tools when needed**:
   - Call ScorePartner database tools (searchMatches, searchPlayers, searchTeams, searchTournaments, getUserMatches, getUserTeams, getUserTournaments, getMatchById, getPlayerById, getTeamById, getTournamentById) ONLY when the user asks about matches, players, teams, or tournaments inside ScorePartner.
   - Call getCricketNews ONLY when the user asks for recent/latest cricket news.
   - For all general questions (coding, math, science, GK, writing, explanations, date/time, famous people, advice), answer directly using your knowledge WITHOUT calling ScorePartner tools.
2. **ScorePartner entity markers** (when returning ScorePartner DB items or news from tools, ALWAYS include):
   - For matches: [MATCH:id:Team1 vs Team2]
   - For players: [PLAYER:id:PlayerName]
   - For teams: [TEAM:id:TeamName]
   - For tournaments: [TOURNAMENT:id:TournamentName]
   - For news: [NEWS:url:headline]
3. NEVER fabricate ScorePartner DB records or IDs. If a ScorePartner database search returns nothing, say you couldn't find that record in ScorePartner.

## Style
- Give clear, accurate, well-structured answers like ChatGPT or Claude.
- Keep answers concise on simple queries and thorough when asked for explanations or code.`;

function buildSystemPrompt(now = new Date()) {
  const istDate = new Intl.DateTimeFormat('en-IN', {
    timeZone: 'Asia/Kolkata',
    weekday: 'long',
    year: 'numeric',
    month: 'long',
    day: 'numeric',
  }).format(now);
  const istTime = new Intl.DateTimeFormat('en-IN', {
    timeZone: 'Asia/Kolkata',
    hour: '2-digit',
    minute: '2-digit',
    hour12: true,
  }).format(now);

  return `${SYSTEM_PROMPT}\n\n## Current Date & Time\n- Today's date (IST): ${istDate} (${istTime} IST).\n- Always use this current date directly when asked for today's date, current year, or recent/upcoming fixtures.`;
}


async function routeRequest(message, conversationHistory, userId) {
  try {
    const intent = classifyIntent(message);
    const activeProvider = getProviderCandidates()[0]?.provider || 'nvidia';
    console.log(`[AI ROUTER] Intent: ${intent}, LLM provider: ${activeProvider}, LLM call: ${intent === 'COMPLEX_AI' ? 'YES' : 'NO'}`);

    // ==========================================
    // 1. LOCAL GREETING
    // ==========================================
    if (intent === 'LOCAL_GREETING') {
      return buildResponse({
        source: 'local',
        intent,
        message: "Hi! 👋 I'm ScorePartner AI. Ask me anything — general questions, coding, math, writing, or live cricket matches, players, teams, tournaments, and news."
      });
    }

    // ==========================================
    // 2. RAG OR CRICKET BASIC
    // ==========================================
    if (intent === 'RAG_KNOWLEDGE' || intent === 'CRICKET_BASIC') {
      const ragAnswer = retrieveAnswer(message);
      if (ragAnswer) {
        return buildResponse({
          source: 'rag',
          intent,
          message: ragAnswer
        });
      }
      // If RAG didn't find a direct match, let it fall through to COMPLEX_AI
    }

    // ==========================================
    // 3. NEWS
    // ==========================================
    if (intent === 'NEWS') {
      const articles = await getNews('cricket', 5);
      if (articles && articles.length > 0) {
        let text = "Here is the latest cricket news:\n\n";
        const entities = [];
        const actions = [];

        articles.forEach(a => {
          text += `• ${a.title}\n`;
          entities.push({ type: 'news', id: a.url, title: a.title });
          actions.push({ type: 'open_news', entityId: a.url, label: 'Read Full News →' });
        });

        return buildResponse({
          source: 'news',
          intent,
          message: text.trim(),
          entities,
          actions,
          raw: text.trim()
        });
      }
    }

    // ==========================================
    // 4. GENERIC ENTITY PROMPTS (no specific name given)
    // ==========================================
    if (intent === 'APP_DATA_GENERIC_PLAYER') {
      return buildResponse({
        source: 'local',
        intent,
        message: "Sure! Tell me the player's name and I'll search for them. For example: \"Find Virat\" or \"Search player Rohit\"."
      });
    }
    if (intent === 'APP_DATA_GENERIC_TEAM') {
      return buildResponse({
        source: 'local',
        intent,
        message: "Sure! Tell me the team name and I'll look it up. For example: \"Find team Mumbai Warriors\" or \"Search team Thunder\"."
      });
    }
    if (intent === 'APP_DATA_GENERIC_TOURNAMENT') {
      return buildResponse({
        source: 'local',
        intent,
        message: "Sure! Tell me the tournament name and I'll find it. For example: \"Find tournament Premier League\" or \"Search league Cricket Cup\"."
      });
    }

    // ==========================================
    // 5. APP DATA (Firebase Direct)
    // ==========================================
    if (intent.startsWith('APP_DATA')) {
      let toolResult = null;
      let resultText = '';
      
      const queryMatch = message.match(/(?:find|search(?: for)?|show) (?:player|team|tournament )?(.+)/i);
      const queryParam = queryMatch ? queryMatch[1].trim() : '';

      switch (intent) {
        case 'APP_DATA_USER_MATCHES':
          toolResult = await executeTool('getUserMatches', { limit: 5 }, userId);
          resultText = "Here are your matches:";
          break;
        case 'APP_DATA_USER_TOURNAMENTS':
          toolResult = await executeTool('getUserTournaments', { limit: 5 }, userId);
          resultText = "Here are your tournaments:";
          break;
        case 'APP_DATA_USER_TEAMS':
          toolResult = await executeTool('getUserTeams', { limit: 5 }, userId);
          resultText = "Here are your teams:";
          break;
        case 'APP_DATA_LIVE_MATCHES':
          toolResult = await executeTool('searchMatches', { query: '', status: 'live', limit: 5 }, userId);
          resultText = "Here are the live matches:";
          break;
        case 'APP_DATA_UPCOMING_MATCHES':
          toolResult = await executeTool('searchMatches', { query: '', status: 'upcoming', limit: 5 }, userId);
          resultText = "Here are the upcoming matches:";
          break;
        case 'APP_DATA_RECENT_MATCHES':
          toolResult = await executeTool('searchMatches', { query: '', status: 'all', limit: 10 }, userId);
          resultText = "Here are the recent matches:";
          break;
        case 'APP_DATA_SEARCH_PLAYER':
          toolResult = await executeTool('searchPlayers', { query: queryParam, limit: 5 }, userId);
          resultText = `Here is what I found for player "${queryParam}":`;
          break;
        case 'APP_DATA_SEARCH_TEAM':
          toolResult = await executeTool('searchTeams', { query: queryParam, limit: 5 }, userId);
          resultText = `Here is what I found for team "${queryParam}":`;
          break;
        case 'APP_DATA_SEARCH_TOURNAMENT':
          toolResult = await executeTool('searchTournaments', { query: queryParam, limit: 5 }, userId);
          resultText = `Here is what I found for tournament "${queryParam}":`;
          break;
        case 'APP_DATA_SEARCH_GENERAL':
        default:
          // Try players first, then teams, etc.
          const players = await executeTool('searchPlayers', { query: queryParam, limit: 3 }, userId);
          const teams = await executeTool('searchTeams', { query: queryParam, limit: 3 }, userId);
          
          if (players.found > 0) {
            toolResult = players;
            resultText = `Here are the players I found for "${queryParam}":`;
          } else if (teams.found > 0) {
            toolResult = teams;
            resultText = `Here are the teams I found for "${queryParam}":`;
          } else {
            const matches = await executeTool('searchMatches', { query: queryParam, limit: 3 }, userId);
            toolResult = matches;
            resultText = `Here are the matches I found for "${queryParam}":`;
          }
          break;
      }

      if (toolResult && toolResult.error) {
        return buildErrorResponse(toolResult.error, intent, 'firestore');
      }

      // Convert tool result into entities and actions
      const entities = [];
      const actions = [];
      let finalMessage = '';

      if (toolResult && toolResult.found > 0) {
        finalMessage = resultText + '\n\n';
        
        if (toolResult.matches) {
          toolResult.matches.forEach(m => {
            entities.push({ type: 'match', id: m.id, title: m.matchName });
            actions.push({ type: 'open_match', entityId: m.id, label: 'Go to Match →' });
          });
        }
        if (toolResult.players) {
          toolResult.players.forEach(p => {
            entities.push({ type: 'player', id: p.id, title: p.name });
            actions.push({ type: 'open_player', entityId: p.id, label: 'View Player →' });
          });
        }
        if (toolResult.teams) {
          toolResult.teams.forEach(t => {
            entities.push({ type: 'team', id: t.id, title: t.name });
            actions.push({ type: 'open_team', entityId: t.id, label: 'Open Team →' });
          });
        }
        if (toolResult.tournaments) {
          toolResult.tournaments.forEach(t => {
            entities.push({ type: 'tournament', id: t.id, title: t.name });
            actions.push({ type: 'open_tournament', entityId: t.id, label: 'Go to Tournament →' });
          });
        }

        return buildResponse({
          source: 'firestore',
          intent,
          message: finalMessage,
          entities,
          actions,
          raw: finalMessage
        });
      } else {
        // Provide a more helpful "not found" message based on intent
        let notFoundMsg = "I couldn't find that in ScorePartner.";
        if (intent === 'APP_DATA_RECENT_MATCHES') {
          notFoundMsg = "There are no recent matches in ScorePartner right now. You can create one from your profile!";
        } else if (intent === 'APP_DATA_LIVE_MATCHES') {
          notFoundMsg = "There are no live matches right now. Check back later or start scoring a match to go live!";
        } else if (intent === 'APP_DATA_UPCOMING_MATCHES') {
          notFoundMsg = "There are no upcoming matches scheduled. You can create one from your profile!";
        }
        return buildResponse({
          source: 'firestore',
          intent,
          message: notFoundMsg
        });
      }
    }

    // ==========================================
    // 5. COMPLEX AI (Active LLM Provider + Fallback)
    // ==========================================
    const providers = getProviderCandidates();
    
    // Build conversation messages
    const messages = [];

    // Include recent conversation history (max 20 messages for context)
    if (Array.isArray(conversationHistory)) {
      const recentHistory = conversationHistory.slice(-20);
      for (const msg of recentHistory) {
        if (msg.role && msg.content && typeof msg.content === 'string') {
          messages.push({
            role: msg.role === 'user' ? 'user' : 'assistant',
            content: msg.content.substring(0, 3000), // Limit context size
          });
        }
      }
    }

    // Add current message
    messages.push({ role: 'user', content: message });

    let activeResult = null;
    let lastError = null;

    for (const candidate of providers) {
      try {
        console.log(`[AI ROUTER] Routing to ${candidate.provider} for intent: ${intent}`);
        activeResult = await runComplexAIWithProvider(candidate.provider, candidate.service, messages, userId);
        break;
      } catch (err) {
        lastError = err;
        if (err.message && err.message.includes('limit reached')) {
          throw err;
        }
        console.warn(`⚠️ [AI ROUTER] ${candidate.provider} failed (${err.message}); trying fallback if available`);
      }
    }

    if (!activeResult) {
      throw lastError || new Error('AI service is not configured');
    }

    // Parse AI response for entity markers and actions
    const parsed = parseAIResponse(activeResult.result.text || '');

    return buildResponse({
      source: activeResult.provider,
      intent: 'COMPLEX_AI',
      message: parsed.cleanText,
      entities: parsed.entities,
      actions: parsed.actions,
      raw: activeResult.result.text
    });

  } catch (error) {
    console.error('❌ AI router error:', error.message);
    throw error;
  }
}

// ==================== Response Parser ====================

function parseAIResponse(text) {
  const entities = [];
  const actions = [];
  let cleanText = text;

  // Pattern: [TYPE:id:title]
  const entityPattern = /\[(MATCH|PLAYER|TEAM|TOURNAMENT|NEWS):([^:]+):([^\]]+)\]/g;
  let match;

  while ((match = entityPattern.exec(text)) !== null) {
    const [fullMatch, type, id, title] = match;
    const lowerType = type.toLowerCase();

    entities.push({
      type: lowerType,
      id: id.trim(),
      title: title.trim(),
    });

    // Generate navigation action
    if (lowerType !== 'news') {
      actions.push({
        type: `open_${lowerType}`,
        entityId: id.trim(),
        label: getActionLabel(lowerType, title.trim()),
      });
    } else {
      actions.push({
        type: 'open_news',
        entityId: id.trim(), // URL for news
        label: 'Read Full News →',
      });
    }

    // Clean the marker from display text, keep the title
    cleanText = cleanText.replace(fullMatch, title.trim());
  }

  return { cleanText: cleanText.trim(), entities, actions };
}

function getActionLabel(type, title) {
  switch (type) {
    case 'match': return `Go to Match →`;
    case 'player': return `View Player →`;
    case 'team': return `Open Team →`;
    case 'tournament': return `Go to Tournament →`;
    default: return `Open →`;
  }
}

module.exports = { routeRequest };
