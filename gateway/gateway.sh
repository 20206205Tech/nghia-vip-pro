#!/usr/bin/env bash
# Soạn cấu hình Kong bằng curl / Kong Manager, rồi để Kong tự sinh gateway/kong.yaml.
# gateway/kong.yaml là nguồn duy nhất. Không sửa tay, không lưu lại lệnh curl.
#
#   bash gateway/gateway.sh edit    Bật Kong tạm trên máy, nạp kong.yaml hiện tại
#   (curl http://localhost:8001/... hoặc mở http://localhost:8002)
#   bash gateway/gateway.sh save    Xuất cấu hình ra kong.yaml, tắt Kong tạm
#   bash gateway/gateway.sh stop    Tắt Kong tạm, bỏ thay đổi chưa lưu
#   bash gateway/gateway.sh check   Kiểm tra kong.yaml (CI chạy lệnh này)
#
# Bí mật: khi soạn, gõ giá trị giả local-secret-DECK_<TEN> (ví dụ local-secret-DECK_REQUEST_KONG_SECRET).
# Lệnh save đổi nó thành ${{ env "DECK_<TEN>" }}; giá trị thật để trong Doppler.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
file=gateway/kong.yaml
compose() { docker compose -f docker/gateway/docker-compose.yml "$@"; }

# Chạy decK, đặt giá trị giả cho mọi biến DECK_* có trong kong.yaml
deck() {
  local name args=()
  while read -r name; do
    [[ -z "$name" ]] || args+=(-e "$name=local-secret-$name")
  done < <(grep -oE 'env "DECK_[A-Z0-9_]+"' "$file" | cut -d'"' -f2 | sort -u)
  compose run --rm -T "${args[@]}" deck gateway "$@"
}

# File trống mà đem sync sẽ xoá sạch cấu hình Kong
not_empty() {
  local path=$1
  grep -qE '^(services|routes|plugins|consumers|upstreams):' "$path" ||
    { echo "$path không có cấu hình nào, dừng lại" >&2; exit 1; }
}

start() {
  not_empty "$file"
  compose up -d --wait kong
  deck sync - < "$file"
}

dump() { deck dump --yes -o - < /dev/null | sed -E 's/local-secret-(DECK_[A-Z0-9_]+)/${{ env "\1" }}/g'; }

stop() { compose --profile tools down -v --remove-orphans; }

case "${1:-}" in
  edit)
    if [[ -n "$(compose ps -q kong)" ]]; then
      echo "Kong tạm đang chạy, có thể còn thay đổi chưa lưu. Chạy save hoặc stop trước." >&2
      exit 1
    fi
    start
    echo "Admin API: http://localhost:8001 - Kong Manager: http://localhost:8002. Xong thì chạy: bash gateway/gateway.sh save"
    ;;
  save)
    tmp=$(mktemp)
    trap 'rm -f "$tmp"' EXIT
    dump > "$tmp"
    not_empty "$tmp"
    cat "$tmp" > "$file"
    stop
    git --no-pager diff --stat -- "$file"
    ;;
  check)
    trap stop EXIT
    start
    # Kong nhận file rồi xuất lại phải giống hệt: bắt lỗi YAML sai và file sửa tay
    if ! diff -u "$file" <(dump); then
      echo "::error file=$file::kong.yaml khác bản Kong sinh ra. Chạy gateway.sh edit rồi save"
      exit 1
    fi
    echo "kong.yaml đạt"
    ;;
  stop) stop ;;
  *) sed -n '2,13p' "${BASH_SOURCE[0]}"; exit 1 ;;
esac
