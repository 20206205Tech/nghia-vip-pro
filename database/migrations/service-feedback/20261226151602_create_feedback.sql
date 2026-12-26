-- Bảng góp ý của người dùng.
-- user_id: id user Supabase (claim sub), để trống được cho tới khi chốt có nhận góp ý của khách hay không.
-- RLS bật nhưng chưa có policy: qua Data API chưa ai đọc / ghi được, sẽ thêm policy ở migration sau.

-- migrate:up
CREATE TABLE feedback (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  user_id text,
  content text NOT NULL CHECK (length(content) BETWEEN 1 AND 5000),
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE feedback ENABLE ROW LEVEL SECURITY;

-- migrate:down
DROP TABLE feedback;
