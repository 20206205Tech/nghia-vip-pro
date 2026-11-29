// Chạy một lần trước khi chạy test E2E (playwright.e2e.config.ts):
//  1. Seed: tạo 5 user trong fixtures/users.ts nếu chưa có, user đã có thì đặt lại
//     mật khẩu theo E2E_USER_PASSWORD (chạy lại bao nhiêu lần cũng được).
//  2. Đăng nhập từng user bằng email/mật khẩu, ghi session ra playwright/.auth/<key>.json
//     để test dùng qua test.use({ storageState }).
//
// Session được ghi theo cả hai cách app Supabase hay lưu:
//  - localStorage `sb-<ref>-auth-token` (@supabase/supabase-js trên trình duyệt)
//  - cookie `sb-<ref>-auth-token` dạng "base64-..." chia chunk (@supabase/ssr)
//
// KHÔNG BAO GIỜ chạy trên prod: E2E_ENV bắt buộc và chỉ nhận dev, stg, test.
//
// Biến môi trường cần có (CI lấy từ Doppler, local để trong tests/.env):
//   E2E_ENV, SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY, E2E_USER_PASSWORD, E2E_APP_URL
// Tuỳ chọn: E2E_EMAIL_DOMAIN, SUPABASE_STORAGE_KEY (khi dùng custom domain / storageKey riêng)
import fs from 'node:fs';
import path from 'node:path';
import { createClient, type Session, type SupabaseClient, type User } from '@supabase/supabase-js';
import { TEST_USERS } from './fixtures/users';

// Môi trường được phép chạy E2E (seed user, đăng nhập). prod không bao giờ nằm trong danh sách này.
export const ALLOWED_E2E_ENVS = ['dev', 'stg', 'test'] as const;

function assertNotProd(): string {
  const env = (process.env.E2E_ENV ?? '').trim().toLowerCase();
  if (!(ALLOWED_E2E_ENVS as readonly string[]).includes(env)) {
    throw new Error(
      `E2E_ENV="${process.env.E2E_ENV ?? ''}" không được phép. Chỉ chạy E2E trên: ${ALLOWED_E2E_ENVS.join(', ')} (không bao giờ prod).`,
    );
  }
  return env;
}

const COOKIE_CHUNK_SIZE = 3180; // giống MAX_CHUNK_SIZE của @supabase/ssr
const COOKIE_MAX_AGE = 400 * 24 * 60 * 60; // giống mặc định của @supabase/ssr

function required(name: string): string {
  const value = process.env[name];
  if (!value) throw new Error(`Thiếu biến môi trường ${name}`);
  return value;
}

const noPersist = { auth: { persistSession: false, autoRefreshToken: false, detectSessionInUrl: false } };

async function listAllUsers(admin: SupabaseClient): Promise<User[]> {
  const all: User[] = [];
  for (let page = 1; ; page++) {
    const { data, error } = await admin.auth.admin.listUsers({ page, perPage: 1000 });
    if (error) throw new Error(`listUsers lỗi: ${error.message}`);
    all.push(...data.users);
    if (data.users.length < 1000) return all;
  }
}

async function seedUsers(admin: SupabaseClient, password: string) {
  const byEmail = new Map((await listAllUsers(admin)).map((u) => [u.email?.toLowerCase(), u]));

  for (const u of TEST_USERS) {
    const existing = byEmail.get(u.email.toLowerCase());
    if (existing) {
      const { error } = await admin.auth.admin.updateUserById(existing.id, { password, email_confirm: true });
      if (error) throw new Error(`Cập nhật ${u.email} lỗi: ${error.message}`);
      console.log(`  = ${u.email}`);
    } else {
      const { error } = await admin.auth.admin.createUser({
        email: u.email,
        password,
        email_confirm: true,
        user_metadata: { e2e: true, e2e_key: u.key },
      });
      if (error) throw new Error(`Tạo ${u.email} lỗi: ${error.message}`);
      console.log(`  + ${u.email}`);
    }
  }
}

function ssrCookies(storageKey: string, session: Session, appUrl: URL) {
  const encoded = 'base64-' + Buffer.from(JSON.stringify(session)).toString('base64url');
  const chunks: string[] = [];
  for (let i = 0; i < encoded.length; i += COOKIE_CHUNK_SIZE) chunks.push(encoded.slice(i, i + COOKIE_CHUNK_SIZE));

  const expires = Math.floor(Date.now() / 1000) + COOKIE_MAX_AGE;
  return chunks.map((value, i) => ({
    name: chunks.length === 1 ? storageKey : `${storageKey}.${i}`,
    value,
    domain: appUrl.hostname,
    path: '/',
    expires,
    httpOnly: false,
    secure: appUrl.protocol === 'https:',
    sameSite: 'Lax' as const,
  }));
}

export default async function globalSetup() {
  const env = assertNotProd();
  const supabaseUrl = required('SUPABASE_URL');
  const serviceKey = required('SUPABASE_SERVICE_ROLE_KEY');
  const password = required('E2E_USER_PASSWORD');
  const appUrl = new URL(required('E2E_APP_URL'));

  const ref = new URL(supabaseUrl).hostname.split('.')[0];
  const storageKey = process.env.SUPABASE_STORAGE_KEY || `sb-${ref}-auth-token`;

  console.log(`[${env}] Seed ${TEST_USERS.length} user E2E vào ${supabaseUrl}`);
  const admin = createClient(supabaseUrl, serviceKey, noPersist);
  await seedUsers(admin, password);

  console.log(`Đăng nhập và lưu session cho ${appUrl.origin}`);
  for (const u of TEST_USERS) {
    // Client riêng cho từng user để session không ghi đè lên nhau
    const client = createClient(supabaseUrl, serviceKey, noPersist);
    const { data, error } = await client.auth.signInWithPassword({ email: u.email, password });
    if (error || !data.session) throw new Error(`Đăng nhập ${u.email} lỗi: ${error?.message ?? 'không có session'}`);

    const state = {
      cookies: ssrCookies(storageKey, data.session, appUrl),
      origins: [{ origin: appUrl.origin, localStorage: [{ name: storageKey, value: JSON.stringify(data.session) }] }],
    };
    fs.mkdirSync(path.dirname(u.storageState), { recursive: true });
    fs.writeFileSync(u.storageState, JSON.stringify(state, null, 2));
    console.log(`  ✓ ${u.key} -> ${path.relative(process.cwd(), u.storageState)}`);
  }
}
