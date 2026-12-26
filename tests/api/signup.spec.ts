import { createHash, randomBytes, randomUUID } from 'node:crypto';
import { createMailbox } from './support/mailbox';
import { mask } from './support/secret';
import { call, expect, test } from './support/test';

// Đăng ký bằng email như người dùng thật: nhận thư, bấm link, đăng nhập.

const SITE = 'https://motorbike-ten.vercel.app/';

test('đăng ký bằng email: nhận thư tiếng Việt, bấm link thì đăng nhập được', async ({ api }) => {
  test.skip(api.env !== 'dev', 'Chỉ dev được đọc hộp thư');
  test.setTimeout(120_000);
  const auth = `${api.gateway.url}/${api.env}/auth`;
  const mailbox = createMailbox(api.env);
  const email = mailbox.address;
  const password = randomUUID();
  const verifier = randomBytes(48).toString('base64url');
  mask(password, verifier);
  const login = () => call('POST', `${auth}/token?grant_type=password`, { body: { email, password } });

  const signup = await call('POST', `${auth}/signup?redirect_to=${encodeURIComponent(SITE)}`, {
    body: { email, password, code_challenge: createHash('sha256').update(verifier).digest('base64url'), code_challenge_method: 's256' },
  });
  expect(signup.status, signup.body.msg).toBe(200);
  api.created.push(signup.body.id);
  expect((await login()).body.error_code).toBe('email_not_confirmed');

  const mail = await mailbox.waitForMail();
  expect.soft(mail.subject).toBe('Xác nhận đăng ký tài khoản');
  expect.soft(mail.html.includes('Vui lòng nhấn vào nút'), 'Thư dùng mẫu tiếng Việt').toBe(true);
  const link = /href="([^"]*\/auth\/v1\/verify\?[^"]*)"/.exec(mail.html)?.[1].replaceAll('&amp;', '&');
  if (!link) throw new Error('Thư không có link xác nhận');
  mask(link);

  const opened = await fetch(link, { redirect: 'manual' });
  const back = new URL(opened.headers.get('location') ?? '');
  const code = back.searchParams.get('code') ?? '';
  mask(code);
  expect(back.origin + back.pathname).toBe(SITE);
  const session = await call('POST', `${auth}/token?grant_type=pkce`, { body: { auth_code: code, code_verifier: verifier } });
  expect(session.status).toBe(200);
  mask(session.body.access_token);
  expect((await login()).status).toBe(200);
});
