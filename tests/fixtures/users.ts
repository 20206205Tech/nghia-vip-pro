import path from 'node:path';

// 5 user E2E, giống nhau ở mọi môi trường (mỗi môi trường là một project Supabase riêng).
// Email không phải bí mật nên để trong repo; mật khẩu lấy từ E2E_USER_PASSWORD (Doppler).
// global-setup.ts tạo/đồng bộ các user này rồi lưu session vào playwright/.auth/<key>.json.
//
// Dùng trong test:
//   test.use({ storageState: testUser('user1').storageState });

export const TEST_USER_KEYS = ['user1', 'user2', 'user3', 'user4', 'user5'] as const;
export type TestUserKey = (typeof TEST_USER_KEYS)[number];

export interface TestUser {
  key: TestUserKey;
  email: string;
  storageState: string;
}

const EMAIL_DOMAIN = process.env.E2E_EMAIL_DOMAIN || 'example.com';
const AUTH_DIR = path.join(__dirname, '..', 'playwright', '.auth');

export const TEST_USERS: TestUser[] = TEST_USER_KEYS.map((key) => ({
  key,
  email: `e2e-${key}@${EMAIL_DOMAIN}`,
  storageState: path.join(AUTH_DIR, `${key}.json`),
}));

export function testUser(key: TestUserKey): TestUser {
  return TEST_USERS.find((u) => u.key === key)!;
}
