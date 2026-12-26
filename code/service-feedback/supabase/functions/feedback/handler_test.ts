import { type Deps, handle } from './handler.ts';

const equal = (a: unknown, b: unknown) => {
  if (JSON.stringify(a) !== JSON.stringify(b)) throw new Error(`${JSON.stringify(a)} khác ${JSON.stringify(b)}`);
};

function setup(over: Partial<Deps> = {}) {
  const saved: unknown[] = [];
  const deps: Deps = {
    allowedOrigins: ['https://app.test'],
    verifyCaptcha: (t) => Promise.resolve(t === 'ok'),
    verifyUser: (t) => Promise.resolve(t === 'good' ? 'user-1' : null),
    hashSender: (ip) => Promise.resolve(`h:${ip}`),
    save: (...args) => (saved.push(args), Promise.resolve(true)),
    ...over,
  };
  const send = async (body: unknown, headers: Record<string, string> = {}, method = 'POST') => {
    const req = new Request('https://x.test', {
      method,
      headers: { 'x-forwarded-for': '1.2.3.4, 5.6.7.8', ...headers },
      body: method === 'POST' ? (typeof body === 'string' ? body : JSON.stringify(body)) : undefined,
    });
    const res = await handle(req, deps);
    return { status: res.status, headers: res.headers, error: res.status === 204 ? undefined : (await res.json()).error };
  };
  return { saved, send };
}
const ok = { content: ' xin chào ', captchaToken: 'ok' };

Deno.test('khách gửi được, user_id trống', async () => {
  const { saved, send } = setup();
  equal((await send(ok)).status, 201);
  equal(saved, [[null, 'xin chào', 'h:1.2.3.4']]);
});

Deno.test('user đăng nhập gửi được, có user_id', async () => {
  const { saved, send } = setup();
  equal((await send(ok, { authorization: 'Bearer good' })).status, 201);
  equal(saved, [['user-1', 'xin chào', 'h:1.2.3.4']]);
});

Deno.test('request không hợp lệ bị từ chối và không ghi', async () => {
  const { saved, send } = setup();
  const cases: [unknown, Record<string, string>, number, string][] = [
    ['{', {}, 400, 'invalid_json'],
    ['null', {}, 400, 'invalid_content'],
    [{ ...ok, content: '   ' }, {}, 400, 'invalid_content'],
    [{ ...ok, content: 'a'.repeat(5001) }, {}, 400, 'invalid_content'],
    [{ ...ok, content: 'a\0b' }, {}, 400, 'invalid_content'],
    [{ ...ok, content: 'a'.repeat(40_000) }, {}, 413, 'too_large'],
    [{ content: 'a' }, {}, 400, 'captcha_required'],
    [{ ...ok, captchaToken: 'bot' }, {}, 403, 'captcha_failed'],
    [ok, { authorization: 'Bearer bad' }, 401, 'invalid_token'],
  ];
  for (const [body, headers, status, error] of cases) {
    const res = await send(body, headers);
    equal([res.status, res.error], [status, error]);
  }
  equal((await send(null, {}, 'GET')).status, 405);
  equal(saved, []);
});

Deno.test('hết lượt trả về 429, lỗi database không lộ chi tiết', async () => {
  equal((await setup({ save: () => Promise.resolve(false) }).send(ok)).status, 429);
  const res = await setup({ save: () => Promise.reject(new Error('bí mật')) }).send(ok);
  equal([res.status, res.error], [500, 'internal_error']);
});

Deno.test('CORS chỉ cho origin đã khai báo', async () => {
  const { send } = setup();
  const good = await send(null, { origin: 'https://app.test' }, 'OPTIONS');
  equal([good.status, good.headers.get('access-control-allow-origin')], [204, 'https://app.test']);
  equal((await send(null, { origin: 'https://evil.test' }, 'OPTIONS')).headers.get('access-control-allow-origin'), null);
});
