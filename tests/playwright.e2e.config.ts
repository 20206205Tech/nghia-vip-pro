import 'dotenv/config';
import { defineConfig, devices } from '@playwright/test';

/**
 * Test E2E thật (khác playwright.config.ts chỉ để chạy lại bản ghi codegen trong ./temp).
 * global-setup.ts seed 5 user và lưu session vào playwright/.auth/user1..5.json trước khi chạy.
 *   npm run test:e2e
 */
export default defineConfig({
  testDir: './e2e',
  globalSetup: './global-setup.ts',
  forbidOnly: !!process.env.CI,
  retries: process.env.CI ? 1 : 0,
  reporter: process.env.CI ? [['github'], ['html', { open: 'never' }]] : 'html',
  use: {
    baseURL: process.env.E2E_APP_URL,
    trace: 'retain-on-failure',
  },
  projects: [{ name: 'chromium', use: { ...devices['Desktop Chrome'] } }],
});
