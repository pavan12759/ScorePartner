/**
 * Shared daily usage limit tracker for external LLM requests.
 */

const userUsage = new Map();
let lastPrunedDay = '';

function pruneOldUsageEntries(today) {
  if (lastPrunedDay === today && userUsage.size < 5000) return;
  lastPrunedDay = today;
  const suffix = `_${today}`;
  for (const key of userUsage.keys()) {
    if (!key.endsWith(suffix)) {
      userUsage.delete(key);
    }
  }
  // Hard cap to prevent unbounded memory growth under bursty traffic
  while (userUsage.size >= 10000) {
    const oldestKey = userUsage.keys().next().value;
    if (oldestKey === undefined) break;
    userUsage.delete(oldestKey);
  }
}

function checkUsageLimit(userId) {
  if (!userId) return true;

  const limit = parseInt(process.env.AI_FREE_DAILY_LIMIT, 10) || 50;
  const today = new Date().toISOString().split('T')[0];
  pruneOldUsageEntries(today);
  const userKey = `${userId}_${today}`;

  const usage = userUsage.get(userKey) || 0;
  if (usage >= limit) {
    throw new Error(`AI usage limit reached for today. Limit is ${limit} advanced requests.`);
  }

  userUsage.set(userKey, usage + 1);
  return true;
}

module.exports = { checkUsageLimit };
