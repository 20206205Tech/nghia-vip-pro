# shellcheck shell=bash
# Hàm dùng chung để gọi Neon API, nạp bằng `source`. Cần: jq, NEON_API_KEY (không có thì lấy từ Doppler).
key="${NEON_API_KEY:-$(doppler secrets get NEON_API_KEY --plain)}"
org=$(sed -nE 's/.*"(org-[a-z0-9-]+)".*/\1/p' code/infra/terraform/neon/variables.tf)
mask() {
  local value=$1
  [[ -z "${GITHUB_ACTIONS:-}" ]] || echo "::add-mask::$value"
}
mask "$key"

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
# Khoá đưa qua file header, không nằm trong tham số dòng lệnh
(umask 077; printf 'Authorization: Bearer %s\n' "$key" > "$tmp/neon")
neon() {
  local path=$1
  curl -sSf --retry 3 --max-time 30 -H "@$tmp/neon" -H 'Accept: application/json' "https://console.neon.tech/api/v2$path"
}

# In ra ID của project Neon theo tên
neon_project_id() {
  local name=$1 id
  id=$(neon "/projects?org_id=$org&limit=100&search=$name" | jq -r --arg name "$name" '[.projects[] | select(.name == $name) | .id] | if length == 1 then .[0] else empty end')
  [[ -n "$id" ]] || { echo "Không tìm thấy đúng một project Neon tên $name" >&2; return 1; }
  echo "$id"
}
