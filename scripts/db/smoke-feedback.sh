#!/usr/bin/env bash
# Gửi thử một góp ý thật qua Neon Data API trên DEV, như một khách chưa đăng nhập:
#   xin token tạm của Supabase -> gửi góp ý -> thử đọc, sửa, xoá, giả danh (phải bị từ chối) -> dọn sạch.
# Gọi thẳng Neon, rồi gọi qua Kong: GATEWAY_URL nếu có, không thì build Kong từ repo và chạy tạm (cần Docker).
# Chỉ chạy trên dev. Cần: jq, psql, NEON_API_KEY và SUPABASE_ACCESS_TOKEN_DEV (không có thì lấy từ Doppler).
set -euo pipefail
source scripts/db/neon.sh
marker="smoke-test $(date -u +%Y%m%dT%H%M%SZ)-$RANDOM"
failed=0
gateway="${GATEWAY_URL:-}"

# --- Neon dev ---
id=$(neon_project_id service-feedback-dev)
branch=$(neon "/projects/$id/branches" | jq -r 'first(.branches[] | select(.default)) | .id')
api=$(neon "/projects/$id/branches/$branch/data-api/neondb" | jq -r .url)
mask "$api"
db_url=$(neon "/projects/$id/connection_uri?database_name=neondb&role_name=neondb_owner&pooled=false" | jq -r .uri)
mask "$db_url"
PGPASSWORD=$(sed -nE 's#^[^:]+://[^:]+:([^@]+)@.*#\1#p' <<< "$db_url")
export PGPASSWORD
mask "$PGPASSWORD"
# Mật khẩu đưa qua PGPASSWORD, không nằm trong tham số dòng lệnh
sql() { psql -X -q -At -v ON_ERROR_STOP=1 -v marker="$marker" -d "$(sed -E 's#^([^:]+://[^:]+):[^@]+@#\1@#' <<< "$db_url")"; }

# --- Supabase dev ---
token="${SUPABASE_ACCESS_TOKEN_DEV:-$(doppler secrets get SUPABASE_ACCESS_TOKEN_DEV --plain)}"
mask "$token"
(umask 077; printf 'Authorization: Bearer %s\n' "$token" > "$tmp/supabase")
management=https://api.supabase.com/v1/projects
ref=$(curl -sSf --retry 3 --max-time 30 -H "@$tmp/supabase" "$management" |
  jq -r '[.[] | select(.name == "nghia-vip-dev") | .id] | if length == 1 then .[0] else empty end')
[[ -n "$ref" ]] || { echo "::error::Không tìm thấy đúng một project Supabase nghia-vip-dev"; exit 1; }
mask "$ref"
keys=$(curl -sSf --retry 3 --max-time 30 -H "@$tmp/supabase" "$management/$ref/api-keys?reveal=true")
anon=$(jq -r 'first(.[] | select(.name == "anon") | .api_key) // empty' <<< "$keys")
service=$(jq -r 'first(.[] | select(.name == "service_role") | .api_key) // empty' <<< "$keys")
[[ -n "$anon" && -n "$service" ]] || { echo "::error::Không lấy được khoá anon / service_role của Supabase dev"; exit 1; }
mask "$anon"
mask "$service"
auth="https://$ref.supabase.co/auth/v1"

user=""
cleanup() {
  docker rm -f feedback-smoke >/dev/null 2>&1 || true
  sql <<< "DELETE FROM feedback WHERE content = :'marker';" || echo "::warning::Chưa xoá được góp ý thử"
  if [[ -n "$user" ]]; then
    (umask 077; printf 'apikey: %s\nAuthorization: Bearer %s\n' "$service" "$service" > "$tmp/admin")
    curl -sSf -o /dev/null --max-time 30 -X DELETE -H "@$tmp/admin" "$auth/admin/users/$user" || echo "::warning::Chưa xoá được khách thử"
  fi
  rm -rf "$tmp"
}
trap cleanup EXIT

# Gọi API rồi so mã HTTP. In request và response, địa chỉ API được che
base=$api
call() {
  local title=$1 want=$2 method=$3 path=$4 body=${5:-} header=${6:-$tmp/guest} code
  code=$(curl -sS -o "$tmp/body" -w '%{http_code}' --max-time 30 -X "$method" -H "@$header" \
    -H 'Content-Type: application/json' -H 'Prefer: return=minimal' ${body:+-d "$body"} "$base$path")
  echo
  echo "$title"
  echo "  > $method $path $body"
  echo "  < HTTP $code $(head -c 300 "$tmp/body")"
  if [[ "$code" =~ ^($want)$ ]]; then echo "  ĐẠT"; else echo "::error::$title: chờ HTTP $want, nhận $code"; failed=1; fi
}

(umask 077; printf 'apikey: %s\n' "$anon" > "$tmp/apikey")
code=$(curl -sS -o "$tmp/signup" -w '%{http_code}' --max-time 30 -H "@$tmp/apikey" -H 'Content-Type: application/json' -d '{}' "$auth/signup")
[[ "$code" = 200 ]] || { echo "::error::Không xin được token tạm, HTTP $code $(jq -r '.msg // .message // empty' "$tmp/signup")"; exit 1; }
user=$(jq -r .user.id "$tmp/signup")
jwt=$(jq -r .access_token "$tmp/signup")
mask "$jwt"
echo "Supabase cấp token tạm: HTTP $code, is_anonymous=$(jq -r .user.is_anonymous "$tmp/signup")"
(umask 077; printf 'Authorization: Bearer %s\n' "$jwt" > "$tmp/guest"; printf 'Authorization: Bearer %sx\n' "$jwt" > "$tmp/fake"; printf 'X-Test: 1\n' > "$tmp/none")

denied="401|403"
content=$(jq -nc --arg content "$marker" '{content: $content}')
call "Khách gửi góp ý" 201 POST /feedback "$content"
# Gửi lần hai: từng có lỗi chỉ xảy ra ở lần gọi đầu của mỗi kết nối
call "Khách gửi lần hai" 201 POST /feedback "$content"
call "Đọc góp ý" "$denied" GET /feedback
call "Sửa góp ý" "$denied" PATCH "/feedback?id=gt.0" '{"content":"x"}'
call "Xoá góp ý" "$denied" DELETE "/feedback?id=gt.0"
call "Khai là người khác" "$denied" POST /feedback "$(jq -c '. + {user_id: "nguoi-khac"}' <<< "$content")"
call "Đọc bảng migration" "$denied" GET /schema_migrations
call "Token bị sửa" "400|401|403" POST /feedback "$content" "$tmp/fake"
call "Không có token" "400|401" POST /feedback "$content" "$tmp/none"

# --- Qua Kong ---
if [[ -z "$gateway" ]]; then
  gateway=http://localhost:10000
  host=${api#https://}
  host=${host%%/*}
  mask "$host"
  docker build -q -f docker/gateway/Dockerfile -t feedback-smoke . >/dev/null
  DECK_NEON_FEEDBACK_HOST_DEV=$host docker run -d --name feedback-smoke -p 127.0.0.1:10000:10000 \
    -e DECK_NEON_FEEDBACK_HOST_DEV -e DECK_NEON_FEEDBACK_HOST_PROD=neon.invalid -e DECK_NEON_FEEDBACK_HOST_STG=neon.invalid -e DECK_NEON_FEEDBACK_HOST_TEST=neon.invalid \
    -e DECK_REQUEST_KONG_SECRET=smoke feedback-smoke >/dev/null
fi
# Chờ Kong khởi động (Render gói free ngủ khi không có ai gọi)
for _ in $(seq 40); do
  code=$(curl -s -o /dev/null -m 10 -w '%{http_code}' "$gateway/favicon.ico") || true
  [[ "$code" != 200 ]] || break
  sleep 3
done
echo
echo "Kong: $gateway, sẵn sàng: HTTP $code"
base=$gateway
call "Qua Kong: khách gửi góp ý" 201 POST /dev/feedback "$content"
call "Qua Kong: không có token" "400|401" POST /dev/feedback "$content" "$tmp/none"
call "Qua Kong: đọc góp ý, không có route" 404 GET /dev/feedback

echo
rows=$(sql <<< "SELECT count(*) || ' ' || min(user_id) || ' ' || max(user_id) FROM feedback WHERE content = :'marker';")
if [[ "$rows" = "3 $user $user" ]]; then
  echo "Trong Neon: đúng 3 góp ý, user_id khớp với khách. ĐẠT"
else
  echo "::error::Trong Neon phải có đúng 3 góp ý của khách, nhưng nhận: ${rows:-không có dòng nào}"
  failed=1
fi
exit "$failed"
