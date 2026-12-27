import 'dotenv/config';
import { defineConfig } from '@playwright/test';

/**
 * Test API thật trên localhost, dev, stg (không mở trình duyệt, không bao giờ chạy trên prod).
 *   E2E_ENV=dev doppler run -- npm run test:api
 *   E2E_ENV=dev doppler run -- npm run test:api -- -g "ghi đè"     chỉ chạy một ca
 * Mặc định build Kong từ repo và chạy tạm (cần Docker). Đặt GATEWAY_URL để thử Kong đang chạy thật.
 * Không ghi báo cáo HTML trên CI: repo công khai, báo cáo có thể chứa địa chỉ và token.
 */
export default defineConfig({
  testDir: './api',
  workers: 1, // mọi test dùng chung khách, user A, user B và một Kong
  forbidOnly: !!process.env.CI,
  retries: 0,
  timeout: 30_000,
  reporter: process.env.CI ? [['list'], ['github']] : 'list',
});
