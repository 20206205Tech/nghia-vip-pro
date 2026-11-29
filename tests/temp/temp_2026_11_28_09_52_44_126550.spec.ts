import { test, expect, devices } from '@playwright/test';

test.use({
  ...devices['Desktop Chrome'],
  storageState: 'playwright/.auth/user.json'
});

test('test', async ({ page }) => {
  await page.goto('https://client.123host.vn/index.php?/clientarea/');
  await page.getByRole('button', { name: 'portrait Quản lý dịch vụ' }).click();
  await page.getByRole('button', { name: 'Hosting expand_more' }).click();
  await page.getByRole('link', { name: 'fiber_manual_record Free' }).click();
  await page.getByRole('link', { name: 'Free-Host-200-DA' }).click();
  await page.getByText('Tên miền vuvannghia.tk').click();
  await page.getByText('Ngày đăng ký 21/12/').click();
  await page.getByText('Chu kỳ thanh toán Miễn phí').click();
});