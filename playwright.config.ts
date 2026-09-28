import { defineConfig, devices } from '@playwright/test'

const externalBaseURL = process.env.PLAYWRIGHT_BASE_URL?.trim()

export default defineConfig({
  testDir: './tests',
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
    // WebKit desktop keeps the browser-engine matrix honest.
    {
      name: 'webkit',
      use: { ...devices['Desktop Safari'] },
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
      url: 'http://localhost:5173',
      reuseExistingServer: false,
      timeout: 180 * 1000,
      stdout: 'ignore',
      stderr: 'pipe',
    },
  }),
})
