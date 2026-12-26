import { call, expect, test } from './support/test';

// Góp ý: khách ẩn danh và user đều gửi được, không ai đọc / sửa / xoá được qua API.

test.describe('Góp ý, gọi thẳng Neon', () => {
  test('khách ẩn danh và user gửi được, lưu đúng người gửi', async ({ api }) => {
    const url = `${api.feedback.url}/feedback`;
    // Khách gửi đầu tiên: từng có lỗi chỉ xảy ra ở lần gọi đầu của mỗi kết nối
    for (const person of [api.guest, api.userA]) {
      expect(await call('POST', url, { token: person.token, body: { content: api.marker } })).toMatchObject({ status: 201 });
    }
    const senders = [api.guest.id, api.userA.id];
    const rows = await api.feedback.sql`
      SELECT user_id FROM feedback WHERE content = ${api.marker} AND user_id = ANY (${senders}) ORDER BY id`;
    expect(rows.map((row) => row.user_id)).toEqual(senders);
  });

  // Chỉ nhắm vào góp ý của lượt thử, để lỡ quyền bị hở cũng không đụng dữ liệu khác
  for (const { title, method, path, body } of [
    { title: 'đọc', method: 'GET', path: '/feedback' },
    { title: 'sửa', method: 'PATCH', path: '/feedback', body: { content: 'x' } },
    { title: 'xoá', method: 'DELETE', path: '/feedback' },
  ]) {
    test(`không ${title} được`, async ({ api }) => {
      const url = `${api.feedback.url}${path}?content=eq.${encodeURIComponent(api.marker)}`;
      expect((await call(method, url, { token: api.userA.token, body })).status).toBe(403);
    });
  }

  test('không giả danh người khác được', async ({ api }) => {
    const body = { content: api.marker, user_id: api.userB.id };
    expect((await call('POST', `${api.feedback.url}/feedback`, { token: api.userA.token, body })).status).toBe(403);
  });

  test('không đọc được bảng migration', async ({ api }) => {
    expect((await call('GET', `${api.feedback.url}/schema_migrations`, { token: api.userA.token })).status).toBe(403);
  });

  test('token sai hoặc không có token thì bị từ chối', async ({ api }) => {
    for (const token of [`${api.userA.token}x`, undefined]) {
      expect((await call('POST', `${api.feedback.url}/feedback`, { token, body: { content: api.marker } })).status).toBe(401);
    }
  });
});

test.describe('Góp ý, qua Kong', () => {
  test('khách ẩn danh gửi được', async ({ api }) => {
    const res = await call('POST', `${api.gateway.url}/${api.env}/feedback`, { token: api.guest.token, body: { content: api.marker } });
    expect(res.status).toBe(201);
  });

  test('không có token thì bị từ chối', async ({ api }) => {
    expect((await call('POST', `${api.gateway.url}/${api.env}/feedback`, { body: { content: api.marker } })).status).toBe(401);
  });

  test('không có đường dẫn để đọc', async ({ api }) => {
    expect((await call('GET', `${api.gateway.url}/${api.env}/feedback`, { token: api.userA.token })).status).toBe(404);
  });
});
