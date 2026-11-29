import { test, expect, devices } from '@playwright/test';

test.use({
  ...devices['Desktop Chrome'],
  storageState: 'playwright/.auth/user.json'
});

test('test', async ({ page }) => {
  await page.goto('https://client.123host.vn/index.php?/clientarea/');
  await page.getByRole('button', { name: 'local_mall Đăng ký dịch vụ' }).click();
  await page.getByRole('button', { name: 'portrait Quản lý dịch vụ' }).click();
  await page.locator('#menu-services').getByRole('button', { name: 'Hosting expand_more' }).click();
  await page.getByRole('link', { name: 'fiber_manual_record Free' }).click();
  await page.getByRole('link', { name: 'Free-Host-200-DA' }).click();
  await page.getByRole('link', { name: 'Thời hạn & Gia hạn' }).click();
  await page.getByRole('cell', { name: 'Ngày đến hạn' }).click();
  await page.getByRole('cell', { name: '/01/2027' }).click();
  await page.getByRole('cell', { name: '/01/2027' }).click();
  await page.getByRole('cell', { name: '/01/2027' }).click();
  await page.getByRole('cell', { name: 'Chưa đến thời điểm gia hạn. H' }).click();
  await page.getByRole('row', { name: 'Chưa đến thời điểm gia hạn', exact: true }).locator('form').click();
});