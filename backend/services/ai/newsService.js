/**
 * ScorePartner News Service — World cricket news aggregation.
 * Uses NewsAPI.org for current global cricket news with in-memory caching,
 * and falls back to public cricket RSS feeds if NewsAPI is unavailable or rate-limited.
 */

const NodeCache = require('node-cache');
const https = require('https');

// Cache news for 15 minutes with bounded memory
const newsCache = new NodeCache({ stdTTL: 900, checkperiod: 120, maxKeys: 100 });

const WORLD_CRICKET_QUERY =
  'cricket AND (ICC OR IPL OR Test OR ODI OR T20 OR wicket OR innings OR BCCI OR Ashes OR PSL OR BBL OR "World Cup")';

const CRICKET_RSS_FEEDS = [
  { url: 'https://www.espncricinfo.com/rss/content/story/feeds/0.xml', source: 'ESPNcricinfo' },
  { url: 'https://feeds.bbci.co.uk/sport/cricket/rss.xml', source: 'BBC Sport' },
];

function buildNewsApiQuery(query) {
  const trimmed = (query || '').trim();
  const normalized = trimmed.toLowerCase();
  if (!normalized || normalized === 'cricket' || normalized === 'world' || normalized === 'all' || normalized === 'world cricket') {
    return WORLD_CRICKET_QUERY;
  }
  const baseQuery = normalized.includes('cricket') ? trimmed : `${trimmed} cricket`;
  return `${baseQuery} -"Cricket Wireless" -"Cricut"`;
}

function cleanArticleContent(content) {
  if (!content || typeof content !== 'string') return null;
  const cleaned = content.replace(/\s*\[\+\d+\s+chars\]\s*$/i, '').trim();
  return cleaned || null;
}

function normalizeNewsApiArticles(rawArticles, limit) {
  if (!Array.isArray(rawArticles)) return [];
  const seen = new Set();
  const normalized = [];

  for (const article of rawArticles) {
    const title = (article?.title || '').trim();
    const url = (article?.url || '').trim();
    if (!title || title === '[Removed]' || !url || url.includes('removed.com')) {
      continue;
    }

    const dedupeKey = `${url.toLowerCase()}|${title.toLowerCase()}`;
    if (seen.has(dedupeKey)) continue;
    seen.add(dedupeKey);

    normalized.push({
      id: url,
      title,
      summary: (article.description || '').trim(),
      content: cleanArticleContent(article.content),
      author: article.author ? String(article.author).trim() : null,
      source: article.source?.name || 'Unknown',
      url,
      publishedAt: article.publishedAt || '',
      imageUrl: article.urlToImage || null,
    });

    if (normalized.length >= limit) break;
  }

  return normalized;
}

function decodeXmlEntities(text) {
  if (!text) return '';
  return text
    .replace(/<!\[CDATA\[([\s\S]*?)\]\]>/g, '$1')
    .replace(/&amp;/g, '&')
    .replace(/&lt;/g, '<')
    .replace(/&gt;/g, '>')
    .replace(/&quot;/g, '"')
    .replace(/&#39;|&apos;/g, "'")
    .replace(/<[^>]+>/g, ' ')
    .replace(/\s+/g, ' ')
    .trim();
}

function extractTagValue(block, tagName) {
  const match = block.match(new RegExp(`<${tagName}[^>]*>([\\s\\S]*?)<\\/${tagName}>`, 'i'));
  return match ? decodeXmlEntities(match[1]) : '';
}

function extractRssImage(block) {
  const patterns = [
    /<media:thumbnail[^>]+url=["']([^"']+)["']/i,
    /<media:content[^>]+url=["']([^"']+)["']/i,
    /<enclosure[^>]+url=["']([^"']+)["']/i,
    /<coverImages[^>]*>[\s\S]*?(https?:\/\/[^\s<"']+)/i,
    /<img[^>]+src=["']([^"']+)["']/i,
  ];
  for (const pattern of patterns) {
    const match = block.match(pattern);
    if (match && match[1]) {
      return match[1].replace(/&amp;/g, '&').trim();
    }
  }
  return null;
}

function parseRssFeed(xml, defaultSource) {
  if (!xml || typeof xml !== 'string') return [];
  const items = [];
  const itemRegex = /<item\b[^>]*>([\s\S]*?)<\/item>/gi;
  let match;

  while ((match = itemRegex.exec(xml)) !== null) {
    const block = match[1];
    const title = extractTagValue(block, 'title');
    const url = extractTagValue(block, 'link');
    if (!title || !url) continue;

    const summary = extractTagValue(block, 'description');
    const pubDateRaw = extractTagValue(block, 'pubDate');
    let publishedAt = pubDateRaw;
    if (pubDateRaw) {
      const parsed = new Date(pubDateRaw);
      if (!Number.isNaN(parsed.getTime())) {
        publishedAt = parsed.toISOString();
      }
    }

    items.push({
      id: url,
      title,
      summary,
      content: null,
      author: null,
      source: defaultSource,
      url,
      publishedAt,
      imageUrl: extractRssImage(block),
    });
  }

  return items;
}

async function fetchRssFallback(query, limit, fetchText = httpGetText) {
  const feedResults = await Promise.allSettled(
    CRICKET_RSS_FEEDS.map(async (feed) => {
      const xml = await fetchText(feed.url);
      return parseRssFeed(xml, feed.source);
    })
  );

  const combined = [];
  const seen = new Set();
  for (const res of feedResults) {
    if (res.status !== 'fulfilled') continue;
    for (const item of res.value) {
      const key = item.url.toLowerCase();
      if (seen.has(key)) continue;
      seen.add(key);
      combined.push(item);
    }
  }

  combined.sort((a, b) => (Date.parse(b.publishedAt) || 0) - (Date.parse(a.publishedAt) || 0));

  const tokens = (query || '')
    .toLowerCase()
    .split(/\s+/)
    .filter((t) => t && !['cricket', 'world', 'all', 'news'].includes(t));

  if (tokens.length > 0) {
    const filtered = combined.filter((item) => {
      const haystack = `${item.title} ${item.summary}`.toLowerCase();
      return tokens.some((token) => haystack.includes(token));
    });
    if (filtered.length >= 2) {
      return filtered.slice(0, limit);
    }
  }

  return combined.slice(0, limit);
}

/**
 * Fetch current world cricket news from NewsAPI.org (with RSS fallback on upstream errors).
 * @param {string} query - Search query
 * @param {number} limit - Max articles
 * @param {{ httpGetJson?: Function, httpGetText?: Function }} [deps] - Optional test hooks
 * @returns {Promise<Array>} articles
 */
async function getNews(query = 'cricket', limit = 5, deps = {}) {
  const safeQuery = (query || 'cricket').trim() || 'cricket';
  const safeLimit = Math.min(Math.max(parseInt(limit, 10) || 5, 1), 20);
  const cacheKey = `news_${safeQuery.toLowerCase().replace(/\s+/g, '_')}_${safeLimit}`;
  const useCache = !deps.httpGetJson && !deps.httpGetText;

  if (useCache) {
    const cached = newsCache.get(cacheKey);
    if (cached) {
      return cached;
    }
  }

  const apiKey = process.env.NEWS_API_KEY;

  // Preserve explicit unconfigured guidance when NEWS_API_KEY is absent
  if (!apiKey) {
    console.warn('⚠️ NEWS_API_KEY not set — returning fallback news guidance');
    return [{
      title: 'Cricket News Unavailable',
      summary: 'News API is not configured. Set NEWS_API_KEY in .env to enable live cricket news.',
      source: 'ScorePartner',
      url: '',
      publishedAt: new Date().toISOString(),
      imageUrl: null,
    }];
  }

  const getJson = deps.httpGetJson || httpGet;
  const getText = deps.httpGetText || httpGetText;

  try {
    const searchQuery = buildNewsApiQuery(safeQuery);
    const pageSize = Math.min(Math.max(safeLimit * 2, 10), 30);
    const url = `https://newsapi.org/v2/everything?q=${encodeURIComponent(searchQuery)}&sortBy=publishedAt&pageSize=${pageSize}&language=en&apiKey=${apiKey}`;

    const response = await getJson(url);

    if (response && response.status === 'error') {
      throw new Error(response.message || response.code || 'NewsAPI error');
    }

    const result = normalizeNewsApiArticles(response?.articles, safeLimit);
    if (result.length > 0) {
      if (useCache) newsCache.set(cacheKey, result);
      return result;
    }

    const rssArticles = await fetchRssFallback(safeQuery, safeLimit, getText);
    if (rssArticles.length > 0) {
      if (useCache) newsCache.set(cacheKey, rssArticles);
      return rssArticles;
    }

    return [];
  } catch (error) {
    console.error('❌ NewsAPI fetch error, trying RSS fallback:', error.message);
    try {
      const rssArticles = await fetchRssFallback(safeQuery, safeLimit, getText);
      if (rssArticles.length > 0) {
        if (useCache) newsCache.set(cacheKey, rssArticles);
        return rssArticles;
      }
    } catch (rssError) {
      console.error('❌ RSS fallback error:', rssError.message);
    }

    return [{
      title: 'Unable to fetch cricket news',
      summary: 'There was a problem retrieving the latest cricket news. Please try again later.',
      source: 'ScorePartner',
      url: '',
      publishedAt: new Date().toISOString(),
      imageUrl: null,
    }];
  }
}

const MAX_NEWS_RESPONSE_BYTES = 2 * 1024 * 1024;

function httpGetText(url, redirectsLeft = 3) {
  return new Promise((resolve, reject) => {
    const req = https.get(url, { timeout: 10000, headers: { 'User-Agent': 'ScorePartner/1.0' } }, (res) => {
      if (res.statusCode && res.statusCode >= 300 && res.statusCode < 400 && res.headers.location) {
        res.resume();
        if (redirectsLeft <= 0) {
          return reject(new Error('Too many redirects'));
        }
        let nextUrl;
        try {
          nextUrl = new URL(res.headers.location, url).href;
        } catch (_) {
          return reject(new Error('Invalid redirect URL'));
        }
        return httpGetText(nextUrl, redirectsLeft - 1).then(resolve, reject);
      }
      if (res.statusCode && res.statusCode >= 400) {
        res.resume();
        return reject(new Error(`HTTP ${res.statusCode}`));
      }
      let data = '';
      let byteCount = 0;
      res.on('data', chunk => {
        byteCount += Buffer.byteLength(chunk);
        if (byteCount > MAX_NEWS_RESPONSE_BYTES) {
          req.destroy(new Error('News response exceeded size limit'));
          return;
        }
        data += chunk;
      });
      res.on('end', () => resolve(data));
    });
    req.on('error', reject);
    req.on('timeout', () => {
      req.destroy();
      reject(new Error('News request timed out'));
    });
  });
}

/**
 * Simple HTTPS GET JSON helper
 */
async function httpGet(url) {
  const raw = await httpGetText(url);
  try {
    return JSON.parse(raw);
  } catch (e) {
    throw new Error('Failed to parse news response');
  }
}

module.exports = { getNews, buildNewsApiQuery, normalizeNewsApiArticles, parseRssFeed };
