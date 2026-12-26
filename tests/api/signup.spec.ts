import { createHash, randomBytes, randomUUID } from 'node:crypto';
import { createMailbox } from './support/mailbox';
import { mask } from './support/secret';
import { call, expect, test } from './support/test';

// Đăng ký bằng email như người dùng thật: nhận thư, bấm link, đăng nhập, đặt lại mật khẩu.

const SITE = 'https://motorbike-ten.vercel.app/';

/** Mã bí mật giữ ở máy người dùng và bản băm gửi cho máy chủ (PKCE). */
function createChallenge() {
  const verifier = randomBytes(48).toString('base64url');
  mask(verifier);
  return {
    verifier,
    challenge: { code_challenge: createHash('sha256').update(verifier).digest('base64url'), code_challenge_method: 's256' },
  };
}

test('email: đăng ký, bấm link trong thư, quên rồi đặt lại mật khẩu', async ({ api }) => {
  test.skip(api.env !== 'dev', 'Chỉ dev được đọc hộp thư');
  test.setTimeout(180_000);
  const auth = `${api.gateway.url}/${api.env}/auth`;
  const back = `redirect_to=${encodeURIComponent(SITE)}`;
  const mailbox = createMailbox(api.env);
  const email = mailbox.address;
  const [password, newPassword] = [randomUUID(), randomUUID()];
  mask(password, newPassword);
  const login = (secret: string) => call('POST', `${auth}/token?grant_type=password`, { body: { email, password: secret } });

  /** Chờ thư, kiểm tra tiếng Việt, bấm link rồi đổi mã lấy token. */
  const openMail = async (subject: string, text: string, verifier: string): Promise<string> => {
    const mail = await mailbox.waitForMail();
    expect.soft(mail.subject).toBe(subject);
    expect.soft(mail.html.includes(text), 'Thư dùng mẫu tiếng Việt').toBe(true);
    const link = /href="([^"]*\/auth\/v1\/verify\?[^"]*)"/.exec(mail.html)?.[1].replaceAll('&amp;', '&');
    if (!link) throw new Error('Thư không có link');
    mask(link);
    const opened = await fetch(link, { redirect: 'manual' });
    const page = new URL(opened.headers.get('location') ?? '');
    const code = page.searchParams.get('code') ?? '';
    mask(code);
    expect(page.origin + page.pathname).toBe(SITE);
    const session = await call('POST', `${auth}/token?grant_type=pkce`, { body: { auth_code: code, code_verifier: verifier } });
    expect(session.status).toBe(200);
    mask(session.body.access_token);
    return session.body.access_token;
  };

  await test.step('đăng ký', async () => {
    const { verifier, challenge } = createChallenge();
    const signup = await call('POST', `${auth}/signup?${back}`, { body: { email, password, ...challenge } });
    expect(signup.status, signup.body.msg).toBe(200);
    api.created.push(signup.body.id);
    expect((await login(password)).body.error_code).toBe('email_not_confirmed');
    await openMail('Xác nhận đăng ký tài khoản', 'Vui lòng nhấn vào nút', verifier);
    expect((await login(password)).status).toBe(200);
  });

  await test.step('quên mật khẩu', async () => {
    const { verifier, challenge } = createChallenge();
    const recover = await call('POST', `${auth}/recover?${back}`, { body: { email, ...challenge } });
    expect(recover.status, recover.body?.msg).toBe(200);
    const token = await openMail('Yêu cầu đặt lại mật khẩu', 'Đặt lại mật khẩu của bạn', verifier);
    const changed = await call('PUT', `${auth}/user`, { token, body: { password: newPassword } });
    expect(changed.status, changed.body.msg).toBe(200);
    expect((await login(password)).status, 'mật khẩu cũ').toBe(400);
    expect((await login(newPassword)).status, 'mật khẩu mới').toBe(200);
  });
});
