#!/usr/bin/env bash
# Cấu hình Kong: sửa file trong gateway/src (mỗi API một file), rồi ghép thành gateway/kong.yaml cho Kong đọc.
# Không sửa tay kong.yaml, CI sẽ báo đỏ.
#
#   bash gateway/gateway.sh build   Ghép gateway/src thành kong.yaml, không cần Docker
#   bash gateway/gateway.sh check   Kiểm tra kong.yaml khớp gateway/src và Kong nhận được (CI chạy lệnh này)
#   bash gateway/gateway.sh plan [file cũ]
#                                   Xem sẽ thêm, sửa, xoá gì so với kong.yaml trên origin/main (giống terraform plan)
#   bash gateway/gateway.sh scan    Chỉ tìm bí mật ghi thẳng trong kong.yaml, không cần Docker
#
# Muốn thử bằng curl hoặc Kong Manager trước khi viết vào gateway/src:
#   bash gateway/gateway.sh edit    Bật Kong tạm trên máy, nạp kong.yaml hiện tại
#   (curl http://localhost:8001/... hoặc mở http://localhost:8002)
#   bash gateway/gateway.sh diff    Xem Kong tạm khác gì kong.yaml, để chép vào gateway/src
#   bash gateway/gateway.sh stop    Tắt Kong tạm, bỏ mọi thay đổi trên đó
#
# Bí mật: trong gateway/src viết ${{ env "DECK_<TEN>" }}; trên Kong tạm gõ giá trị giả local-secret-DECK_<TEN>
# (ví dụ local-secret-DECK_REQUEST_KONG_SECRET), lệnh diff tự đổi lại. Giá trị thật để trong Doppler.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
file=gateway/kong.yaml
old="" # Bản cũ để so, chỉ lệnh plan dùng
compose() { docker compose -f docker/gateway/docker-compose.yml "$@"; }

# Chạy decK, đặt giá trị giả cho mọi biến DECK_* có trong kong.yaml
deck() {
  local name args=()
  while read -r name; do
    [[ -z "$name" ]] || args+=(-e "$name=local-secret-$name")
  done < <(grep -ohE 'env "DECK_[A-Z0-9_]+"' "$file" ${old:+"$old"} | cut -d'"' -f2 | sort -u)
  compose run --rm -T "${args[@]}" deck gateway "$@"
}

# File trống mà đem sync sẽ xoá sạch cấu hình Kong
not_empty() {
  local path=$1
  grep -qE '^(services|routes|plugins|consumers|upstreams):' "$path" ||
    { echo "$path không có cấu hình nào, dừng lại" >&2; exit 1; }
}

# Chặn giá trị bí mật ghi thẳng trong YAML. Chỉ in số dòng và tên trường, không in giá trị.
# Bắt theo tên trường / tên header hay gặp, không bắt được mọi trường hợp.
no_secrets() {
  local path=$1
  awk '
    function is_secret(name) {
      name = tolower(name); gsub(/-/, "_", name)
      return name ~ /^(key|token|cookie)$/ || name ~ /(secret|password|passwd|authorization|private_key|api_?key|aws_key|_token|auth_token)$/
    }
    function report(name) { printf "dòng %d: %s\n", NR, name; bad = 1 }
    /\$\{\{ env "DECK_[A-Z0-9_]+" \}\}/ || /\{vault:\/\// { next }
    /:\/\/[^\/@ ]*:[^\/@ ]+@/ { report("mật khẩu trong URL"); next }
    {
      line = $0
      sub(/^[ ]*(- )*/, "", line); gsub(/["\047]/, "", line)
      i = index(line, ":")
      if (i == 0) next
      name = substr(line, 1, i - 1); value = substr(line, i + 1)
      gsub(/^[ ]+|[ ]+$/, "", value)
      if (is_secret(name) && value !~ /^(null|true|false|\[\]|\{\}|)$/) report(name)
    }
    END { exit bad }
  ' "$path" >&2 || {
    echo "$path có vẻ chứa bí mật thật ở các dòng trên. Dùng \${{ env \"DECK_<TEN>\" }} trong gateway/src, hoặc giá trị giả local-secret-DECK_<TEN> trên Kong tạm." >&2
    exit 1
  }
}

start() {
  local config=${1:-$file}
  not_empty "$config"
  compose up -d --wait kong
  deck sync - < "$config"
}

# Chỉ ghi giá trị khác mặc định của Kong, để file ngắn và đọc được khi review
dump() { deck dump --yes --skip-defaults -o - < /dev/null | sed -E 's/local-secret-(DECK_[A-Z0-9_]+)/${{ env "\1" }}/g'; }

stop() { compose --profile tools down -v --remove-orphans; }

case "${1:-}" in
  edit)
    if [[ -n "$(compose ps -q kong)" ]]; then
      echo "Kong tạm đang chạy, có thể còn thay đổi chưa chép vào gateway/src. Chạy diff hoặc stop trước." >&2
      exit 1
    fi
    start
    echo "Admin API: http://localhost:8001 - Kong Manager: http://localhost:8002. Xem thay đổi: bash gateway/gateway.sh diff"
    ;;
  build)
    tmp=$(mktemp)
    trap 'rm -f "$tmp"' EXIT
    bash gateway/build.sh > "$tmp"
    not_empty "$tmp"
    no_secrets "$tmp"
    cat "$tmp" > "$file"
    git --no-pager diff --stat -- "$file"
    ;;
  diff)
    [[ -n "$(compose ps -q kong)" ]] || { echo "Kong tạm chưa chạy. Chạy edit trước." >&2; exit 1; }
    tmp=$(mktemp)
    trap 'rm -f "$tmp"' EXIT
    dump > "$tmp"
    not_empty "$tmp"
    no_secrets "$tmp"
    if diff -u --label kong.yaml --label "Kong tạm" "$file" "$tmp"; then
      echo "Kong tạm giống kong.yaml"
    else
      [[ $? = 1 ]] || exit 1
      echo "Chép phần cần giữ vào gateway/src, rồi chạy: bash gateway/gateway.sh stop && bash gateway/gateway.sh build"
    fi
    ;;
  check)
    # So trước khi bật Kong: lỗi quên build hoặc sửa tay báo ngay
    built=$(bash gateway/build.sh)
    if ! diff -u --label kong.yaml --label "ghép từ gateway/src" "$file" - <<< "$built"; then
      echo "::error file=$file::kong.yaml không khớp gateway/src. Sửa trong gateway/src rồi chạy gateway.sh build"
      exit 1
    fi
    no_secrets "$file"
    trap stop EXIT
    start
    # Kong nhận file rồi xuất lại phải giống hệt: bắt lỗi YAML sai và cách viết khác Kong
    if ! diff -u "$file" <(dump); then
      echo "::error file=$file::Kong hiểu khác cách viết trong gateway/src. Sửa gateway/src theo các dòng + ở trên rồi chạy gateway.sh build"
      exit 1
    fi
    echo "kong.yaml đạt"
    ;;
  plan)
    [[ -z "$(compose ps -q kong)" ]] || { echo "Kong tạm đang chạy. Chạy stop trước." >&2; exit 1; }
    old=$(mktemp)
    trap 'stop >&2; rm -f "$old"' EXIT
    if [[ -n "${2:-}" ]]; then cat "$2" > "$old"; else git show "origin/main:$file" > "$old"; fi
    not_empty "$file"
    # Nạp bản cũ vào Kong tạm rồi hỏi decK bản mới khác gì. Chỉ xem, không đụng Kong thật
    start "$old" >&2
    deck diff - < "$file"
    ;;
  scan) no_secrets "${2:-$file}" ;;
  stop) stop ;;
  *) sed -n '2,18p' "${BASH_SOURCE[0]}"; exit 1 ;;
esac
