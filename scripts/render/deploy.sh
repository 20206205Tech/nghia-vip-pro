#!/usr/bin/env bash
# Đưa Kong lên Render qua Render API: tự điền tên máy Neon, deploy, chờ xong, rồi gọi thử.
# Dùng API vì Terraform của Render không hỗ trợ gói Free. Service phải được tạo sẵn trên Render.
# Cần: jq, RENDER_API_KEY và NEON_API_KEY (không có thì lấy từ Doppler).
set -euo pipefail
service_name=nghia-vip-pro
source scripts/db/neon.sh

token="${RENDER_API_KEY:-$(doppler secrets get RENDER_API_KEY --plain)}"
mask "$token"
(umask 077; printf 'Authorization: Bearer %s\n' "$token" > "$tmp/render")
# In ra nội dung trả về. Lỗi thì in mã HTTP và lời báo của Render rồi dừng
render() {
  local method=$1 path=$2 body=${3:-} code
  code=$(curl -sS -o "$tmp/body" -w '%{http_code}' --max-time 30 -X "$method" -H "@$tmp/render" \
    -H 'Accept: application/json' -H 'Content-Type: application/json' ${body:+-d "$body"} "https://api.render.com/v1$path")
  [[ "$code" = 2?? ]] || { echo "::error::Render $method: HTTP $code $(jq -r '.message // empty' "$tmp/body" 2>/dev/null)" >&2; return 1; }
  cat "$tmp/body"
}

service=$(render GET "/services?name=$service_name&limit=20" |
  jq -c --arg name "$service_name" '[.[].service | select(.name == $name)] | if length == 1 then .[0] else empty end')
[[ -n "$service" ]] || { echo "::error::Không tìm thấy đúng một service Render tên $service_name"; exit 1; }
id=$(jq -r .id <<< "$service")
url=$(jq -r .serviceDetails.url <<< "$service")
mask "$id"

# <database> <tên trong biến DECK_NEON_*> <đường dẫn trên Kong> <env>, mỗi route một dòng
routes=()
for env in dev test stg prod; do routes+=("service-feedback FEEDBACK feedback $env"); done
# Prod chưa có bảng settings
for env in dev test stg; do routes+=("service-user-setting USER_SETTING user-settings $env"); done

# Lấy đủ mọi địa chỉ rồi mới ghi, để không ghi dở dang
hosts=()
for route in "${routes[@]}"; do
  read -r db variable _ env <<< "$route"
  project=$(neon_project_id "$db-$env")
  branch=$(neon "/projects/$project/branches" | jq -r 'first(.branches[] | select(.default)) | .id')
  api=$(neon "/projects/$project/branches/$branch/data-api/neondb" | jq -r .url)
  host=${api#https://}
  host=${host%%/*}
  mask "$host"
  [[ "$host" =~ ^[a-z0-9.-]+\.neon\.tech$ ]] || { echo "::error::Địa chỉ Data API của $db-$env không đúng dạng"; exit 1; }
  hosts+=("DECK_NEON_${variable}_HOST_${env^^} $host")
done
for item in "${hosts[@]}"; do
  read -r name host <<< "$item"
  render PUT "/services/$id/env-vars/$name" "$(jq -nc --arg value "$host" '{value: $value}')" >/dev/null
  echo "Đã điền $name"
done

commit=$(git rev-parse HEAD)
deploy=$(render POST "/services/$id/deploys" "$(jq -nc --arg commit "$commit" '{commitId: $commit}')" | jq -r '.id // empty')
# Đang có bản khác chạy thì Render chỉ xếp hàng, không trả mã deploy: tìm bản mới nhất của commit này
for _ in $(seq 30); do
  [[ -z "$deploy" ]] || break
  sleep "${RETRY_WAIT:-5}"
  deploy=$(render GET "/services/$id/deploys?limit=10" |
    jq -r --arg commit "$commit" 'first(.[].deploy | select(.commit.id == $commit) | .id) // empty')
done
[[ -n "$deploy" ]] || { echo "::error::Render nhận lệnh nhưng không thấy bản deploy của commit này, xem trên Render"; exit 1; }
status=""
for _ in $(seq 90); do
  now=$(render GET "/services/$id/deploys/$deploy" | jq -r .status)
  [[ "$now" = "$status" ]] || echo "Render: $now"
  status=$now
  case "$status" in
    live|*failed|canceled|deactivated) break ;;
    *) sleep "${RETRY_WAIT:-8}" ;;
  esac
done
[[ "$status" = live ]] || { echo "::error::Deploy chưa xong: $status. Xem log trên Render"; exit 1; }

# Không có token: Neon phải trả 401 (400), nghĩa là Kong đã chuyển đúng tới Neon
failed=0
for route in "${routes[@]}"; do
  read -r _ _ path env <<< "$route"
  for _ in $(seq 10); do
    code=$(curl -s -o /dev/null -w '%{http_code}' --max-time 30 -X POST -H 'Content-Type: application/json' -d '{"content":"x"}' "$url/$env/$path") || true
    [[ "$code" != 40[01] ]] || break
    sleep "${RETRY_WAIT:-3}"
  done
  echo "POST /$env/$path, không có token: HTTP $code"
  [[ "$code" = 40[01] ]] || { echo "::error::/$env/$path chưa tới được Neon"; failed=1; }
done
exit "$failed"
