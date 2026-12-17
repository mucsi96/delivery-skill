import { playwright } from '@vitest/browser-playwright';
import { defineConfig } from 'vitest/config';
import { commands } from './commands.ts';

const ci = !!process.env.CI;

// End-to-end tests against the test pod on http://localhost:8150, in two projects:
// - `api`: HTTP contract tests (status codes, headers, auth) with Node fetch.
// - `ui`: Vitest Browser Mode with the Playwright provider. The app is opened in
//   an iframe (see app.ts) and driven with Vitest locators.
export default defineConfig({
  test: {
    globalSetup: ['./global-setup.ts'],
    // The tests share one database and one pod.
    fileParallelism: false,
    retry: ci ? 2 : 0,
    allowOnly: !ci,
    testTimeout: 30_000,
    projects: [
      {
        extends: true,
        test: {
          name: 'api',
          include: ['tests/**/*.api.test.ts'],
          environment: 'node',
        },
      },
      {
        extends: true,
        test: {
          name: 'ui',
          include: ['tests/**/*.ui.test.ts'],
          browser: {
            enabled: true,
            headless: true,
            provider: playwright({
              // The app iframe (localhost:8150) is cross-origin to the Vitest page.
              // Without this flag, expect.element() can't read elements inside it.
              // Test-only browser; never use this flag anywhere else.
              launchOptions: { args: ['--disable-web-security'] },
            }),
            instances: [{ browser: 'chromium' }],
            viewport: { width: 1280, height: 800 },
            commands,
            trace: { mode: 'retain-on-failure', tracesDir: 'test-results/traces' },
          },
        },
      },
    ],
  },
});
