import type { Cookie } from 'playwright';
import { page } from 'vitest/browser';

const APP_URL = 'http://localhost:8150';

declare module 'vitest/browser' {
  interface BrowserCommands {
    signIn(user?: { email: string; name: string }): Promise<void>;
    signOut(): Promise<void>;
    appCookies(): Promise<Cookie[]>;
    resetData(): Promise<void>;
  }
}

// Vitest runs the test itself inside the browser, so the app can't replace the
// test page. It's loaded into a full-size iframe instead, and the returned
// FrameLocator is used like `page`:
//   const app = await openApp('/');
//   await expect.element(app.getByRole('heading', { name: 'Welcome' })).toBeVisible();
export async function openApp(path = '/') {
  document.body.replaceChildren();
  const iframe = document.createElement('iframe');
  iframe.dataset.testid = 'app';
  iframe.title = 'App under test';
  iframe.style.cssText = 'position:fixed;inset:0;width:100%;height:100%;border:0';
  const loaded = new Promise(resolve => iframe.addEventListener('load', resolve, { once: true }));
  iframe.src = new URL(path, APP_URL).href;
  document.body.append(iframe);
  await loaded;
  return page.frameLocator(page.getByTestId('app'));
}
