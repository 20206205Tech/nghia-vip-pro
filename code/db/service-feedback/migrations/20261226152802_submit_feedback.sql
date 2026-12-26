-- Hàm ghi góp ý, dùng bởi Edge Function feedback.
-- - feedback_writer chỉ gọi được submit_feedback, không đọc / ghi thẳng bảng.
--   Mật khẩu của role do scripts/feedback/deploy.sh đặt, không nằm trong migration.
-- - Tối đa 5 góp ý mỗi giờ cho một người gửi. sender_hash là IP đã băm có khoá, không lưu IP gốc.

-- migrate:up
CREATE ROLE feedback_writer NOLOGIN;
ALTER TABLE feedback ADD COLUMN sender_hash text;
CREATE INDEX feedback_sender_idx ON feedback (sender_hash, created_at);

-- Trả về false khi người gửi đã hết lượt
CREATE FUNCTION submit_feedback(p_user_id text, p_content text, p_sender_hash text) RETURNS boolean
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  -- Khoá theo người gửi để nhiều request cùng lúc không vượt giới hạn
  PERFORM pg_advisory_xact_lock(hashtextextended(p_sender_hash, 0));
  IF (SELECT count(*) FROM public.feedback
      WHERE sender_hash = p_sender_hash AND created_at > now() - interval '1 hour') >= 5 THEN
    RETURN false;
  END IF;
  INSERT INTO public.feedback (user_id, content, sender_hash) VALUES (p_user_id, p_content, p_sender_hash);
  RETURN true;
END $$;
REVOKE ALL ON FUNCTION submit_feedback(text, text, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION submit_feedback(text, text, text) TO feedback_writer;

-- migrate:down
DROP FUNCTION submit_feedback(text, text, text);
DROP INDEX feedback_sender_idx;
ALTER TABLE feedback DROP COLUMN sender_hash;
DROP ROLE feedback_writer;
