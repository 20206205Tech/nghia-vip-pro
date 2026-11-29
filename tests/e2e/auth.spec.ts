import fs from 'fs';
import { test, expect } from '@playwright/test';
import { TEST_USERS, testUser } from '../fixtures/users';

// Kiểm tra global-setup: session của từng user hợp lệ với Supabase.
for (const u of TEST_USERS) {
  test(`session hợp lệ: ${u.key}`, async ({ request }) => {
    const state = JSON.parse(fs.readFileSync(u.storageState, 'utf8'));
    const session = JSON.parse(state.origins[0].localStorage[0].value);

    const res = await request.get(`${process.env.SUPABASE_URL}/auth/v1/user`, {
      headers: { apikey: process.env.SUPABASE_SERVICE_ROLE_KEY!, Authorization: `Bearer ${session.access_token}` },
    });
    expect(res.status()).toBe(200);
    expect((await res.json()).email).toBe(u.email);
  });
}

// Mẫu test chạy trên app với một user đã đăng nhập.
test.describe('app với user1', () => {
  test.use({ storageState: testUser('user1').storageState });

  test('mở được trang chủ', async ({ page }) => {
    await page.goto('/');
    await expect(page).toHaveURL(/.*/);
    // TODO: thay bằng kiểm tra thật, ví dụ:
    // await expect(page.getByText(testUser('user1').email)).toBeVisible();
  });
});
