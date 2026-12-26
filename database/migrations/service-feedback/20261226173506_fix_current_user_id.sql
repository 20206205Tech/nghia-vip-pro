-- Sửa lỗi gửi góp ý bị 403 "permission denied for schema auth".
-- Schema auth thuộc về Neon: role authenticated không được dùng và ta không cấp thêm quyền được,
-- chỉ chủ database được dùng. Vì vậy hàm chạy bằng quyền chủ database; nó chỉ trả về mã user trong token.

-- migrate:up
ALTER FUNCTION current_user_id() SECURITY DEFINER;

-- migrate:down
ALTER FUNCTION current_user_id() SECURITY INVOKER;
