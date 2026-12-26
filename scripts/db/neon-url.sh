#!/usr/bin/env bash
# In địa chỉ kết nối (có mật khẩu của owner) của một project Neon ra stdout. Nơi gọi phải tự che trong log.
#   bash scripts/db/neon-url.sh service-feedback-dev
# Cần: jq, NEON_API_KEY (không có thì lấy từ Doppler).
set -euo pipefail
name="${1:?Thiếu tên project Neon}"
key="${NEON_API_KEY:-$(doppler secrets get NEON_API_KEY --plain)}"
org=$(sed -nE 's/.*"(org-[a-z0-9-]+)".*/\1/p' code/infra/terraform/neon/variables.tf)

header=$(mktemp)
trap 'rm -f "$header"' EXIT
printf 'Authorization: Bearer %s\n' "$key" > "$header"
neon() {
  local path=$1
  curl -sSf --retry 3 --max-time 30 -H "@$header" -H 'Accept: application/json' "https://console.neon.tech/api/v2$path"
}

id=$(neon "/projects?org_id=$org&limit=100&search=$name" | jq -r --arg name "$name" '[.projects[] | select(.name == $name) | .id] | if length == 1 then .[0] else empty end')
[[ -n "$id" ]] || { echo "Không tìm thấy đúng một project Neon tên $name" >&2; exit 1; }
neon "/projects/$id/connection_uri?database_name=neondb&role_name=neondb_owner&pooled=false" | jq -er .uri
