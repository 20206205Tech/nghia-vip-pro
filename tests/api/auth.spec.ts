import { call, expect, test } from './support/test';

// Đăng nhập qua Kong và quyền gọi từ trình duyệt.

const SITE = 'https://motorbike-ten.vercel.app';

test.describe('Đăng nhập, qua Kong', () => {
  test('khách ẩn danh lấy được token rồi gửi được góp ý', async ({ api }) => {
    const root = `${api.gateway.url}/${api.env}`;
    const res = await call('POST', `${root}/auth/signup`, { body: {} });
    expect(res.status).toBe(200);
    api.created.push(res.body.user.id);
    const sent = await call('POST', `${root}/feedback`, { token: res.body.access_token, body: { content: api.marker } });
    expect(sent.status).toBe(201);
  });

  test('nút đăng nhập Google chuyển tới Google', async ({ api }) => {
    const query = new URLSearchParams({ provider: 'google', redirect_to: `${SITE}/` });
    const res = await fetch(`${api.gateway.url}/${api.env}/auth/authorize?${query}`, { redirect: 'manual' });
    expect(res.status).toBe(302);
    expect(new URL(res.headers.get('location') ?? '').hostname).toBe('accounts.google.com');
  });

  test('chỉ trang được phép mới gọi được từ trình duyệt', async ({ api }) => {
    const allowed = async (origin: string, path: string, method: string) => {
      const res = await fetch(`${api.gateway.url}/${api.env}/${path}`, {
        method: 'OPTIONS',
        headers: { Origin: origin, 'Access-Control-Request-Method': method, 'Access-Control-Request-Headers': 'authorization,content-type' },
      });
      return res.headers.get('access-control-allow-origin') === origin;
    };
    for (const [path, method] of [
      ['auth/token', 'POST'],
      ['auth/user', 'PUT'],
      ['feedback', 'POST'],
      ['user-settings', 'POST'],
      ['motorbike/answers', 'DELETE'],
      ['motorbike/exams', 'GET'],
    ]) {
      expect(await allowed(SITE, path, method), path).toBe(true);
      expect(await allowed('https://example.com', path, method), path).toBe(false);
    }
  });
});
