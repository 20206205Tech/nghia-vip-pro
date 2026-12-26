import { call, expect, test } from './support/test';

// Cài đặt của user: chỉ user đã đăng nhập, mỗi người chỉ thấy và sửa của mình.

const UPSERT = '/settings?on_conflict=user_id,key';
const prefer = 'resolution=merge-duplicates';

test.describe('Cài đặt của user, gọi thẳng Neon', () => {
  test('lưu, ghi đè, mỗi user chỉ thấy của mình', async ({ api }) => {
    const save = (token: string, value: unknown) =>
      call('POST', api.setting.url + UPSERT, { token, prefer, body: { key: 'theme', value } });
    const read = (token: string) => call('GET', `${api.setting.url}/settings?select=key,value`, { token });

    expect((await save(api.userA.token, 'dark')).status).toBe(201);
    expect((await save(api.userB.token, 'blue')).status).toBe(201);
    expect((await save(api.userA.token, { mode: 'light' })).status).toBe(201);
    expect(await read(api.userA.token)).toEqual({ status: 200, body: [{ key: 'theme', value: { mode: 'light' } }] });
    expect(await read(api.userB.token)).toEqual({ status: 200, body: [{ key: 'theme', value: 'blue' }] });
  });

  test('khách ẩn danh không lưu được, đọc không thấy gì', async ({ api }) => {
    const { token } = api.guest;
    const saved = await call('POST', api.setting.url + UPSERT, { token, prefer, body: { key: 'theme', value: 'x' } });
    expect(saved.status).toBe(403);
    expect(await call('GET', `${api.setting.url}/settings`, { token })).toEqual({ status: 200, body: [] });
  });

  test('không giả danh người khác được', async ({ api }) => {
    const body = { key: 'gia-danh', value: 'x', user_id: api.userB.id };
    expect((await call('POST', api.setting.url + UPSERT, { token: api.userA.token, prefer, body })).status).toBe(403);
  });

  test('không xoá được', async ({ api }) => {
    const url = `${api.setting.url}/settings?user_id=eq.${api.userA.id}`;
    expect((await call('DELETE', url, { token: api.userA.token })).status).toBe(403);
  });

  test('khoá sai mẫu thì báo lỗi 400', async ({ api }) => {
    const body = { key: 'SAI KHOA', value: 'x' };
    expect((await call('POST', api.setting.url + UPSERT, { token: api.userA.token, prefer, body })).status).toBe(400);
  });

  test('không đọc được bảng migration', async ({ api }) => {
    expect((await call('GET', `${api.setting.url}/schema_migrations`, { token: api.userA.token })).status).toBe(403);
  });

  test('token sai hoặc không có token thì bị từ chối', async ({ api }) => {
    for (const token of [`${api.userA.token}x`, undefined]) {
      expect((await call('GET', `${api.setting.url}/settings`, { token })).status).toBe(401);
    }
  });
});

test.describe('Cài đặt của user, qua Kong', () => {
  test('lưu, ghi đè rồi đọc lại, không cần tự thêm on_conflict', async ({ api }) => {
    const url = `${api.gateway.url}/${api.env}/user-settings`;
    const { token } = api.userA;
    for (const value of ['vi', 'en']) {
      expect((await call('POST', url, { token, body: { key: 'lang', value } })).status).toBe(201);
    }
    expect(await call('GET', `${url}?key=eq.lang&select=key,value`, { token })).toEqual({
      status: 200,
      body: [{ key: 'lang', value: 'en' }],
    });
  });

  test('khách ẩn danh không lưu được', async ({ api }) => {
    const body = { key: 'lang', value: 'x' };
    expect((await call('POST', `${api.gateway.url}/${api.env}/user-settings`, { token: api.guest.token, body })).status).toBe(403);
  });

  test('không có token thì bị từ chối', async ({ api }) => {
    expect((await call('GET', `${api.gateway.url}/${api.env}/user-settings`)).status).toBe(401);
  });

  test('không có đường dẫn để xoá', async ({ api }) => {
    expect((await call('DELETE', `${api.gateway.url}/${api.env}/user-settings`, { token: api.userA.token })).status).toBe(404);
  });
});
