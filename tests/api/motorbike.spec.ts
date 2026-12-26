import { call, expect, test } from './support/test';

// Tiến độ ôn thi A1: chỉ user đã đăng nhập, mỗi người chỉ thấy, sửa, xoá của mình.

const answer = (question_id: number, correct: boolean, wrong_count: number) => ({
  question_id,
  correct,
  wrong_count,
  answered_at: '2026-01-01T00:00:00+00:00',
});
const exam = { exam_key: 't1', score: 22, passed: true, finished_at: '2026-01-01T00:00:00+00:00' };

test.describe('Tiến độ ôn thi, qua Kong', () => {
  test('lưu nhiều câu, ghi đè, xoá: mỗi user chỉ đụng tới của mình', async ({ api }) => {
    const url = `${api.gateway.url}/${api.env}/motorbike/answers`;
    const read = async (token: string) => {
      const res = await call('GET', `${url}?select=question_id,correct,wrong_count&order=question_id`, { token });
      return res.body;
    };
    const { userA, userB } = api;
    expect((await call('POST', url, { token: userA.token, body: [answer(1, false, 1), answer(2, true, 0)] })).status).toBe(201);
    expect((await call('POST', url, { token: userA.token, body: [answer(1, true, 1)] })).status).toBe(201);
    expect((await call('POST', url, { token: userB.token, body: [answer(1, false, 5)] })).status).toBe(201);
    expect(await read(userA.token)).toEqual([
      { question_id: 1, correct: true, wrong_count: 1 },
      { question_id: 2, correct: true, wrong_count: 0 },
    ]);

    expect((await call('DELETE', url, { token: userA.token })).status).toBe(204);
    expect(await read(userA.token)).toEqual([]);
    expect(await read(userB.token)).toEqual([{ question_id: 1, correct: false, wrong_count: 5 }]);
  });

  test('lưu, ghi đè và xoá kết quả thi thử', async ({ api }) => {
    const url = `${api.gateway.url}/${api.env}/motorbike/exams`;
    const { token } = api.userA;
    for (const score of [20, 22]) {
      expect((await call('POST', url, { token, body: [{ ...exam, score }] })).status).toBe(201);
    }
    expect((await call('GET', `${url}?select=exam_key,score`, { token })).body).toEqual([{ exam_key: 't1', score: 22 }]);
    expect((await call('GET', url, { token: api.userB.token })).body).toEqual([]);
    expect((await call('DELETE', url, { token })).status).toBe(204);
  });

  test('khách ẩn danh không lưu được, đọc không thấy gì', async ({ api }) => {
    const url = `${api.gateway.url}/${api.env}/motorbike`;
    const { token } = api.guest;
    expect((await call('POST', `${url}/answers`, { token, body: [answer(1, true, 0)] })).status).toBe(403);
    expect((await call('POST', `${url}/exams`, { token, body: [exam] })).status).toBe(403);
    expect((await call('GET', `${url}/answers`, { token })).body).toEqual([]);
  });

  test('không giả danh, không gửi dữ liệu sai được', async ({ api }) => {
    const url = `${api.gateway.url}/${api.env}/motorbike/answers`;
    const { token } = api.userA;
    expect((await call('POST', url, { token, body: [{ ...answer(3, true, 0), user_id: api.userB.id }] })).status).toBe(403);
    expect((await call('POST', url, { token, body: [answer(601, true, 0)] })).status).toBe(400);
  });

  test('không có token thì bị từ chối', async ({ api }) => {
    for (const path of ['answers', 'exams']) {
      expect((await call('GET', `${api.gateway.url}/${api.env}/motorbike/${path}`)).status).toBe(401);
    }
  });
});
