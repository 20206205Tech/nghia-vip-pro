-- Tiến độ ôn thi bằng lái xe máy: câu đã trả lời và kết quả thi thử. Web đọc / ghi thẳng qua Neon Data API bằng token Supabase.
-- - Chỉ user đã đăng nhập, khách ẩn danh không dùng được.
-- - Mỗi user chỉ thấy, sửa, xoá tiến độ của mình; user_id tự lấy từ token, không tự khai được.
-- - Mỗi câu, mỗi đề chỉ giữ lần gần nhất (upsert), nên mỗi user có tối đa 600 câu và 100 đề.

-- migrate:up
-- Data API tạo sẵn role này; tạo trước để migration chạy được cả ở nơi chưa bật
DO $$ BEGIN
  IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname = 'authenticated') THEN
    CREATE ROLE authenticated NOLOGIN;
  END IF;
END $$;

-- Mã user trong token, rỗng nếu là khách ẩn danh hoặc token không ghi rõ.
-- Không dùng auth.user_id(): lần gọi đầu trên mỗi kết nối nó trả về rỗng
CREATE FUNCTION current_member_id() RETURNS text
LANGUAGE sql STABLE SET search_path = pg_catalog, pg_temp AS $$
  SELECT CASE WHEN claims ->> 'is_anonymous' = 'false' THEN claims ->> 'sub' END
  FROM (SELECT nullif(current_setting('request.jwt.claims', true), '')::json AS claims) AS token
$$;

-- question_id là số câu trong bộ 600 câu của nhà nước
CREATE TABLE answers (
  user_id text NOT NULL DEFAULT current_member_id(),
  question_id smallint NOT NULL CHECK (question_id BETWEEN 1 AND 600),
  correct boolean NOT NULL,
  wrong_count integer NOT NULL CHECK (wrong_count >= 0),
  answered_at timestamptz NOT NULL,
  PRIMARY KEY (user_id, question_id)
);

-- exam_key là mã đề trên web: t0, t1, ...
CREATE TABLE exam_results (
  user_id text NOT NULL DEFAULT current_member_id(),
  exam_key text NOT NULL CHECK (exam_key ~ '^t[0-9]{1,2}$'),
  score smallint NOT NULL CHECK (score BETWEEN 0 AND 100),
  passed boolean NOT NULL,
  finished_at timestamptz NOT NULL,
  PRIMARY KEY (user_id, exam_key)
);

ALTER TABLE answers ENABLE ROW LEVEL SECURITY;
ALTER TABLE exam_results ENABLE ROW LEVEL SECURITY;
GRANT SELECT, DELETE,
  INSERT (question_id, correct, wrong_count, answered_at),
  UPDATE (question_id, correct, wrong_count, answered_at) ON answers TO authenticated;
GRANT SELECT, DELETE,
  INSERT (exam_key, score, passed, finished_at),
  UPDATE (exam_key, score, passed, finished_at) ON exam_results TO authenticated;
CREATE POLICY answers_own ON answers TO authenticated
  USING (user_id = current_member_id()) WITH CHECK (user_id = current_member_id());
CREATE POLICY exam_results_own ON exam_results TO authenticated
  USING (user_id = current_member_id()) WITH CHECK (user_id = current_member_id());

-- migrate:down
-- Giữ role authenticated vì Data API dùng chung
DROP TABLE exam_results;
DROP TABLE answers;
DROP FUNCTION current_member_id();
