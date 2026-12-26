-- Cho web gửi góp ý thẳng qua Neon Data API bằng token Supabase (user hoặc khách đăng nhập ẩn danh).
-- - Chỉ được thêm, và chỉ được gửi cột content. Không đọc, sửa, xoá được.
-- - user_id tự lấy từ token, người gửi không tự khai được.
-- Khi bật Data API: nhà cung cấp Other, KHÔNG tick "Grant public schema access" (mở mọi bảng cho mọi user).

-- migrate:up
-- Data API tạo sẵn role này; tạo trước để migration chạy được cả ở nơi chưa bật
DO $$ BEGIN
  IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname = 'authenticated') THEN
    CREATE ROLE authenticated NOLOGIN;
  END IF;
END $$;

-- auth.user_id() do Data API tạo. Gọi trong plpgsql nên chỉ cần có lúc chạy, không cần có lúc migrate
CREATE FUNCTION current_user_id() RETURNS text
LANGUAGE plpgsql STABLE SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  RETURN auth.user_id();
END $$;

ALTER TABLE feedback ALTER COLUMN user_id SET DEFAULT current_user_id();
GRANT INSERT (content) ON feedback TO authenticated;
CREATE POLICY feedback_insert ON feedback FOR INSERT TO authenticated WITH CHECK (user_id = current_user_id());

-- migrate:down
-- Giữ role authenticated vì Data API dùng chung
DROP POLICY feedback_insert ON feedback;
REVOKE INSERT (content) ON feedback FROM authenticated;
ALTER TABLE feedback ALTER COLUMN user_id DROP DEFAULT;
DROP FUNCTION current_user_id();
