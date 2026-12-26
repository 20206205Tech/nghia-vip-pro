-- Cài đặt của user, mỗi cài đặt một dòng (khoá, giá trị). Web đọc / ghi thẳng qua Neon Data API bằng token Supabase.
-- - Chỉ user đã đăng nhập, khách ẩn danh không dùng được.
-- - Mỗi user chỉ thấy và sửa cài đặt của mình; user_id tự lấy từ token, không tự khai được.
-- - Lưu lại cùng một khoá là ghi đè giá trị cũ (upsert theo user_id, key).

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

CREATE TABLE settings (
  user_id text NOT NULL DEFAULT current_member_id(),
  key text NOT NULL CHECK (key ~ '^[a-z0-9_.-]{1,70}$'),
  value jsonb NOT NULL CHECK (length(value::text) <= 10000),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, key)
);

CREATE FUNCTION set_updated_at() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  NEW.updated_at = now();
  RETURN NEW;
END $$;
CREATE TRIGGER settings_updated_at BEFORE UPDATE ON settings FOR EACH ROW EXECUTE FUNCTION set_updated_at();

ALTER TABLE settings ENABLE ROW LEVEL SECURITY;
GRANT SELECT, INSERT (key, value), UPDATE (key, value) ON settings TO authenticated;
CREATE POLICY settings_own ON settings TO authenticated
  USING (user_id = current_member_id()) WITH CHECK (user_id = current_member_id());

-- migrate:down
-- Giữ role authenticated vì Data API dùng chung
DROP TABLE settings;
DROP FUNCTION set_updated_at();
DROP FUNCTION current_member_id();
