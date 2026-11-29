import { test, expect, devices } from '@playwright/test';

test.use({
  ...devices['Desktop Chrome'],
  storageState: 'playwright/.auth/user.json'
});

test('test', async ({ page }) => {
  await page.goto('https://client.123host.vn/index.php?/clientarea/');
  await page.getByRole('link', { name: 'Free-Host-200-DA' }).click();
});