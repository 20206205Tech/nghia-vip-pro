import { test, expect, devices } from '@playwright/test';

test.use({
  ...devices['Desktop Chrome'],
  storageState: 'playwright/.auth/user.json'
});

test('test', async ({ page }) => {
  await page.goto('https://client.123host.vn/index.php?/clientarea/');
  await page.getByText('Tạm khoá').click();
  await page.locator('#dashboard_services_list').getByRole('columnheader', { name: 'Trạng thái' }).click();
  await page.getByRole('cell', { name: 'Tạm khoá' }).click();
});