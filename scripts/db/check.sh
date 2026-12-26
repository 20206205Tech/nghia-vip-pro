#!/usr/bin/env bash
# Kiểm tra migration của mọi database trong database/migrations trên một Postgres TẠM (không phải Neon):
#   - version (số đầu tên file) không trùng, mỗi file có cả migrate:up và migrate:down
#   - chạy up -> rollback hết -> up -> rollback hết. Nếu down không xoá sạch thì lần up thứ hai sẽ lỗi,
#     nên không dùng IF NOT EXISTS trong migrate:up.
# Cần: dbmate, CHECK_DATABASE_URL dạng postgres://user:pass@localhost:5432 (không kèm tên database).
set -euo pipefail
base="${CHECK_DATABASE_URL:?Thiếu CHECK_DATABASE_URL}"
case "$base" in
  *@localhost:*|*@127.0.0.1:*) ;;
  *) echo "CHECK_DATABASE_URL phải là localhost" >&2; exit 1 ;;
esac

for dir in database/migrations/*/migrations; do
  db=$(basename "$(dirname "$dir")")
  echo "== $db"
  dup=$(find "$dir" -name '*.sql' -printf '%f\n' | cut -d_ -f1 | sort | uniq -d)
  [[ -z "$dup" ]] || { echo "::error::$db: trùng version $dup"; exit 1; }
  count=0
  for file in "$dir"/*.sql; do
    # Sau migrate:down phải có ít nhất một câu lệnh, không chỉ comment
    awk '/^-- migrate:up/{u=1} /^-- migrate:down/{d=1; next} d && !/^[[:space:]]*(--.*)?$/{ok=1} END{exit !(u && ok)}' "$file" ||
      { echo "::error file=$file::Thiếu migrate:up hoặc migrate:down"; exit 1; }
    count=$((count + 1))
  done
  run() { dbmate --url "$base/check_${db//-/_}?sslmode=disable" -d "$dir" --no-dump-schema "$@"; }
  run drop
  run up
  rollback_all() { for _ in $(seq "$count"); do run rollback; done; }
  rollback_all
  run up
  # Role dùng chung cả server, xoá database không mất: rollback để lần kiểm tra sau chạy được
  rollback_all
  run drop
done
echo "Đạt"
