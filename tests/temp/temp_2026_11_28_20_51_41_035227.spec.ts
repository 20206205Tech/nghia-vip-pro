import { test, expect, devices } from '@playwright/test';

test.use({
  ...devices['Desktop Chrome'],
});

test('test', async ({ page }) => {
  await page.goto('https://www.facebook.com/');
  await page.getByRole('textbox', { name: 'Email address or mobile number' }).click();
  await page.getByRole('textbox', { name: 'Email address or mobile number' }).fill('123');
  await page.locator('div').filter({ hasText: /^Password$/ }).nth(2).click();
  await page.getByRole('textbox', { name: 'Password' }).click();
  await page.getByRole('textbox', { name: 'Password' }).fill('555');
  await page.getByRole('button', { name: 'Log in' }).click();
});