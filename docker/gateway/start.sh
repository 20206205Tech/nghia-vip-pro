#!/usr/bin/env bash
# Điền bí mật từ biến môi trường DECK_* vào kong.yaml rồi chạy Kong.
# Thiếu biến thì dừng, không chạy với cấu hình thiếu. Không in giá trị ra log.
set -euo pipefail
umask 077
config=$(cat /gateway/kong.yaml)
for name in $(grep -oE 'env "DECK_[A-Z0-9_]+"' /gateway/kong.yaml | cut -d'"' -f2 | sort -u); do
  value="${!name:-}"
  [[ -n "$value" ]] || { echo "Thiếu biến môi trường $name" >&2; exit 1; }
  # Ký tự khác có thể làm hỏng YAML
  [[ "$value" =~ ^[A-Za-z0-9._~+/=-]+$ ]] || { echo "$name chỉ được chứa chữ, số và . _ ~ + / = -" >&2; exit 1; }
  config="${config//"\${{ env \"$name\" }}"/$value}"
done
printf '%s\n' "$config" > "$KONG_DECLARATIVE_CONFIG"

# Render cho biết cổng qua biến PORT
export KONG_PROXY_LISTEN="0.0.0.0:${PORT:-10000}"
exec /docker-entrypoint.sh kong docker-start
