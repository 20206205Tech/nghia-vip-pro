#!/usr/bin/env bash
# Thử thật hai API trên dev, test hoặc stg: góp ý (feedback) và cài đặt của user (settings).
#   bash scripts/db/smoke-api.sh <dev|test|stg>
# Đóng vai khách ẩn danh và hai user đã đăng nhập, gọi thẳng Neon rồi gọi qua Kong, xong thì dọn sạch.
# Kong: GATEWAY_URL nếu có, không thì build từ repo và chạy tạm (cần Docker).
# Cần: jq, psql, openssl, NEON_API_KEY và SUPABASE_ACCESS_TOKEN_<ENV> (không có thì lấy từ Doppler).
set -euo pipefail
env="${1:?Thiếu env}"
# Không bao giờ chạy trên prod
case "$env" in dev|test|stg) ;; *) echo "Chỉ chạy trên dev, test, stg" >&2; exit 1 ;; esac
source scripts/db/neon.sh
marker="smoke-test $(date -u +%Y%m%dT%H%M%SZ)-$RANDOM"
failed=0
gateway="${GATEWAY_URL:-}"
fail() {
  local message=$1
  echo "::error::$env: $message"
  failed=1
}

# --- Neon: lưu địa chỉ API và địa chỉ kết nối của từng database ---
declare -A api=() db_url=()
for db in service-feedback service-user-setting; do
  id=$(neon_project_id "$db-$env")
  branch=$(neon "/projects/$id/branches" | jq -r 'first(.branches[] | select(.default)) | .id')
  api[$db]=$(neon "/projects/$id/branches/$branch/data-api/neondb" | jq -r .url)
  mask "${api[$db]}"
  db_url[$db]=$(neon "/projects/$id/connection_uri?database_name=neondb&role_name=neondb_owner&pooled=false" | jq -r .uri)
  mask "${db_url[$db]}"
  mask "$(sed -nE 's#^[^:]+://[^:]+:([^@]+)@.*#\1#p' <<< "${db_url[$db]}")"
done
# Mật khẩu đưa qua PGPASSWORD, không nằm trong tham số dòng lệnh
sql() {
  local url=${db_url[$1]}
  PGPASSWORD=$(sed -nE 's#^[^:]+://[^:]+:([^@]+)@.*#\1#p' <<< "$url") psql -X -q -At -v ON_ERROR_STOP=1 \
    -v marker="$marker" -v users="${users[*]:-}" -d "$(sed -E 's#^([^:]+://[^:]+):[^@]+@#\1@#' <<< "$url")"
}

# --- Supabase ---
token_name="SUPABASE_ACCESS_TOKEN_${env^^}"
token="${!token_name:-$(doppler secrets get "$token_name" --plain)}"
mask "$token"
(umask 077; printf 'Authorization: Bearer %s\n' "$token" > "$tmp/supabase")
management=https://api.supabase.com/v1/projects
ref=$(curl -sSf --retry 3 --max-time 30 -H "@$tmp/supabase" "$management" |
  jq -r --arg name "nghia-vip-$env" '[.[] | select(.name == $name) | .id] | if length == 1 then .[0] else empty end')
[[ -n "$ref" ]] || { echo "::error::Không tìm thấy đúng một project Supabase nghia-vip-$env"; exit 1; }
mask "$ref"
keys=$(curl -sSf --retry 3 --max-time 30 -H "@$tmp/supabase" "$management/$ref/api-keys?reveal=true")
anon=$(jq -r 'first(.[] | select(.name == "anon") | .api_key) // empty' <<< "$keys")
service=$(jq -r 'first(.[] | select(.name == "service_role") | .api_key) // empty' <<< "$keys")
[[ -n "$anon" && -n "$service" ]] || { echo "::error::Không lấy được khoá anon / service_role của Supabase $env"; exit 1; }
mask "$anon"
mask "$service"
auth="https://$ref.supabase.co/auth/v1"
(umask 077; printf 'apikey: %s\n' "$anon" > "$tmp/apikey"; printf 'apikey: %s\nAuthorization: Bearer %s\n' "$service" "$service" > "$tmp/admin")

users=()
cleanup() {
  docker rm -f api-smoke >/dev/null 2>&1 || true
  sql service-feedback <<< "DELETE FROM feedback WHERE content = :'marker';" || echo "::warning::Chưa xoá được góp ý thử"
  sql service-user-setting <<< "DELETE FROM settings WHERE user_id = ANY (string_to_array(:'users', ' '));" || echo "::warning::Chưa xoá được cài đặt thử"
  for user in "${users[@]}"; do
    curl -sSf -o /dev/null --max-time 30 -X DELETE -H "@$tmp/admin" "$auth/admin/users/$user" || echo "::warning::Chưa xoá được user thử"
  done
  rm -rf "$tmp"
}
trap cleanup EXIT

supabase() {
  local header=$1 path=$2 body=$3
  curl -sSf --max-time 30 -H "@$tmp/$header" -H 'Content-Type: application/json' -d "$body" "$auth$path"
}
# Lưu token thành file header, dùng tên file để chọn người gọi
save_token() {
  local name=$1 jwt=$2
  mask "$jwt"
  (umask 077; printf 'Authorization: Bearer %s\n' "$jwt" > "$tmp/$name")
}
login_guest() {
  supabase apikey /signup '{}' > "$tmp/signup"
  users+=("$(jq -r .user.id "$tmp/signup")")
  save_token khach "$(jq -r .access_token "$tmp/signup")"
}
login_member() {
  local name=$1 body
  body=$(jq -nc --arg email "smoke-$RANDOM$RANDOM@example.com" --arg password "$(openssl rand -hex 16)" '{email: $email, password: $password, email_confirm: true}')
  users+=("$(supabase admin /admin/users "$body" | jq -r .id)")
  save_token "$name" "$(supabase apikey '/token?grant_type=password' "$body" | jq -r .access_token)"
}
login_guest
login_member A
login_member B
printf 'X-Test: 1\n' > "$tmp/khong-token"
save_token token-sai "$(sed 's/^Authorization: Bearer //' "$tmp/A")x"

# Gọi API rồi so mã HTTP, và nội dung trả về nếu có $body_want. In request và response
base="" body_want=""
call() {
  local title=$1 want=$2 who=$3 method=$4 path=$5 body=${6:-} code
  code=$(curl -sS -o "$tmp/body" -w '%{http_code}' --max-time 30 -X "$method" -H "@$tmp/$who" \
    -H 'Content-Type: application/json' ${prefer:+-H "Prefer: $prefer"} ${body:+-d "$body"} "$base$path")
  echo
  echo "$title"
  echo "  > [$who] $method $path $body"
  echo "  < HTTP $code $(tr -d '\n' < "$tmp/body" | head -c 200)"
  if [[ ! "$code" =~ ^($want)$ ]]; then
    fail "$title: chờ HTTP $want, nhận $code"
  elif [[ -n "$body_want" ]] && ! jq -e --argjson want "$body_want" '. == $want' "$tmp/body" >/dev/null; then
    fail "$title: chờ $body_want"
  else
    echo "  ĐẠT"
  fi
  body_want=""
}
denied="401|403"
no_token="400|401"
bad_token="400|401|403"
content=$(jq -nc --arg content "$marker" '{content: $content}')

echo
echo "===== $env: GÓP Ý, gọi thẳng Neon"
base=${api[service-feedback]} prefer="return=minimal"
call "Khách gửi góp ý" 201 khach POST /feedback "$content"
# Gửi lần hai: từng có lỗi chỉ xảy ra ở lần gọi đầu của mỗi kết nối
call "User A gửi góp ý" 201 A POST /feedback "$content"
call "Đọc góp ý" "$denied" A GET /feedback
call "Sửa góp ý" "$denied" A PATCH "/feedback?id=gt.0" '{"content":"x"}'
call "Xoá góp ý" "$denied" A DELETE "/feedback?id=gt.0"
call "Khai là người khác" "$denied" A POST /feedback "$(jq -c '. + {user_id: "nguoi-khac"}' <<< "$content")"
call "Đọc bảng migration" "$denied" A GET /schema_migrations
call "Token bị sửa" "$bad_token" token-sai POST /feedback "$content"
call "Không có token" "$no_token" khong-token POST /feedback "$content"

echo
echo "===== $env: CÀI ĐẶT NGƯỜI DÙNG, gọi thẳng Neon"
base=${api[service-user-setting]} prefer="resolution=merge-duplicates"
upsert="/settings?on_conflict=user_id,key"
read_own="/settings?select=key,value&order=key"
call "A lưu cài đặt" "200|201" A POST "$upsert" '{"key":"theme","value":"dark"}'
call "A lưu lại cùng khoá, ghi đè" "200|201" A POST "$upsert" '{"key":"theme","value":"light"}'
call "B lưu cùng khoá" "200|201" B POST "$upsert" '{"key":"theme","value":"blue"}'
body_want='[{"key":"theme","value":"light"}]'
call "A chỉ thấy của mình, giá trị mới" 200 A GET "$read_own"
body_want='[{"key":"theme","value":"blue"}]'
call "B chỉ thấy của mình" 200 B GET "$read_own"
call "Khách ẩn danh lưu" "$denied" khach POST "$upsert" '{"key":"theme","value":"x"}'
body_want='[]'
call "Khách ẩn danh đọc, không thấy gì" 200 khach GET "$read_own"
call "A khai là người khác" "$denied" A POST "$upsert" '{"key":"theme","value":"x","user_id":"nguoi-khac"}'
call "A xoá" "$denied" A DELETE "/settings?key=eq.theme"
call "Khoá sai mẫu" 400 A POST "$upsert" '{"key":"SAI KHOA","value":"x"}'
call "Đọc bảng migration" "$denied" A GET /schema_migrations
call "Token bị sửa" "$bad_token" token-sai GET "$read_own"
call "Không có token" "$no_token" khong-token GET "$read_own"

# --- Qua Kong ---
if [[ -z "$gateway" ]]; then
  gateway=http://localhost:10000
  docker build -q -f docker/gateway/Dockerfile -t api-smoke . >/dev/null
  {
    grep -oE 'DECK_NEON_[A-Z_]+' gateway/kong.yaml | sort -u | sed 's/$/=neon.invalid/'
    echo "DECK_REQUEST_KONG_SECRET=smoke"
    for item in "FEEDBACK service-feedback" "USER_SETTING service-user-setting"; do
      read -r name db <<< "$item"
      host=${api[$db]#https://}
      host=${host%%/*}
      mask "$host"
      echo "DECK_NEON_${name}_HOST_${env^^}=$host" # ghi sau nên thay giá trị giả ở trên
    done
  } > "$tmp/hosts"
  # add-mask in ra cùng luồng: đưa ra log rồi chỉ giữ các dòng biến
  grep '^::add-mask::' "$tmp/hosts" || true
  sed -i '/^::add-mask::/d' "$tmp/hosts"
  docker run -d --name api-smoke -p 127.0.0.1:10000:10000 --env-file "$tmp/hosts" api-smoke >/dev/null
fi
# Chờ Kong khởi động (Render gói free ngủ khi không có ai gọi)
for _ in $(seq 40); do
  code=$(curl -s -o /dev/null -m 10 -w '%{http_code}' "$gateway/favicon.ico") || true
  [[ "$code" != 200 ]] || break
  sleep 3
done
echo
echo "===== $env: QUA KONG $gateway, sẵn sàng: HTTP $code"
base=$gateway prefer=""
call "Khách gửi góp ý" 201 khach POST "/$env/feedback" "$content"
call "Đọc góp ý, không có route" 404 A GET "/$env/feedback"
call "Góp ý không có token" "$no_token" khong-token POST "/$env/feedback" "$content"
# Kong tự thêm on_conflict và Prefer, người gọi không cần biết
call "A ghi đè cài đặt" "200|201" A POST "/$env/user-settings" '{"key":"theme","value":"qua-kong"}'
body_want='[{"key":"theme","value":"qua-kong"}]'
call "A đọc lại cài đặt" 200 A GET "/$env/user-settings?select=key,value"
call "Khách ẩn danh lưu cài đặt" "$denied" khach POST "/$env/user-settings" '{"key":"theme","value":"x"}'
call "Cài đặt không có token" "$no_token" khong-token GET "/$env/user-settings"
call "Xoá cài đặt, không có route" 404 A DELETE "/$env/user-settings"

echo
rows=$(sql service-feedback <<< "SELECT string_agg(user_id, ' ' ORDER BY id) FROM feedback WHERE content = :'marker';")
if [[ "$rows" = "${users[0]} ${users[1]} ${users[0]}" ]]; then
  echo "Trong Neon: 3 góp ý, đúng người gửi. ĐẠT"
else
  fail "Trong Neon phải có 3 góp ý của khách, A, khách, nhưng nhận: ${rows:-không có dòng nào}"
fi
rows=$(sql service-user-setting <<< "SELECT count(*) FROM settings WHERE user_id = ANY (string_to_array(:'users', ' '));")
if [[ "$rows" = 2 ]]; then echo "Trong Neon: 2 cài đặt, mỗi user một dòng. ĐẠT"; else fail "Trong Neon phải có 2 cài đặt, nhận $rows"; fi
exit "$failed"
