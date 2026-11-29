import { defineConfig, devices } from '@playwright/test';

/**
 * Runs the recordings in ./temp (made by `npm run codegen -- <url>`) so you can
 * replay one before copying it into the target project:
 *   npx playwright test temp/temp_xxx.spec.ts --headed
 */
export default defineConfig({
  testDir: './temp',
  reporter: 'html',
  use: {
    trace: 'on',
  },
  projects: [{ name: 'chromium', use: { ...devices['Desktop Chrome'] } }],
});
