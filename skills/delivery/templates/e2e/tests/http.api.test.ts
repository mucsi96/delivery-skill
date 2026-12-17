import { expect, test } from 'vitest';
import { apiHeaders } from '../auth.ts';

const APP_URL = 'http://localhost:8150';

test('API rejects missing and forged tokens', async () => {
  expect((await fetch(`${APP_URL}/api/greeting`)).status).toBe(401);
  expect((await fetch(`${APP_URL}/api/greeting`, { headers: { Authorization: 'Bearer forged' } })).status).toBe(401);
  const greeting = await fetch(`${APP_URL}/api/greeting`, { headers: await apiHeaders() });
  expect(greeting.status).toBe(200);
  expect(greeting.headers.get('cache-control')).toContain('no-store');
});

test('serves SPA documents with no-store', async () => {
  const response = await fetch(`${APP_URL}/some/deep/link`, { headers: { Accept: 'text/html' } });
  expect(response.status).toBe(200);
  expect(response.headers.get('cache-control')).toContain('no-store');
});

test('missing assets return 404 instead of the SPA shell', async () => {
  expect((await fetch(`${APP_URL}/missing.js`)).status).toBe(404);
});
