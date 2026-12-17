import type { BrowserCommand } from 'vitest/node';
import { getAccessToken } from './auth.ts';

// Browser commands run in the Vitest Node process. Tests call them through
// `commands` from 'vitest/browser'; the types are declared in app.ts.

export const APP_URL = 'http://localhost:8150';

const signIn: BrowserCommand<[user?: { email: string; name: string }]> = async (
  ctx,
  user = { email: 'owner@example.test', name: 'Owner' },
) => {
  if (ctx.provider.name !== 'playwright') throw new Error('E2E tests need the playwright provider');
  const token = await getAccessToken();
  await ctx.context.unrouteAll({ behavior: 'ignoreErrors' });
  // Stand in for the gateway's verified identity; no oauth2-proxy or Redis in tests.
  await ctx.context.route(`${APP_URL}/api/**`, route =>
    route.continue({ headers: { ...route.request().headers(), authorization: `Bearer ${token}` } }),
  );
  await ctx.context.route(`${APP_URL}/oauth2/userinfo`, route =>
    route.fulfill({ json: { email: user.email, additionalClaims: { name: user.name } } }),
  );
};

const signOut: BrowserCommand<[]> = async ctx => {
  if (ctx.provider.name !== 'playwright') throw new Error('E2E tests need the playwright provider');
  await ctx.context.unrouteAll({ behavior: 'ignoreErrors' });
  await ctx.context.clearCookies();
};

// Cookies the app set, including HttpOnly ones the page can't read.
const appCookies: BrowserCommand<[]> = async ctx => {
  if (ctx.provider.name !== 'playwright') throw new Error('E2E tests need the playwright provider');
  return ctx.context.cookies(APP_URL);
};

// Add one command per piece of test data the UI tests need, e.g. a fixed
// greeting row. Keep the SQL here, in Node, never in the browser bundle.
const resetData: BrowserCommand<[]> = async () => {
  // await cleanupDbRecords();
  // await insertGreeting('World', 'Welcome!');
};

export const commands = { signIn, signOut, appCookies, resetData };
