#!/usr/bin/env bash
# Neon Data API: cho web gọi thẳng database bằng token đăng nhập của Supabase cùng môi trường.
#   bash scripts/db/data-api.sh <database> <env> <enable|refresh>
#   enable   Bật nếu chưa bật. Đã bật thì chỉ kiểm tra, không đổi cấu hình
#   refresh  Cho Data API đọc lại bảng và cột sau khi migrate
# Bật xong chưa ai đọc / ghi được gì: quyền từng bảng do migration cấp (GRANT + policy).
# Cần: jq, NEON_API_KEY và SUPABASE_ACCESS_TOKEN_<ENV> (không có thì lấy từ Doppler).
set -euo pipefail
db="${1:?Thiếu database}" env="${2:?Thiếu env}" command="${3:?Thiếu lệnh}"
case "$env" in localhost|dev|stg|prod) ;; *) echo "env phải là localhost, dev, stg, prod" >&2; exit 1 ;; esac
case "$command" in enable|refresh) ;; *) echo "Lệnh phải là enable, refresh" >&2; exit 1 ;; esac
source scripts/db/neon.sh

name="$db-$env"
id=$(neon_project_id "$name")
branch=$(neon "/projects/$id/branches" | jq -r 'first(.branches[] | select(.default)) | .id')
api="https://console.neon.tech/api/v2/projects/$id/branches/$branch/data-api/neondb"

# In ra mã HTTP, nội dung ở $tmp/body. 423: Neon đang bận việc khác trên project, chờ rồi thử lại
request() {
  local method=$1 body=${2:-} code
  for _ in 1 2 3 4 5 6; do
    code=$(curl -sS -o "$tmp/body" -w '%{http_code}' --max-time 60 -X "$method" -H "@$tmp/neon" \
      -H 'Content-Type: application/json' ${body:+-d "$body"} "$api")
    [[ "$code" = 423 ]] || break
    sleep "${RETRY_WAIT:-5}"
  done
  echo "$code"
}
fail() {
  local message=$1
  echo "::error::$name: $message" >&2
  exit 1
}

if [[ "$command" = refresh ]]; then
  code=$(request PATCH '{}')
  [[ "$code" = 2?? ]] || fail "không làm mới được Data API, HTTP $code $(jq -r '.message // empty' "$tmp/body")"
  echo "== $name: Data API đã đọc lại bảng"
  exit
fi

# Địa chỉ khoá công khai của Supabase, Neon dùng để kiểm tra token
token_name="SUPABASE_ACCESS_TOKEN_${env^^}"
token="${!token_name:-$(doppler secrets get "$token_name" --plain)}"
mask "$token"
(umask 077; printf 'Authorization: Bearer %s\n' "$token" > "$tmp/supabase")
ref=$(curl -sSf --retry 3 --max-time 30 -H "@$tmp/supabase" https://api.supabase.com/v1/projects |
  jq -r --arg name "nghia-vip-$env" '[.[] | select(.name == $name) | .id] | if length == 1 then .[0] else empty end')
[[ -n "$ref" ]] || fail "không tìm thấy đúng một project Supabase nghia-vip-$env"
mask "$ref"
jwks="https://$ref.supabase.co/auth/v1/.well-known/jwks.json"
curl -sSf --retry 3 --max-time 30 "$jwks" | jq -e '.keys | length > 0' > /dev/null || fail "Supabase chưa có khoá ký token công khai"

code=$(request GET)
case "$code" in
  200)
    current=$(jq -r '.jwks_url // empty' "$tmp/body")
    [[ -z "$current" || "$current" = "$jwks" ]] || fail "Data API đang dùng nhà cung cấp đăng nhập khác, kiểm tra lại trên Neon"
    echo "== $name: Data API đã bật sẵn" ;;
  404)
    body=$(jq -n --arg jwks "$jwks" '{auth_provider: "external", provider_name: "Supabase", jwks_url: $jwks, jwt_audience: "authenticated", add_default_grants: false}')
    code=$(request POST "$body")
    [[ "$code" = 2?? ]] || fail "không bật được Data API, HTTP $code $(jq -r '.message // empty' "$tmp/body")"
    echo "== $name: đã bật Data API" ;;
  *) fail "không xem được Data API, HTTP $code $(jq -r '.message // empty' "$tmp/body")" ;;
esac

# Không có token thì phải bị từ chối
url=$(jq -r .url "$tmp/body")
mask "$url"
for _ in $(seq 12); do
  code=$(curl -sS -o /dev/null -w '%{http_code}' --max-time 20 "$url/") || true
  [[ "$code" = 401 || "$code" = 2?? ]] && break
  sleep "${RETRY_WAIT:-5}"
done
[[ "$code" = 401 ]] || fail "gọi không có token phải bị từ chối (401), nhưng nhận HTTP $code"
echo "== $name: gọi không có token bị từ chối, đúng"
