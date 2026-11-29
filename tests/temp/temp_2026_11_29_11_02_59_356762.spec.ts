import { test, expect, devices } from '@playwright/test';

test.use({
  ...devices['Desktop Chrome'],
  storageState: 'playwright/.auth/user.json'
});

test('test', async ({ page }) => {
});