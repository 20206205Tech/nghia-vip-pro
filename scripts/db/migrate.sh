#!/usr/bin/env bash
# Chạy dbmate trên một project Neon.
#   bash scripts/db/migrate.sh <database> <env> <status|migrate|rollback>
#   Ví dụ: bash scripts/db/migrate.sh service-feedback dev status
# Migration ở database/migrations/<database>/migrations, project Neon tên <database>-<env>.
# Địa chỉ kết nối lấy từ Neon API, không cần lưu thêm secret.
# Cần: dbmate, jq, NEON_API_KEY (không có thì lấy từ Doppler).
set -euo pipefail
db="${1:?Thiếu database}" env="${2:?Thiếu env}" command="${3:?Thiếu lệnh}"
case "$env" in dev|test|stg|prod) ;; *) echo "env phải là dev, test, stg, prod" >&2; exit 1 ;; esac
case "$command" in status|migrate|rollback) ;; *) echo "Lệnh phải là status, migrate, rollback" >&2; exit 1 ;; esac
dir="database/migrations/$db/migrations"
[[ -d "$dir" ]] || { echo "Không có $dir" >&2; exit 1; }

key="${NEON_API_KEY:-$(doppler secrets get NEON_API_KEY --plain)}"
org=$(sed -nE 's/.*"(org-[a-z0-9-]+)".*/\1/p' code/infra/terraform/neon/variables.tf)
mask() {
  local value=$1
  [[ -z "${GITHUB_ACTIONS:-}" ]] || echo "::add-mask::$value"
}
mask "$key"

header=$(mktemp)
trap 'rm -f "$header"' EXIT
printf 'Authorization: Bearer %s\n' "$key" > "$header"
neon() {
  local path=$1
  curl -sSf --retry 3 --max-time 30 -H "@$header" -H 'Accept: application/json' "https://console.neon.tech/api/v2$path"
}

name="$db-$env"
id=$(neon "/projects?org_id=$org&limit=100&search=$name" | jq -r --arg name "$name" '[.projects[] | select(.name == $name) | .id] | if length == 1 then .[0] else empty end')
[[ -n "$id" ]] || { echo "Không tìm thấy đúng một project Neon tên $name" >&2; exit 1; }
# Kết nối trực tiếp (không qua pooler): khoá --migration-lock cần giữ nguyên một phiên
url=$(neon "/projects/$id/connection_uri?database_name=neondb&role_name=neondb_owner&pooled=false" | jq -r .uri)
mask "$url"
password=$(sed -nE 's#^[^:]+://[^:]+:([^@]+)@.*#\1#p' <<< "$url")
[[ -z "$password" ]] || mask "$password"

echo "== $name: $command"
DATABASE_URL="$url" dbmate -d "$dir" --no-dump-schema --migration-lock "$command"
