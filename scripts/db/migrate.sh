#!/usr/bin/env bash
# Chạy dbmate trên một project Neon.
#   bash scripts/db/migrate.sh <database> <env> <status|migrate|rollback>
#   Ví dụ: bash scripts/db/migrate.sh service-feedback dev status
# Migration ở database/migrations/<database>, project Neon tên <database>-<env>.
# Địa chỉ kết nối lấy từ Neon API, không cần lưu thêm secret.
# Cần: dbmate, jq, NEON_API_KEY (không có thì lấy từ Doppler).
set -euo pipefail
db="${1:?Thiếu database}" env="${2:?Thiếu env}" command="${3:?Thiếu lệnh}"
case "$env" in localhost|dev|stg|prod) ;; *) echo "env phải là localhost, dev, stg, prod" >&2; exit 1 ;; esac
case "$command" in status|migrate|rollback) ;; *) echo "Lệnh phải là status, migrate, rollback" >&2; exit 1 ;; esac
dir="database/migrations/$db"
[[ -d "$dir" ]] || { echo "Không có $dir" >&2; exit 1; }

source scripts/db/neon.sh
name="$db-$env"
id=$(neon_project_id "$name")
# Kết nối trực tiếp (không qua pooler): khoá --migration-lock cần giữ nguyên một phiên
url=$(neon "/projects/$id/connection_uri?database_name=neondb&role_name=neondb_owner&pooled=false" | jq -r .uri)
mask "$url"
password=$(sed -nE 's#^[^:]+://[^:]+:([^@]+)@.*#\1#p' <<< "$url")
[[ -z "$password" ]] || mask "$password"

echo "== $name: $command"
DATABASE_URL="$url" dbmate -d "$dir" --no-dump-schema --migration-lock "$command"
