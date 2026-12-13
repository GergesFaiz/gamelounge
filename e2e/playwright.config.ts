import { defineConfig } from '@playwright/test';

/**
 * Needs, already running:
 *   - the API (GL_E2E_API, default http://127.0.0.1:5080) with Cors:AllowedOrigins including the web origin;
 *   - the e2e web build served at GL_E2E_WEB (default http://127.0.0.1:8090):
 *       flutter build web -t lib/main_e2e.dart --no-web-resources-cdn --dart-define=GL_API_URL=<api>
 * See docs/release.md ("End-to-end check").
 */
export default defineConfig({
  testDir: '.',
  timeout: 120_000,
  expect: { timeout: 15_000 },
  workers: 1,
  reporter: [['list']],
  use: {
    baseURL: process.env.GL_E2E_WEB ?? 'http://127.0.0.1:8090',
    viewport: { width: 1280, height: 800 },
    trace: 'off',
  },
  projects: [
    { name: 'ar', metadata: { lang: 'ar' } },
    { name: 'en', metadata: { lang: 'en' } },
  ],
});
