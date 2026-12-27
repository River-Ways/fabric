import { defineConfig, devices } from '@playwright/test'

const externalBaseURL = process.env.PLAYWRIGHT_BASE_URL?.trim()

export default defineConfig({
  testDir: './tests',
  // Playwright specs live under tests/{ux,e2e,performance,platform,security}.
  // Vitest specs (*.test.ts) live under tests/{unit,frontend} and are run by
  // `vitest`, not Playwright. Without this filter, Playwright's default
  // testMatch also collects the vitest files and `npm test` dies with
  // "Cannot read properties of undefined (reading 'config')" instead of
  // running the browser specs. testIgnore keeps the two runners separate.
  testIgnore: ['**/*.test.ts', '**/database/**', '**/frontend/**', '**/unit/**'],
  fullyParallel: true,
  forbidOnly: !!process.env.CI,
  retries: process.env.CI ? 2 : 0,
  workers: process.env.CI ? 1 : undefined,
  reporter: [['html', { open: 'never' }], ['list']],
  
  use: {
    baseURL: externalBaseURL || 'http://localhost:5173',
    trace: 'on-first-retry',
    screenshot: 'only-on-failure',
  },

  projects: [
    // Chromium for desktop tests
    {
      name: 'chromium',
      use: { ...devices['Desktop Chrome'] },
    },
    // Mobile Safari for iPhone
    {
      name: 'Mobile Safari',
      use: { ...devices['iPhone 12'] },
    },
  ],

  ...(externalBaseURL ? {} : {
    webServer: {
      command: 'npm run dev',
      // Public test-only ID: the browser tests intercept the Pixel script and never send events to Meta.
      env: { ...process.env, VITE_META_PIXEL_ID: process.env.VITE_META_PIXEL_ID ?? '123456789012345' },
      url: 'http://localhost:5173',
      reuseExistingServer: false,
      timeout: 180 * 1000,
      stdout: 'ignore',
      stderr: 'pipe',
    },
  }),
})
