#!/usr/bin/env bash
# Deploy Edge Function feedback lên Supabase nghia-vip-<env>, ghi vào Neon service-feedback-<env>.
#   bash scripts/feedback/deploy.sh <dev|test|stg|prod>
# 1. Chạy migration còn thiếu trên Neon.
# 2. Đặt mật khẩu mới ngẫu nhiên cho role feedback_writer (chỉ gọi được submit_feedback).
# 3. Đặt secret cho hàm rồi deploy.
# Cần: dbmate, jq, psql, npx, doppler. Secret lấy từ Doppler:
#   SUPABASE_ACCESS_TOKEN_<ENV>, NEON_API_KEY, TURNSTILE_SECRET_KEY_<ENV> (bắt buộc với stg, prod)
set -euo pipefail
env="${1:?Thiếu env}"
case "$env" in
  dev|test) origins="http://localhost:3000" ;;
  stg) origins="http://localhost:3000" ;; # stg chưa có domain
  prod) origins="https://20206205.tech" ;;
  *) echo "env phải là dev, test, stg, prod" >&2; exit 1 ;;
esac
suffix="${env^^}"
mask() {
  local value=$1
  [[ -z "${GITHUB_ACTIONS:-}" ]] || echo "::add-mask::$value"
}
get() {
  local name=$1
  doppler secrets get "$name" --plain 2>/dev/null || true
}

turnstile=$(get "TURNSTILE_SECRET_KEY_$suffix")
if [[ -z "$turnstile" ]]; then
  case "$env" in
    dev|test)
      echo "::warning::Doppler chưa có TURNSTILE_SECRET_KEY_$suffix: dùng khoá thử của Cloudflare, captcha luôn đạt"
      turnstile="1x0000000000000000000000000000000AA" ;;
    *) echo "::error::Doppler thiếu TURNSTILE_SECRET_KEY_$suffix"; exit 1 ;;
  esac
fi
mask "$turnstile"

SUPABASE_ACCESS_TOKEN=$(get "SUPABASE_ACCESS_TOKEN_$suffix")
[[ -n "$SUPABASE_ACCESS_TOKEN" ]] || { echo "::error::Doppler thiếu SUPABASE_ACCESS_TOKEN_$suffix"; exit 1; }
export SUPABASE_ACCESS_TOKEN
mask "$SUPABASE_ACCESS_TOKEN"

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
printf 'Authorization: Bearer %s\n' "$SUPABASE_ACCESS_TOKEN" > "$tmp/header"
ref=$(curl -sSf --retry 3 --max-time 30 -H "@$tmp/header" https://api.supabase.com/v1/projects |
  jq -r --arg name "nghia-vip-$env" '[.[] | select(.name == $name) | .id] | if length == 1 then .[0] else empty end')
[[ -n "$ref" ]] || { echo "::error::Không tìm thấy project Supabase nghia-vip-$env"; exit 1; }
mask "$ref"

bash scripts/db/migrate.sh service-feedback "$env" migrate

owner_url=$(bash scripts/db/neon-url.sh "service-feedback-$env")
mask "$owner_url"
password=$(openssl rand -hex 32)
hash_key=$(openssl rand -hex 32)
mask "$password"
mask "$hash_key"
psql "$owner_url" -q -v ON_ERROR_STOP=1 <<< "ALTER ROLE feedback_writer LOGIN PASSWORD '$password';"

# postgres://owner:mk@ep-xxx.region.aws.neon.tech/neondb?... -> role feedback_writer, qua pooler
host_and_path="${owner_url#*@}"
endpoint="${host_and_path%%.*}"
writer_url="postgres://feedback_writer:$password@$endpoint-pooler.${host_and_path#*.}"
mask "$writer_url"

(umask 077; cat > "$tmp/secrets.env" <<EOF
FEEDBACK_DATABASE_URL="$writer_url"
FEEDBACK_HASH_KEY="$hash_key"
FEEDBACK_ALLOWED_ORIGINS="$origins"
TURNSTILE_SECRET_KEY="$turnstile"
EOF
)
supabase() { npx --yes supabase@3.8.0 "$@" --remote="$ref" --workdir code/service-feedback --yes; }
supabase secrets set --env-file "$tmp/secrets.env"
supabase functions deploy feedback --use-api
echo "Đã deploy feedback lên $env"
