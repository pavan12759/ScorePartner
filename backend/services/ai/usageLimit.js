/**
 * Shared daily usage limit tracker for external LLM requests.
 */

const userUsage = new Map();

function checkUsageLimit(userId) {
  if (!userId) return true;

  const limit = parseInt(process.env.AI_FREE_DAILY_LIMIT, 10) || 50;
  const today = new Date().toISOString().split('T')[0];
  const userKey = `${userId}_${today}`;

  const usage = userUsage.get(userKey) || 0;
  if (usage >= limit) {
    throw new Error(`AI usage limit reached for today. Limit is ${limit} advanced requests.`);
  }

  userUsage.set(userKey, usage + 1);
  return true;
}

module.exports = { checkUsageLimit };
