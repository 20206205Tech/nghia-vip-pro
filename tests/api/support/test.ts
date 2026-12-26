import { randomUUID } from 'node:crypto';
import { test as base } from '@playwright/test';
import { assertNotProd } from '../../fixtures/allowed-env';
import { startGateway } from './gateway';
import { connectNeon } from './neon';
import { createPeople } from './people';

interface Call {
  token?: string;
  body?: unknown;
  prefer?: string;
}

async function setup() {
  const env = assertNotProd();
  const [feedback, setting, motorbike, people] = await Promise.all([
    connectNeon(`service-feedback-${env}`),
    connectNeon(`service-user-setting-${env}`),
    connectNeon(`service-motorbike-${env}`),
    createPeople(env),
  ]);
  const marker = `api-test ${randomUUID()}`;
  const ids = [people.guest.id, people.userA.id, people.userB.id];
  const clean = async () => {
    await feedback.sql`DELETE FROM feedback WHERE content = ${marker}`;
    await setting.sql`DELETE FROM settings WHERE user_id = ANY (${ids})`;
    await motorbike.sql`DELETE FROM answers WHERE user_id = ANY (${ids})`;
    await motorbike.sql`DELETE FROM exam_results WHERE user_id = ANY (${ids})`;
    await people.remove();
  };
  try {
    const name = env.toUpperCase();
    const suffix = `HOST_${name}`;
    const gateway = await startGateway({
      [`DECK_NEON_FEEDBACK_${suffix}`]: new URL(feedback.url).hostname,
      [`DECK_NEON_USER_SETTING_${suffix}`]: new URL(setting.url).hostname,
      [`DECK_NEON_MOTORBIKE_${suffix}`]: new URL(motorbike.url).hostname,
      [`DECK_SUPABASE_${suffix}`]: people.supabaseHost,
      [`DECK_SUPABASE_ANON_KEY_${name}`]: people.anonKey,
    });
    return { env, marker, feedback, setting, motorbike, gateway, clean, ...people };
  } catch (error) {
    await clean();
    throw error;
  }
}

type Api = Awaited<ReturnType<typeof setup>>;

/** Gọi API, trả về mã HTTP và nội dung. */
export async function call(method: string, url: string, { token, body, prefer }: Call = {}) {
  const res = await fetch(url, {
    method,
    headers: {
      'Content-Type': 'application/json',
      ...(token && { Authorization: `Bearer ${token}` }),
      ...(prefer && { Prefer: prefer }),
    },
    body: body === undefined ? undefined : JSON.stringify(body),
    signal: AbortSignal.timeout(20_000),
  });
  const text = await res.text();
  return { status: res.status, body: text ? JSON.parse(text) : undefined };
}

export const test = base.extend<object, { api: Api }>({
  // Chuẩn bị một lần cho mọi test, xong thì xoá user, dữ liệu thử và Kong tạm
  api: [
    async ({}, use) => {
      const api = await setup();
      await use(api);
      try {
        api.gateway.stop();
      } finally {
        await api.clean();
      }
    },
    { scope: 'worker', timeout: 240_000 },
  ],
});
export { expect } from '@playwright/test';
