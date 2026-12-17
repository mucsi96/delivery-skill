import { beforeEach, expect, test } from 'vitest';
import { commands } from 'vitest/browser';
import { openApp } from '../app.ts';

beforeEach(async () => {
  await commands.resetData();
  await commands.signIn();
});

test('shows the home page to a signed-in user', async () => {
  const app = await openApp('/');
  await expect.element(app.getByRole('heading', { name: 'Welcome, World' })).toBeVisible();
});

test('sets the CSRF cookie for the SPA', async () => {
  const app = await openApp('/');
  await expect.element(app.getByRole('heading', { name: 'Welcome, World' })).toBeVisible();
  const cookie = (await commands.appCookies()).find(value => value.name === '__Host-XSRF-TOKEN');
  expect(cookie).toMatchObject({ path: '/', secure: true, httpOnly: false, sameSite: 'Lax' });
});
