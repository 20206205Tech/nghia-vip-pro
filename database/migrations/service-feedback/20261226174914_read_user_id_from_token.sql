-- Lấy mã user thẳng từ token (request.jwt.claims do Data API đặt cho từng request, sau khi đã kiểm tra token).
-- Không dùng auth.user_id(): lần gọi đầu trên mỗi kết nối nó trả về rỗng, vì lúc nạp pg_session_jwt 0.5.0
-- giá trị request.jwt.claims bị xoá. Khi đó góp ý bị từ chối 403, lúc được lúc không.

-- migrate:up
CREATE OR REPLACE FUNCTION current_user_id() RETURNS text
LANGUAGE sql STABLE SECURITY INVOKER SET search_path = pg_catalog, pg_temp AS $$
  SELECT nullif(current_setting('request.jwt.claims', true), '')::json ->> 'sub'
$$;

-- migrate:down
CREATE OR REPLACE FUNCTION current_user_id() RETURNS text
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  RETURN auth.user_id();
END $$;
